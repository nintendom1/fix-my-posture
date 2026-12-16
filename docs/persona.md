# Extra Personable

Extra Personable lets the notification character notice meaningful workout and posture history and say something
about it: a new record, a habit, a skipped exercise, a comeback, a posture trend. It is deterministic. Detectors read
saved history, a planner picks at most one observation per message, and copy comes from templates and fragments in
`Design/NotificationCharacter/persona-content.json`. There is no LLM and no network.

## Gating and settings

- Extra Personable is a sub-setting of Character-style workout reminders. It runs only when reminders are on, the style
  is Character, and the Extra Personable toggle is on (it is on by default). It reuses the reminders' notification
  permission and scheduler.
- Settings → Workout reminders shows the toggle with the explanation "She may occasionally notice progress, habits, and
  patterns from your workout and posture history." Turning it off removes pending persona notifications. History and
  derived state are untouched.
- **Reset Persona** (same page, with confirmation) sets `persona.resetDate` to now and clears the decision traces,
  engagement, and tone history. Workouts, assessments, and the toggle stay. History before the reset still counts for
  factual records such as an all-time PR, but not for familiarity, patterns, or lapses.
- A dismissible intro card on the Posture and Train tabs introduces the feature once, and the first persona message
  after install or reset that can render it (This week only) carries a short intro line. The card shows only while Character reminders are on (reminders
  are off on a fresh install), and its Settings button opens Settings over the current tab.
- Reset Persona is also available on the Persona debug page.

## Data flow

```text
PersonaHistory (workouts, assessments, routine names and minutes, exercise names)
  + PersonaTrigger (workoutSaved, saved workout + correlated adaptive events, or calibration events)
  + preferences (enabled, reset date) + PersonaTraceState (recent decisions, engagement)
    → PersonaContextBuilder.build      familiarity, trajectory, streak, relationship records, reminder slot times
    → PersonaDetectors.all              achievement · pattern · lapse · posture · adaptive → [PersonaObservation]
    → PersonaPlanner.plan               one winner per event or day; salience, cap, quiet hours, cooling, tone, copy
    → PersonaPlan { immediate, scheduled, traces }
    → WorkoutReminderCoordinator        fold into the acknowledgment, add/replace persona requests, store traces
```

`AdaptiveTrainingCoordinator` sends event batches to `WorkoutReminderCoordinator` in production. Calibration and
recalibration events use the immediate planner gate. Workout-bound events wait for a successful workout save, then run
with that record at the existing acknowledgment step. Evidence events must fall within the saved record's
`startedAt...endedAt` interval. A `tinySessionPrescribed` event may start up to five seconds before that interval, and
only matches a saved Today's Session plan. Unmatched buffered events are discarded at a save; a newer tiny-session
prescription replaces an older unsaved one. Without a matching save, workout-bound events never reach the planner or
scheduler.

Everything under `PostureAnalysisApp/Notifications/Persona/` is Foundation-only and pure: detectors and the planner read
time only from the context, so the same inputs always produce the same decision.

## When she speaks

- **Workout saved**: the coordinator evaluates the saved workout. If the day's acknowledgment is firing, persona content
  rides on it: HIGH and MEDIUM replace its title, body, and art; LOW adds one line. Otherwise HIGH sends an Active
  notification and MEDIUM a Passive one, a second after the save. LOW alone is kept for the debug page only.
- **Reconciliation** (launch, activation, settings and routine changes, workout save): the planner projects today and the
  next 7 days, at most one notification per day at about 11:30, moved at least 90 minutes from any reminder slot.
  Projected requests use the identifier prefix `fixMyPosture.persona.plan.` and are all replaced on every reconciliation,
  so they always reflect current history. Immediate requests use `fixMyPosture.persona.now.` and are never replaced.
- **Adaptive events**: `AdaptiveEventDetector` maps package events to `adaptive.*` observations. Calibration and
  recalibration use an immediate trigger; workout-bound events join the saved-workout trigger only after correlation
  with a successful save. They use the same cap, quiet hours, cooling, deduplication, and trace path, and are never
  projected. The detector reads event semantics only; it does not decide whether a movement step is easier or harder,
  and copy cannot change adaptive state.
