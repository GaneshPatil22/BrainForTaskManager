# 15 — The planner: commitments, periods and reviews

> Commitments are **scheduled**. Candidates are **ranked**. Keeping them apart
> is not cosmetic — it is what stops the capture product from dying.

**Accepted 2026-11-24 (Ganesh).** A year-long day planner sits alongside the
capture-and-prioritise core. This document is the spec; it supersedes B-05,
B-06c and B-06d in `12-backlog.md`, and pulls B-01 in with them.

## Why this belongs in Brain rather than beside it

The leverage formula has three terms: `unblocks`, `servesGoals`, `duePressure`.
In production **`servesGoals` is 0 for every item**, because nothing ever
assigns a goal — so ranking is really just unblocks plus due pressure.

Declared monthly and quarterly goals are the missing input. *"Start iOS
contract job hunt flow"* for the month, rolling up to *"iOS contract job"* for
the quarter, is what makes "this task is worth more than that one" defensible.
The planner is not scope creep against the ranking engine. It repairs it.

## The two kinds of thing

| | Commitments | Candidates |
|---|---|---|
| Examples | read 10 pages, Friday 3h office block, Sunday review, rent on the 4th | everything dumped into capture |
| Decided | once, by the user | continuously, by the user |
| Surfaced by | the calendar | the ranking |
| In `ranked`? | **never** | yes |

Nine daily commitments plus rituals and payments is ~10 rows every single day.
If they enter `ranked`, "the one thing to do next" is permanently a habit
checkbox. `Brain.compute` therefore returns commitments as their **own
section**, never as rows in `ranked`.

**The hinge: "one big task".** It is a daily commitment whose *occupant* comes
from the ranked pile. The planner supplies the slots; Brain fills the
discretionary ones. That is what makes these one product and not two.

**This is not the 1-3-5 board.** The board (B-06a, still parked) is a
toggleable *display* that groups today's rows by effort size. "One big task"
is a *commitment*. They share a word and nothing else: the big task surfaces
as Today's Do-next card, which renders whether the board is on or off, so
nothing in this spec depends on the board existing or being any good.
Ganesh's instruction, 2026-11-24: *"that is not our primary thing, it's just
one thing and I like that so I can toggle it on/off from settings."*

## Charter boundaries

`00-charter.md` rejects expense tracking and gym/health without discussion.
The line, agreed with Ganesh:

| In | Out |
|---|---|
| "Pay rent 22k" as a monthly reminder, amount in the title or a note | Any sum, category, trend or report over amounts |
| "Move body" as a daily habit with a streak | Reps, weight, calories, workout plans |

B-05 already listed *"₹10k ICICI SIP on the 15th"* as a legitimate recurring
reminder, so money-on-a-date has precedent in these docs. **Nothing ever adds
amounts together.** The moment a total appears, that is the rejected product.

## Resolved decisions

### D1 — Template plus lazily materialised instances

The B-05 fork, answered: **one `Commitment` template; occurrences computed on
read; a row persisted only when the occurrence carries state** (done, skipped,
moved).

Generating a year eagerly is ~3,000+ rows per user, almost all empty
`pending`. Expansion is pure arithmetic and cheap. The table then stays
proportional to what was actually done, not to how long the app has been
installed.

### D2 — A missed day is forgiving daily, visible weekly

> **Superseded in part by D2a (2026-11-29).** Still in force for habits and
> blocks. Payments and rituals now carry. The reasoning below is why habits
> still do not, so it is kept rather than rewritten.

Yesterday's unread 10 pages does **not** carry forward as debt. Tomorrow shows
one fresh occurrence and the streak resets. The Sunday review surfaces the
pattern ("4 of 7 on reading").

**Consequence worth stating:** a miss needs **no row at all**. Expansion gives
the expected occurrences; persisted rows give the actuals; *missed = expected
minus actual*. D2 and D1 reinforce each other — the forgiving model is also
the cheap one.

### D2a — Payments and rituals carry; habits and blocks still do not

**Accepted 2026-11-29 (Ganesh).** D2 applied one rule to all four kinds, and
one rule was wrong.

For a **habit** or a **block**, D2 is right and stays: yesterday's unread ten
pages are gone, tomorrow shows one fresh occurrence, the streak resets, and
the Sunday review surfaces the pattern. A planner that greets you with nine
red rows from last week is one you stop opening, and that failure mode is
worse than any amount of forgetting.

For a **payment** or a **ritual** it is wrong. An unpaid rent that silently
vanishes from the screen is the opposite of useful, and a weekly review does
not stop being owed because Sunday ended. These two are dated for a reason —
which is already why `Commitment.scheduled` sorts them first.

