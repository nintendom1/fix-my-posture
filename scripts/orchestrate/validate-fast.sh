#!/usr/bin/env bash
# The fast local validation: build once, then run the tests in two halves on two simulators at the same time, first
# in local time and then (only the date and time zone classes) in UTC. validate-both.sh calls this while it holds the
# validation lock; `validate-both.sh --serial` runs scripts/validate.sh instead, exactly as CI does.
#
#   validate-fast.sh [--sim <id|name>] [--only local|utc]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

SECOND_SIM_NAME="FMP 15 Pro B"
DERIVED="$ROOT/build/validation"
RESULTS="$DERIVED/Logs/Test"
LOGS="$ROOT/build"
SPLIT="$SCRIPT_DIR/test_split.py"
BOUNDED=("python3" "$SCRIPT_DIR/run_bounded.py")
# Deadlines in seconds, each settable from the environment. A stuck test or simulator runner must not hold the
# validation lock forever; these are generous so a slow machine still finishes.
HALF_TIMEOUT="${FMP_HALF_TIMEOUT:-1500}"
CHECK_TIMEOUT="${FMP_CHECK_TIMEOUT:-1500}"
BUILD_TIMEOUT="${FMP_BUILD_TIMEOUT:-2700}"
SHUTDOWN_TIMEOUT="${FMP_SHUTDOWN_TIMEOUT:-60}"

sim=""
only=""
while (($#)); do
    case "$1" in
        --sim) sim="$2"; shift 2 ;;
        --only) only="$2"; shift 2 ;;
        *) echo "Error: unexpected argument: $1" >&2; exit 2 ;;
    esac
done

# Either variable asks for a deep run; `run_half` hands it to the local pass alone.
[[ "${TEST_RUNNER_FMP_DEEP:-}" != 1 ]] || export FMP_DEEP=1
unset TEST_RUNNER_FMP_DEEP

