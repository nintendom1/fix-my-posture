#!/usr/bin/env bash
# Drives the DEBUG agent bridge in a running Debug build, through files in the app's container.
# No network and no second app: simulators use simctl's container path, the phone uses devicectl device copy.
#
#   scripts/agent/app.sh <sim-id|device> launch [launch-json]   start the app with FMP_AGENT (default {"sandbox":true})
#   scripts/agent/app.sh <sim-id|device> send '<command-json>'   send one command, print the reply
#   scripts/agent/app.sh <sim-id|device> state                   shortcut for {"command":"state"}
#   scripts/agent/app.sh <sim-id|device> shot                    screenshot; prints where the PNG is
#   scripts/agent/app.sh <sim-id|device> sheet                   one HTML contact sheet of every screen
#
# "device" means the owner's iPhone (UDID below); another phone is its UDID (8 hex, a dash, 16 hex). A simulator id is a
# 36-character UUID.
# See docs/agent-testing.md for the rules (low volume, sandbox, screenshots stay in the container).
set -euo pipefail

# The simulator build keeps the project's bundle id; the phone build is re-signed with the owner's team id.
SIM_BUNDLE_ID="com.postureanalysis.PostureAnalysisApp"
PHONE_BUNDLE_ID="com.nm2w3jmg55.PostureAnalysisApp"
PHONE_UDID="00008130-0011092C1481001C"
AGENT_DIR="Library/Caches/agent"
SHEET_ROUTES=(train routines progress posture library history postureHistory settings root)

target="${1:?usage: scripts/agent/app.sh <sim-id|device> launch|send|shot|state|sheet [args]}"
action="${2:?usage: scripts/agent/app.sh <sim-id|device> launch|send|shot|state|sheet [args]}"
shift 2

if [[ "$target" == "device" ]]; then
    kind="device"
    udid="$PHONE_UDID"
    BUNDLE_ID="$PHONE_BUNDLE_ID"
elif [[ "$target" =~ ^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{16}$ ]]; then
    # A physical device's UDID, such as 00008130-0011092C1481001C.
    kind="device"
    udid="$target"
    BUNDLE_ID="$PHONE_BUNDLE_ID"
elif [[ "$target" =~ ^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$ ]]; then
    kind="sim"
    udid="$target"
    BUNDLE_ID="$SIM_BUNDLE_ID"
else
    echo "Error: first argument must be 'device' or a simulator UUID." >&2
    exit 2
fi

# Replies and (for the phone) copied PNGs land here, outside the repository.
work_root="${TMPDIR:-/private/tmp}/fmp-agent-$(id -u)"
umask 077
mkdir -p "$work_root"
chmod 700 "$work_root"
if [[ -L "$work_root" || ! -O "$work_root" ]]; then
    echo "Error: $work_root is not a private directory owned by you." >&2
    exit 1
fi
work="$work_root/$udid"
mkdir -p "$work"

sim_agent_dir() {
    local container
    container="$(xcrun simctl get_app_container "$udid" "$BUNDLE_ID" data)"
    echo "$container/$AGENT_DIR"
}

device_copy_to() { # local file, remote relative path
    xcrun devicectl device copy to --device "$udid" --domain-type appDataContainer \
        --domain-identifier "$BUNDLE_ID" --source "$1" --destination "$2" >/dev/null
}

device_copy_from() { # remote relative path, local file
    xcrun devicectl device copy from --device "$udid" --domain-type appDataContainer \
        --domain-identifier "$BUNDLE_ID" --source "$1" --destination "$2" >/dev/null 2>&1
}

# Waits up to $2 seconds for a reply file; leaves it in $work and returns its local path.
wait_for_reply() { # outbox file name, seconds
    local name="$1" deadline=$((SECONDS + $2))
    while ((SECONDS < deadline)); do
        if [[ "$kind" == "sim" ]]; then
            local path
            path="$(sim_agent_dir)/outbox/$name"
            if [[ -f "$path" ]]; then echo "$path"; return 0; fi
        else
            if device_copy_from "$AGENT_DIR/outbox/$name" "$work/$name"; then echo "$work/$name"; return 0; fi
        fi
        sleep 0.3
    done
    return 1
}