| Kind | Missed |
|---|---|
| `habit`, `block` | Nothing carries. Streak resets. Visible in the review. |
| `payment`, `ritual` | Carries to every following day until resolved, showing how late it is. Stops at **15 days** and moves to the archive. |

**Resolved, not done.** A skip and a move are resolutions: a deliberately
skipped review must not nag. `completed` (done only) still drives streaks,
where a skip must not count as a success; a second input, `resolved`, drives
carrying. Passing only the first makes skips carry, so the parameter is
documented as required for any caller that stores skips.

**Why 15 days.** "Until done" with no bound means a payment ticked off in 2029
is still on the screen, and the scan that finds it grows for as long as the app
is installed. Fifteen days covers a holiday and keeps the list readable.

**The archive is derived, not stored.** A miss still needs no row — D1 and D2's
cheap model survives intact. `missedBeyondHorizon` computes it, and
un-archiving one is an ordinary *move to today*, a state the schema already
has. No `missed` state was added anywhere.

**Committed minutes exclude carried items.** A rent due eleven days ago does
not consume today's hours; counting it would shrink the day for a payment that
takes two minutes to make.

### D5 — A week task is an item, scheduled rather than ranked

**Accepted 2026-11-29 (Ganesh).** Planning a week needs somewhere to put the
things planned. Two shapes were considered: a new entity beside `Commitment`,
or an ordinary `Item` carrying a week.

**An item**, because a week task is captured the same way as everything else,
should appear in All items, should be able to serve a goal and to block a
task, and should be correctable through the same editor. A new entity would
have had to re-earn all of that, and would have made "capture is the only way
in" false.

`Item` therefore gains `plannedWeek` and, optionally, `plannedDay`. Neither is
`Classified`: planning a week is a decision, not a guess about a sentence, so
no model may set either.

**Scheduled, not ranked.** `Scoring.appearsInPlan` excludes a week task from
`ranked` and everything derived from it, exactly as it excludes an idea and as
`Commitment` is excluded structurally. The user already decided to do it; it
should not also be competing to be "the one thing to do next".

It still blocks. An open week task that blocks a task is still named as that
task's blocker — the same half of the ideas decision that is easy to lose.

### D6 — `plannedDay` is an intention; `dueAt` stays a deadline

The first design pinned a week task to a day using `dueAt`, with a rule that
such an item appears in the daily ranking **only** on that day and never
becomes overdue.

**Rejected.** It would have made `dueAt` mean two different things depending
on whether `plannedWeek` was set, so every future reader of `dueAt` — the
review stats, the calendar, a notification, an iOS app not yet written — would
need to know to check a second field. The one that forgot would produce a bug
that reads as corrupt data rather than as a missing condition. It also created
a membership rule that depended on *what day it is*, which nothing else in
scoring does.

So `plannedDay` is its own field. `dueAt` keeps exactly one meaning
everywhere: a deadline, which creates pressure, climbs the ranking, and goes
overdue. `plannedDay` creates no pressure and never goes overdue; it simply
stops being today. An item may carry both — a real deadline and a day you mean
to get to it.

**Consequence, stated so it is not discovered:** a pinned week task will never
show as overdue in any view. Missing it is judged at the end of the week, not
that evening.

### D7 — Week tasks carry, and archive at three weeks

A week task not finished stays, ageing in whole weeks: `1 week old`, `2 weeks
old`. At **three** weeks it leaves the main list for the archive.

**Three, not two**, because the product shows two escalating nudges and
archiving at two would mean the louder one was never seen. A task gets a full
week of being conspicuously late before it is moved aside.

Archiving is **derived, not stored**: archived means `weeksOld >=
archiveAfterWeeks`. Un-archiving is replanning it into the current week, which
resets the age by construction — so there is no flag to set, nothing to
migrate, and no way for a stored flag to disagree with the age.

Nothing is ever deleted.

### D3 — Calendar quarters

`2026-Q1` is January–March, not the Indian financial year. These are personal
goals, not tax periods. (`12-backlog.md` raised the fork; this settles it.)

### D4 — Brain proposes the big task, the user confirms

The next-day planning ritual shows Brain's top-ranked pick; the user accepts
or swaps it. Invariant 3 holds — a proposal is never a decision.

**A swap is a correction.** It records against the tier that ranked, in the
`corrections` table that already exists, with field `bigTask`. That makes the
richest training signal in the product a by-product of normal use.

## Recurrence grammar

Five shapes cover every case in the brief. A closed enum, not an RRULE
library: five shapes do not justify a dependency, and a closed set is
T0-testable.