run_start=$SECONDS
stage_start=$SECONDS
python_pid=""
helper_pids=()      # every run_bounded.py still running: each owns a process group that it stops when told to
booted_by_us=()     # simulators this invocation booted, which it shuts down again
finish() {
    local pid sim
    trap - EXIT INT TERM
    # SIGTERM makes each helper stop its whole group, then exit; wait so that nothing outlives the lock.
    for pid in ${helper_pids[@]+"${helper_pids[@]}"}; do kill -TERM "$pid" 2>/dev/null || true; done
    for pid in ${helper_pids[@]+"${helper_pids[@]}"}; do wait "$pid" 2>/dev/null || true; done
    # Bounded too: a CoreSimulator that hangs on shutdown must not hold the validation lock.
    local shutdown_pids=()
    for sim in ${booted_by_us[@]+"${booted_by_us[@]}"}; do
        "${BOUNDED[@]}" --timeout "$SHUTDOWN_TIMEOUT" --grace 2 -- xcrun simctl shutdown "$sim" >/dev/null 2>&1 &
        shutdown_pids+=("$!")
    done
    for pid in ${shutdown_pids[@]+"${shutdown_pids[@]}"}; do wait "$pid" 2>/dev/null || true; done
    printf 'stage %-28s %4ss\n' "TOTAL" "$((SECONDS - run_start))"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mark() { # mark <label>: print how long the stage since the last mark took
    printf 'stage %-28s %4ss\n' "$1" "$((SECONDS - stage_start))"
    stage_start=$SECONDS
}

# --- Two simulators of the same model and runtime ------------------------------------------------------------------
pick="$(python3 "$SCRIPT_DIR/pick_sims.py" --sim "$sim" --second-name "$SECOND_SIM_NAME")" \
    || { echo "Error: could not select two simulators."; exit 1; }
read -r SIM_A SIM_B STATE_A STATE_B <<< "$pick"
echo "Simulators: A=$SIM_A B=$SIM_B ($SECOND_SIM_NAME)"
# Boot both while the build runs.
# A simulator that was already running stays running when this ends; only the ones booted here are shut down.
[[ "$STATE_A" == "Booted" ]] || booted_by_us+=("$SIM_A")
[[ "$STATE_B" == "Booted" ]] || booted_by_us+=("$SIM_B")
xcrun simctl boot "$SIM_A" >/dev/null 2>&1 || true
xcrun simctl boot "$SIM_B" >/dev/null 2>&1 || true

# --- Checks and package tests, at the same time as the build -------------------------------------------------------
# Each check writes its own log, and they run side by side; a failure names the check that failed.
checks_dir="$LOGS/validation-checks"
rm -rf "$checks_dir"; mkdir -p "$checks_dir"
check_pids=(); check_names=(); check_messages=()
start_check() { # start_check <name> <failure message> <command...>
    local name="$1" message="$2"; shift 2
    # The helper itself is the background process, so stopping its pid stops the command's whole tree.
    "${BOUNDED[@]}" --timeout "$CHECK_TIMEOUT" -- "$@" > "$checks_dir/$name.log" 2>&1 &
    check_pids+=("$!"); check_names+=("$name"); check_messages+=("$message"); helper_pids+=("$!")
}
start_check python "Python helper tests failed." python3 -m unittest discover -s scripts/tests -q
start_check viewer "Session replay viewer tests failed." bash -c 'node --test tools/session-replay/test/*.test.mjs'
start_check story-editor "Story editor tests failed." bash -c 'node --test tools/story-editor/test/*.test.mjs'
start_check pbxproj "Xcode project Swift registration check failed." python3 scripts/pbxproj.py check
for package in AdaptiveTraining Narrative StoryProgress; do
    start_check "package-$package" "$package package tests failed." swift test --package-path "$ROOT/Packages/$package" --quiet
done

build_log="$LOGS/validation-build.log"
build_status=0
# In the background and waited for with the shell's own `wait`, so INT and TERM reach the trap at once and `finish` stops it.
"${BOUNDED[@]}" --timeout "$BUILD_TIMEOUT" -- xcodebuild build-for-testing \
    -project "$ROOT/PostureAnalysisApp.xcodeproj" -scheme PostureAnalysisApp \
    -destination "platform=iOS Simulator,id=$SIM_A" -derivedDataPath "$DERIVED" \
    CODE_SIGNING_ALLOWED=NO > "$build_log" 2>&1 &
build_pid=$!
helper_pids+=("$build_pid")
wait "$build_pid" || build_status=$?
helper_pids=("${helper_pids[@]/$build_pid}")
mark "build-for-testing"
# The Python helper tests spend most of their time sleeping on locks, so they keep running beside the simulator tests
# (waited for at the end); every other check finishes first.
checks_status=0
failed_check=""
for index in "${!check_pids[@]}"; do
    if [[ "${check_names[$index]}" == "python" ]]; then python_pid="${check_pids[$index]}"; continue; fi
    if ! wait "${check_pids[$index]}"; then
        echo "Error: ${check_messages[$index]}" >> "$checks_dir/${check_names[$index]}.log"
        checks_status=1
        failed_check="${failed_check:-${check_names[$index]}}"
    fi
done
mark "checks + packages (wait)"
if [[ "$build_status" -ne 0 ]]; then
    printf 'Error: build failed. log=%s\n' "$build_log"
    grep -E 'error:' "$build_log" | tail -n 15 || true
    exit 1
fi
if [[ "$checks_status" -ne 0 ]]; then
    printf '%s log=%s\n' "$(grep -m1 '^Error:' "$checks_dir/$failed_check.log" || echo 'Error: checks failed.')" "$checks_dir/$failed_check.log"
    tail -n 15 "$checks_dir/$failed_check.log"
    exit 1
fi
python3 "$SPLIT" check || { echo "Error: the test lists are out of date."; exit 1; }

# --- Which tests the bundle holds ----------------------------------------------------------------------------------
enum_json="$LOGS/validation-tests.json"
rm -f "$enum_json"  # xcodebuild refuses to overwrite it
xcodebuild test-without-building -project "$ROOT/PostureAnalysisApp.xcodeproj" -scheme PostureAnalysisApp \
    -destination "platform=iOS Simulator,id=$SIM_A" -derivedDataPath "$DERIVED" \
    -enumerate-tests -test-enumeration-style flat -test-enumeration-format json \
    -test-enumeration-output-path "$enum_json" CODE_SIGNING_ALLOWED=NO > "$LOGS/validation-enumerate.log" 2>&1 \
    || { echo "Error: could not list the tests in the bundle. log=$LOGS/validation-enumerate.log"; exit 1; }

# The test code a simulator holds must be the one just built: a stale install would report on old code.
BUILT_APP="$DERIVED/Build/Products/Debug-iphonesimulator/PostureAnalysisApp.app"
BUNDLE_ID="$(plutil -extract CFBundleIdentifier raw "$BUILT_APP/Info.plist")"
runs_built_code() { # runs_built_code <sim>
    local installed file
    installed="$(xcrun simctl get_app_container "$1" "$BUNDLE_ID" app 2>/dev/null)" || return 1
    for file in PostureAnalysisApp.debug.dylib PlugIns/PostureAnalysisAppTests.xctest/PostureAnalysisAppTests; do
        cmp -s "$BUILT_APP/$file" "$installed/$file" || return 1
    done
}

# --- Run one pass: two halves at once ------------------------------------------------------------------------------
run_half() { # run_half <mode> <half> <sim> <bundle> <log> <selection kind>
    local mode="$1" half="$2" simulator="$3" bundle="$4" log="$5" kind="$6"
    local args=()
    while IFS= read -r line; do args+=("$line"); done < <(python3 "$SPLIT" args "$kind")
    local env_args=()
    if [[ "$mode" == "utc" ]]; then env_args+=(TEST_RUNNER_TZ=UTC)
    elif [[ "${FMP_DEEP:-}" == 1 ]]; then env_args+=(TEST_RUNNER_FMP_DEEP=1); fi
    rm -rf "$bundle"
    # exec: the background pid must be the helper, not a subshell around it.
    exec env "${env_args[@]+"${env_args[@]}"}" "${BOUNDED[@]}" --timeout "$HALF_TIMEOUT" -- xcodebuild test-without-building \
        -project "$ROOT/PostureAnalysisApp.xcodeproj" -scheme PostureAnalysisApp \
        -destination "platform=iOS Simulator,id=$simulator" -derivedDataPath "$DERIVED" \
        -parallel-testing-enabled NO -resultBundlePath "$bundle" \
        "${args[@]+"${args[@]}"}" CODE_SIGNING_ALLOWED=NO > "$log" 2>&1
}

# Waits for both halves. A half that timed out or was killed (status 124 or 128 and up) means a broken runner, so the
# other half is stopped at once instead of being left to run to its own deadline. A half that merely failed tests is not.
wait_halves() { # wait_halves <pid a> <pid b>; sets WAIT_A and WAIT_B
    local pid_a="$1" pid_b="$2" done_a=0 done_b=0
    WAIT_A=0; WAIT_B=0
    while [[ "$done_a" -eq 0 || "$done_b" -eq 0 ]]; do
        if [[ "$done_a" -eq 0 ]] && ! kill -0 "$pid_a" 2>/dev/null; then
            wait "$pid_a" || WAIT_A=$?; done_a=1
            if [[ "$WAIT_A" -ge 124 && "$done_b" -eq 0 ]]; then kill -TERM "$pid_b" 2>/dev/null || true; fi
        fi
        if [[ "$done_b" -eq 0 ]] && ! kill -0 "$pid_b" 2>/dev/null; then
            wait "$pid_b" || WAIT_B=$?; done_b=1
            if [[ "$WAIT_B" -ge 124 && "$done_a" -eq 0 ]]; then kill -TERM "$pid_a" 2>/dev/null || true; fi
        fi
        [[ "$done_a" -eq 1 && "$done_b" -eq 1 ]] || sleep 1
    done
}

run_pass() { # run_pass <mode>; prints the combined line, returns 0 when both halves pass and all tests ran
    local mode="$1" kind_a kind_b
    if [[ "$mode" == "utc" ]]; then kind_a=utc-a; kind_b=utc-b; else kind_a=a; kind_b=b; fi
    local bundle_a="$RESULTS/fast-$mode-a.xcresult" bundle_b="$RESULTS/fast-$mode-b.xcresult"
    local log_a="$LOGS/validation-$mode-a.log" log_b="$LOGS/validation-$mode-b.log"
    mkdir -p "$RESULTS"
    local status_a=0 status_b=0
    unset TEST_RUNNER_TZ
    run_half "$mode" A "$SIM_A" "$bundle_a" "$log_a" "$kind_a" & pid_a=$!
    run_half "$mode" B "$SIM_B" "$bundle_b" "$log_b" "$kind_b" & pid_b=$!
    helper_pids+=("$pid_a" "$pid_b")
    wait_halves "$pid_a" "$pid_b"
    status_a=$WAIT_A; status_b=$WAIT_B
    helper_pids=("${helper_pids[@]/$pid_a}"); helper_pids=("${helper_pids[@]/$pid_b}")
    mark "$mode tests (both halves)"
    local halves=() failed=0 half bundle log status summary
    local simulator
    for simulator in "$SIM_A" "$SIM_B"; do
        if ! runs_built_code "$simulator"; then
            failed=1
            printf '%s: simulator %s does not hold the code just built, so its result does not count.\n' "$mode" "$simulator"
        fi
    done
    for half in a b; do
        bundle="$RESULTS/fast-$mode-$half.xcresult"; log="$LOGS/validation-$mode-$half.log"
        status="status_$half"; summary=""
        if [[ -d "$bundle" && -f "$bundle/Info.plist" ]] && summary="$(python3 "$SCRIPT_DIR/test-summary.py" "$bundle" 2>&1)"; then
            :
        else
            summary="${summary:-}"
        fi
        if [[ "$summary" == *"xcresulttool could not run:"* ]]; then
            printf 'RUNNER_ERROR: xcresulttool could not be launched. log=%s\n' "$log" >&2
            return 2
        fi
        halves+=(--half "${summary%%$'\n'*}" "$bundle")
        if [[ "$summary" == *$'\n'* ]]; then printf '%s\n' "${summary#*$'\n'}"; fi
        if [[ "${!status}" -ne 0 ]]; then
            failed=1
            printf '%s half %s: xcodebuild exited %s. log=%s\n' "$mode" "$half" "${!status}" "$log"
            grep -E '(error:|Test Case .*failed|Testing failed|\*\* TEST FAILED)' "$log" | tail -n 5 || true
        fi
    done
    local combined=0
    line="$(python3 "$SPLIT" combine --tests "$enum_json" --mode "$mode" "${halves[@]}")" || combined=1
    printf '%s: %s logs=%s,%s\n' "$mode" "$line" "$LOGS/validation-$mode-a.log" "$LOGS/validation-$mode-b.log"
    local tier=short deep_only
    [[ "$mode" != "local" || "${FMP_DEEP:-}" != 1 ]] || tier=deep
    deep_only="$(cat "$log_a" "$log_b" | grep -c 'Test skipped - deep-only' || true)"
    printf '%s: %s run, %s deep-only skipped\n' "$mode" "$tier" "$deep_only"
    if [[ "$tier" == deep && "$deep_only" -ne 0 ]]; then
        failed=1
        printf '%s: the tests did not know that this run is deep.\n' "$mode"
    fi
    [[ "$failed" -eq 0 && "$combined" -eq 0 ]]
}

overall=0
for mode in local utc; do
    [[ -z "$only" || "$only" == "$mode" ]] || continue
    if run_pass "$mode"; then :; else
        code=$?
        [[ "$code" -ne 2 ]] || exit 2
        overall=1
    fi
done
if [[ -n "$python_pid" ]]; then
    if wait "$python_pid"; then :; else
        echo "Error: Python helper tests failed." >> "$checks_dir/python.log"
        printf '%s log=%s\n' "$(grep -m1 '^Error:' "$checks_dir/python.log" || echo 'Error: Python helper tests failed.')" "$checks_dir/python.log"
        tail -n 15 "$checks_dir/python.log"
        overall=1
    fi
    python_pid=""
    mark "python tests (wait)"
fi
exit "$overall"
