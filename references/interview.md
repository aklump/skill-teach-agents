# Interview

Goal: learn what an agent needs to write code like this user, asking as few
questions as possible. The questions come from `interview-bank.yml`, in its
order; never invent one, never mark an option as recommended, and never
reorder the options except to put a "(Seen in this project)" one first.

**Order**: §1 (silent), §2, §4 (the opening question), the setup questions
(`role`, `os`), §3 (confirm what the project shows: it needs `role` to know
which facts matter), the rest of §5, then §6 to §9.

## 1. Before saying anything

1. Run `bash <skill folder>/scripts/detect.sh` from the project. It prints
   `fact <name>` lines, which a bank question's `detect` maps to an option;
   `fact <name> <value>` lines, which a question's `value_fact` takes as its
   answer; and `conflict <id>` lines.
2. Read the answers already recorded: `interview.answers` in the
   state, `answers` in the project state (`references/state.md`).
3. Sort the detected facts:
   - **Settled**: the fact has `settles: true`, or is the question's
     `value_fact`; the question has no recorded answer; and there is no
     `conflict` line for it. Confirmed in §3 instead of asked.
   - **Conflict**: the question is asked, with each detected option marked
     "(Seen in this project)".
   - **Hints**: any other fact. Its option is listed first in the question,
     marked "(Seen in this project)"; the question is still asked.
4. Count the pending `priority: 1` questions (§5's rules, after removing
   settled ones). `role` isn't answered yet, so count every `when` that
   depends on an unanswered question as true: the count is an upper bound,
   and is announced as "at most". Estimated minutes = 5 + (questions +
   batches) ÷ 4, rounded, where batches = questions ÷ 3, rounded up: about 3
   minutes for the opening answer, 2 to review the rules, 15 seconds a
   question, and one "just this project?" follow-up a batch (§7).

## 2. Introduce it, and let the user skip it

One interview length: the essentials (`priority: 1`). The rest is offered
at the end (§6). A fixed overhead of about 5 minutes made a "quick" and a
"full" choice differ by only a few minutes, so there is no length choice.

Say, in two or three sentences: the interview teaches every coding agent the
user works with how they like code written, so it's right the first time;
answers become rules in their agents files, shown before anything is
written; they can stop at any time, and what's left is asked next time.
Then, on its own line, how to start it later:

> You can re-interview any time by typing `/teach-agents interview`.

Then one question:
- "Start the interview (at most {n} questions, about {min} minutes)"
- "Skip it"

