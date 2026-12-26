# Audio architecture

## Current ownership

`WorkoutAudioSession` is the only workout component that calls `AVAudioSession`. It owns category changes, activation, ducking, interruption handling, and restoration. `WorkoutVoiceController` owns microphone listening and coordinates half-duplex transitions with `SpeechCoach`.

## Session worker and categories

The main-actor owner queues every operation and starts the next only after the previous request completes. Its private `WorkoutAudioSessionWorker` actor performs the `AVAudioSession` operations off the main actor, in request order.

With voice listening enabled, the base category is `.playAndRecord` and the session stays active between utterances; it uses `.mixWithOthers`, `.defaultToSpeaker`, and `.allowBluetoothA2DP`. A2DP preserves high-quality Bluetooth headphone playback while the built-in microphone listens. With listening disabled, the base is `.playback` with `.mixWithOthers`.

Ducking requires activation: the worker deactivates an already-active listening session, applies the base category plus `.duckOthers`, then activates before speech starts. When speech ends, it deactivates with `.notifyOthersOnDeactivation`, restores the base category, and reactivates only if listening should continue. Restoration is idempotent and safe on completion, error, and teardown paths; a busy deactivation retries every 0.25 seconds, up to four attempts.

## Speech path

`WorkoutSession` emits value-only `Utterance` effects. `WorkoutCoachModel` sends them to `SpeechCoach`, which keeps at most two pending lines and remembers the last instruction. Before ducking audio, it marks speech active so listening stops; after the queue drains, it restores audio through the shared session owner, then marks speech inactive so listening can resume.

`SpeechCoach` uses `SystemSpeechSynthesizer` by default. The wrapper forwards speak, stop, speaking state, and start/finish/cancel callbacks to `AVSpeechSynthesizer`; callbacks arrive asynchronously on the main queue. Its watchdog is `max(1, words / 2.5) + 5` seconds and is rearmed when playback starts. If deactivation reports busy, `WorkoutAudioSession` retries restoration every 0.25 seconds, up to four attempts. `SpeechCoachQueueTests` covers queueing, interruption, repeat, watchdog, activity, ducking, restoration order, and wrapper callback timing through the real coach and a fake synthesizer. The injected watchdog scheduler is for tests; production uses a Foundation timer.

## Dormant and internal contracts

**Dormant and internal:** `AudioCoordinating` and `WorkoutAudioCoordinator` forward calls and events to a supplied `AudioSessionControlling` owner. They are not wired into production.

**Dormant and internal:** `SoundCueID`, `AudioPriority`, `BackgroundMusicPlaying`, and `SoundEffectPlaying` define vocabulary and contracts only. There are no players or production callers. The policy labels describe speech above effects above music, with recognition pausing effects and music and speech ducking lower-priority audio.

The workout session code is unchanged by the app's music (see below): music hands the audio session over before a workout and takes it back after, and the existing audio tests and golden traces pass as they were.

## App music and effects (#204)

`AudioDirector` (`PostureAnalysisApp/Audio/`, `@MainActor`) owns one `AVAudioEngine` outside workouts: two music nodes, six effect nodes and the main mixer. `AudioEngineBackend` is the real engine; `AudioBackend` lets tests drive the director with a fake. The engine is rebuilt on `AVAudioEngineConfigurationChange` and on a media-services reset, and the track comes back where it was.

**On by default, and quiet.** Music and Effects are on, "Music during workouts" is on, and both volumes start at 60%. Settings has a Sound section with the Music and Effects toggles and their two sliders (`settings.sound.*` keys). A slider takes touches across 44 pt and draws at the system's height (`VolumeSlider`). The "Music during workouts" switch stays hidden while `AudioGate.workoutMusicShips` is `false`; its saved value and the gate rule are kept for when workout music ships. Each track also has a fixed gain from `music-map.json` (menus target -23 LUFS).

**Other apps win.** Outside workouts the session is `.ambient`, which mixes with other apps and follows the silent switch. If another app is playing audio, music stays silent and effects play at 35% of their volume. The director checks again when the app becomes active and on `silenceSecondaryAudioHintNotification`.

**Silence is deliberate only when** music is off or at zero volume, another app is playing audio, the silent switch is on (menus only), a call or other interruption is active, the app is inactive or in the background, or during the handover into and out of a workout. `AudioDirector.snapshot` (`AudioDirectorSnapshot`) names the current track, area, level, session category, silence reasons and last error for the developer bridge. Any other silence is a bug.