| Shape | Example from the brief |
|---|---|
| daily | read 10 pages, ukulele, move body, 3-line journal |
| weekly on weekday | Sunday plan/review; Friday 3h office block |
| monthly on day-of-month | rent on the 4th, loan on the 9th |
| monthly on nth weekday | month review on the first Saturday |
| quarterly | quarter goals |

`src/local/repeats.ts` in the web app already implements the first three,
with month-day clamping and streaks, and is tested. Lift it rather than
rewrite it. **New here: nth-weekday and quarterly.**

Calendar edge cases, as `12-backlog.md` enumerated them: the 31st in a 30-day
month (clamp to last day), 29 February, "first Saturday" when the month opens
on a Saturday, quarter boundaries, and DST — everything resolving in the
user's zone, never the server's.

## Entities

| Entity | Notes |
|---|---|
| `Commitment` | title, kind (habit/ritual/payment/block), rule, minutes, category, optional `goalId`, active window, paused |
| `Occurrence` | `commitmentId` + date + state. **Only persisted once it has state** (D1) |
| `Goal` | gains `horizon` (quarter/month), period bounds, `parentGoalId` for month→quarter rollup |
| `JournalEntry` | its own entity, **not an `Item`** |
| `DailyPlan` | the confirmed big task per day, and whether it was a swap (D4) |

**Why the journal is not an `Item`** — the argument B-06c asked for. A 3-line
entry does not rank, does not block, has no effort and no open/done status.
Putting it in `Items` pollutes every list, every filter and every scorecard
slice, in exchange for no reuse.

## Scoring changes

1. Commitments are excluded from `ranked` and returned as their own section.
2. `servesGoals` counts only the **current period's** goals, so a task serving
   this month outranks one serving a lapsed goal.
3. **B-01 (time budget) is pulled in.** Nine daily commitments are 3–4 hours
   before any captured work. Today already computes "about 4h 25min left". A
   planner that recommends a big task into a day with no room is worse than no
   planner, so the committed load is subtracted before Brain offers more.

## Capture stays the single door

"har mahine 4 ko", "every Friday", "roz", "har sunday" — recurrence is the
existing date grammar with a quantifier, and `DateParser` already handles
"15 tarikh". A capture that states a repeat should **propose** a commitment,
confirmed like any other suggestion. No model: T0, passes the Justification
Test without argument.

## Build order

The gate between each step is the usual one: measured, reviewed, then the next.

| Step | Where | Why here |
|---|---|---|
| 1 | Server + Web | Timezone bug; corrections export. The export must exist before friends generate data worth having. |
| 2 | **Brain** | ~~Recurrence engine, period goals, scoring split~~ — **done 2026-11-24.** Pure, offline-testable, proved itself with no server or UI. |
| 3 | Server | Migrations, endpoints, `/v1/plan` extension, materialise-on-read. |
| 4 | Web | Swap `src/local/*` to the server; then review, journal and month screens. |
| 5 | Web + Server | Reminders and PWA. A planner you must remember to open is not a planner. |
| 6 | Brain | Duplicates, dependency backfill, T3 questions. |

Steps 2–4 are roughly as much work as the capture half already built.

## Step 2, as built

| Piece | Where | Notes |
|---|---|---|
| `CalendarDay`, `Weekday`, `RecurrenceRule`, `Commitment` | `Sources/BrainCore/Commitment.swift` | the five shapes, expansion, streaks, missed days, hit rate |
| `GoalHorizon`, `GoalPeriod`, `Goal.period`/`parentId` | `Sources/BrainCore/GoalPeriod.swift` | lapsed goals stop scoring; open-ended ones never lapse |
| The split | `Sources/BrainCore/Outputs.swift` | `BrainOutputs.commitments` and `.day`, `Brain.compute(commitments:completed:)` |

**The separation is structural, not a filter.** A `ScheduledCommitment` is not
a `RankedItem`, so no code path can put a commitment into `ranked` — it is not
something a future change could forget to apply.

**Nothing the server calls changed shape.** `commitments:` and `completed:`
are defaulted and `Goal.init` gained two defaulted parameters, so `/v1/plan`
compiles and behaves identically until the server chooses to pass them.

**`committedMinutes` is exposed, not applied.** Subtracting it from the day and
choosing what still fits is B-01's knapsack — a decision about the user's
available time, which does not belong inside a ranking pass.

Verified across 50 tests added in step 2; `make ci` and `make ci-linux` both
GATE: PASS, with every ranking metric unchanged.

## Deliberately not in this spec

- Any arithmetic over amounts (charter).
- Fitness modelling of any kind (charter).
- Calendar integration, invitations, or anything multi-person (charter:
  collaboration).
- RRULE, iCal import/export. Five shapes, closed enum.
- Auto-generated goals. `01-domain.md`: goals are only ever created by the user.