"Skip it": set `interview.next: never` in the state and repeat the
command in one line ("Skipped. Type `/teach-agents interview` whenever you
want it."). The skill never offers the first interview again by itself.
The cadence questions (§9) weren't asked, so add one line: "I'll offer a
tidy-up every 30 days; `/teach-agents setup` changes that."

A scheduled (later) interview that comes due is offered through the due
notice (`SKILL.md` step 6), which also names the command; this section's
question is asked only when the interview starts from onboarding.

## 3. Confirm what the project already shows

After the setup questions, so `role` is known: a settled question whose
`when` is false (a front-end fact, for someone who doesn't do front end) is
dropped without a word.

Settled facts: one message, one line each ("pnpm · TypeScript (strict) ·
Sass with `@use` · Playwright in `tests_playwright/` · PHPUnit · Lando ·
MariaDB · PHP 8.2 · Drupal 10 and 11"), then one question:
- "All correct for this project"
- "Some are wrong" (the user says which in text)

Corrected items become ordinary pending questions. Confirmed items are
answers at **project** scope: one project's facts are not the user's
defaults. Then, only if at least one confirmed item's rule is not `obvious`
(§7), one more question: "Is any of these how you work in every project?"
with "No, just here" first, and the items as a multi-select. Only the picked
ones are also recorded and written at global scope.

A settled answer whose option is `obvious: true` is recorded (§8) and
writes nothing: the agent reads it from the lockfile or manifest that
settled it. The confirmation message says so in its last line: "I won't
write rules for what your project files already say."

First interview, and the agents files already hold rules: read them once and
list the bank ids they settle with the answer they imply, as one more
confirmation ("Your files already say: BEM, Conventional Commits. Still
true?"). Record the confirmed ones; don't rewrite those rules.

**From your corrections.** If `corrections` has entries since
`interview.last_run` (all of them, at a first interview), show them grouped,
one line each, before the opening question:

> Since last time you corrected agents on: commit attribution (twice),
> package manager, test selectors. The rules are in your files.

Then one question: "Are these still how you want it?" (Yes / Some changed).
For "Some changed", the user says which; edit those rules (§7). A bank
question whose topic a confirmed correction covers is settled: record its
answer and don't ask it. Map only clear matches (the same judgement as §4,
shown before anything is written).

## 4. The opening question (`open`)

Ask in plain text, not with the question tool, and wait: "Tell me all of
your preferences that you want me to remember about writing code."

1. Turn each preference into a rule in the bank's style (imperative, one
   line, the reason only if it isn't obvious).
2. Match preferences to pending questions: a clear match to an option is
   recorded as that option (and uses the option's rule); an answer in other
   words is recorded as "Other" with the text. Unmatched preferences stay as
   their own rules.
3. Show once: the rules, and "I'll skip these questions: …". The user
   corrects or confirms. Nothing is written yet.

"Nothing to add" goes straight to §5.

## 5. Walk the bank

In file order. A question is **pending** when:
- it has no recorded answer and wasn't settled in §3 or §4,
- its `when` is true for the answers so far (`<id> has "<label>"`: that
  multi-select answer includes the label; `<id> is "<label>"`: the answer is
  that label; `<id> not "<label>"`: the question was answered, and not with
  that label; a clause about an unanswered question is false; clauses are
  joined by ` or `),
- it isn't a `cadence.` question, unless this is the first interview (§9),
- its section wasn't closed by a gate (`gates: <section>` answered "No"
  skips every later question in that section), and
- it's `priority: 1`, unless the user chose to go on in §6.

Ask in batches with the question tool: up to 3 pending questions in file
order, plus the scope follow-up (§7) when any of them has scope `ask`; 4
when none has. Hold back a question whose `when` names a question in the
same batch (it goes in the next call). `ask` as written; `short` as the
header; `options` labels in the bank's order, hints first; `multi` sets
multi-select; no option is marked as recommended. "Other" is always
available.

A `free_text` question that wasn't settled is asked in plain text, by
itself, between batches; its answer fills `other_rule`.

`role`: neither front end nor back end → say the questions are written for
web developers and continue with the testing and workflow sections only.

"Enough" at any point: stop asking `priority: 2` questions, finish the
`priority: 1` ones.

## 6. Essentials finished

If `priority: 2` questions remain: "That's the essentials. {n} more
questions, about {min} minutes: now, or at the next interview?" Now →
continue §5 with them. Later → they stay unanswered, so the next interview
asks them.

## 7. Scope and writing

Scope: `global` → the global file; `project` → the project's loaded agents
file; `ask` → one follow-up per batch, as its last question, multi-select:
"Which of these are only for this project?", with "None: that's how I
always work" first and then the `short` of each `ask` question in the batch.
What isn't picked is global. Settled answers were scoped in §3. Outside a
project there is no follow-up: everything is global.

- An answer settled by detection (§3) whose option is `obvious: true`
  writes nothing. The same option chosen by the user, for a project where
  nothing detected it, is written.
- Each answer writes the chosen option's `rule` exactly; multi-select, one
  rule per option; `null` writes nothing; "Other" fills `other_rule`'s
  `{answer}` (if it's `null`, a rule in the same style or none).
- Put each rule under the matching section of the target file; add a
  heading only when none fits.
- A rule that contradicts an existing one: edit that passage; show
  before/after.
- The cascade checks in `references/cascade.md` §5 apply before writing.
- Show all proposed text per file; write on confirmation; then the global
  commit question.

## 8. Record the answers

Global-scope answers in `interview.answers` (the state), project ones in
`answers` (project state): `id: label`, `id: "Other: <text>"`, or a list for
multi-select. Then `interview.last_run`. Not a git project: project answers
can't be kept; say so once (`references/state.md`).

## 9. Cadence (first interview only)

Ask `cadence.interview` and `cadence.housekeeping` last; write the schedule
to the state (`interview.next`, `interview.interval`,
`housekeeping.interval_days`). Confirm in one line: "Next interview:
2027-06-07 (every 6 months). Tidy-up every 30 days." For "Never": "I won't
interview you again unless you ask (`/teach-agents interview`)." For "Only
when I ask": `housekeeping.interval_days: never`, and "I'll tidy up only
when you type `/teach-agents housekeep`."

After a later interview: move `next` forward by `interval`, update
`last_run`, one line. Whenever the user changes the schedule, in any mode:
update it and confirm.

## 10. Refresh interviews

Same steps. The corrections since the last interview come first (§3); with
none, say so in one line ("Nothing you corrected since June"). §4 is
phrased "Anything new or changed in how you like code written?". Unanswered questions (skipped last time, or added in a skill
update) are pending. After §5, ask once, multi-select by section (Front end /
Back end / Testing / Workflow): "Anything changed here?"; for each section
picked, re-ask its answered questions with the current answer first.