**Inactive pauses sound (#232).** On `willResignActive` (Notification Center, Control Center, the app switcher, Siri, a full-screen call, a permission prompt) music fades out in 0.3 s and no effect or fanfare plays. On `didBecomeActive` music resumes where it was. A fanfare cut off this way is not replayed. Going to the background passes through inactive, so that fade is also 0.3 s rather than the crossfade.

**Music follows the screen.** `AppRouter.currentMusicArea` picks the area (`AppRoute.musicArea` has no `default`); sheets keep the screen beneath them. `MusicScheduler` is pure and holds every timing rule: a new area takes over only after 0.3 s, the crossfade lasts 0.5 s on an equal-power curve (a quarter sine in, a quarter cosine out), staying in one track never restarts it, and returning to a track resumes it. Sparkling Twilight is streamed unmodified with volume changes only; a second complete playback starts at 178.8 s on the other node while the first runs out. Starlight loops are decoded to buffers with the 31 ms encoder silence dropped, and loop without a gap. The first time music is audible, every looping track that an area other than the workout, or a story mood, uses is decoded in the background, one at a time, so switching to it does not wait. Fanfares: `.gradeReveal` plays Random House Joint twice, when the weekly rating reveals its letter, and then the story's current mood. `playFanfare(.workoutResults)` (Castle Grounds twice, then the Home track) is available but not yet triggered by a screen.

**Threading rule: the main thread never waits for the audio system to play or stop.** AVAudio node calls can block for seconds while the system switches sessions, for example right after a workout (#231). `AudioEngineBackend` runs every player node call (play, stop, schedule, volume) and graph reconnection on one private serial queue, in order; generations, envelopes and voice times stay on the main actor. A queued block checks `engine.isRunning` before `play()`, a queued music start for a superseded generation is skipped, and an effect that could only start more than 0.3 s late is dropped. Only `start`, `rebuild` and `stop` wait for the queue, and only when nothing is pending on it; otherwise they enqueue and return, and a failed start is reported through `onError` and `onPlaybackLost`. `isRunning` is remembered instead of asked of the engine, and reads true for a pending start. Each rebuild makes a new graph object, so older blocks never touch the new one. New AVAudio calls in the backend go through `perform`.

**Lost playback comes back by itself.** The backend calls `onPlaybackLost` when a queued start fails, or when queued music or an effect finds the engine stopped (an intentional stop or a newer request reports nothing). The director then treats the music as stopped, activates the session again and restarts the current track at its saved position after 0.25 s, then 0.5, 1, 2 and 4 s if it keeps failing. It then waits for something new: a screen change, the app becoming active, a setting, or the end of a call or workout, any of which also restores the full set of retries. A failed synchronous start is retried the same way. Whenever the director has to restart a stopped engine itself (for an effect or a screen change), it restarts the current music with it. Every retry goes through `AudioGate`, so nothing starts while music must be silent.

**Effects** are synthesized by `SynthEffects`, rendered off the main thread on first use and played on six voices (the oldest is dropped). Use `AudioDirector.play(_:)`. There are no per-rep sounds, because they would compete with speech recognition.

**Menu cues are soft**, because they play on nearly every tap. Tab change, menu select and menu back are a single rounded sine, 70 ms long, that swells in over 15 ms and peaks at 0.08 (about -22 dBFS, 9 dB under the other cues). Tab change holds 392 Hz; select glides from 440 to 554 Hz and back glides the other way. Change the recipe in `SynthEffects`, not the call sites.

**Workouts are silent unless package 10 ships.** When the first workout audio call arrives, `DirectedWorkoutAudioSession` asks the director to fade music out over 0.4 s, stop the engine and release the session, and only then forwards the call to `WorkoutAudioSession`. Calls made in between are replayed in order. After `WorkoutAudioSession.deactivate(completion:)` finishes, the director restarts the ambient session and music. The workout screen tears down twice (the close button, then the screen disappearing), so from `deactivate` until the next call that starts audio, `DirectedWorkoutAudioSession` drops calls that only release it: they would take the session away from the music again. A restore retry left over from speech is cancelled when `deactivate` releases the session. `AudioGate.workoutMusicShips` stays `false` until workout music exists.

## Prerecorded speech

The production backend remains system text-to-speech. [Issue #129](https://github.com/nintendom1/fix-my-posture/issues/129) tracks replacing it with prerecorded clips and no live text-to-speech fallback; scope includes the clip catalog, cue resolution, assets, and playback durations. Any backend must stay behind a feature switch that is off by default, preserve `SpeechCoach` queue, interruption, repeat, and completion behavior, and use the shared audio-session owner. It may need a sibling protocol because `SpeechSynthesizing` accepts `AVSpeechUtterance`.
