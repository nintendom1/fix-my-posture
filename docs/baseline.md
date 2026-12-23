# Behaviour baseline

This file records current behaviour and coverage for behaviour-preserving changes. Update it when a listed guarantee or gap changes. Detailed rules belong in the linked owner docs.

## Test environment

`./scripts/validate.sh` is the full validation entry point. It runs:

1. `python3 -m unittest discover -s scripts/tests -q`.
2. `node --test tools/session-replay/test/*.test.mjs` and `node --test tools/story-editor/test/*.test.mjs` (Node 20 or later).
3. `python3 scripts/pbxproj.py check`.
4. `swift test --package-path Packages/<Name> --quiet` for `AdaptiveTraining`, `Narrative` and `StoryProgress`.
5. Full Xcode and `simctl` checks.
6. App XCTest: `xcodebuild build-for-testing`, then `test-without-building` on one simulator with `-derivedDataPath build/validation -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`, each timed on its own.

`SIMULATOR_DESTINATION` must start with `platform=iOS Simulator,` and name an installed simulator. When unset, the script selects an iPhone 15 Pro on the newest iOS 17+ runtime that has one, because the layout references are measured on it; without one it takes an iPhone SE, then any other iPhone, never a foldable. It prefers a simulator whose iOS is no newer than the selected Xcode's SDK: an app built with an older SDK draws older tab bars on a newer iOS, which the Duo audit would report. GitHub's Mac uses the iPhone SE: drawing the Duo audit on an iPhone 16 Pro (three pixels a point) ran out of its graphics memory. An SE shows a Duo-sized window's sheet as a narrow card, so the audit leaves sheets out there, in a deep run too. A green run on an SE, and so on GitHub, says nothing about the sheets; only a run on an iPhone 15 Pro does. `WorkoutSessionReplayTests.testLocalRecordingsReplayToWhatThePhoneCounted` skips unless `FMP_SESSION_DIR` or `TEST_RUNNER_FMP_SESSION_DIR` names a recordings folder. CI uses Xcode 16.4 on `macos-15` and skips markdown-only changes. GitHub's runners use UTC, so date-string tests must pin a time zone; reproduce locally with `TEST_RUNNER_TZ=UTC ./scripts/validate.sh` (xcodebuild passes `TEST_RUNNER_`-prefixed variables to the test process without the prefix).

### Short and deep runs

The short run is the default, locally and on GitHub. It draws a sample of the slow matrices. The deep run draws all of them. `--deep` and `FMP_DEEP=1` mean the same for `validate-both.sh`, with or without `--serial`: its local pass is deep, its UTC pass is not. `FMP_DEEP=1 ./scripts/validate.sh` works too. A deep run ignores `FMP_BASE_REF`, so it never leaves a group out.

Run the deep run on the top of a stack before its PRs open, and after a fix to layout or workout code.

The owner's limit for the short run is 2 minutes of tests once everything is compiled; 30 seconds is the goal. The goal is not met anywhere. The limit holds in some places only:

| Run (tests only, already compiled) | Time | Within 2 minutes |
| --- | --- | --- |
| Short, two iPhone 15 Pro simulators (`validate-both.sh`), slower half | 115 s; 131 to 162 s with several other builds running | Yes, unless the Mac is very busy |
| Short, one iPhone 15 Pro (`--serial`, `validate.sh`) | about 210 s | No |
| Short, one iPhone SE as on GitHub: a push to `main`, or a pull request to shared code | 189 to 237 s | No |
| Same SE, a pull request to a Story file | 153 to 174 s | No |
| Same SE, a pull request to a workout screen | 194 s on a very busy Mac | No |
| Same SE, a pull request to Settings | 73 to 101 s | Yes |
| Deep, two iPhone 15 Pro simulators, slower half | about 400 s | Not meant to |

These were measured on the developer's Mac in December 2026, the higher numbers with other builds running. GitHub's own Mac is slower and has not been measured. Starting the simulators and installing the app adds about 20 to 70 s.

What keeps it there:

