# Persona content

<!-- Generated from Design/NotificationCharacter/persona-content.json by render_character.py --assets. Do not edit by hand: edit the JSON and re-run. -->

The copy library used by the on-device persona planner. The JSON file is the source of truth; the app data set, character portraits, and this page are generated from it. To change copy or art, edit `Design/NotificationCharacter/persona-content.json` and run `make notification-character`.

- 27 content entries, 117 authored rows.

A row is one line for every story voice stage or worded per stage (Neutral, Stranger, Forgotten, This week); *week* and *reported* mark the memory a wording needs, and — means the row is not said in that stage. [notification-scenarios.md](notification-scenarios.md#voice-stages) describes the stages. Neutral has no art and never says "I", "me" or "we".

Silent in Neutral: `pattern.weekday`, `pattern.weekday.established`, `pattern.weekday.upcoming`, `pattern.routineRepeat`, `pattern.timeOfDay`, `lapse.skippedExercise`, `lapse.skippedExercise.escalated`, `lapse.neglectedRoutine`, `lapse.decliningWeeks`, `lapse.comeback`.

## Tokens

| Token | Sample | Meaning |
|---|---|---|
| `{exercise}` | Rows | Exercise name, such as "Rows". |
| `{value}` | 20 lb | A weight with its unit, such as "20 lb", or "bodyweight". |
| `{count}` | 5 | A count from the evidence: workouts, reps, weeks in a row, or skips. |
| `{weekday}` | Sunday | A weekday name, such as "Sunday". |
| `{routine}` | Shoulder Day | A saved routine's name. |
| `{days}` | 16 | Calendar days, such as the gap before a comeback. |
| `{weeks}` | 3 | Weeks, such as how long a routine has gone untouched. |
| `{measurement}` | shoulder line angle | A posture measurement's name, such as "shoulder line angle". |
| `{suggestion}` | Quick Upper · about 8 min | A gentler routine or exercise to try, such as "Quick Upper · about 8 min". |
| `{time}` | 7 AM | A time of day, such as "7 AM". |
| `{name}` | — | Reserved for the user's name in a later version. Not allowed in v1 copy. |

## Tone art

| Tone | Image |
|---|---|
| `proud` | `delighted-hoodie-portrait` |
| `pleased` | `smile2-hoodie-portrait` |
| `relieved` | `smile2-hoodie-close` |
| `annoyed` | `annoyed-hoodie-close` |
| `disappointed` | `sad-hoodie-close` |
| `smug` | `smug-hoodie-portrait` |
| `competitive` | `smug-pe-uniform-portrait` |
| `concerned` | `normal-hoodie-close` |
| `warm` | `smile-hoodie-portrait` |

## Content

### `achievement.pr.weight`

- **Family:** `achievement`
- **Default tone:** `pleased`
- **Tokens:** `exercise`, `value`
- **Art overrides:** `competitive` → `shocked-hoodie-close`

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `New high on {exercise}`
  - Stranger, reported: `New high on {exercise}`
  - Forgotten, reported: `New high on {exercise}`
  - This week, reported: `New high on {exercise}`
- By stage — tones: `proud`, `pleased`, `smug`, `competitive`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger, reported: `{exercise}, record breaker`
  - Forgotten, reported: `{exercise}, record breaker`
  - This week, reported: `{exercise}, record breaker`

**Body variants**
- By stage — tones: `proud`, `pleased`; minimum familiarity: `new`
  - Neutral: `{value}. Your highest yet.`
  - Stranger, reported: `{value}! Your log says that’s your highest.`
  - Forgotten, reported: `{value}… your log says that’s your highest yet.`
  - This week, reported: `Your log says {value} is your highest yet!`
- By stage — tones: `proud`, `pleased`; minimum familiarity: `new`
  - Neutral: `{value}. A first for this exercise.`
  - Stranger, reported: `Your log says {value} is a first. Wow!`
  - Forgotten, reported: `{value}. Your log says that’s a first…`
  - This week, reported: `Your log says {value} is a first. Wow!`
- By stage — tones: `proud`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger: —
  - Forgotten: —
  - This week, reported: `{value}, your log says. I’m proud of you.`
- By stage — tones: `proud`, `pleased`; minimum familiarity: `familiar`
  - Neutral: `{value}. Worth a little celebration.`
  - Stranger, reported: `{value} is new in your log. Little celebration?`
  - Forgotten, reported: `Your log says {value} is new. Yay…?`
  - This week, reported: `{value} is new in your log. Little celebration?`
- By stage — tones: `smug`; minimum familiarity: `established`
  - Neutral: —
  - Stranger, reported: `{value}, says your log. Heh… show-off.`
  - Forgotten, reported: `{value}? Your log says so… wow, okay.`
  - This week, reported: `{value}, says your log. Heh… show-off.`
- By stage — tones: `smug`; minimum familiarity: `established`
  - Neutral: `{value}. The old record is passed.`
  - Stranger, reported: `{value}. Your old record’s gone, your log says.`
  - Forgotten, reported: `{value} passes the old one in your log…`
  - This week, reported: `{value}. Your old record’s gone, your log says.`
- By stage — tones: `competitive`; minimum familiarity: `established`
  - Neutral: —
  - Stranger, reported: `Wait. Your log says {value}?!`
  - Forgotten, reported: `Wait… {value}? Your log says that’s new.`
  - This week, reported: `Wait. Your log says {value}?!`

### `achievement.pr.reps`

- **Family:** `achievement`
- **Default tone:** `pleased`
- **Tokens:** `exercise`, `count`, `value`
- **Art overrides:** none

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `New rep record on {exercise}`
  - Stranger, reported: `New rep record on {exercise}`
  - Forgotten, reported: `New rep record on {exercise}`
  - This week, reported: `New rep record on {exercise}`
- By stage — tones: `proud`, `pleased`, `smug`, `competitive`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger, reported: `{exercise}: new territory`
  - Forgotten, reported: `{exercise}: new territory`
  - This week, reported: `{exercise}: new territory`

**Body variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `{count} reps at {value}. Best so far.`
  - Stranger, reported: `{count} reps at {value}. Best in your log!`
  - Forgotten, reported: `{count} reps at {value}. Your log says it’s your best.`
  - This week, reported: `{count} reps at {value}. Best in your log!`
- By stage — tones: `proud`, `pleased`; minimum familiarity: `new`
  - Neutral: `{count} reps at {value}. More than before.`
  - Stranger, reported: `Your log says {count} reps at {value} is new!`
  - Forgotten: —
  - This week, reported: `Your log says {count} reps at {value} is new!`
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `{count} reps. Your best yet at {value}.`
  - Stranger, reported: `{count} reps. Your log’s best yet at {value}.`
  - Forgotten, reported: `Your log says {count} reps is your best at {value}.`
  - This week, reported: `{count} reps. Your log’s best yet at {value}.`
- By stage — tones: `proud`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger: —
  - Forgotten: —
  - This week, reported: `{count} reps at {value}, your log says. Proud of you.`
- By stage — tones: `smug`, `competitive`; minimum familiarity: `established`
  - Neutral: —
  - Stranger, reported: `Your log says {count} at {value}. Heh, look at you.`
  - Forgotten, reported: `{count} at {value}? Your log says that’s new…`
  - This week, reported: `Your log says {count} at {value}. Heh, look at you.`
- By stage — tones: `smug`, `competitive`; minimum familiarity: `established`
  - Neutral: `{count} reps at {value}. Old record passed.`
  - Stranger, reported: `{count} at {value}. Your log retired the old one.`
  - Forgotten, reported: `{count} at {value} passes the old one in your log.`
  - This week, reported: `{count} at {value}. Your log retired the old one.`

### `achievement.milestone`

- **Family:** `achievement`
- **Default tone:** `proud`
- **Tokens:** `count`
- **Art overrides:** `proud` → `laugh-sundress-portrait`; `pleased` → `delighted-sundress-portrait`

**Title variants**
- `A milestone` — tones: all tones; minimum familiarity: `new`
- By stage — tones: `proud`, `pleased`, `warm`; minimum familiarity: `familiar`
  - Neutral: `{count} workouts`
  - Stranger, reported: `Log: {count} workouts`
  - Forgotten, reported: `Log: {count} workouts`
  - This week, reported: `Log: {count} workouts`

**Body variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `{count} workouts logged. That’s a lot of showing up.`
  - Stranger, reported: `Your log says {count} workouts. That’s so many!`
  - Forgotten, reported: `Your log says {count} workouts. That’s… a lot.`
  - This week, reported: `Your log says {count} workouts. Lots of showing up!`
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `{count} workouts. That’s real.`
  - Stranger, reported: `{count} workouts in your log. That’s real.`
  - Forgotten, reported: `{count} workouts in your log. That’s real.`
  - This week, reported: `{count} workouts in your log. That’s real.`
- By stage — tones: `proud`, `warm`; minimum familiarity: `new`
  - Neutral: `{count} workouts. Each one counts.`
  - Stranger, reported: `{count} in your log. I think each one counts.`
  - Forgotten, reported: `Your log has {count} workouts. Each one counts.`
  - This week, reported: `{count} in your log. I think each one counts.`
- By stage — tones: `proud`, `pleased`, `warm`; minimum familiarity: `familiar`
  - Neutral: `{count} workouts. You built that.`
  - Stranger, reported: `Your log says {count}. You built that.`
  - Forgotten, reported: `Your log says {count}. You built that.`
  - This week, reported: `Your log says {count}. You built that.`
- By stage — tones: `proud`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger: —
  - Forgotten: —
  - This week, reported: `Your log says {count} workouts. I’m proud of you.`
- By stage — tones: `proud`, `pleased`; minimum familiarity: `familiar`
  - Neutral: `{count} workouts! That deserves a moment.`
  - Stranger, reported: `Your log says {count} workouts! That’s a big one.`
  - Forgotten, reported: `{count} workouts in your log?! Wow…`
  - This week, reported: `Your log says {count} workouts! That’s a big one.`

### `pattern.weekday`

- **Family:** `pattern`
- **Default tone:** `pleased`
- **Tokens:** `weekday`, `count`
- **Art overrides:** none

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Log: {weekday}s`
  - Forgotten, reported: `Log: {weekday}s`
  - This week, reported: `Log: {weekday}s`

**Body variants**
- By stage — tones: `pleased`, `warm`; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Your log shows {count} {weekday}s in a row. Neat!`
  - Forgotten, reported: `Your log says {count} {weekday}s in a row…`
  - This week, reported: `Your log shows {count} {weekday}s in a row. Neat!`
- By stage — tones: `pleased`, `warm`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger, reported: `{count} {weekday}s in your log. Heh, I checked.`
  - Forgotten, reported: `I counted your log: {count} {weekday}s in a row.`
  - This week, reported: `{count} {weekday}s in your log. Heh, I checked.`
- By stage — tones: `smug`, `pleased`; minimum familiarity: `established`
  - Neutral: —
  - Stranger, reported: `{count} {weekday}s in your log. I see it now.`
  - Forgotten, reported: `Your log has a pattern: {count} {weekday}s.`
  - This week, reported: `{count} {weekday}s in your log. I see it now.`

### `pattern.weekday.established`

- **Family:** `pattern`
- **Default tone:** `smug`
- **Tokens:** `weekday`, `count`
- **Art overrides:** none

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Log: {weekday}s`
  - Forgotten, reported: `Log: {weekday}s`
  - This week, reported: `Log: {weekday}s`

**Body variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Your log says {count} {weekday}s in a row. Wow!`
  - Forgotten, reported: `{count} {weekday}s in a row? Your log says so…`
  - This week, reported: `Your log says {count} {weekday}s in a row. Wow!`
- By stage — tones: `pleased`, `warm`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger, reported: `{count} {weekday}s in your log. Is it your day?`
  - Forgotten, reported: `Your log says you like {weekday}s. {count} of them.`
  - This week, reported: `{count} {weekday}s in your log. Is it your day?`
- By stage — tones: `smug`, `pleased`; minimum familiarity: `established`
  - Neutral: —
  - Stranger, reported: `Your log says {count}. {weekday} is basically yours.`
  - Forgotten, reported: `{weekday}s look like your day. Your log says {count}.`
  - This week, reported: `Your log says {count}. {weekday} is basically yours.`

### `pattern.weekday.upcoming`

- **Family:** `pattern`
- **Default tone:** `pleased`
- **Tokens:** `weekday`, `count`
- **Art overrides:** none

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Log: {weekday}s`
  - Forgotten, reported: `Log: {weekday}s`
  - This week, reported: `Log: {weekday}s`

**Body variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Your log says today makes {count} {weekday}s…?`
  - Forgotten, reported: `Your log says {weekday}’s your day. Make it {count}?`
  - This week, reported: `Your log says today makes {count} {weekday}s…?`
- By stage — tones: `pleased`, `warm`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger, reported: `Your log says one more {weekday} makes {count}.`
  - Forgotten, reported: `It’s {weekday}. Your log says today would make {count}.`
  - This week, reported: `Your log says one more {weekday} makes {count}.`
- By stage — tones: `smug`, `pleased`; minimum familiarity: `established`
  - Neutral: —
  - Stranger, reported: `{weekday}! Your log says you could make it {count}.`
  - Forgotten, reported: `Your log says you could make it {count} today.`
  - This week, reported: `{weekday}! Your log says you could make it {count}.`

### `pattern.routineRepeat`

- **Family:** `pattern`
- **Default tone:** `pleased`
- **Tokens:** `routine`, `count`
- **Art overrides:** none

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, week: `{routine} again`
  - Stranger, reported: `Log: {routine}`
  - Forgotten, reported: `Log: {routine}`
  - This week, week: `{routine} again`
  - This week, reported: `Log: {routine}`

**Body variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, week: `{routine}, {count} sessions running. There’s a rhythm.`
  - Stranger, reported: `Your log says {routine}, {count} times running.`
  - Forgotten, reported: `Your log says {routine}, {count} in a row…`
  - This week, week: `{routine}, {count} sessions running. There’s a rhythm.`
  - This week, reported: `Your log says {routine}, {count} times running.`
- By stage — tones: `pleased`, `smug`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger, week: `{routine}, {count} in a row. You like it, huh?`
  - Stranger, reported: `Your log has {routine} {count} in a row. A favorite?`
  - Forgotten, reported: `Your log has {routine} {count} in a row. A favorite?`
  - This week, week: `{routine}, {count} in a row. You like it, huh?`
  - This week, reported: `Your log has {routine} {count} in a row. A favorite?`

### `pattern.timeOfDay`

- **Family:** `pattern`
- **Default tone:** `pleased`
- **Tokens:** `time`
- **Art overrides:** none

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, week: `Your usual time`
  - Stranger, reported: `From your log`
  - Forgotten, reported: `From your log`
  - This week, week: `Your usual time`
  - This week, reported: `From your log`

**Body variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, week: `Around {time} again. Clockwork.`
  - Stranger, reported: `Your log says you like around {time}.`
  - Forgotten, reported: `Your log says you often train around {time}.`
  - This week, week: `Around {time} again. Clockwork.`
  - This week, reported: `Your log says you like around {time}.`
- By stage — tones: `pleased`, `warm`, `smug`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger, week: `Around {time} again. Is that your time?`
  - Stranger, reported: `Your log shows {time} a lot. Your time?`
  - Forgotten, reported: `Your log shows {time} a lot. Your time?`
  - This week, week: `Around {time} again. Is that your time?`
  - This week, reported: `Your log shows {time} a lot. Your time?`

### `lapse.skippedExercise`

- **Family:** `lapse`
- **Default tone:** `concerned`
- **Tokens:** `exercise`, `count`
- **Art overrides:** none

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, week: `About {exercise}…`
  - Stranger, reported: `Log: {exercise}`
  - Forgotten, reported: `Log: {exercise}`
  - This week, week: `About {exercise}…`
  - This week, reported: `Log: {exercise}`

**Body variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, week: `{exercise} got skipped {count} times. Is it hard?`
  - Stranger, reported: `Your log says {exercise} got skipped {count} times…`
  - Forgotten, reported: `Your log says {exercise}: {count} skips. Is it okay?`
  - This week, week: `{exercise} got skipped {count} times. Is it hard?`
  - This week, reported: `Your log says {exercise} got skipped {count} times…`
- By stage — tones: `concerned`, `warm`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger, week: `{count} skips on {exercise}. Want to try it slowly?`
  - Stranger, reported: `Your log shows {count} skips on {exercise}. Go slow?`
  - Forgotten, reported: `Your log shows {count} skips on {exercise}. Go slow?`
  - This week, week: `{count} skips on {exercise}. Want to try it slowly?`
  - This week, reported: `Your log shows {count} skips on {exercise}. Go slow?`
- By stage — tones: `annoyed`, `smug`; minimum familiarity: `established`
  - Neutral: —
  - Stranger, week: `{count} skips on {exercise}… not a favorite?`
  - Stranger, reported: `{count} skips on {exercise} in your log. Not a favorite?`
  - Forgotten, reported: `{count} skips on {exercise} in your log. Not a favorite?`
  - This week, week: `{count} skips on {exercise}… not a favorite?`
  - This week, reported: `{count} skips on {exercise} in your log. Not a favorite?`

### `lapse.skippedExercise.escalated`

- **Family:** `lapse`
- **Default tone:** `concerned`
- **Tokens:** `exercise`, `count`
- **Art overrides:** none

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Log: {exercise}`
  - Forgotten, reported: `Log: {exercise}`
  - This week, reported: `Log: {exercise}`

**Body variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Your log says {count} skips on {exercise}. Is it okay?`
  - Forgotten, reported: `{exercise}: {count} skips in your log. Too hard?`
  - This week, reported: `Your log says {count} skips on {exercise}. Is it okay?`
- By stage — tones: `concerned`, `warm`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger, reported: `Your log: {count} skips on {exercise}. Want a swap?`
  - Forgotten, reported: `Your log: {count} skips on {exercise}. Want a swap?`
  - This week, reported: `Your log: {count} skips on {exercise}. Want a swap?`
- By stage — tones: `annoyed`; minimum familiarity: `established`
  - Neutral: —
  - Stranger, reported: `{count} skips in your log… is {exercise} scary?`
  - Forgotten, reported: `{count} skips in your log… is {exercise} scary?`
  - This week, reported: `{count} skips in your log… is {exercise} scary?`
- By stage — tones: `smug`; minimum familiarity: `established`
  - Neutral: —
  - Stranger, reported: `{count} skips on {exercise}, your log says. Heh… fair.`
  - Forgotten, reported: `Your log says {count} skips. I might skip it too…`
  - This week, reported: `{count} skips on {exercise}, your log says. Heh… fair.`

### `lapse.neglectedRoutine`

- **Family:** `lapse`
- **Default tone:** `concerned`
- **Tokens:** `routine`, `weeks`
- **Art overrides:** none

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Log: {routine}`
  - Forgotten, reported: `Log: {routine}`
  - This week, reported: `Log: {routine}`

**Body variants**
- By stage — tones: `concerned`; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Your log says no {routine} for {weeks} weeks.`
  - Forgotten, reported: `Your log says {routine} was {weeks} weeks ago…`
  - This week, reported: `Your log says no {routine} for {weeks} weeks.`
- By stage — tones: `concerned`; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Your log says {weeks} weeks since {routine}. Try it?`
  - Forgotten, reported: `{routine} was {weeks} weeks ago, your log says. Show me?`
  - This week, reported: `Your log says {weeks} weeks since {routine}. Try it?`
- By stage — tones: `annoyed`; minimum familiarity: `established`
  - Neutral: —
  - Stranger, reported: `{weeks} weeks off {routine}, your log says. A break?`
  - Forgotten, reported: `{weeks} weeks off {routine}, your log says. A break?`
  - This week, reported: `{weeks} weeks off {routine}, your log says. A break?`
- By stage — tones: `disappointed`; minimum familiarity: `established`
  - Neutral: —
  - Stranger, reported: `Your log has a {weeks}-week gap for {routine}…`
  - Forgotten, reported: `Your log has a {weeks}-week gap for {routine}…`
  - This week, reported: `Your log has a {weeks}-week gap for {routine}…`

### `lapse.decliningWeeks`

- **Family:** `lapse`
- **Default tone:** `concerned`
- **Tokens:** `suggestion`
- **Art overrides:** none

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `From your log`
  - Forgotten, reported: `From your log`
  - This week, reported: `From your log`

**Body variants**
- By stage — tones: `concerned`; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Your log looks quieter lately. Are you okay?`
  - Forgotten, reported: `Your log looks quieter lately… are you okay?`
  - This week, reported: `Your log looks quieter lately. Are you okay?`
- By stage — tones: `concerned`; minimum familiarity: `new`
  - Neutral: —
  - Stranger: `If you want a lighter one: {suggestion}.`
  - Forgotten: `If you want a lighter one: {suggestion}.`
  - This week: `If you want a lighter one: {suggestion}.`
- By stage — tones: `disappointed`; minimum familiarity: `longTerm`
  - Neutral: —
  - Stranger, reported: `Your log shows three quieter weeks in a row…`
  - Forgotten, reported: `Your log shows three quieter weeks in a row…`
  - This week, reported: `Your log shows three quieter weeks in a row…`

### `lapse.comeback`

- **Family:** `lapse`
- **Default tone:** `warm`
- **Tokens:** `days`
- **Art overrides:** `relieved` → `smile2-hoodie-portrait`

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Welcome back`
  - Forgotten, reported: `Welcome back?`
  - This week, reported: `Welcome back`

**Body variants**
- By stage — tones: `warm`; minimum familiarity: `new`
  - Neutral: —
  - Stranger, reported: `Your log says first workout in {days} days. Nice!`
  - Forgotten, reported: `Your log says it’s been {days} days… welcome back?`
  - This week, reported: `Your log says it’s been {days} days. Welcome back!`
- By stage — tones: `warm`, `relieved`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger, reported: `You said your last workout was {days} days ago? Welcome back!`
  - Forgotten, reported: `Your log says {days} days, then today. That’s good.`
  - This week, reported: `You said your last workout was {days} days ago? Welcome back!`
- By stage — tones: `warm`, `relieved`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger, reported: `Your log says {days} days. You’re here, that’s good.`
  - Forgotten, reported: `{days} days, your log says. You came. That’s good.`
  - This week, reported: `Your log says {days} days. You’re here, that’s good.`
- By stage — tones: `warm`, `relieved`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger, reported: `Your log says {days} days. I’m just glad.`
  - Forgotten, reported: `Your log says {days} days? I’m glad you’re here.`
  - This week, reported: `Your log says {days} days. I’m just glad.`
- By stage — tones: `warm`, `relieved`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger: `Welcome in. No speech… just glad.`
  - Forgotten: `Umm… welcome in. I’m glad you’re here.`
  - This week: `Welcome in. No speech… just glad.`

### `posture.returned`

- **Family:** `posture`
- **Default tone:** `pleased`
- **Tokens:** `days`
- **Art overrides:** none

**Title variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `Back for a posture check`
  - Stranger: `A posture check`
  - Forgotten: `A posture check`
  - This week: `A posture check`

**Body variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `First check in {days} days. Good timing.`
  - Stranger, reported: `Your log says first check in {days} days. Nice!`
  - Forgotten, reported: `Your log says {days} days since a check. Good timing?`
  - This week, reported: `Your log says first check in {days} days. Nice!`
- By stage — tones: `pleased`, `warm`; minimum familiarity: `familiar`
  - Neutral: `{days} days since the last check. Good to revisit.`
  - Stranger, reported: `Your log says {days} days. Glad you checked.`
  - Forgotten, reported: `{days} days since a check, your log says. Nice.`
  - This week, reported: `Your log says {days} days. Glad you checked.`

### `posture.improved`

- **Family:** `posture`
- **Default tone:** `pleased`
- **Tokens:** `measurement`
- **Art overrides:** none

**Title variants**
- `A measurable shift` — tones: all tones; minimum familiarity: `new`

**Body variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `Your {measurement} trend is moving the right way.`
  - Stranger, reported: `Your log shows a nice shift in your {measurement}.`
  - Forgotten, reported: `Your log shows a nice shift in your {measurement}.`
  - This week, reported: `Your log shows a nice shift in your {measurement}.`
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `Less deviation in {measurement} on two checks. Nice.`
  - Stranger, reported: `Your log: less {measurement} deviation, twice. Nice!`
  - Forgotten, reported: `Your log: less {measurement} deviation, twice. Nice.`
  - This week, reported: `Your log: less {measurement} deviation, twice. Nice!`

### `adaptive.tinySessionPrescribed`

- **Family:** `adaptive`
- **Default tone:** `warm`
- **Tokens:** none
- **Art overrides:** none

**Title variants**
- `Today counts` — tones: all tones; minimum familiarity: `new`

**Body variants**
- `Small is enough today.` — tones: all tones; minimum familiarity: `new`
- `A small session still counts.` — tones: all tones; minimum familiarity: `new`

### `adaptive.sessionCompleted`

- **Family:** `adaptive`
- **Default tone:** `warm`
- **Tokens:** none
- **Art overrides:** none

**Title variants**
- `Session complete` — tones: all tones; minimum familiarity: `new`

**Body variants**
- `Checked off. You’re done.` — tones: all tones; minimum familiarity: `new`
- `That session counts. Nicely done.` — tones: all tones; minimum familiarity: `new`

### `adaptive.effortTooHard`

- **Family:** `adaptive`
- **Default tone:** `warm`
- **Tokens:** none
- **Art overrides:** none

**Title variants**
- `Thanks for the signal` — tones: all tones; minimum familiarity: `new`

**Body variants**
- `That was too hard. Thanks for the honest read.` — tones: all tones; minimum familiarity: `new`
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `A useful signal. The plan can adjust from here.`
  - Stranger: `A useful signal. We can adjust from here.`
  - Forgotten: `A useful signal. It can adjust from here.`
  - This week: `A useful signal. We can adjust from here.`

### `adaptive.effortOkay`

- **Family:** `adaptive`
- **Default tone:** `warm`
- **Tokens:** none
- **Art overrides:** none

**Title variants**
- `About right` — tones: all tones; minimum familiarity: `new`

**Body variants**
- `About right. Good signal.` — tones: all tones; minimum familiarity: `new`
- `That sounds well matched today.` — tones: all tones; minimum familiarity: `new`

### `adaptive.effortEasy`

- **Family:** `adaptive`
- **Default tone:** `warm`
- **Tokens:** none
- **Art overrides:** none

**Title variants**
- `Good to know` — tones: all tones; minimum familiarity: `new`

**Body variants**
- `Easy today. Good to know.` — tones: all tones; minimum familiarity: `new`
- `Noted. That helps shape the next step.` — tones: all tones; minimum familiarity: `new`

### `adaptive.bonusOffered`

- **Family:** `adaptive`
- **Default tone:** `warm`
- **Tokens:** none
- **Art overrides:** none

**Title variants**
- `Extra is optional` — tones: all tones; minimum familiarity: `new`

**Body variants**
- `A little extra is here if you want it.` — tones: all tones; minimum familiarity: `new`
- `There’s a little more, only if it suits you.` — tones: all tones; minimum familiarity: `new`

### `adaptive.bonusAccepted`

- **Family:** `adaptive`
- **Default tone:** `warm`
- **Tokens:** none
- **Art overrides:** none

**Title variants**
- `Extra accepted` — tones: all tones; minimum familiarity: `new`

**Body variants**
- `You chose a little extra. Good to know.` — tones: all tones; minimum familiarity: `new`
- `A little extra sounded right to you.` — tones: all tones; minimum familiarity: `new`

### `adaptive.bonusDeclined`

- **Family:** `adaptive`
- **Default tone:** `warm`
- **Tokens:** none
- **Art overrides:** none

**Title variants**
- `No bonus today` — tones: all tones; minimum familiarity: `new`

**Body variants**
- `No bonus today. The work still counts.` — tones: all tones; minimum familiarity: `new`
- `You left the extra. Today’s work is done.` — tones: all tones; minimum familiarity: `new`

### `adaptive.progressed`

- **Family:** `adaptive`
- **Default tone:** `warm`
- **Tokens:** none
- **Art overrides:** none

**Title variants**
- `Next step ready` — tones: all tones; minimum familiarity: `new`

**Body variants**
- `A harder step is ready to try.` — tones: all tones; minimum familiarity: `new`
- `The next challenge is ready when you are.` — tones: all tones; minimum familiarity: `new`

### `adaptive.regressed`

- **Family:** `adaptive`
- **Default tone:** `warm`
- **Tokens:** none
- **Art overrides:** none

**Title variants**
- `A gentler step` — tones: all tones; minimum familiarity: `new`

**Body variants**
- `A gentler step. Still real work.` — tones: all tones; minimum familiarity: `new`
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `A better fit was set for today.`
  - Stranger: `We found a better fit for today.`
  - Forgotten: `This one might fit better today.`
  - This week: `We found a better fit for today.`

### `adaptive.calibrationCompleted`

- **Family:** `adaptive`
- **Default tone:** `warm`
- **Tokens:** none
- **Art overrides:** none

**Title variants**
- `Starting point set` — tones: all tones; minimum familiarity: `new`

**Body variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `Starting point set. Build from here.`
  - Stranger: `Starting point set. We can build from here.`
  - Forgotten: `Your starting point is set. Nice.`
  - This week: `Starting point set. We can build from here.`
- `A clear starting point. One step at a time.` — tones: all tones; minimum familiarity: `new`

### `adaptive.recalibrationCompleted`

- **Family:** `adaptive`
- **Default tone:** `warm`
- **Tokens:** none
- **Art overrides:** none

**Title variants**
- `Starting point refreshed` — tones: all tones; minimum familiarity: `new`

**Body variants**
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `Starting point refreshed. Build from here.`
  - Stranger: `Starting point refreshed. We can build from here.`
  - Forgotten: `Starting point refreshed. Nice.`
  - This week: `Starting point refreshed. We can build from here.`
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: `A fresh starting point to build from.`
  - Stranger: `A fresh starting point. We can build from here.`
  - Forgotten: `A fresh starting point. One step at a time.`
  - This week: `A fresh starting point. We can build from here.`

## Fragments

Said in This week only.

### Openers

- By stage — tones: `smug`, `competitive`; minimum familiarity: `established`
  - Neutral: —
  - Stranger: —
  - Forgotten: —
  - This week: `Oh.`
- By stage — tones: `proud`, `pleased`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger: —
  - Forgotten: —
  - This week: `Well, look.`
- By stage — tones: `smug`, `annoyed`, `competitive`; minimum familiarity: `established`
  - Neutral: —
  - Stranger: —
  - Forgotten: —
  - This week: `Um…`

### Closers

- By stage — tones: `smug`, `competitive`, `annoyed`; minimum familiarity: `established`
  - Neutral: —
  - Stranger: —
  - Forgotten: —
  - This week: `Heh.`
- By stage — tones: `proud`, `pleased`, `smug`, `competitive`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger: —
  - Forgotten: —
  - This week: `Heh, nice.`
- By stage — tones: `proud`, `pleased`, `warm`, `relieved`, `concerned`; minimum familiarity: `familiar`
  - Neutral: —
  - Stranger: —
  - Forgotten: —
  - This week: `Worth a mention.`

### Intro

- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger: —
  - Forgotten: —
  - This week: `I notice little things…`
- By stage — tones: all tones; minimum familiarity: `new`
  - Neutral: —
  - Stranger: —
  - Forgotten: —
  - This week: `I’m noticing now.`

## Persona images

12 distinct persona images, included in the shared notification character asset catalog:

- `annoyed-hoodie-close` — tones: `annoyed`
- `delighted-hoodie-portrait` — tones: `proud`
- `delighted-sundress-portrait` — content: `achievement.milestone (pleased)`
- `laugh-sundress-portrait` — content: `achievement.milestone (proud)`
- `normal-hoodie-close` — tones: `concerned`
- `sad-hoodie-close` — tones: `disappointed`
- `shocked-hoodie-close` — content: `achievement.pr.weight (competitive)`
- `smile-hoodie-portrait` — tones: `warm`
- `smile2-hoodie-close` — tones: `relieved`
- `smile2-hoodie-portrait` — tones: `pleased`; content: `lapse.comeback (relieved)`
- `smug-hoodie-portrait` — tones: `smug`
- `smug-pe-uniform-portrait` — tones: `competitive`