next_number() {
    # The next unused number: one past the highest reply in the outbox, tracked locally for the phone.
    local counter="$work/counter"
    local n=0 stored
    if [[ -f "$counter" && ! -L "$counter" ]]; then
        stored="$(head -c 12 "$counter")"
        # Only a bounded decimal number is ever used in arithmetic; anything else restarts the count.
        if [[ "$stored" =~ ^[0-9]{1,9}$ ]]; then n=$((10#$stored)); fi
    fi
    n=$((n + 1))
    echo "$n" >"$counter"
    echo "$n"
}

do_launch() {
    local json="${1:-}"
    if [[ -z "$json" ]]; then json='{"sandbox":true}'; fi
    rm -f "$work/counter"
    if [[ "$kind" == "sim" ]]; then
        xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
        SIMCTL_CHILD_FMP_AGENT="$json" xcrun simctl launch "$udid" "$BUNDLE_ID" >/dev/null
    else
        xcrun devicectl device process launch --device "$udid" --terminate-existing \
            --environment-variables "{\"FMP_AGENT\": $(python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$json")}" \
            "$BUNDLE_ID" >/dev/null
    fi
    local ready
    ready="$(wait_for_reply ready.json 30)" || { echo "The bridge did not report ready. Is this a Debug build?" >&2; exit 1; }
    cat "$ready"
}

do_send() {
    local json="$1" n
    n="$(next_number)"
    if [[ "$kind" == "sim" ]]; then
        local dir
        dir="$(sim_agent_dir)"
        printf '%s' "$json" >"$dir/inbox/$n.json.tmp"
        mv "$dir/inbox/$n.json.tmp" "$dir/inbox/$n.json"
    else
        printf '%s' "$json" >"$work/$n.json"
        device_copy_to "$work/$n.json" "$AGENT_DIR/inbox/$n.json"
    fi
    local reply
    reply="$(wait_for_reply "$n.json" 20)" || { echo "No reply to command $n within 20 seconds." >&2; exit 1; }
    cat "$reply"
    LAST_REPLY="$reply"
    LAST_N="$n"
}

# Where a reply's PNG is: in the container for a simulator, copied beside the reply for the phone.
png_path() {
    local n="$1"
    if [[ "$kind" == "sim" ]]; then
        echo "$(sim_agent_dir)/outbox/$n.png"
    else
        device_copy_from "$AGENT_DIR/outbox/$n.png" "$work/$n.png"
        echo "$work/$n.png"
    fi
}

case "$action" in
    launch)
        do_launch "${1:-}"
        ;;
    send)
        do_send "${1:?send needs a command JSON}"
        ;;
    state)
        do_send '{"command":"state"}'
        ;;
    shot)
        do_send '{"command":"screenshot"}' >/dev/null
        png_path "$LAST_N"
        ;;
    sheet)
        sheet="$work/sheet-$(date +%Y%m%dT%H%M%S).html"
        {
            echo '<!doctype html><meta charset="utf-8"><title>Agent contact sheet</title>'
            echo '<body style="font:14px -apple-system;background:#111;color:#eee;display:flex;flex-wrap:wrap;gap:12px;padding:12px">'
        } >"$sheet"
        for route in "${SHEET_ROUTES[@]}"; do
            do_send "{\"command\":\"route\",\"route\":\"$route\"}" >/dev/null
            sleep 1
            do_send '{"command":"screenshot"}' >/dev/null
            printf '<figure style="margin:0"><img src="file://%s" style="height:560px"><figcaption>%s</figcaption></figure>\n' \
                "$(png_path "$LAST_N")" "$route" >>"$sheet"
        done
        echo "$sheet"
        ;;
    *)
        echo "Error: unknown action '$action'. Use launch, send, shot, state or sheet." >&2
        exit 2
        ;;
esac