- **A drawing costs only what its caller uses.** `SnapshotHost.render` lays a screen out and measures it. It makes a picture only when the caller gives an `imageScale` or pictures are asked for, and a PNG or an attachment only when pictures are asked for. When a test fails after a render, its last screen is drawn and attached.
- **Wait for a condition, not for a time.** `AtRest.wait(for:)` ends when nothing on the window has moved for a tenth of a second and three delivered frames, so a busy Mac waits longer by itself. `SnapshotHost` always waits for the layout to settle. Give it `eases: true` for a screen that eases into place, and an `until:` condition for what a screen's own timer does later; the layout must settle again after it. A wait that runs out fails the test (3 seconds, longer only while the Mac is too busy to draw), so nothing is measured on its way. `AtRestTests` shows it with a screen that never stops.
- **Free each window at once.** `SnapshotHost.render` does. A test that opens windows in a loop needs an `autoreleasepool` around each round, or every window stays in memory until the test ends: the audit once held 240 of them, 1.7 GB.
- **Animate only where the check is about moving.** The hosted skip card and chooser tests take `animated: false`.

A test says which tier it is in: `TestTier.cases(all, short:)` for a matrix, `skipUnlessDeep()` for a repeat. Both are in `Tests/Support/SnapshotHost.swift`. The Duo audit's short windows are `DuoPostureFixtures.sample`.

### Selection by change

`scripts/orchestrate/select_tests.py --base <ref>` compares with where the branch left `<ref>`. The quick tests always run. The slow groups run only for the paths it maps to them. A file in a feature's folder also brings the groups of every other feature that uses a type it declares: `HomeStyle.swift` brings Story's, because Story draws with it. It follows the users of the users too: `StoryPane.swift` brings Home's drawings, because one of them draws the player around it. It stops only at the files that put every screen together, the app's shell and the Duo audit with its fixtures. About a third of the feature files select everything this way, most of them exercise definitions and analysis. The script reads that from the source each time, so there is no list to keep. It finds a type by its name; a file that reaches one only through an inferred value is not found, and the run on `main` is what covers that. A shared or unmapped path selects everything. A change to docs, tools or unrelated scripts needs no Xcode. GitHub compares a pull request with its own base; a push to `main` runs the whole short run. Local runs do not select: `validate-both.sh` always runs everything. A run fails unless the tests in its result are exactly the selected ones, by name, or when Xcode's list of tests is empty or has an unknown form.

### Fast local run

`scripts/orchestrate/validate-both.sh` is the orchestrator's local run (CI keeps using `./scripts/validate.sh`; `validate-both.sh --serial` runs it the CI way, one simulator, whole suite, once per time zone). It does the same checks faster:

1. The Python, Node, `pbxproj` and package checks run while `xcodebuild build-for-testing` builds once.
2. The tests run twice at once with `test-without-building`, on two iPhone 15 Pro simulators of the same runtime (the second is created as `FMP 15 Pro B` when missing). Half A names its classes in `scripts/orchestrate/test-halves.txt`; half B skips exactly those, so a new class lands in B without anyone listing it. The halves are balanced by measured time (`scripts/orchestrate/test_split.py balance`). A calm half holds the load-sensitive classes if one only fails when both run together.
3. The UTC pass runs only the classes in `scripts/orchestrate/utc-classes.txt`, without the slow groups of `select_tests.py` (CI runs in UTC). `python3 scripts/orchestrate/test_split.py check`, run by the Python tests, fails when a test file that uses `Date`, `Calendar`, `TimeZone`, `DateFormatter`, `DateComponents` or `ISO8601DateFormatter` has a class missing from the list. When in doubt, add the class.
4. The tests both halves ran are compared by name with the tests the bundle holds (`xcodebuild -enumerate-tests`). A test that never ran or ran twice, a failed half or a half without a summary fails the whole run.

The picture-only snapshot classes (`MenuReskinSnapshotTests`, `SettingsResultsSnapshotTests`, `CameraGlassSnapshotTests`, `LightMenuSnapshotTests`; 21 tests that write PNGs and assert only that they rendered) skip unless `FMP_PICTURES=1`. `scripts/orchestrate/pictures.sh` runs just them and writes the pictures under `build/agents/p07`, `p08`, `p09` and `p18`. Other classes that draw screens write their pictures only then too: give their names as well (`pictures.sh StoryPlayerViewTests`). `EveryScreenOpensTests` renders each main screen once from its fixture, so a crash or a layout that never settles is still caught in the normal run. CI skips them as well, because `validate.sh` leaves the flag unset; run the script when you want the pictures.

Other checks:

