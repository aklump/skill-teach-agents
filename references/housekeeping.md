# Housekeeping

Goal: the same knowledge in fewer, clearer words, in the right file. Never
drop a rule silently: every removal is shown and approved.

## 1. Gather

- The global file and its size (`wc -lc`; tokens ≈ bytes / 4).
- The project's agents files (`references/cascade.md` §1 inventory).
- Their section lists (`grep -n '^## '`).

## 2. Check

| Kind | What to look for |
|---|---|
| Duplicate | The same rule in two places: in one file, project repeating global, or `CLAUDE.md` repeating `AGENTS.md`. Keep one. |
| Contradiction | Two rules that disagree; ask which is current. |
| Misplaced | A rule under the wrong heading; project-specific content (project names, project paths) in the global file; a general rule stuck in one project. |
| Stale | Dated facts ("as of", versions, "on this machine") older than ~6 months or checkable now — check with one command where possible; TRACK items re-checked; paths and commands that no longer exist. |
| Verbose | Narratives, examples longer than the rule, repeated why-clauses. |
| Fails the audience test | Lines that don't change an agent's action. |
| Structure | Sections in add-order rather than grouped; near-empty or overlong sections. |
| Pointer | The project's root `AGENTS.md` lacks the pointer to the global file. |
| Cascade | Anything `references/cascade.md` would report, including acknowledged items older than the last housekeeping (ask again once). |

Report only what you'd actually change.

Stale checks are slow when there are many (one command or lookup each). With
more than ~5, hand them to a background subagent: give it the list (each item:
the claim, file:line, how to check it), ask for a verdict per item (still true
/ changed / can't tell, with the evidence), and no edits. Meanwhile present
the other findings; add the stale ones when it reports.

## 3. Present

1. One summary line: files, sizes, findings, estimated saving.
2. A findings table: #, kind, file:line, finding, proposed change.
3. Ask which groups to apply (multi-select).
4. For the approved ones, the before/after text per file; large reorders as
   the new section order plus the moved text.

## 4. Apply and finish

- Edit in place; keep each file's voice.
- A rule moving from global to a project: write it only into the project the
  skill was invoked from; otherwise list it for the user and keep a general
  version globally.
- Show the new size.
- Global file: the commit question (`global-file.md` §5).
- State: `housekeeping.last_run` in the state; `housekept` in the
  project state.
