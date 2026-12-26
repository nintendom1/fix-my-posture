# Agent testing (DEBUG bridge)

A DEBUG-only interface lets an agent or script drive the running app and read screens back. It exists only when the
app is launched with the `FMP_AGENT` environment variable. Release builds contain none of it: every file in
`PostureAnalysisApp/AgentBridge/` is wrapped in `#if DEBUG`, and `AgentBridgeReleaseSafetyTests` checks that, and that
no code outside the folder names a bridge symbol outside `#if DEBUG`.

## Rules

- **Low volume.** `audioGain` defaults to `0.15`. Keep it low; raise it only when a check needs it.
- **Never run against real data without a sandbox.** Use `{"sandbox":true}`. Without it only `state`, `screenshot`,
  `layout`, `audio`, `frames` and `route` (non-saving screens) work; every other command replies that a sandbox is
  required.
- **Screenshots stay in the container.** PNGs are written to `Library/Caches/agent/outbox/` in the app container. Do not
  commit them or paste them into issues or PRs. `state` returns record counts, never contents.

## Launch JSON (`FMP_AGENT`)

All keys optional: `sandbox`, `seed` (with `sandbox`, starts the sandbox empty), `now` (ISO 8601, freezes the clock),
`route`, `skipOpening`, `reduceMotion`, `textSize` (`large`, `accessibility3`, ...), `audioGain` (0 to 1, default 0.15).
`skipOpening` is reported in `state` for the opening screens to read; `now` is frozen until `setNow` changes it.

The sandbox uses `Library/Caches/agent/sandbox` for the store, its own preferences suite, and a scheduler that drops
every notification request.

## Commands

Write `Library/Caches/agent/inbox/<n>.json`; read `outbox/<n>.json` (and `<n>.png`). `{"command": ...}` with:
`state`, `screenshot`, `route` (`"route"`: train, routines, progress, posture, library, history, postureHistory,
settings (the tab, at its root), root, dismiss; calibration, livePostureCheck and workout (an Air Squat set) need a sandbox), `action` (sandbox; `selectTab`, `popToRoot`,
`dismissFullScreen`), `layout` (elements, frames, overlaps, interactive targets under 44 pt), `fold` (window, safe area, fold regions,
hinge, gravity and camera angles, for foldable iPhones; send it twice, since motion and hinge updates arrive after the
first), `animation` (sandbox; replies `supported:false` until wired), `story` (sandbox; the saved story state, see `docs/story-mode.md`), `setNow` (sandbox; `"date"`, or none for real time), `audio` (reports the
audio director's snapshot: track, area, level, session category, silence reasons, engine, workout, last error and `launchGain`; `audioGain` scales all music and effects, is never saved, and 0 is silent),
`frames` (dropped-frame counter; `"argument":"reset"`).

## Script

`scripts/agent/app.sh <sim-id|device> launch|send|shot|state|sheet` wraps `simctl` (simulator) and
`devicectl device copy` (`device` = the owner's iPhone). `launch` defaults to `{"sandbox":true}`; `send '<json>'`;
`shot` prints the PNG's path; `sheet` writes one HTML contact sheet of every main screen.