- `make design-snapshots` runs the fixed-window snapshots (393×852). Position tests were retired by issue 204. See [design.md](design.md).
- Home matrix (package 6): `HomeViewModelTests`, `OpeningModelTests`, `ContinueStoryOverlayTests` and `HomeLayoutTests` cover Home states, the opening skip rules, Continue Story and the layout at standard, largest and iPhone SE sizes. With `pictures.sh HomeLayoutTests` they write PNGs under `build/agents/<name>/snapshots`. See [presentation.md](presentation.md).
- `make replay-sessions` replays local recordings in `diagnostics/sessions` or `SESSION_DIR`. See [diagnostics.md](diagnostics.md); recordings stay local.
- `make notification-character-check` checks generated character assets and runs their Python tests.
- `make adaptive-replay FILE="export.json"` replays an adaptive-training export; optional parameters use `PARAMS`.
- Every commit requires `gitleaks git . --pre-commit --staged --redact --exit-code=1`. See [commit-and-pr.md](commit-and-pr.md).

Device builds use `make ios`. [validation.md](validation.md) documents photo warnings, not test execution.

## Behaviour and coverage

| Area | Current guarantee | Coverage and remaining gap |
|---|---|---|
| Navigation | Five tabs keep independent navigation paths. Workouts, Today's Session, calibration, and Live Posture Check use full-screen presentation. See [design.md](design.md). | `AppRouteTests` and `RouteParityTests` cover route ownership and presentation flows; presented covers and the no-store screen are not rendered by tests. |
| Workout Coach | `WorkoutSession` is a reducer. Analyzers, framing, coaching, speech, and recording feed its value-based effects. See [workout.md](workout.md). | Session, analyzer, replay, and golden-trace tests cover behaviour. The SwiftUI history-saved lifecycle guard remains untested. |
| Speech and audio | `SpeechCoach` uses system text-to-speech. `WorkoutAudioSession` is the only workout `AVAudioSession` owner. Other audio contracts are marked Dormant and internal. See [audio.md](audio.md) and [workout.md](workout.md). | Queue and audio parity tests use fakes. Real speech timing, recognition, audio routes, and OS interruptions require device checks. |
| Posture analysis | Geometry uses aspect-correct pixel coordinates. Live camera results are generation-checked and remain local. See [geometry.md](geometry.md) and [realtime.md](realtime.md). | Geometry and camera lifecycle tests use synthetic poses and injected capture. Vision accuracy, camera capture, and latency require a device. |
| Reminders and persona | Reminders and character messages are local notifications. Persona state and traces are local files. See [reminders.md](reminders.md), [notifications.md](notifications.md), and [persona.md](persona.md). | Planner and routing tests cover decisions; actual notification delivery and banner presentation require a device. |
| Persistence | Versioned SwiftData stores migrate V1 to V2. Repository writes are explicit; assessment photos are separate files. See [persistence.md](persistence.md). | Migration, repository, and preference tests cover storage. The persistence-unavailable screen is untested. |
| Adaptive training | `Packages/AdaptiveTraining` is Foundation-only and owns progression decisions. App integration stays behind adapters in `PostureAnalysisApp/AdaptiveTraining/`. The app coordinator forwards derived events, including `tinySessionPrescribed`, to the production `WorkoutReminderCoordinator`. It buffers workout-bound events until a saved workout and evaluates calibration events immediately when reminder settings and authorization allow. See [adaptive-training.md](adaptive-training.md) and [persona.md](persona.md). | Package, adapter, and persona tests cover decisions and delivery. |
| Narrative | `Packages/Narrative` is a Foundation-only runtime and is not linked into the app. See [narrative.md](narrative.md). | Package tests cover the runtime and the app-project boundary. |

Focused test map:

- Routes: [AppRouteTests](../PostureAnalysisApp/Tests/AppRouteTests.swift) and [RouteParityTests](../PostureAnalysisApp/Tests/RouteParityTests.swift).
- Speech/audio: [SpeechCoachQueueTests](../PostureAnalysisApp/Tests/SpeechCoachQueueTests.swift), [AudioSessionParityTests](../PostureAnalysisApp/Tests/AudioSessionParityTests.swift), [AudioWorkTimingTests](../PostureAnalysisApp/Tests/AudioWorkTimingTests.swift), and [VoiceListeningParityTests](../PostureAnalysisApp/Tests/VoiceListeningParityTests.swift).
- Storage: [AppModelContainerTests](../PostureAnalysisApp/Tests/AppModelContainerTests.swift), [SchemaMigrationTests](../PostureAnalysisApp/Tests/SchemaMigrationTests.swift), and [PersistenceRepositoryTests](../PostureAnalysisApp/Tests/PersistenceRepositoryTests.swift).

