# Re:Mamoritai

*Fix My Posture*

Native SwiftUI app for iPhone: camera-guided workouts with a story companion, and posture analysis from still photos and a live camera preview using on-device Apple Vision. The installed app is **Re:Mamoritai**; the bundle ID, Xcode project, scheme and repository keep their earlier names. The app has Home, Routines, Progress, and Posture tabs. Photos and camera frames stay on the device.

## Features

- Camera-guided workouts, saved routines, exercise guidance, and workout history.
- A story that follows your training week ([Story mode](docs/story-mode.md)).
- Geometric posture measurements, baseline comparisons, and manual landmark editing.
- Optional on-device workout reminders, including a notification character.
- Live posture feedback from the front or rear camera.
- Layouts for foldable iPhones ([Foldable iPhones](docs/foldable.md)).

## Requirements

- Xcode 16.4 or later with an iOS 17 or later simulator runtime.
- An iPhone running iOS 17 or later for device installation.

## Build and run on iPhone

Connect and unlock the phone, trust the Mac, enable Developer Mode, and pair the phone in Xcode if prompted. Then run:

```bash
make ios-devices
cp ios.local.env.example ios.local.env
```

For first-time signing, add your Apple account in Xcode → Settings → Accounts. In the app target's **Signing & Capabilities**, enable automatic signing, choose a team (a Personal Team works), and set a unique bundle identifier. Copy the 10-character `DEVELOPMENT_TEAM` from the target's build settings or `project.pbxproj` into `IOS_TEAM_ID`. For an initial run from Xcode, in **Build Settings** override Debug's **Code Signing Allowed** to `YES` and **Code Signing Identity** to `Apple Development`, select your iPhone, and press **Cmd + R** once to establish signing and device registration. `make ios` supplies these signing overrides automatically.

Set `IOS_DEVICE`, `IOS_TEAM_ID` (your 10-character Apple development team ID), and the same unique `IOS_BUNDLE_ID` in the ignored `ios.local.env`. Run `make ios` to build, sign, install, and launch the Debug app. Keep the bundle ID the same when updating the app so it uses the existing app container. Signing may contact Apple for provisioning assets; posture processing stays on-device. `bash scripts/run-ios.sh` runs the same installer directly.

## Tools

Double-click a file in the repository root in Finder to open a tool. Terminal opens running its server, your browser opens the page, and Ctrl-C or closing the window stops it. Opening it again while it runs just reopens the page.

| File | Same as | Needs |
|---|---|---|
| `Story Editor.command` | `make story` | Node 20+, Swift |
| `Session Replay.command` (recordings and Movement Lab dashboard) | `make viewer` | Node 20+ |

The first time macOS may ask you to approve opening the file (right-click → Open). To open one from a script or an LLM agent, run `open "Story Editor.command"` from the repository root.

## Validate

```bash
./scripts/validate.sh
```

This runs the Python, Node, Swift package, project-registration, and app simulator tests. It selects an installed iPhone simulator on the newest iOS 17+ runtime; set `SIMULATOR_DESTINATION`, for example `platform=iOS Simulator,name=iPhone 15 Pro,OS=18.6`, to choose one. Full Xcode and an installed simulator runtime are required. No physical phone or signing team is needed. Results go under `build/validation/`.

## Movement Lab

The Movement Lab runs deterministic synthetic pose scenarios through the workout counting pipeline. Use it to check analyzer changes without a person or physical phone; it still needs Xcode and an installed iOS simulator.

From the repository root:

```bash
node tools/session-replay/lab.mjs presets
node tools/session-replay/lab.mjs run --preset <id>
make viewer
```

`presets` accepts `--exercise ID` and `--sim ID`; `run` accepts `--sim ID` and `--mode pipeline|coach` (default `pipeline`). Both CLI commands run XCTest on an iOS simulator, using the default ID in `tools/session-replay/lib/lab/runner.mjs`; pass `--sim ID` to select an installed simulator on your machine. `make viewer` starts the local Runs and Scenario coverage dashboards; it requires Node 20 or later and no Node packages, but no simulator. See [Workout Session Recordings and Movement Lab](docs/diagnostics.md) for details.

## Story editor

`make story` opens a local editor for the story scenes (`PostureAnalysisApp/Resources/Story/scenes/`): the screenplay with a phone preview beside it. It needs Node 20 or later and a Swift toolchain (to build `narrative-tool`), and listens on 127.0.0.1 only. See [Story scenes](docs/story.md) and [the protocol](tools/story-editor/PROTOCOL.md).

## Gitleaks

Install Gitleaks with `brew install gitleaks`. Before every commit, scan the staged snapshot:

```bash
gitleaks git . --pre-commit --staged --redact --exit-code=1
```

To scan all locally available Git history:

```bash
gitleaks git . --log-opts="--all" --redact --exit-code=1
```

The [Gitleaks workflow](.github/workflows/gitleaks.yml) scans full history on pushes and pull requests. `./scripts/validate.sh` does not run Gitleaks.

## Assets and acknowledgements

See [Design/AppIcon/README.md](Design/AppIcon/README.md) to export the app icon and [Design/NotificationCharacter/README.md](Design/NotificationCharacter/README.md) to render notification portraits. Credits and licenses are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and in the app under **Settings → Acknowledgements**.

## Limits

The posture measurements are geometric observations, not medical advice or diagnoses. Live tracking needs a physical camera, adequate lighting, and a visible body. Live measurements are not saved or compared with stored baselines; see [Realtime posture check](docs/realtime.md). Voice commands are English-only, require on-device recognition, and can mishear in noise or speaker music; headphones can help, and touch controls remain available. See [Voice control](docs/workout.md#voice-control).

## Agent workflow index

Project-local skills load on demand. Codex reads `.agents/skills/`; Claude Code reads matching copies in `.claude/skills/`.

- [Herdr orchestration](.agents/skills/herdr-orchestration/SKILL.md)
- [Implementer workflow](.agents/skills/implementer-workflow/SKILL.md)
- [Mutation checks](.agents/skills/mutation-checks/SKILL.md)
- [Review workflow](.agents/skills/review-workflow/SKILL.md)
- [PR handoff](.agents/skills/pr-handoff/SKILL.md)
