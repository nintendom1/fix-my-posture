#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

fail() { echo "Error: $*" >&2; exit 1; }

echo "=== Posture Analysis App Simulator Validation ==="
# A deep run draws everything, so it never leaves a group out. Xcode forwards only TEST_RUNNER_ variables to the tests.
if [[ "${FMP_DEEP:-}" == 1 || "${TEST_RUNNER_FMP_DEEP:-}" == 1 ]]; then
    export TEST_RUNNER_FMP_DEEP=1
    FMP_BASE_REF=""
    echo "Deep run: every slow test in full, whatever changed."
fi
# With FMP_BASE_REF set (a pull request), only the slow tests the change touches run; the quick ones always do.
selection=()
if [[ -n "${FMP_BASE_REF:-}" ]]; then
    python3 scripts/orchestrate/select_tests.py --base "$FMP_BASE_REF" || fail "Could not select the tests."
    chosen="$(python3 scripts/orchestrate/select_tests.py --base "$FMP_BASE_REF" --args)" || fail "Could not select the tests."
    while IFS= read -r line; do [[ -z "$line" ]] || selection+=("$line"); done <<< "$chosen"
fi
python3 -m unittest discover -s scripts/tests -q || fail "Python helper tests failed."
command -v node >/dev/null 2>&1 || fail "Node 20 or later is required for the session replay viewer tests."
node --test tools/session-replay/test/*.test.mjs || fail "Session replay viewer tests failed."
node --test tools/story-editor/test/*.test.mjs || fail "Story editor tests failed."
node --test tools/lib/test/*.test.mjs || fail "Tool launcher tests failed."
python3 scripts/pbxproj.py check || fail "Xcode project Swift registration check failed."
if [[ "${selection[0]:-}" == "none" ]]; then
    echo "=== Validation Successful (no Xcode needed) ==="
    exit 0
fi
command -v swift >/dev/null 2>&1 || fail "The Swift toolchain is required for the AdaptiveTraining package tests."
swift test --package-path "$REPO_ROOT/Packages/AdaptiveTraining" --quiet || fail "AdaptiveTraining package tests failed."
swift test --package-path "$REPO_ROOT/Packages/Narrative" --quiet || fail "Narrative package tests failed."
swift test --package-path "$REPO_ROOT/Packages/StoryProgress" --quiet || fail "StoryProgress package tests failed."
xcodebuild -version >/dev/null 2>&1 || fail "Install full Xcode and select it with xcode-select before running validation."
xcrun --find simctl >/dev/null 2>&1 || fail "The selected Xcode installation does not provide simctl."

DESTINATION="${SIMULATOR_DESTINATION:-}"
if [[ -z "$DESTINATION" ]]; then
    command -v python3 >/dev/null 2>&1 || fail "Python 3 is required to select an installed simulator."
    SDK_VERSION="$(xcrun --sdk iphonesimulator --show-sdk-version)" || fail "Could not read the simulator SDK version."
    # An app built with an older SDK is drawn in the older style on a newer iOS (tab bar), which no phone the app
    # is installed on shows. So prefer a simulator whose iOS this Xcode knows; CI has both kinds.
    SIMULATOR="$(xcrun simctl list devices available -j | SDK_VERSION="$SDK_VERSION" python3 -c '
import json, os, sys
sdk_major = int(os.environ["SDK_VERSION"].split(".")[0])
inventory = json.load(sys.stdin)["devices"]
candidates = []
for runtime, devices in inventory.items():
    if not runtime.startswith("com.apple.CoreSimulator.SimRuntime.iOS-"):
        continue
    version = tuple(int(part) for part in runtime.split("iOS-")[1].split("-"))
    if version < (17,):
        continue
    for device in devices:
        # The layout references are for ordinary iPhones; a foldable keeps a strip of its screen for the clock.
        if "Duo" in device["name"]:
            continue
        if device.get("isAvailable") and device["name"].startswith("iPhone"):
            name = device["name"]
            # Next best is an iPhone SE: at two pixels a point the Duo audit fits the graphics memory of the GitHub Mac,
            # which ran out with an iPhone 16 Pro. The audit leaves out the sheets an SE draws differently.
            is_light = name.startswith("iPhone SE")
            candidates.append((version[0] <= sdk_major, name == "iPhone 15 Pro", is_light, version, name, device["udid"]))
if not candidates:
    sys.exit("No available iPhone simulator with iOS 17+. Install an iOS runtime in Xcode Settings > Components and create an iPhone simulator in Devices and Simulators.")
_, _, _, version, name, udid = max(candidates)
print(udid, name, "(iOS", ".".join(map(str, version)) + ")")
')" || fail "Could not select an iOS simulator. Check the diagnostic above."
    echo "Simulator: ${SIMULATOR#* }, built with the iOS $SDK_VERSION SDK"
    DESTINATION="platform=iOS Simulator,id=${SIMULATOR%% *}"
fi

# Reject physical-device and generic destinations: tests need a concrete simulator.
case "$DESTINATION" in
    "platform=iOS Simulator,"*) ;;
    *) fail "SIMULATOR_DESTINATION must start with 'platform=iOS Simulator,' and identify a simulator by name or id." ;;
esac

# Xcode forwards only TEST_RUNNER_ variables to XCTest, so this is how the layout goldens learn they are on CI.
if [[ -n "${CI:-}" || -n "${GITHUB_ACTIONS:-}" ]]; then
    [[ -z "${TEST_RUNNER_FMP_RECORD_LAYOUT:-}" ]] || fail "Layout recording (TEST_RUNNER_FMP_RECORD_LAYOUT) is not allowed on CI."
    export TEST_RUNNER_FMP_CI=1
fi

echo "Building and running unit tests on $DESTINATION..."
common=(-project "$REPO_ROOT/PostureAnalysisApp.xcodeproj" -scheme PostureAnalysisApp -destination "$DESTINATION"
        -derivedDataPath "$REPO_ROOT/build/validation" CODE_SIGNING_ALLOWED=NO)
started=$SECONDS
xcodebuild build-for-testing "${common[@]}"
echo "Built in $((SECONDS - started)) s"
tests="$REPO_ROOT/build/validation-tests.json"
results="$REPO_ROOT/build/validation-results.xcresult"
rm -rf "$tests" "$results"
xcodebuild test-without-building "${common[@]}" -enumerate-tests -test-enumeration-style flat \
    -test-enumeration-format json -test-enumeration-output-path "$tests" > /dev/null
started=$SECONDS
xcodebuild test-without-building "${common[@]}" -parallel-testing-enabled NO -resultBundlePath "$results" \
    "${selection[@]+"${selection[@]}"}"
echo "Tested in $((SECONDS - started)) s"
summary="$(python3 scripts/orchestrate/test-summary.py "$results")" || fail "${summary:-No test summary.}"
python3 scripts/orchestrate/test_split.py combine --tests "$tests" "${selection[@]+"${selection[@]/#/--skip=}"}" \
    --half "${summary%%$'\n'*}" "$results" || fail "The tests that ran are not the ones that were selected."

echo "=== Validation Successful ==="