`VoiceListeningParityTests` covers manual retry through fakes, not the real recognizer's automatic error-backoff timer in [OnDeviceSpeechRecognizer.swift](../PostureAnalysisApp/Voice/OnDeviceSpeechRecognizer.swift). `AudioSessionParityTests` records the first busy restoration retry but does not wait through the full retry sequence in [WorkoutAudioSession.swift](../PostureAnalysisApp/Voice/WorkoutAudioSession.swift); neither timer path is injectable in tests.

## Documentation update matrix

| Change | Update in the same PR |
|---|---|
| Workout, coach, or workout event | `docs/workout.md` |
| Adaptive training | `docs/adaptive-training.md` |
| Voice or audio | `docs/workout.md` and `docs/audio.md` |
| Navigation or design | `docs/design.md`, `Design/Metrics`, and anchor fixtures |
| Persistence | `docs/persistence.md`, including migration and recovery behaviour |
| Persona or notifications | Relevant files among `docs/persona.md`, `docs/persona-content.md`, `docs/notifications.md`, `docs/notification-scenarios.md`, and `docs/reminders.md` |
| Replay or diagnostics | `docs/diagnostics.md` |
| User-visible capability or setup | `README.md` |
| Assets | `THIRD_PARTY_NOTICES.md`, asset source manifests, and in-app acknowledgements |
| New directory or responsibility | `AGENTS.md` |
| Tests or validation steps | The doc that owns them, with runnable commands; never `docs/validation.md` |
| Dormant and internal interfaces | Label them Dormant and internal wherever documented |
| A fact recorded here | `docs/baseline.md` |

## Behaviour-preserving checklist

For a refactor that claims behaviour parity, check each item or explain why it does not apply:

- [ ] No new or changed UI, sound, haptic, route, notification, or preference key.
- [ ] No `@Model`, schema, asset, or exercise-definition change.
- [ ] Golden traces (utterances, effects, reps) and committed design metrics are unchanged.
- [ ] Existing tests are unchanged; only additions are made.
- [ ] SwiftData move-aside recovery behaviour is unchanged.
- [ ] Optional observer parameters default to nil; production wiring is explicit and tested.
- [ ] Docs are updated, or the PR explains why they are unchanged.

## Internal contracts

The speech seam supports existing behaviour. The workout model's observer is nil in production; the adaptive coordinator uses `WorkoutReminderCoordinator` for adaptive events. The presentation mapper remains test-only. Sound and narrative contracts below are dormant.

| Contract | Current guarantee | Required before activation |
|---|---|---|
| Workout observer and presentation events (`PostureAnalysisApp/Workout/Session/WorkoutObserving.swift`, `PostureAnalysisApp/Workout/Presentation/WorkoutPresentationEvent.swift`) | `WorkoutCoachModel` receives no observer in production. `AdaptiveTrainingCoordinator` sends adaptive events to `WorkoutReminderCoordinator`, which defers workout-bound events until history is saved and evaluates calibration milestones immediately. The semantic mapper is test-only. | Keep workout-model callbacks opt-in and preserve observer-free golden traces; test the production adaptive-event path and save correlation. |
| Audio coordinator (`PostureAnalysisApp/Voice/AudioCoordinating.swift`) | `WorkoutAudioCoordinator` forwards to its supplied owner; `WorkoutAudioSession` remains the only system owner. | Require an off-by-default feature switch and parity tests before wiring, without adding another `AVAudioSession` owner. |
| Sound cues and music/effect contracts (`PostureAnalysisApp/Voice/SoundCue.swift`) | Stable vocabulary and policy labels only; no players or production callers. | Add policy-aware players, an opt-in switch, and audio-focus tests. |
| Narrative runtime and presentation (`Packages/Narrative/`) | Validates scripts and runs a pure value runtime. The app does not link or present it. | Define app, asset, audio, and persistence ownership; add opt-in integration and isolation tests. |

`SpeechSynthesizing` is the active backend seam. `SpeechCoach` defaults to the system wrapper, and its queue behaviour is tested through the injected synthesizer. Any future speech backend requires an off-by-default feature switch and must preserve queue, repeat, cancellation, callback order, and shared-session ownership; a sibling protocol may be needed because the seam accepts `AVSpeechUtterance`. See [audio.md](audio.md#prerecorded-speech) for the #129 clip scope.

## Known limits

Simulator tests use fakes for camera, speech, recognition, audio sessions, and clocks. They cannot establish hardware behaviour. Physical-device checks in [workout.md](workout.md) and [realtime.md](realtime.md) cover camera, speech, audio routes, permissions, and notification delivery; run them on an iPhone with `make ios` when a change depends on those behaviours.
