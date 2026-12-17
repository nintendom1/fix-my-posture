# Character notification planner

The planner turns the workout reminder schedule and saved workout history into local character notifications. The decision engine is pure Foundation code; callers supply the current time, calendar, settings, records, and bundled scenario catalog.

## Vocabulary

- A **planned day** is a calendar day selected by the reminder recurrence: every day, selected weekdays, or every other calendar day from its anchor.
- A **workout day** contains at least one saved workout, using `endedAt` and the supplied calendar.
- A **streak** counts consecutive planned workout days through the latest completed planned day. A planned day today with no workout is pending and is excluded. Workouts on unplanned days do not change a streak. `priorRunLength` records the run before the missed stretch that preceded the current run; when there is no current run, it equals `brokenRunLength`.
- A **run** is a maximal sequence of planned workout days. The longest run is the record; previous record means the longest run other than the current run.
- A **missed planned day** is a planned day that was not completed, excluding a pending today.

## Voice stages

The story decides how a message sounds. `StoryVoiceProviding` answers for a delivery date with a `StoryVoiceSnapshot`
(stage, the days she remembers, and whether the player said "Not today" that day). With no story, everything is Neutral.
The stage is read for each delivery time, so a reminder that fires after a week ends is written for that day.

| Stage | Art | Tones | Familiarity | Fragments |
|---|---|---|---|---|
| Neutral (not met) | None | warm, pleased, relieved, concerned | new | None |
| Stranger (week she met the player) | Yes | warm, pleased, relieved, concerned | new | None |
| Forgotten (a later week, not seen yet) | Yes | warm, pleased, relieved, concerned | new | None |
| This week | Yes | the four above and proud | at most familiar | Gentle ones |

Each row of copy (`NotificationLine`) is a plain string, the same everywhere, or an object keyed by `neutral`,
`stranger`, `forgotten`, and `thisWeek`. A missing stage says nothing there. A stage value is a string (needs no
memory) or `{"week": …, "reported": …}`:

- `week` is used only when the oldest workout behind the message *started* on a day inside her memory window. An
  unknown date, or a clock set back, never counts.
- `reported` says where the fact came from ("Your log says…"). A reported body takes the reported title.
- A lone `week` row is skipped when the facts are older.

Neutral is the app speaking: it never says "I", "me", or "we". The scenario catalog rejects data with a stage that has
no title or body for facts outside her memory. `partialScheduleTitles` replaces a title on schedules that are not daily,
where seven planned days in a row is not "A whole week".

The facts and their oldest date: the running streak's first workout; the ended run for `streak-broken` and
`immediate-post-break`; the run before the break for `restart-after-broken-streak`; the first planned day of the Monday
week for `perfect-week` and `weekly-recovery`; the oldest early completion for `notification-free-success`.

"Not today" in a scene drops that day's remaining character reminders and projected persona messages.

## Nudge slots

| Slot | Time | Rules |
|---|---|---|
| Reminder | User's selected local time T | Always the first slot, when future. |
| Follow-up | T + 3 hours, capped at 21:00 | Requires recent history and at least 30 minutes after T. |
| Final warning | 21:30 | Requires recent history and at least 30 minutes after the previous slot. |

Recent history means the last workout was within 14 calendar days. `NotificationSlotSchedule.slots(day:settings:calendar:policy:)` is the shared source for reminder, follow-up, and final-warning dates; follow-up is computed from T + 3 elapsed hours and capped at local 21:00. It is used by the planner, nudge context, and acknowledgment context. Slot indexes are 0, 1, and 2; earlier same-day slots are treated as ignored. Late night begins at 21:00. Only the first future reminder slot in a plan can use `first-ever-notification`.
In Neutral it is used only when there is no saved workout, and it never records the introduction date, so her first
message is still an introduction.

## Reminder selection

First matching rule wins.

| Order | Condition | Scenario id |
|---:|---|---|
| 1 | Never scheduled before | `first-ever-notification` |
| 2 | One missed day after a run of 5+ | `streak-broken` |
| 3 | Two missed days after a run of 5+ | `immediate-post-break` |
| 4 | Last workout 7+ days ago | `long-absence` |
| 5 | No workout history | `never-established-history` |
| 6 | Late night with recent history | `late-night-streak-at-risk` or `late-night-reminder` |
| 7 | Meaningful streak within 1–3 sessions of a 7+ record | `approaching-personal-best` |
| 8 | Streak is 6 | `almost-one-week` |
| 9 | Meaningful streak | `established-streak-reminder` |
| 10 | Streak is 2–4 | `early-streak-forming` |
| 11 | Streak <= 1 and 3 of 4 recent planned days completed | `neutral-check-in` |
| 12 | Reminder before 10:00 | `morning-reminder` |
| 13 | Saturday or Sunday | `weekend-reminder` |
| 14 | Otherwise | `ordinary-daily-reminder` |

## Follow-up selection

| Order | Condition | Scenario id |
|---:|---|---|
| 1 | Late night | `late-night-streak-at-risk` or `late-night-reminder` |
| 2 | High-value streak | `high-value-streak-at-risk` |
| 3 | Meaningful streak | `established-streak-at-risk` |
| 4 | Otherwise | `first-ignored-reminder` |

## Final-warning selection

| Order | Condition | Scenario id |
|---:|---|---|
| 1 | Meaningful streak 30+ and day number divisible by 5 | `rare-escalation` |
| 2 | Meaningful streak and habitual late completion | `strong-repeated-dismissal` |
| 3 | Meaningful streak | `final-streak-warning` |
| 4 | Otherwise | `repeated-ignored-reminder` |

## Acknowledgments

