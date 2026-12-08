---
name: teach-agents
description: Only use when the user explicitly invokes this skill by name (e.g. "/teach-agents", "/teach-agents interview", "/teach-agents housekeep", "/teach-agents check", "/teach-agents test", "teach agents what we learned this session"). Keeps the user's global and project AGENTS.md files right: captures session lessons, interviews the user about how they work, cleans the files up, keeps the global file in git, and warns when an agents file isn't actually being read.
---

# Capture Session Learnings into AGENTS.md

The goal: every session that fights through a real bug, a tooling quirk, or a
non-obvious architectural constraint should leave that knowledge behind for
the next agent, instead of making them rediscover it. This skill runs at the
end of (or during) a session, over the conversation you already have full
context of — do NOT delegate this to a subagent via the Agent tool, since a
fresh agent has none of this session's context and would have nothing to
review.

## Modes

| Invocation | Mode | Instructions |
|---|---|---|
| `/teach-agents` (or "teach agents what we learned") | Capture | This file, below |
| `/teach-agents interview` | Interview | `references/interview.md` |
| `/teach-agents housekeep` | Housekeeping | `references/housekeeping.md` |
| `/teach-agents setup` (or "change the housekeeping interval") | Global file, git, schedules | `references/global-file.md` |
| `/teach-agents check` (or "which agents files are loaded?") | Full cascade report | `references/cascade.md` |
| `/teach-agents test` (or "test my rules") | Rule tests (each is a fresh session; asks first) | `references/rule-tests.md` |

Read a mode's reference file only when that mode runs. `references/cascade.md`
is read only when the cascade script reports something (step 2 below).

**Subagents**: use a background subagent, where the tool has them, for slow
work that needs no questions and none of this conversation (verifying loading
rules, checking stale facts, merging two large files); say so in one line.
Never for the cascade script, capture, the interview or writing files.

Two scopes, always: the **global file** holds the user's defaults for every
project; the **project agents files** hold the rules of the project the user
is working in, and win where they differ. Every mode says which scope each
change goes to.

"The project" means the repository the user invoked this skill from: the git
root of the working directory (`git rev-parse --show-toplevel`), or the
working directory if it isn't a git repo. Never this skill's own folder or
repository. If the working directory is the user's home folder or another
place that isn't a project, say so and offer global-only changes.

**Home folder**: run `printenv TEACH_AGENTS_HOME` once. If it's set, use it
in place of `~` for every global path in this skill (entry files, settings,
the state). It exists for testing the skill without touching a real home
folder; say "Using test home <path>" in the banner.

## Start of every run

1. **Cascade check**: run `bash <skill folder>/scripts/cascade.sh`, where the
   skill folder is the directory containing this `SKILL.md` (Claude Code shows
   it as "Base directory for this skill"; elsewhere, the path this file was
   read from). Always via `bash`, so it runs in Git Bash on Windows too. The
   script finds the global file and the state itself and always prints one
   line first:
   `status global=<path|none> state=<ok|missing> local=<ok|missing>`
   - Only that line → say nothing, read nothing more.
   - A `docs unchanged …` or `docs offline` line → set `docs_attempted` to
     today in the local file (`references/state.md`). Nothing else.
   - A `finding`, `stale-ack`, `offer`, `overrides` or `docs changed` line →
     read `references/cascade.md` and handle it there (warnings first, before
     anything else).
   If the file a mode is about to write to isn't loaded, say so before writing.
2. **`local=missing`** (first run here) → `references/state.md`, "First run
   and lost state".
3. **`state=missing` after onboarding** → lost state: same section.
4. **Read the state and the local file**, in one call, when `state=ok`. With
   `onboarding: declined` skip steps 5–7's notices.
5. **Interview due?** From `interview.next`: missing → due; a date on or
   before today → due; `never` or a later date → not due.
6. **Housekeeping due?** `today >= housekeeping.last_run +
   housekeeping.interval_days`. A missing `interval_days` means 30;
   `interval_days: never` is never due. `last_run` is set to the day the
   state is created, so the first tidy-up comes one interval after
   onboarding. Also due for the project if the project state's `housekept` is older than the interval (a
   missing one counts from today: write it).
