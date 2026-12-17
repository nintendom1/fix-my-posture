# Notification scenarios

<!-- Generated from Design/NotificationCharacter/notification-scenarios.json by render_character.py --assets. Do not edit by hand: edit the JSON and re-run. -->

Every state the notification character can be in, with the art and copy it uses. The JSON file is the source of truth; the app loads it at runtime and this page, the portrait images and the app's data set are generated from it. To add or change a scenario, edit `Design/NotificationCharacter/notification-scenarios.json` and run `make notification-character`.

- **nudge**: scheduled ahead of time as a reminder.
- **acknowledgment**: sent about a second after a workout is saved.
- **crop**: `portrait` is head and shoulders. `close` is the tighter face crop used for heavier moments.
- **art**: the first entry is the primary image. Other entries are alternates, chosen by variant.
- 35 scenarios, 27 portrait images, 124 copy rows.

## Voice stages

The story decides how a message sounds. A title or copy row is either one line for every stage or worded per stage:

| Stage | When | Art |
|---|---|---|
| Neutral | She has not met the player. The app speaks, never "I", "me" or "we". | None |
| Stranger | The week she met the player. | Yes |
| Forgotten | A later week in which she has not seen the player yet. | Yes |
| This week | She has seen the player this week. | Yes |

A *week* wording is used only when the oldest workout behind the message started inside her memory; a *reported* wording says where the fact came from. Wordings with neither mark need no memory, and — means the row is not said in that stage. Selection rules are in [notifications.md](notifications.md#voice-stages).

## Tokens

| Token | Meaning |
|---|---|
| `{suggestion}` | The routine or exercise being advertised, such as "Shoulder Day · about 12 min". |
| `{streak}` | The current streak in planned days. For streak-broken it is the length that just ended. |
| `{record}` | The longest streak before the current one. |
| `{remaining}` | Sessions still needed to beat the record. |
| `{days}` | Calendar days since the last saved workout. |

## Summary

| # | Scenario | Kind | Crop | Expression | Outfit |
|---|---|---|---|---|---|
| 1 | [Never established history](#1-never-established-history) | nudge | portrait | smile | hoodie |
| 2 | [First-ever notification](#2-first-ever-notification) | nudge | portrait | smile | hoodie |
| 3 | [Ordinary daily reminder](#3-ordinary-daily-reminder) | nudge | portrait | smile | hoodie |
| 4 | [Neutral check-in](#4-neutral-check-in) | nudge | portrait | normal | hoodie |
| 5 | [Early streak forming](#5-early-streak-forming) | nudge | portrait | smile / normal | hoodie |
| 6 | [Almost one week](#6-almost-one-week) | nudge | portrait | normal | hoodie |
| 7 | [One-week milestone](#7-one-week-milestone) | acknowledgment | portrait | delighted | hoodie |
| 8 | [Established streak reminder](#8-established-streak-reminder) | nudge | portrait | smile | hoodie |
| 9 | [Established streak at risk](#9-established-streak-at-risk) | nudge | close | sad | hoodie |
| 10 | [High-value streak at risk](#10-high-value-streak-at-risk) | nudge | close | sad | hoodie |
| 11 | [First ignored reminder](#11-first-ignored-reminder) | nudge | close | normal | hoodie |
| 12 | [Repeated ignored reminder](#12-repeated-ignored-reminder) | nudge | close | annoyed | hoodie |
| 13 | [Strong repeated-dismissal reminder](#13-strong-repeated-dismissal) | nudge | close | annoyed | hoodie |
| 14 | [Late-night reminder](#14-late-night-reminder) | nudge | portrait | sleepy | pajamas |
| 15 | [Late-night streak at risk](#15-late-night-streak-at-risk) | nudge | close | sleepy / sad | pajamas |
| 16 | [Final streak warning](#16-final-streak-warning) | nudge | close | sad | hoodie / pajamas |
| 17 | [Rare escalation](#17-rare-escalation) | nudge | close | angry | hoodie |
| 18 | [Session completed](#18-session-completed) | acknowledgment | portrait | smile2 | hoodie |
| 19 | [Session completed after reminders](#19-session-completed-after-reminders) | acknowledgment | portrait | smug / smile2 | hoodie |
| 20 | [Streak preserved at last minute](#20-streak-preserved-last-minute) | acknowledgment | portrait | delighted | hoodie |
| 21 | [Streak broken](#21-streak-broken) | nudge | close | sad | hoodie |
| 22 | [Immediate post-break](#22-immediate-post-break) | nudge | portrait | sad / normal | hoodie |
| 23 | [Restart after broken streak](#23-restart-after-broken-streak) | acknowledgment | portrait | smile2 | hoodie |
| 24 | [Second day after restart](#24-second-day-after-restart) | acknowledgment | portrait | smile | hoodie |
| 25 | [Long absence](#25-long-absence) | nudge | portrait | normal / sad | hoodie |
| 26 | [Comeback after long absence](#26-comeback-after-long-absence) | acknowledgment | portrait | smile2 | hoodie |
| 27 | [New personal-best streak](#27-new-personal-best-streak) | acknowledgment | portrait | smug | hoodie / pe-uniform |
| 28 | [Approaching personal best](#28-approaching-personal-best) | nudge | portrait | smug | hoodie |
| 29 | [Major streak milestone](#29-major-streak-milestone) | acknowledgment | portrait | laugh / delighted | hoodie / sundress |
| 30 | [Perfect week](#30-perfect-week) | acknowledgment | portrait | delighted / laugh | hoodie |
| 31 | [Weekly recovery](#31-weekly-recovery) | acknowledgment | portrait | smile2 | hoodie |
| 32 | [Morning reminder](#32-morning-reminder) | nudge | portrait | smile | hoodie / coat |
| 33 | [Weekend reminder](#33-weekend-reminder) | nudge | portrait | smile / normal | hoodie |
| 34 | [First completed session](#34-first-completed-session) | acknowledgment | portrait | delighted / smile2 | hoodie |
| 35 | [Notification after notification-free success](#35-notification-free-success) | acknowledgment | portrait | smile / smug | hoodie |

## Scenarios

### 1. never-established-history

**Never established history** · nudge

- **Trigger:** The user has never developed a meaningful streak or recurring habit.
- **Tone:** Inviting rather than guilt-driven. Establish the idea that this can become something shared.
- **Art:** `smile-hoodie-portrait`
- **Title:** `{suggestion}`
- **Copy:**
  1. By stage:
     - Neutral: Want to start your first session?
     - Stranger: Hey. Want to start one with me?
     - Forgotten: Umm… hi. Want to try a first one?
     - This week: Hey. Want to start one with me?
  2. A streak starts with one day. Want it to be today?
  3. By stage:
     - Neutral: No pressure. See how far you can take this?
     - Stranger: No pressure. Want to see how far we can take this?
     - Forgotten: No pressure… want to see how far it goes?
     - This week: No pressure. Want to see how far we can take this?
  4. By stage:
     - Neutral: Ready when you are.
     - Stranger: I’d like to do this with you. Ready when you are.
     - Forgotten: I think I’d like to join you, if that’s okay.
     - This week: I’d like to do this with you. Ready when you are.

### 2. first-ever-notification

**First-ever notification** · nudge

- **Trigger:** The character is appearing to the user for the first time.
- **Tone:** Warm introduction. No guilt, because no relationship has been established yet.
- **Art:** `smile-hoodie-portrait`
- **Title:** `{suggestion}`
- **Copy:**
  1. By stage:
     - Neutral: Reminders are on. Ready for a first session?
     - Stranger: Hi. Want to do this together?
     - Forgotten, reported: Umm, hi. Your number’s in my phone. Want to work out?
     - This week: Hi. Want to do this together?
  2. By stage:
     - Neutral: Reminders will check in now and then. Start with one today?
     - Stranger: Hi! I’ll check in now and then. Want to start with one today?
     - Forgotten: Hi… I found your number in my phone. Could I check in sometimes?
     - This week: Hi! I’ll check in now and then. Want to start with one today?
  3. By stage:
     - Neutral: Reminders are set. Start whenever you like.
     - Stranger: Hello. I’m here whenever you want to get started.
     - Forgotten: Hello… the gym’s open, if you want to get started.
     - This week: Hello. I’m here whenever you want to get started.

### 3. ordinary-daily-reminder

**Ordinary daily reminder** · nudge

- **Trigger:** Today’s session is incomplete and there is no meaningful streak pressure.
- **Tone:** Friendly and low-pressure.
- **Art:** `smile-hoodie-portrait`
- **Title:** `{suggestion}`
- **Copy:**
  1. Want to get today’s one in?
  2. Ready for today’s session?
  3. Got a few minutes for today’s one?
  4. Today’s session is waiting. Want to knock it out?
  5. No rush. Want to do today’s now?

### 4. neutral-check-in

**Neutral check-in** · nudge

- **Trigger:** Today’s session is incomplete and the user has recently been consistent.
- **Tone:** Quietly expectant.
- **Art:** `normal-hoodie-portrait`
- **Title:** `{suggestion}`
- **Copy:**
  1. By stage:
     - Neutral: Still planning to do this today?
     - Stranger: Still planning to do this today?
     - Forgotten: Are you planning to work out today?
     - This week: Still planning to do this today?
  2. Checking in. Today’s session is still open.
  3. By stage:
     - Neutral: Is today still on?
     - Stranger: Is today still on?
     - Forgotten: Is today a workout day for you?
     - This week: Is today still on?
  4. By stage:
     - Neutral: Quiet one today. Still on for it?
     - Stranger: Quiet one today. Still on for it?
     - Forgotten: Quiet day… are you working out?
     - This week: Quiet one today. Still on for it?

### 5. early-streak-forming

**Early streak forming** · nudge

- **Trigger:** Roughly 2 to 4 consecutive planned days are complete.
- **Tone:** Reinforce momentum without overstating it.
- **Art:** `smile-hoodie-portrait`, `normal-hoodie-portrait`
- **Title:**
  - Neutral: `{streak}-day streak`
  - Stranger, week: `{streak}-day streak`
  - Stranger, reported: `Log: {streak} days`
  - Forgotten, reported: `Log: {streak} days`
  - This week, week: `{streak}-day streak`
  - This week, reported: `Log: {streak} days`
- **Dev preview sample:** streak = 3
- **Copy:**
  1. By stage:
     - Neutral: A streak is building.
     - Stranger, week: We’re getting a streak going.
     - Stranger, reported: Your log says a streak is going. Nice!
     - Forgotten, reported: Our texts say a streak is going…? Want to add one?
     - This week, week: We’re getting a streak going.
     - This week, reported: Our texts say a streak’s going. I like that.
  2. By stage:
     - Neutral: {streak} in a row so far. Keep it moving.
     - Stranger, week: {streak} in a row so far. Let’s keep it moving.
     - Stranger, reported: Your log says {streak} in a row. Keep going?
     - Forgotten, reported: Your log says {streak} in a row. Umm… keep going?
     - This week, week: {streak} in a row so far. Let’s keep it moving.
     - This week, reported: Your log says {streak} in a row. Keep going?
  3. By stage:
     - Neutral: {streak} days in a row. Nice momentum.
     - Stranger, week: Look at that. {streak} days. Keep going?
     - Stranger, reported: Your log says {streak} days. That’s really good.
     - Forgotten, reported: Your log says {streak} days. That’s… really good.
     - This week, week: Look at that. {streak} days. Keep going?
     - This week, reported: Your log says {streak} days. That’s really good!
  4. By stage:
     - Neutral: This is turning into a habit.
     - Stranger, week: This is turning into something.
     - Forgotten: —
     - This week, week: This is turning into something.

### 6. almost-one-week

**Almost one week** · nudge

- **Trigger:** One session away from a 7-day streak.
- **Tone:** Goal-gradient pressure.
- **Art:** `normal-hoodie-portrait`
- **Title:**
  - Neutral: `{streak}-day streak`
  - Stranger, week: `{streak}-day streak`
  - Stranger, reported: `Log: {streak} days`
  - Forgotten, reported: `Log: {streak} days`
  - This week, week: `{streak}-day streak`
  - This week, reported: `Log: {streak} days`
- **Dev preview sample:** streak = 6
- **Copy:**
  1. By stage:
     - Neutral: One more makes seven in a row.
     - Stranger, week: One more makes seven in a row.
     - Forgotten: —
     - This week, week: One more makes seven in a row.
  2. By stage:
     - Neutral: {streak} down. One more makes seven.
     - Stranger, week: {streak} down. One more makes seven.
     - Stranger, reported: Your log says {streak} down. One more is seven?
     - Forgotten, reported: Your log says {streak} down. One more makes seven…
     - This week, week: {streak} down. One more makes seven.
     - This week, reported: Your log says {streak} down. One more is seven!
  3. By stage:
     - Neutral: Seven in a row is one session away.
     - Stranger, week: Seven in a row is one session away.
     - Stranger, reported: Your log says seven in a row is one session away.
     - Forgotten, reported: Your log says one more makes seven. Want to?
     - This week, week: Seven in a row is one session away.
     - This week, reported: Your log says you’re one session from seven!
  4. By stage:
     - Neutral: So close to seven in a row. One more to go.
     - Stranger, week: So close to seven. Want to finish it?
     - Forgotten: —
     - This week, week: So close to seven. Want to finish it?

### 7. one-week-milestone

**One-week milestone** · acknowledgment

- **Trigger:** A 7-day streak was just achieved.
- **Tone:** Strong positive reinforcement.
- **Art:** `delighted-hoodie-portrait`
- **Title:**
  - Neutral: `A whole week`
  - Stranger, week: `A whole week`
  - Stranger, reported: `From your log`
  - Forgotten, reported: `From your log`
  - This week, week: `A whole week`
  - This week, reported: `From your log`
- **Title when the schedule is not daily:** `A whole week` → `Seven in a row`
- **Copy:**
  1. By stage:
     - Neutral: Seven in a row!
     - Stranger, week: A whole week!
     - Stranger, reported: Your log says that’s seven in a row!
     - Forgotten, reported: Your log says that’s seven in a row!
     - This week, week: A whole week!
     - This week, reported: Your log says that’s seven in a row!
  2. By stage:
     - Neutral: Seven in a row. Nicely done.
     - Stranger, week: Seven in a row. Heh… that’s really good.
     - Forgotten: —
     - This week, week: Seven in a row. Heh… that’s really good.
  3. By stage:
     - Neutral: Seven in a row. Great work.
     - Stranger, week: Seven in a row, together. Hooray!
     - Forgotten: —
     - This week, week: Seven in a row, together. Hooray!
  4. By stage:
     - Neutral: A streak of seven: done.
     - Stranger, week: Seven in a row, all done. Heh… yay.
     - Forgotten: —
     - This week, week: Seven in a row, all done. Heh… yay.

### 8. established-streak-reminder

**Established streak reminder** · nudge

- **Trigger:** A meaningful streak exists but is not yet in immediate danger.
- **Tone:** Make the streak feel shared.
- **Art:** `smile-hoodie-portrait`
- **Title:**
  - Neutral: `{streak}-day streak`
  - Stranger, week: `{streak}-day streak`
  - Stranger, reported: `Log: {streak} days`
  - Forgotten, reported: `Log: {streak} days`
  - This week, week: `{streak}-day streak`
  - This week, reported: `Log: {streak} days`
- **Dev preview sample:** streak = 12
- **Copy:**
  1. By stage:
     - Neutral: Keep the streak going today?
     - Stranger, week: Let’s keep this going.
     - Stranger, reported: Your log shows a streak. Want to keep it?
     - Forgotten, reported: Your log shows a streak… want to keep it?
     - This week, week: Let’s keep this going.
     - This week, reported: Your log shows a streak. Want to keep it?
  2. By stage:
     - Neutral: Something good is going. Keep it?
     - Stranger, week: We’ve got something good going. Let’s keep it.
     - Stranger, reported: Your log shows something good. Keep it?
     - Forgotten, reported: Our texts say you’ve got something good going.
     - This week, week: We’ve got something good going. Let’s keep it.
     - This week, reported: Our texts say you’ve got something good. Keep it?
  3. By stage:
     - Neutral: Day after day. Ready for today’s?
     - Stranger, week: Day after day. Ready for today’s?
     - Forgotten: —
     - This week, week: Day after day. Ready for today’s?
  4. By stage:
     - Neutral: The streak is at {streak}. Keep it safe today.
     - Stranger, week: Our streak’s at {streak}. Let’s protect it.
     - Stranger, reported: Your log says {streak}. Want to keep it safe?
     - Forgotten, reported: Your log says your streak’s at {streak}. Keep it safe?
     - This week, week: Our streak’s at {streak}. Let’s protect it.
     - This week, reported: Your log says {streak}. Want to keep it safe?

### 9. established-streak-at-risk

**Established streak at risk** · nudge

- **Trigger:** A meaningful streak exists and the session is still incomplete later in the day.
- **Tone:** Relational guilt.
- **Art:** `sad-hoodie-close`
- **Title:**
  - Neutral: `{streak}-day streak`
  - Stranger, week: `{streak}-day streak`
  - Stranger, reported: `Log: {streak} days`
  - Forgotten, reported: `Log: {streak} days`
  - This week, week: `{streak}-day streak`
  - This week, reported: `Log: {streak} days`
- **Dev preview sample:** streak = 26
- **Copy:**
  1. By stage:
     - Neutral: {streak} days so far, and today is still open.
     - Stranger, week: {streak} days… are you still coming today?
     - Stranger, reported: Your log says {streak} days. Are you still coming?
     - Forgotten, reported: Your log says {streak} days… will you still come?
     - This week, week: {streak} days… are you still coming today?
     - This week, reported: Your log says {streak} days. Are you still coming?
  2. By stage:
     - Neutral: {streak}-day streak. There is still time today.
     - Stranger, week: We’re at {streak} days. There’s still time, okay?
     - Stranger, reported: Your log says {streak} days. There’s still time.
     - Forgotten, reported: Your log says {streak} days. There’s still time, okay?
     - This week, week: We’re at {streak} days. There’s still time, okay?
     - This week, reported: Your log says {streak} days. There’s still time.
  3. By stage:
     - Neutral: {streak} days counted. Add today’s?
     - Stranger, week: I’ve been counting… {streak} days. One more?
     - Forgotten: —
     - This week, week: I’ve been counting… {streak} days. One more?
  4. By stage:
     - Neutral: Today keeps {streak} days going.
     - Stranger, week: It’d be sad to lose {streak} days… want to try?
     - Stranger, reported: Your log says {streak} days. It’d be sad to lose them.
     - Forgotten, reported: Your log says {streak} days. It’d be sad to lose them…
     - This week, week: It’d be sad to lose {streak} days… want to try?
     - This week, reported: Your log says {streak} days. It’d be sad to lose them.

### 10. high-value-streak-at-risk

**High-value streak at risk** · nudge

- **Trigger:** A long or personal-best-adjacent streak is at risk and the session is incomplete.
- **Tone:** Stronger concern.
- **Art:** `sad-hoodie-close`
- **Title:**
  - Neutral: `{streak}-day streak`
  - Stranger, reported: `Log: {streak} days`
  - Forgotten, reported: `Log: {streak} days`
  - This week, reported: `Log: {streak} days`
- **Dev preview sample:** streak = 31
- **Copy:**
  1. By stage:
     - Neutral: {streak} days are on the line today.
     - Stranger, reported: Your log says {streak} days. I’d hate to see them go.
     - Forgotten, reported: Your log says {streak} days… please don’t lose them.
     - This week, reported: Your log says {streak} days. I’d hate to see them go.
  2. By stage:
     - Neutral: {streak} days of work. Today keeps them.
     - Stranger, reported: Your log says {streak} days? That’s a lot to lose…
     - Forgotten, reported: Your log says {streak} days. Umm… that’s a lot to lose.
     - This week, reported: Your log says {streak} days. Don’t lose that, okay?
  3. By stage:
     - Neutral: {streak} days in. Keep it going today?
     - Stranger, reported: {streak} days, your log says. That’s so far in…
     - Forgotten, reported: Your log says {streak} days. That’s far to stop now…
     - This week, reported: {streak} days, your log says. Keep going?

### 11. first-ignored-reminder

**First ignored reminder** · nudge

- **Trigger:** An earlier reminder was dismissed or ignored and the task remains incomplete.
- **Tone:** Minimal, watchful follow-up.
- **Art:** `normal-hoodie-close`
- **Title:** `{suggestion}`
- **Copy:**
  1. By stage:
     - Neutral: A second reminder: today’s session is open.
     - Stranger: …still here.
     - Forgotten: …hello? Today’s still open.
     - This week: …still here.
  2. By stage:
     - Neutral: Today’s session is still open.
     - Stranger: Still waiting.
     - Forgotten: Umm… just checking about today.
     - This week: Still waiting.
  3. By stage:
     - Neutral: Today’s session is not done yet.
     - Stranger: Hey. Still here.
     - Forgotten: Um, hey. Want to work out today?
     - This week: Hey. Still here.
  4. By stage:
     - Neutral: Just a gentle second reminder.
     - Stranger: Just a gentle second knock.
     - Forgotten: Just a gentle second knock.
     - This week: Just a gentle second knock.

### 12. repeated-ignored-reminder

**Repeated ignored reminder** · nudge

- **Trigger:** Multiple reminders were ignored during the same relevant window.
- **Tone:** Mildly confrontational but playful.
- **Art:** `annoyed-hoodie-close`
- **Title:** `{suggestion}`
- **Copy:**
  1. By stage:
     - Neutral: One more reminder for today’s session.
     - Stranger: Oh… um, is today not a good day?
     - Forgotten: Oh… um, is today not a good day?
     - This week: Oh… um, is today not a good day?
  2. By stage:
     - Neutral: Last reminder for today’s session.
     - Stranger: I keep messaging… sorry. Want to do one?
     - Forgotten: Sorry to message late… want to do one?
     - This week: I keep messaging… sorry. Want to do one?
  3. By stage:
     - Neutral: —
     - Stranger: I’m still up, if you want to do one.
     - Forgotten: The gym’s open a bit longer, if you want.
     - This week: I’m still up, if you want to do one.
  4. By stage:
     - Neutral: Today’s session is open a little longer.
     - Stranger: It’s okay if not… but today’s still open.
     - Forgotten: It’s okay if not… but today’s still open.
     - This week: It’s okay if not… but today’s still open.

### 13. strong-repeated-dismissal

**Strong repeated-dismissal reminder** · nudge

- **Trigger:** An established streak plus repeated ignored reminders.
- **Tone:** Earned social pressure.
- **Art:** `annoyed-hoodie-close`
- **Title:**
  - Neutral: `{streak}-day streak`
  - Stranger, week: `{streak}-day streak`
  - Stranger, reported: `Log: {streak} days`
  - Forgotten, reported: `Log: {streak} days`
  - This week, week: `{streak}-day streak`
  - This week, reported: `Log: {streak} days`
- **Dev preview sample:** streak = 26
- **Copy:**
  1. By stage:
     - Neutral: Today’s session is still open.
     - Stranger: Is it okay if I keep asking?
     - Forgotten: Umm… is it okay if I ask about today?
     - This week: Is it okay if I keep asking?
  2. By stage:
     - Neutral: {streak} days of work. Today is still open.
     - Stranger, week: {streak} days of work… are you okay today?
     - Stranger, reported: Your log says {streak} days of work. You okay?
     - Forgotten, reported: Your log says {streak} days. Are you doing okay?
     - This week, week: {streak} days of work… are you okay today?
     - This week, reported: Your log says {streak} days of work. You okay?
  3. By stage:
     - Neutral: The streak is safe with a session today.
     - Stranger: I’m not leaving yet. Want to keep your streak?
     - Forgotten: Your streak can stay, if you work out today.
     - This week: I’m not leaving yet. Want to keep your streak?

### 14. late-night-reminder

**Late-night reminder** · nudge

- **Trigger:** The session is incomplete late in the evening.
- **Tone:** Contextual, low-key guilt.
- **Art:** `sleepy-pajamas-portrait`
- **Title:** `{suggestion}`
- **Copy:**
  1. By stage:
     - Neutral: It’s late, and today’s session is still open.
     - Stranger: I’m getting sleepy… want to do one first?
     - Forgotten: I’m getting sleepy… want to do one first?
     - This week: I’m getting sleepy… want to do one first?
  2. By stage:
     - Neutral: It’s late. One quick session closes out the day.
     - Stranger: It’s late. One quick session and we’re both done.
     - Forgotten: It’s late… one quick one before bed?
     - This week: It’s late. One quick session and we’re both done.
  3. By stage:
     - Neutral: —
     - Stranger: I stayed up a little. Want to do a quick one?
     - Forgotten: I’m still up… want to do a quick one?
     - This week: I stayed up a little. Want to do a quick one?
  4. Almost bedtime. Want to squeeze today’s in?

### 15. late-night-streak-at-risk

**Late-night streak at risk** · nudge

- **Trigger:** A meaningful streak, late night, and the session is incomplete.
- **Tone:** Combine streak loss with the relationship.
- **Art:** `sleepy-pajamas-close`, `sad-pajamas-close`
- **Title:**
  - Neutral: `{streak}-day streak`
  - Stranger, week: `{streak}-day streak`
  - Stranger, reported: `Log: {streak} days`
  - Forgotten, reported: `Log: {streak} days`
  - This week, week: `{streak}-day streak`
  - This week, reported: `Log: {streak} days`
- **Dev preview sample:** streak = 26
- **Copy:**
  1. By stage:
     - Neutral: Late, and the streak still needs today.
     - Stranger: It’s late… can you still do today’s?
     - Forgotten: It’s really late… can you still do today’s?
     - This week: It’s late… can you still do today’s?
  2. By stage:
     - Neutral: {streak} days, and it’s getting late.
     - Stranger, week: {streak} days and it’s this late. Please.
     - Stranger, reported: Your log says {streak} days, and it’s late…
     - Forgotten, reported: Your log says {streak} days. It’s so late… please?
     - This week, week: {streak} days and it’s this late. Please.
     - This week, reported: Your log says {streak} days, and it’s late…
  3. By stage:
     - Neutral: {streak} days to keep. There is still tonight.
     - Stranger, week: I’m half asleep and still here for our {streak} days.
     - Stranger, reported: I’m half asleep… your log says {streak} days.
     - Forgotten, reported: I’m half asleep, but your log says {streak} days.
     - This week, week: I’m half asleep and still here for our {streak} days.
     - This week, reported: I’m half asleep… your log says {streak} days.

### 16. final-streak-warning

**Final streak warning** · nudge

- **Trigger:** Near the end of the useful reminder window, and a meaningful streak would be lost.
- **Tone:** Concerned rather than angry. Keep copy short and direct.
- **Art:** `sad-hoodie-close`, `sad-pajamas-close`
- **Title:**
  - Neutral: `{streak}-day streak`
  - Stranger, week: `{streak}-day streak`
  - Stranger, reported: `Log: {streak} days`
  - Forgotten, reported: `Log: {streak} days`
  - This week, week: `{streak}-day streak`
  - This week, reported: `Log: {streak} days`
- **Dev preview sample:** streak = 26
- **Copy:**
  1. Last chance for today.
  2. Almost out of time.
  3. By stage:
     - Neutral: There is time for just one set.
     - Stranger: Please. Just one set.
     - Forgotten: Please. Just one set.
     - This week: Please. Just one set.
  4. By stage:
     - Neutral: Today is almost over.
     - Stranger: It’s almost over for today.
     - Forgotten: It’s almost over for today.
     - This week: It’s almost over for today.

### 17. rare-escalation

**Rare escalation** · nudge

- **Trigger:** A very long streak, repeated ignored reminders, and imminent loss.
- **Tone:** Use extremely rarely so it keeps its novelty. Comedic frustration rather than hostility.
- **Art:** `angry-hoodie-close`
- **Title:**
  - Neutral: `{streak}-day streak`
  - Stranger, reported: `Log: {streak} days`
  - Forgotten, reported: `Log: {streak} days`
  - This week, reported: `Log: {streak} days`
- **Dev preview sample:** streak = 52
- **Copy:**
  1. By stage:
     - Neutral: {streak} days, and today is nearly over.
     - Stranger, reported: Your log says {streak} days… is this how it ends?
     - Forgotten, reported: Your log says {streak} days… is it ending tonight?
     - This week, reported: Your log says {streak} days… is this how it ends?
  2. By stage:
     - Neutral: Last call to keep the streak.
     - Stranger: I waited… could you still come?
     - Forgotten: It’s not too late… could you work out?
     - This week: I waited… could you still come?
  3. By stage:
     - Neutral: A few minutes now keeps the streak.
     - Stranger: Umm… please don’t let it end like this.
     - Forgotten: Please… just a few minutes?
     - This week: Umm… please don’t let it end like this.

### 18. session-completed

**Session completed** · acknowledgment

- **Trigger:** The user finishes an ordinary session.
- **Tone:** Warm acknowledgment.
- **Art:** `smile2-hoodie-portrait`
- **Title:** `Nice work`
- **Copy:**
  1. By stage:
     - Neutral: Session done.
     - Stranger: There we go.
     - Forgotten: Oh, you did it.
     - This week: There we go.
  2. Done. Nice and steady.
  3. That’s today’s. Good job.
  4. By stage:
     - Neutral: Session logged.
     - Stranger: Session logged. Good job.
     - Forgotten: Session logged. Good job.
     - This week: Session logged. Proud of you.

### 19. session-completed-after-reminders

**Session completed after reminders** · acknowledgment

- **Trigger:** The user completes a session after one or more escalating reminders.
- **Tone:** Playful recognition.
- **Art:** `smug-hoodie-portrait`, `smile2-hoodie-portrait`
- **Title:** `Nice work`
- **Copy:**
  1. By stage:
     - Neutral: Done for today.
     - Stranger: Oh! You did it. Nice job.
     - Forgotten: Oh, you did it. Nice job.
     - This week: Oh! You did it. Nice job.
  2. By stage:
     - Neutral: Done after a reminder or two.
     - Stranger: Heh… worth the messages.
     - Forgotten: Heh… worth a message or two.
     - This week: Heh… worth the messages.
  3. By stage:
     - Neutral: Today’s session is done.
     - Stranger: See? Not so bad… I think.
     - Forgotten: See? Not so bad.
     - This week: See? Not so bad… I think.
  4. By stage:
     - Neutral: Reminder answered. Nicely done.
     - Stranger: You showed up. I’m glad.
     - Forgotten: You showed up… that’s nice.
     - This week: You showed up. I’m glad.

### 20. streak-preserved-last-minute

**Streak preserved at last minute** · acknowledgment

- **Trigger:** A session was completed shortly before the streak would have broken.
- **Tone:** Relief and celebration.
- **Art:** `delighted-hoodie-portrait`
- **Title:**
  - Neutral: `{streak}-day streak`
  - Stranger, week: `{streak}-day streak`
  - Stranger, reported: `Log: {streak} days`
  - Forgotten, reported: `Log: {streak} days`
  - This week, week: `{streak}-day streak`
  - This week, reported: `Log: {streak} days`
- **Dev preview sample:** streak = 14
- **Copy:**
  1. By stage:
     - Neutral: That was close. Streak kept.
     - Stranger: Phew… that was close.
     - Forgotten: Phew… that was close.
     - This week: Phew… that was close.
  2. By stage:
     - Neutral: {streak} days, saved late in the day.
     - Stranger, week: Phew. {streak} days, saved with no time to spare.
     - Stranger, reported: Phew. Your log says {streak} days, just saved.
     - Forgotten, reported: Your log says {streak} days. Phew… just in time.
     - This week, week: Phew. {streak} days, saved with no time to spare.
     - This week, reported: Phew. Your log says {streak} days, just saved.
  3. By stage:
     - Neutral: —
     - Stranger: I got nervous… but you made it.
     - Forgotten: Oh, you made it. I was getting nervous.
     - This week: I got nervous… but you made it.

### 21. streak-broken

**Streak broken** · nudge

- **Trigger:** A meaningful streak actually ended.
- **Tone:** Briefly acknowledge the loss rather than pretending it did not matter.
- **Art:** `sad-hoodie-close`
- **Title:**
  - Neutral: `{streak}-day streak ended`
  - Stranger, week: `Your {streak}-day streak ended`
  - Stranger, reported: `Log: {streak}-day streak ended`
  - Forgotten, reported: `Log: {streak}-day streak ended`
  - This week, week: `Your {streak}-day streak ended`
  - This week, reported: `Log: {streak}-day streak ended`
- **Dev preview sample:** streak = 26
- **Copy:**
  1. By stage:
     - Neutral: The streak ended at {streak}. A new one can start.
     - Stranger, week: {streak} days ended… that one’s sad.
     - Stranger, reported: Your log says a {streak}-day streak ended. Sorry…
     - Forgotten, reported: Your log says a {streak}-day streak ended. I’m sorry.
     - This week, week: {streak} days ended… that one’s sad.
     - This week, reported: Your log says a {streak}-day streak ended. Sorry…
  2. By stage:
     - Neutral: {streak} days, ended. Today can start a new one.
     - Stranger, week: {streak} days are over. It’s okay. Start again?
     - Stranger, reported: Your log says {streak} days ended. It’s okay.
     - Forgotten, reported: Your log says {streak} days ended. It’s okay to restart.
     - This week, week: {streak} days are over. It’s okay. Start again?
     - This week, reported: Your log says {streak} days ended. It’s okay.
  3. By stage:
     - Neutral: —
     - Stranger: That mattered… I’m sorry it ended.
     - Forgotten: I think that mattered to you. I’m sorry.
     - This week: That mattered… I’m sorry it ended.

### 22. immediate-post-break

**Immediate post-break** · nudge

- **Trigger:** The first appropriate contact after a streak break.
- **Tone:** Brief disappointment, then a transition toward recovery.
- **Art:** `sad-hoodie-portrait`, `normal-hoodie-portrait`
- **Title:** `{suggestion}`
- **Copy:**
  1. By stage:
     - Neutral: A new streak can start today.
     - Stranger, reported: Your log says a streak ended. Start over today?
     - Forgotten, reported: Our texts say a streak ended. Want to start over?
     - This week, reported: Your log says a streak ended. Start over today?
  2. By stage:
     - Neutral: Want to start a new streak?
     - Stranger: Want to start a new streak today?
     - Forgotten: Want to start a new streak today?
     - This week: Want to start a new streak today?
  3. A fresh start is still a start.
  4. By stage:
     - Neutral: The last streak is over. Begin a new one?
     - Stranger, reported: Your log says that one’s over. Begin again?
     - Forgotten: Umm… want to begin a new one?
     - This week, reported: Your log says that one’s over. Begin again?

### 23. restart-after-broken-streak

**Restart after broken streak** · acknowledgment

- **Trigger:** The first new session after a streak break.
- **Tone:** Reassuring reset.
- **Art:** `smile2-hoodie-portrait`
- **Title:**
  - Neutral: `Fresh start`
  - Stranger: `A fresh start`
  - Forgotten: `A fresh start`
  - This week: `A fresh start`
- **Copy:**
  1. By stage:
     - Neutral: A new streak starts today.
     - Stranger: A new start. I’m here.
     - Forgotten: A fresh start… that sounds nice.
     - This week: A new start. I’m here.
  2. By stage:
     - Neutral: A new streak: one so far.
     - Stranger, week: You’re back at it. Nice.
     - Stranger, reported: Your log says a new streak. Good job.
     - Forgotten, reported: Your log says a new streak. Good job.
     - This week, week: You’re back at it. Nice.
     - This week, reported: Your log says a new streak. Good job.
  3. By stage:
     - Neutral: Fresh start. Welcome back.
     - Stranger, week: Fresh start. I’m glad you came back.
     - Stranger, reported: Your log says it’s a fresh start. I’m glad.
     - Forgotten, reported: Your log says it’s a fresh start. I’m glad you came.
     - This week, week: Fresh start. I’m glad you came back.
     - This week, reported: Your log says it’s a fresh start. I’m glad.

### 24. second-day-after-restart

**Second day after restart** · acknowledgment

- **Trigger:** The user follows through again after restarting.
- **Tone:** Reinforce recovery rather than dwelling on the loss.
- **Art:** `smile-hoodie-portrait`
- **Title:** `Two in a row`
- **Copy:**
  1. By stage:
     - Neutral: Two in a row. Moving again.
     - Stranger, week: Two in a row. We’re getting going.
     - Stranger, reported: Your log says two in a row. Nice!
     - Forgotten, reported: Your log says two in a row. Nice.
     - This week, week: Two in a row. We’re getting going.
     - This week, reported: Your log says two in a row. Nice!
  2. By stage:
     - Neutral: Two days in a row.
     - Stranger, week: Two days. Look at that.
     - Stranger, reported: Your log says two days. Look at that.
     - Forgotten, reported: Your log says two days. Look at that…
     - This week, week: Two days. Look at that.
     - This week, reported: Your log says two days. Look at that.
  3. By stage:
     - Neutral: Comeback confirmed: two in a row.
     - Stranger, reported: Your log says you’re back on it. Two now!
     - Forgotten, reported: Your log says you’re back on it. Two now.
     - This week, reported: Your log says you’re back on it. Two now!

### 25. long-absence

**Long absence** · nudge

- **Trigger:** The user has not engaged for an extended period.
- **Tone:** Avoid pretending the streak still matters.
- **Art:** `normal-hoodie-portrait`, `sad-hoodie-portrait`
- **Title:** `{suggestion}`
- **Dev preview sample:** days = 12
- **Copy:**
  1. By stage:
     - Neutral: It’s been a while. Ready for a session?
     - Stranger, reported: Your log says it’s been a while. Want to try?
     - Forgotten, reported: Our texts say it’s been a while…
     - This week, reported: Your log says it’s been a while. Want to try?
  2. By stage:
     - Neutral: {days} days since the last session.
     - Stranger, reported: You said your last workout was {days} days ago?
     - Forgotten, reported: Your log says it’s been {days} days… come by?
     - This week, reported: Your log says {days} days. Want to do one today?
  3. By stage:
     - Neutral: No guilt. Ready to try again?
     - Stranger: No guilt. Just checking in. Ready to try again?
     - Forgotten: No guilt. Um… want to try today?
     - This week: No guilt. Just checking in. Ready to try again?
  4. By stage:
     - Neutral: It’s been {days} days. Want to ease back in?
     - Stranger, reported: Your log says {days} days. Want to ease back in?
     - Forgotten, reported: Your log says {days} days. Ease back in…?
     - This week, reported: Your log says {days} days. Want to ease back in?

### 26. comeback-after-long-absence

**Comeback after long absence** · acknowledgment

- **Trigger:** The user returns and completes a session after a long absence.
- **Tone:** A relationship cue.
- **Art:** `smile2-hoodie-portrait`
- **Title:**
  - Neutral: `Welcome back`
  - Stranger, reported: `Welcome back`
  - Forgotten, reported: `Welcome back?`
  - This week, reported: `Welcome back`
- **Copy:**
  1. By stage:
     - Neutral: A session after a break. Nicely done.
     - Stranger: Oh! You worked out. Nice.
     - Forgotten, reported: Your log says it’s been a while. Welcome in…?
     - This week: Oh! You worked out. Nice.
  2. By stage:
     - Neutral: Back after a break. Good work.
     - Stranger, reported: Your log says that was a break. Nice job!
     - Forgotten, reported: Our texts say you took a break. Welcome back?
     - This week, reported: Your log says it had been a while. Nice job!
  3. By stage:
     - Neutral: Good to have a session again.
     - Stranger: It’s nice that you came back to it.
     - Forgotten: It’s nice that you came back to it.
     - This week: It’s nice that you came back to it.

### 27. new-personal-best-streak

**New personal-best streak** · acknowledgment

- **Trigger:** The streak exceeds the user’s prior record.
- **Tone:** Competitive.
- **Art:** `smug-hoodie-portrait`, `smug-pe-uniform-portrait`
- **Title:**
  - Neutral: `New record`
  - Stranger, reported: `New record`
  - Forgotten, reported: `New record`
  - This week, reported: `New record`
- **Dev preview sample:** streak = 32, record = 31
- **Copy:**
  1. By stage:
     - Neutral: New record. How far will it go?
     - Stranger, reported: Your log says that’s a new record. Wow!
     - Forgotten, reported: Your log says new record. How far will you go?
     - This week, reported: Your log says that’s a new record. Wow!
  2. By stage:
     - Neutral: {streak} days. That’s a personal best.
     - Stranger, reported: Your log says {streak} days is your best!
     - Forgotten, reported: Your log says {streak} days. That’s your best…
     - This week, reported: Your log says {streak} days is a new best for you!
  3. By stage:
     - Neutral: Old record of {record} beaten.
     - Stranger, reported: You passed your old {record}, your log says. Wow!
     - Forgotten, reported: Your log says your record was {record}. You passed it!
     - This week, reported: Your log says you passed your old {record}.

### 28. approaching-personal-best

**Approaching personal best** · nudge

- **Trigger:** One or a few sessions from the previous record.
- **Tone:** Goal-gradient pressure.
- **Art:** `smug-hoodie-portrait`
- **Title:**
  - Neutral: `{streak}-day streak`
  - Stranger, reported: `Log: {streak} days`
  - Forgotten, reported: `Log: {streak} days`
  - This week, reported: `Log: {streak} days`
- **Dev preview sample:** streak = 29, record = 31, remaining = 3
- **Copy:**
  1. By stage:
     - Neutral: {remaining} more and you beat your record.
     - Stranger, reported: Your log says {remaining} more beats your record.
     - Forgotten, reported: Your log says {remaining} more is a record…
     - This week, reported: Your log says {remaining} more beats your record.
  2. By stage:
     - Neutral: The record is {record}. It’s close.
     - Stranger, reported: Your log says your record is {record}. So close!
     - Forgotten, reported: Your log says your record is {record}. You’re close.
     - This week, reported: Your log says your record is {record}. So close!
  3. By stage:
     - Neutral: {remaining} to go for a new record.
     - Stranger, reported: {remaining} to go, your log says. You can do it.
     - Forgotten, reported: Your log says {remaining} to go. Um… good luck!
     - This week, reported: Your log says {remaining} to go. You can do it!

### 29. major-streak-milestone

**Major streak milestone** · acknowledgment

- **Trigger:** A 14, 30, 50, or 100-day streak, and so on.
- **Tone:** Celebrate visibly. Major milestones can justify rarer visual variation.
- **Art:** `laugh-hoodie-portrait`, `delighted-hoodie-portrait`, `laugh-sundress-portrait`, `delighted-sundress-portrait`
- **Title:**
  - Neutral: `{streak} days!`
  - Stranger, reported: `Log: {streak} days!`
  - Forgotten, reported: `Log: {streak} days!`
  - This week, reported: `Log: {streak} days!`
- **Dev preview sample:** streak = 30
- **Copy:**
  1. By stage:
     - Neutral: {streak} days! Can you believe it?
     - Stranger, reported: Your log says {streak} days! Can you believe it?
     - Forgotten, reported: Your log says {streak} days?! That’s amazing…
     - This week, reported: Your log says {streak} days! Can you believe it?
  2. By stage:
     - Neutral: {streak} days. A major milestone.
     - Stranger, reported: Your log says {streak}. That’s amazing…
     - Forgotten, reported: Your log says {streak} days. That’s really something.
     - This week, reported: Your log says {streak}. I’m proud of you!
  3. By stage:
     - Neutral: {streak} days. Consistent work.
     - Stranger, reported: Your log says {streak} days. That’s no accident.
     - Forgotten, reported: Your log says {streak} days. You worked for that.
     - This week, reported: Your log says {streak} days. That’s no accident.
  4. By stage:
     - Neutral: {streak} days. Look what you built.
     - Stranger, reported: {streak} days in your log. Look what you built.
     - Forgotten, reported: Your log says {streak} days. Look what you built…
     - This week, reported: {streak} days in your log. Look what you built.

### 30. perfect-week

**Perfect week** · acknowledgment

- **Trigger:** The user completed every planned session that week.
- **Tone:** Keep this state relatively special.
- **Art:** `delighted-hoodie-portrait`, `laugh-hoodie-portrait`
- **Title:**
  - Neutral: `Every planned day done`
  - Stranger, week: `Every planned day done`
  - Stranger, reported: `Log: every planned day`
  - Forgotten, reported: `Log: every planned day`
  - This week, week: `Every planned day done`
  - This week, reported: `Log: every planned day`
- **Copy:**
  1. By stage:
     - Neutral: Every planned day since Monday, done.
     - Stranger, week: Every day you planned since Monday, done.
     - Stranger, reported: Your log says every planned day since Monday is done!
     - Forgotten, reported: Your log says all planned days since Monday. Wow…
     - This week, week: Every day you planned since Monday, done.
     - This week, reported: Your log says every planned day since Monday is done!
  2. By stage:
     - Neutral: Every planned session since Monday, done.
     - Stranger, week: Every planned session since Monday, done.
     - Stranger, reported: Your log shows every planned day since Monday done. Wow!
     - Forgotten, reported: Your log shows every planned day since Monday done…
     - This week, week: Every planned session since Monday, done.
     - This week, reported: Your log shows every planned day since Monday done. Wow!
  3. By stage:
     - Neutral: No planned day missed since Monday.
     - Stranger, week: Not one planned day missed since Monday.
     - Forgotten: —
     - This week, week: Not one planned day missed since Monday.

### 31. weekly-recovery

**Weekly recovery** · acknowledgment

- **Trigger:** The user had misses earlier in the week but completed the remaining planned sessions.
- **Tone:** Recognize the recovery.
- **Art:** `smile2-hoodie-portrait`
- **Title:**
  - Neutral: `Planned days back on track`
  - Stranger, week: `Back on track since Monday`
  - Stranger, reported: `Log: back on track`
  - Forgotten, reported: `Log: back on track`
  - This week, week: `Back on track since Monday`
  - This week, reported: `Log: back on track`
- **Copy:**
  1. By stage:
     - Neutral: You caught up on the plan since Monday.
     - Stranger, week: You caught up on this week’s plan.
     - Stranger, reported: Your log says you caught up on the plan since Monday.
     - Forgotten, reported: Your log says you caught up since Monday. Nice…
     - This week, week: You caught up on this week’s plan.
     - This week, reported: Your log says you caught up since Monday!
  2. By stage:
     - Neutral: Rough start, strong finish. Nicely done.
     - Stranger, week: Rough start, strong finish. Nicely done.
     - Stranger, reported: Your log: rough start, strong finish. Nice!
     - Forgotten, reported: Your log shows a strong finish. Nicely done.
     - This week, week: Rough start, strong finish. Nicely done.
     - This week, reported: Your log: rough start, strong finish. Nice!
  3. By stage:
     - Neutral: Missed days, then a strong finish.
     - Stranger, week: You missed some, then caught up. Heh… nice.
     - Forgotten: —
     - This week, week: You missed some, then caught up. Heh… nice.

### 32. morning-reminder

**Morning reminder** · nudge

- **Trigger:** Morning is an appropriate user-selected reminder time.
- **Tone:** Fresh and low-pressure.
- **Art:** `smile-hoodie-portrait`, `smile-coat-portrait`
- **Title:** `{suggestion}`
- **Copy:**
  1. Want to get it out of the way early?
  2. Morning. Want to start the day with it?
  3. Early session? Then the rest of the day is free.
  4. Good morning. Today’s session is ready when you are.

### 33. weekend-reminder

**Weekend reminder** · nudge

- **Trigger:** The scheduled session occurs on a weekend.
- **Tone:** Slightly more casual. Don’t over-specialize unless useful.
- **Art:** `smile-hoodie-portrait`, `normal-hoodie-portrait`
- **Title:** `{suggestion}`
- **Copy:**
  1. Weekend session? An easy way to start the day.
  2. By stage:
     - Neutral: It’s the weekend. Still want to fit this in?
     - Stranger: It’s the weekend. Still want to fit this in?
     - Forgotten: It’s the weekend. Want to fit one in?
     - This week: It’s the weekend. Still want to fit this in?
  3. No rush today. Whenever you’re ready.

### 34. first-completed-session

**First completed session** · acknowledgment

- **Trigger:** The user completes their first tracked session.
- **Tone:** Establish a positive association immediately.
- **Art:** `delighted-hoodie-portrait`, `smile2-hoodie-portrait`
- **Title:** `First session done`
- **Copy:**
  1. By stage:
     - Neutral: First one done. That’s how it starts.
     - Stranger: First one done. That’s how it starts.
     - Forgotten, reported: Your log says that’s your first. Nice start.
     - This week: First one done. That’s how it starts.
  2. You did it. The first one is the hardest.
  3. By stage:
     - Neutral: One session done.
     - Stranger: Look at that. One down.
     - Forgotten: Look at that. One down.
     - This week: Look at that. One down.

### 35. notification-free-success

**Notification after notification-free success** · acknowledgment

- **Trigger:** The user has been completing sessions before reminders fire.
- **Tone:** Reinforce self-initiation.
- **Art:** `smile-hoodie-portrait`, `smug-hoodie-portrait`
- **Title:** `Nice work`
- **Copy:**
  1. By stage:
     - Neutral: Done before the reminder again.
     - Stranger, week: You beat me to it again.
     - Stranger, reported: Your log says you’re often early. Nice!
     - Forgotten, reported: Our texts say you’re often early. Nice…
     - This week, week: You beat me to it again.
     - This week, reported: Your log says you’re often early. Nice!
  2. By stage:
     - Neutral: Done before the first reminder.
     - Stranger: Done before I could even ask… I like that.
     - Forgotten: Done before I could even ask… I like that.
     - This week: Done before I could even ask… I like that.
  3. By stage:
     - Neutral: No reminder needed today.
     - Stranger: Didn’t even need a reminder. Impressive.
     - Forgotten: Didn’t even need a reminder. Impressive.
     - This week: Didn’t even need a reminder. Impressive.

## Images

27 images in `PostureAnalysisApp/Assets.xcassets/NotificationCharacter/`:

- `angry-hoodie-close`
- `angry-hoodie-portrait`
- `annoyed-hoodie-close`
- `annoyed-hoodie-portrait`
- `delighted-hoodie-close`
- `delighted-hoodie-portrait`
- `delighted-sundress-portrait`
- `laugh-hoodie-close`
- `laugh-hoodie-portrait`
- `laugh-sundress-portrait`
- `normal-hoodie-close`
- `normal-hoodie-portrait`
- `sad-hoodie-close`
- `sad-hoodie-portrait`
- `sad-pajamas-close`
- `sleepy-hoodie-close`
- `sleepy-hoodie-portrait`
- `sleepy-pajamas-close`
- `sleepy-pajamas-portrait`
- `smile-coat-portrait`
- `smile-hoodie-close`
- `smile-hoodie-portrait`
- `smile2-hoodie-close`
- `smile2-hoodie-portrait`
- `smug-hoodie-close`
- `smug-hoodie-portrait`
- `smug-pe-uniform-portrait`
