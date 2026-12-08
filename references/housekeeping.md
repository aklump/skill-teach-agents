# Housekeeping

Goal: the same knowledge in fewer, clearer words, in the right file. Never
drop a rule silently: every removal is shown and approved.

## 1. Gather

- `bash <skill folder>/scripts/budget.sh`: tokens per loaded file and per
  section, with the date each section last changed in git. Work through the
  sections largest first, and put the summary line's "before" figure from
  its `total`.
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
| Aged | A section not changed in over six months (the budget's date) that states versions, dates, "as of" or "on this machine": check those facts first among the Stale checks. Age alone is not a finding. |
| Scoped | A section of more than ~300 tokens whose rules only matter while working on certain files (one framework, one language, one tool's config). Offer §5. |
| Not working | A rule with two or more `missed-rule` entries in `corrections`. Propose a rewrite or a move (as capture does), and offer a rule test for it (`references/rule-tests.md`). |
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

## 5. Move a topic into a path-scoped rules file (Claude Code)

Offered per section, never done unasked, and only when probe P5 passed
(`references/cascade.md` §2).

A rules file with `paths:` frontmatter is loaded only when the agent reads
or edits a matching file, so its tokens are spent only in sessions that
touch that topic. Show the saving from the budget ("about 1,200 tokens in
every session that doesn't touch Electron code").

Say what it costs before asking:
- **Claude Code only.** Other tools don't read rules files. If the user uses
  another tool (Codex is installed or `~/.codex` exists, or the cascade script
  reported an `other-tool-file`), keep one
  line in the global file in the section's place: "Electron rules:
  `~/.claude/rules/electron.md`. Read it before Electron work." Then every
  tool can still find them.
- **It needs a file to trigger it.** A topic with no file pattern (git
  habits, releases, how to answer) can't be scoped. Don't offer those.
- **On-demand files are cut off past 40,000 characters** (R15).

On yes, for a section of the global file:
1. Choose the patterns with the user, relative to a project's root, e.g.
   `"**/*.php"`, `"**/electron/**"`, `"**/*.{scss,css}"`.
2. Write `<global repository>/rules/<topic>.md`:
   ```markdown
   ---
   paths:
     - "**/*.php"
   ---

   ## PHP
   …the section, unchanged…
   ```
   It lives in the global repository so it stays versioned. Link it into
   place: `ln -s <global repository>/rules/<topic>.md ~/.claude/rules/<topic>.md`
   (the rules folder supports symlinks). Where a symlink can't be made
   (Windows without native symlinks), don't offer the move for the global
   file.
3. Remove the section from the global file (or leave the one-line pointer).
4. Run `budget.sh` again and show the new total. Commit question
   (`global-file.md` §5), now naming the new file too.

For a project file the same, into the project's own `.claude/rules/`, no
symlink needed; say that the change is shared with everyone on the project.