- **Open Today's Session**: every adaptive message that is sent, standalone or folded into the acknowledgment, offers
  this button. A tap or the button opens the Train hero; the **Start** button there issues the current prescription. See
  [Adaptive notifications](notifications.md#adaptive-notifications).
- **Daily cap**: at most 2 standalone persona notifications per calendar day, Active and Passive together. Folded content
  does not count. Only a next-step adaptive prompt after a story workout may exceed the cap; other extra candidates
  are suppressed and rediscovered later from history.
- **Quiet hours**: 22:00–08:00 behind `QuietHoursProviding`. An immediate notification during quiet hours is deferred to
  the end of quiet hours unless the app is active. Projected slots never land in quiet hours. Nothing uses Time Sensitive.

## Story voice

The story's voice stage limits everything she says (see [Voice stages](notifications.md#voice-stages)). Familiarity and
tone are capped by stage, so smug, competitive, annoyed, and disappointed lines and art never appear; openers, closers,
and intros appear only in This week; Neutral has no art.

`pattern.weekday` (all three), `pattern.routineRepeat`, `pattern.timeOfDay`, the skipped-exercise pair,
`lapse.neglectedRoutine`, `lapse.decliningWeeks`, and `lapse.comeback` have no Neutral lines. They are dropped before
ranking, so a silent observation never beats one that can speak, and the trace records `storySkip`
(`silentBeforeMeeting`, or `storyWorkout` for a message the scene covers).

An observation carries `factStartedAt` when its oldest workout is known (routine repeats, time of day, skip runs);
without it, only `reported` wording is used.

## Observations

All thresholds live in `PersonaPolicy`. Keys are deterministic (`family.kind.subject.period`), so the same fact is never
announced twice and a pattern's copy can keep referring back while the detector keeps finding it.

| Kind | Evidence | Salience |
|---|---|---|
| `achievement.pr.weight` | Heaviest comparable weight (lb converted to kg; bands never compare) beats every earlier session, with at least 3 earlier sessions | HIGH at +10 %, else MEDIUM |
| `achievement.pr.reps` | More reps than ever at that weight or heavier, at least 3 earlier sessions; not when the same exercise set a weight PR | HIGH at +3 reps, else MEDIUM |
| `achievement.milestone` | Workout count 10, 25, 50, 100, then every 50 | HIGH from 50 |
| `pattern.weekday` | 3, 4, or 5+ consecutive weeks with a workout on this weekday (5+ uses identity copy) | LOW, MEDIUM, MEDIUM |
| `pattern.weekday.upcoming` | Projected: 3+ previous weeks on today's weekday and none yet today; a goal-gradient nudge | LOW at 3, else MEDIUM |
| `pattern.routineRepeat` | The same routine 3 or 5 times in a row within 21 days | LOW, MEDIUM |
| `pattern.timeOfDay` | The last 5 workouts ended within a 2-hour band | LOW |
| `lapse.skippedExercise` | An exercise skipped 3+ consecutive times it came up (escalated copy at 6) | MEDIUM |
| `lapse.neglectedRoutine` | Projected: a routine done 3+ times, untouched for 3+ weeks while 3+ other workouts happened | MEDIUM |
| `lapse.decliningWeeks` | Projected: three closed weeks strictly decreasing from at least 3 workouts; may suggest the shortest routine | MEDIUM |
| `lapse.comeback` | First workout after 14+ days | HIGH at 28+ days with 10+ earlier workouts, else MEDIUM |
| `posture.returned` | An assessment today after 21+ days without one | LOW, MEDIUM at 45+ days |
| `posture.improved` | The two latest assessments both 2°+ closer to zero than the baseline on the same measurement | MEDIUM |

Adaptive observations use the package's event kind, optional movement family, and fact ID. Supported kinds are tiny
session prescribed, session completed, too hard, okay, easy, bonus offered, bonus accepted, bonus declined, progressed,
regressed, calibration completed, and recalibration completed. Each maps to its matching `adaptive.*` content key at
MEDIUM salience. If a bonus outcome and offer share a fact, the accepted or declined outcome takes the slot; an
offered-only event remains eligible. `returnedAfterAbsence` continues through `lapse.comeback`, so it cannot create a
second observation. Adaptive observations do not count as negative observations.

Negative observations (lapses other than a comeback) need evidence strength 3 or more and never exceed MEDIUM. Lapse
copy can suggest a gentler routine through a tappable target; it never prescribes weight or reps.

## Familiarity, trajectory, tone

- **Familiarity** counts distinct workout days since the reset: new below 5, familiar 5–14, established 15–39, long-term
  at 40+ when the counted days span at least 8 weeks.
- **Trajectory** compares workouts in the last 14 days with the 14 before: ±2 is improving or declining; fewer than 4 in
  total is unknown.
- **Tone** comes from the observation kind, familiarity, and trajectory. Selection prefers not to repeat the latest tone
  and skips tones that already appear more than once in the recent five; if none qualify, it uses the first eligible
  tone. Annoyed and disappointed require established familiarity.

## Engagement cooling

The persona and adaptive categories register `customDismissAction`, so taps and dismissals of their notifications are
recorded (`persona.traceID` in `userInfo`). **Open Today's Session** counts as a tap. Two dismissals with no taps among
the last five standalone messages is mild cooling (MEDIUM becomes LOW). Three dismissals, or five unanswered messages
older than a day, is strong cooling (only HIGH achievements and comebacks get through). A tap on the newest message
clears it; engagement older than 14 days is ignored. Cooling changes frequency only. She never mentions being ignored.

Only standalone messages count. An adaptive message folded into the acknowledgment also reports taps and dismissals,
and they are recorded, but they don't change frequency. Other folded messages report nothing.

Engagement is the only thing a tap or dismissal records. It adds no adaptive evidence or engagement fact and never
calls the adaptive engine.

## Copy and art

`Design/NotificationCharacter/persona-content.json` is the single hand-edited source of truth for persona wording and
art. Each content key has titles and bodies tagged with the tones they fit and a minimum familiarity; openers, closers,
and intro lines are composed around a body. Art is a tone default (`toneArt`) with optional per-key overrides, using the
same expression, outfit, and crop vocabulary as the scenarios. Edit the JSON, run `make notification-character`, and
commit the JSON with the regenerated data set, images, and `docs/persona-content.md`. The voice is described in
`Design/NotificationCharacter/VOICE.md` (observer register).

Length limits apply to the authored templates (title 36, body 70, fragment 18 characters), and the composer drops
fragments to keep a body within 110 characters. Token values are not limited, so a very long routine or exercise name
can still produce a longer line; iOS truncates it in the banner.

## Debug page

Settings → Developer diagnostics → Persona debug shows:

- **Status**: familiarity, trajectory, cooling, standalone count today, quiet hours and pending requests, plus the story
  voice stage and why it applies, the days her memory covers (window start to week end), and the date and stage of the
  next change that needs no scene. Neutral and Forgotten only change after a story scene.
- **Traces**: the last 10 sent and the recent suppressed decisions, with a detail view of each stored
  `PersonaDecisionTrace` (categorical dot meters and a "why this won" sentence). Each shows the stage the message was
  written for, when it has one, and a story skip shows its own reason. Traces live in `persona-traces.json` in
  Application Support.
- **Content preview**: any persona line, or any reminder or acknowledgment scenario with sample values, in a picked voice
  stage (default: the real one) about facts a picked number of days old. It shows the memory tag (`none`, `week`,
  `reported`) and whether there is art, and Send fires that version without waiting for a detector or a new week. The
  stage picker and days back affect only the preview. An `adaptive.*` preview is sent with the adaptive category and its
  button, and shows both under the copy.

A preview fact counts as inside her memory when the picked stage is Stranger or This week and the fact day is between the
real window start and today; when the real stage has no window, the last seven days are used.

Reset Persona clears the notification memory and the tones. Workouts, assessments and settings stay.

## Known limits (v1)

- **Travel**: persona notifications fire on local wall-clock time like reminders, but traces store absolute fire
  dates. After crossing time zones on a day with a projected message, one message can repeat or be counted as delivered
  a few hours early.
- **Count keys**: observations keyed by a count (`pattern.routineRepeat`, `lapse.skippedExercise`) are deduplicated
  only while they are among the newest ten fired traces, so the same count can come up again weeks later.
- **Ending a workout early** marks the remaining routine items as skipped, so the tail exercises of a long routine can
  build a skip run for someone who often runs out of time. The copy only states counts.
- **Comeback** reads all history, not just history since the reset, because a gap is a fact.
- **Passive messages and cooling**: a passive message left unanswered for a day counts toward strong cooling, the same
  as an Active one. People who never open Notification Center can see her go quiet for up to two weeks.
- The debug page's Send uses the developer preview scheduler, so a Passive variant previews with sound and the default
  interruption level.

## Extending

- A new observation family (for example `occasion` for US holidays, or anniversaries) is a new `PersonaDetecting` type,
  its content keys in the JSON, and one line in `PersonaDetectors.all`. The planner, tone selector, composer, trace, and
  debug page need no changes beyond tone preferences for the new kinds.
- New history sources (for example HealthKit facts) become fields on `PersonaHistory`.
- A real quiet-hours source replaces `FixedQuietHours` behind `QuietHoursProviding`.
- `{name}` is a reserved token for a later version; validation rejects it today.