Only the first workout of a calendar day receives an acknowledgment. `NotificationScenarioSelector.acknowledgment(for:records:settings:calendar:policy:)` returns nil unless reminders are enabled and the record is the first workout that day. It builds the summary with the saved record included and `asOf` set to its `endedAt`, computes slot, gap, streak, week, and notification-free facts, then applies the rules below. Weeks use Monday as their first day.

| Order | Condition | Scenario id |
|---:|---|---|
| 1 | First workout day ever | `first-completed-session` |
| 2 | Beats a prior record of at least 7 | `new-personal-best-streak` |
| 3 | Major milestone (14, 30, 50, 100, then each 100) | `major-streak-milestone` |
| 4 | Seven-day streak | `one-week-milestone` |
| 5 | Returns after 7+ calendar days | `comeback-after-long-absence` |
| 6 | Restarts a 5+ run / second day after restart | `restart-after-broken-streak` / `second-day-after-restart` (using `priorRunLength` for the run before the break) |
| 7 | Planned day saved at/after 21:00 preserving meaningful streak | `streak-preserved-last-minute` |
| 8 | Completes every planned session in a week with 3+ planned days | `perfect-week` |
| 9 | Recovers by completing today and the previous planned day | `weekly-recovery` |
| 10 | A slot passed earlier that day and iOS still shows a delivered reminder | `session-completed-after-reminders` |
| 11 | Early completion, and 2 of previous 3 completions were also early | `notification-free-success` |
| 12 | Otherwise | `session-completed` |

A reminder the player already cleared from Notification Center can't be seen, so the plain completion is used.

The acknowledgment's stage is read after the story has recorded the workout, for the moment the message arrives. A
persona line added under an acknowledgment is dropped when the body already starts with "Your log" or the two together
pass 110 characters.

### Story workouts

A workout saved from a story scene is answered in the scene: `workoutSaved(_:fromStory:)` schedules no acknowledgment
and no immediate persona message. Reminders are replanned as usual. Only the next-step adaptive prompts
(`adaptive.progressed`, `adaptive.regressed` and `adaptive.bonusOffered`) still go out, in Neutral wording without
art. The message-frequency limits do not drop them.

## Projection and taper

The planner visits calendar days from today forward until it has considered 14 planned days or has made 60 requests. Each day is summarized using the same saved records and an `asOf` at that day's start, so future planned days project as misses. If today's planned session is already complete, no notification is scheduled today. After three consecutive missed planned days only the reminder slot remains. Once the last workout is 14 calendar days behind, planning stops for that day and every later day. Fire dates use local wall-clock components and are sorted chronologically.

All thresholds and limits live in `NotificationPolicy`. The scenario copy and art source is documented in [notification-scenarios.md](notification-scenarios.md).

## Categories and actions

`NotificationCategoryRegistrar` registers four categories at launch.

| Category | Used by | Buttons | Reports dismissals |
|---|---|---|---|
| `fixMyPosture.character.nudge` | Reminders | None | No |
| `fixMyPosture.character.acknowledgment` | Post-workout messages | None | No |
| `fixMyPosture.character.persona` | Extra Personable | None | Yes |
| `fixMyPosture.character.adaptive` | Extra Personable messages about adaptive training | **Open Today's Session** | Yes |

### Adaptive notifications

A persona message about an `adaptive.` observation uses the adaptive category, whether it is sent on its own or folded
into the post-workout acknowledgment. A folded one replaces or extends the acknowledgment's copy, and the
acknowledgment takes the adaptive category and payload with it. Other folds leave the acknowledgment's category and
empty payload unchanged.

The payload is `persona.traceID` and `persona.observationKey`, nothing else. It never holds a prescription, variant,
dose, exercise ID, or workout target.

A tap or **Open Today's Session** opens the Train tab's root, where the Today's Session hero is. It clears any older
Train stack and starts nothing. The hero reads the current session, and its **Start** button issues the current
prescription. A workout or calibration already in progress is left alone. A dismissal opens nothing. Taps, the button,
and dismissals count only as persona engagement; they never change adaptive training.

A message queued by an earlier app version has the persona category and no button. A tap on it still opens the Train
hero, because its observation key starts with `adaptive.`.

## Developer tools

Settings → Developer diagnostics → Notification preview sends any reminder or acknowledgment scenario, and any adaptive
persona message under **Today's Session**. Persona debug can send the adaptive messages too. `PersonaDebugProviding.scenarioPreview` and `personaPreview` compose a
message for any stage and age of the facts without changing stored state. An adaptive preview has the
adaptive category, the button, and a made-up trace that matches no stored decision, so tapping it opens what the real
one opens. Its taps and dismissals are not recorded as engagement, so they never affect cooling. It carries no
prescription.

The preview page also lists what iOS holds: pending and delivered title and body, each with its category and the buttons
registered for it. The same lines are written to `notification-diagnostics.txt` in Caches. Payloads are never shown or
written.

## Where it runs

The reminder coordinator also reconciles when the story changes what she knows (met, seen, week, wipe, Day 7, "Not
today"), so pending reminders are rewritten the same day.

`WorkoutReminderCoordinator.reconcileNow()` invokes the planner for Character-style real reminders and maps planned content into the existing local notification scheduler. After a workout save, the coordinator first reconciles the remaining reminder plan, then selects and schedules an acknowledgment through that scheduler. Plain reminders keep using `WorkoutReminderScheduleBuilder`.

Extra Personable runs alongside: each reconciliation also asks `PersonaPlanner` for projected persona notifications, and after a workout save the persona evaluates the saved workout before the acknowledgment is scheduled, so a persona observation can replace the acknowledgment's copy or add a line to it instead of sending a second notification. See [persona.md](persona.md).