7. **Run the requested mode.** At the end, if something is due, wasn't the
   mode just run, and its snooze (`interview_snooze_until`,
   `housekeeping_snooze_until` in the local file) is missing or past, say so
   in one line with the dates: Run now / Remind me in a week / Skip until the
   next one / Not now. "Remind me in a week" sets the snooze to today + 7;
   "Skip until the next one" moves `next` (interview) or `last_run`
   (housekeeping) forward one interval; "Not now" lasts this session only.
   An interview notice also names the command that starts it any time:
   `/teach-agents interview`.

## Capture (default mode)

### 1. Mine the session for candidate nuances

**Start with what the user corrected.** List each time the user corrected
you or redirected your approach in this session, in a line each. For every
one, before anything else, search the agents files that were loaded
(`grep -n` for its key words in the global file and the project's files):

- **A rule already covers it** → the rule was *missed*. Don't add a second
  one. Say so ("Your global file already says this, under *Commits*, and I
  didn't follow it"), and propose one change that makes it harder to miss:
  move it out of a part that's cut off or far down an overlong section;
  shorten it to one imperative line; put the instruction first and the
  reason after; or scope it (`references/housekeeping.md` §5). If the rule
  is already short, prominent and clear, change nothing and say that.
- **No rule covers it** → it's a candidate like any other: it still has to
  pass the audience test below, and the repo/global question in step 2.

Log each one in the state (`references/state.md`, `corrections`), whatever
the outcome. If there is no state (onboarding declined), skip the log.

Review the conversation from the start. Look specifically for things that
were **surprising, costly, or non-obvious from reading the code alone**:

- A bug whose root cause wasn't where it looked (wrong layer, wrong
  assumption, a library/runtime limitation rather than a logic error).
- Something that took more than one attempt to get right, or that you had to
  verify empirically (a script, a repro, a real render) rather than reason
  out from the source.
- A tool/library/framework limitation discovered the hard way (e.g. "the PDF
  renderer ignores CSS `transform`", "this test runner needs X installed first").
- A convention, seam, or existing mechanism in the codebase that turned out
  to be the "right place" for a fix, especially if you almost put the fix
  somewhere else first.
- A class of bug that could recur elsewhere (e.g. "never key rows by column
  label — labels aren't unique") rather than a one-off typo fix.
- Anything the user corrected you on that reflects a standing project
  preference, not just a one-time instruction.

Skip anything that's: obvious from reading the code, specific to this one
session's throwaway data/numbers, already documented, or a one-off
preference that doesn't generalize.

**Then apply the audience test to every survivor.** These files exist to
make the *next agent* faster or more accurate — not to explain the product
to a human. For each candidate, name the concrete agent action it changes:
a tool call it would otherwise waste, a wrong file it would otherwise edit,
a test it would otherwise write wrong, a false conclusion it would
otherwise draw. If you can't name one, it's a human-facing lesson (how a
feature behaves, what a button does, why a user was confused) and doesn't
belong — even if it was genuinely surprising in the session. A nugget
that's mixed usually has a small agent-relevant core: keep only that
clause and drop the explanation around it (e.g. "hand the human the
launcher URL, not the viewer URL" survives; "the resize button no-ops in
a plain tab because browsers ignore `resizeTo()` outside popups" was the
human's confusion and doesn't). Being "surprising" or "costly to the
session" is necessary, not sufficient — it must also be *load-bearing for
an agent's next decision*.

If nothing from the session clears this bar, say so plainly and stop — don't
force an update to justify running the skill.

### 2. Route each nugget to the right file

Project rules go to the project file that's actually loaded
(`references/cascade.md`): `AGENTS.md` normally; the project's `CLAUDE.md` if
it has one and the user declined conversion. Never create an `AGENTS.md` next
to a `CLAUDE.md` without an `@AGENTS.md` import, and never add a rule to the
part of a file a tool cuts off (`references/cascade.md` §5).

- Root `AGENTS.md`: cross-cutting conventions that apply repo-wide (style,
  test tooling, workflow).
- A subsystem `AGENTS.md` next to the code it governs (e.g.
  `src/Billing/AGENTS.md`): domain/architecture
  knowledge scoped to that area.
- If the relevant subsystem doesn't have an `AGENTS.md` yet, propose
  creating one, plus a one-line pointer from the root `AGENTS.md`'s
  "Subsystem docs" section (follow the pattern already there).
- **Global vs. repo-scoped — ask per nugget, every time**: for every
  candidate nugget, judge whether it's inherently tied to this repo (its own
  classes, conventions, domain logic) or would apply unchanged in any other
  project — a general tool/library gotcha, an authoring-syntax pitfall (e.g.
  a Mermaid rendering quirk), or a generic engineering heuristic. Whenever a
  nugget looks like it could be either, ask the user to choose, in spirit:
  **this repo only, global only, or both** — don't silently default to the
  current repo, and don't infer the answer from a past session. The
  underlying question for the user: is this one nugget worth remembering for
  every project, or just this one? This is a per-nugget judgment call, not a
  standing setting — ask it fresh each time a nugget qualifies, even within
  the same skill run; never cache or reuse a prior "always global"/"always
  local" answer across nuggets or across sessions.
  - The global file is the one in the state (`global_file`); finding or
    creating it, and the `AGENTS.md` naming, are in
    `references/global-file.md`. Only the per-nugget repo/global/both
    decision is asked every time, never the path.
  - **Whenever a nugget is written to the global file** (global-only or
    both), also ensure the current repo's root `AGENTS.md` carries a short
    pointer to it (e.g. a "Global notes" section near the top) — something
    like: "`<global path>` holds cross-project conventions; read it too."
    This is mandatory, not optional: auto-loading of a user-level file
    isn't guaranteed by every harness, so the pointer is what actually
    makes the global file discoverable from within a normal project
    session. If the repo's root `AGENTS.md` already has such a pointer,
    don't duplicate it — confirm it's present and move on.

Use `Bash(ls -La ...)` / `Glob` to find existing `AGENTS.md` files in the
repo before deciding whether one already covers the area — don't assume the
root file is the only one.

### 3. Draft the additions

Match the existing tone and density exactly: terse, factual, causal (explain
*why*, not just *what*), no marketing language, no restating what the code
already makes obvious by being well-named. Look at how nearby sections are
written (a nearby subsystem `AGENTS.md`, if there is one) and write in that
voice — short paragraphs or tight bullet
lists, concrete over abstract, cite the specific class/method/file the
nuance is anchored to.

If a nugget updates or contradicts something already written, edit that
passage in place rather than appending a second, conflicting note.

Keep it short. One paragraph or a few bullets per nugget. This file is
meant to be read, not skimmed past.

### 4. Present and confirm before writing

Show the user the proposed addition(s) per file — the actual markdown text,
not a vague summary — and ask for confirmation before editing. Do not edit
`AGENTS.md` files silently. If the user wants changes, revise and re-show.

### 5. Write; ask to commit the global file only

Once confirmed, write the edits with the Edit tool.

- **Project files**: don't commit unless the user separately asks.
  If the file is tracked and the project has more than one author
  (`git log -50 --format=%ae | sort -u | wc -l` is above 1), the rule you
  just wrote is everyone's. Say so in one line, and offer: "Text for a pull
  request" (a title, and a body listing each rule with the reason it was
  added, in the project's own PR style if recent PR titles show one) or
  "Nothing more". Never commit, push or open the pull request yourself.
  If the rule is the user's personal preference rather than the project's
  convention, say that the global file is the better home and offer to move
  it there.
- **Global file**: if it's versioned, finish with the commit question in
  `references/global-file.md` §5. If it isn't, say so in one line and offer
  to set that up (§3).

## Anti-patterns to avoid

- Padding out the file with things any competent agent would infer from
  reading the code — that's noise that dilutes the genuinely useful nuances
  already there.
- Writing a session narrative ("we tried X, then Y, then discovered Z") —
  write the conclusion as a standing fact, not a story of how you got there.
- One giant root `AGENTS.md` — prefer a subsystem file next to the code, per
  the existing split.
- Capturing task-specific detail (ticket numbers, specific PR numbers,
  specific report names) instead of the generalizable rule behind it.
- Capturing what the *human* learned (how a feature behaves, why they were
  confused, a browser fact with no agent decision hanging on it) as if it
  were agent knowledge. If the nugget wouldn't change a tool call, an edit
  target, a test, or a conclusion, it's documentation or a changelog
  entry, not an `AGENTS.md` note.
- Proposing more nuggets than the session actually earned to justify
  running the skill. A user pushing back with "do agents really need
  this?" on a whole batch is a signal the audience test was skipped, not
  a request to argue for each item.
