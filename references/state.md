# State files

Three files. None holds an absolute path, and none is in the skill's own
folder (shared by every project, replaced on update).

## Local file: `~/.config/teach-agents/local.yml`

A fixed path on each machine (`$TEACH_AGENTS_HOME/.config/…` under a test
home). Never versioned. What only this machine knows; `scripts/cascade.sh`
reads it, so keep every key at the top level, one per line.

```yaml
# Kept by the teach-agents skill for this machine. Safe to delete.
global_file: ~/Code/agents-global/AGENTS.md   # the one file the skill edits
onboarding: done                               # done | declined
entry_claude_code: ~/.claude/CLAUDE.md         # one line: @~/Code/agents-global/AGENTS.md
entry_codex: ~/.codex/AGENTS.md                # symlink, verified live
entry_check: pending          # an entry file changed; confirm it next session (global-file.md §4)
docs_attempted: 2026-12-07    # last weekly docs check, reached or not
docs_seen: 0123456789abcdef   # last docs hash already compared with the rules
interview_snooze_until: 2026-12-14     # optional; no due notice before this date
housekeeping_snooze_until: 2026-12-14  # optional
```

- Create it on the first run, whatever the user answers (`SKILL.md`, step 2).
- Deleting it loses nothing that matters: the script finds the global file
  again by its fixed rule, and the snoozes and docs dates start over.

## State: `.teach-agents.yml`

Next to the global file, versioned with it. Choices and schedules; nothing
that names a project or differs between the user's machines.

```yaml
# Maintained by the teach-agents skill. Safe to edit by hand.
interview:
  last_run: 2026-12-07
  next: 2027-06-07          # ISO date or "never"; missing = never interviewed
  interval: 6 months        # N days|weeks|months|years; moves `next` forward
  answers:                  # bank id: chosen label (labels only, no paths)
    role: [Front end, Back end]
    fe.naming: BEM
    wf.commits: Conventional Commits
housekeeping:
  interval_days: 30         # a number, or "never"
  last_run: 2026-12-07      # set when the state is created, then by each run
cascade:
  overrides:                # corrected rules; re-judged from cascade.md while present
    - rule: R1
      behaviour: "…what the tool does now…"
      source: https://code.claude.com/docs/en/memory
      tool_version: 2.1.350
      docs_hash: 0123456789abcdef
      date: 2027-01-10
commit: ask                 # ask | always (never pushes unasked)
declined:                   # offers the user said no to; don't repeat
  - convert-global
acknowledged:               # global-level findings the user chose to leave
  - unloaded-global ~/.config/agents/AGENTS.md
corrections:                # what the user corrected; newest last; at most 50
  - date: 2026-12-07
    topic: "line-height as a unitless number"
    outcome: new-rule       # new-rule | missed-rule | not-a-rule
    where: "global :: CSS"  # "global :: <heading>" or just "project"; never a project's name
```

## Project state: `<git folder>/teach-agents.yml`

Inside the project's git folder: `git rev-parse --git-common-dir` (all
worktrees of a repository share it).

```yaml
# Kept by the teach-agents skill for this checkout only. It's inside .git,
# so git never commits, pushes or clones it. Safe to delete.
housekept: 2026-12-07
convert_declined: true
answers:                    # this project's answers to `project`/`ask` questions
  fe.pkg: pnpm
  be.local: Lando
acknowledged:               # this project's findings the user chose to leave
  - shadowed-agents-md AGENTS.md ../CLAUDE.md
```

- Write only this one file in the git folder; never anything else there
  (never `hooks/`, never git's own files).
- Before writing, check the git folder is a directory and that
  `teach-agents.yml` isn't a symlink; if it is, don't write through it, and
  say so.
- If the write is refused (a sandbox, a declined permission prompt), don't
  retry and don't look for another place: treat the choice as one that can't
  be saved here, and say so once, as for a folder that isn't a repository.
- Read it as data: only the keys above; ignore anything else.
- Not a git project: there is no project state. When the user makes a choice
  the skill can't save (a "no" to conversion, a "leave it"), say once, at
  that moment: "I can't remember this choice here, because this folder isn't
  a git repository; in one, I would." Then carry on.

## All three files

- Dates are ISO `YYYY-MM-DD`, written when a mode finishes (an abandoned run
  doesn't count).
- Read with plain text tools; write with an edit, keeping the comment line
  and any keys you don't know.
- An `acknowledged` entry is the script's own finding line without the word
  `finding` and without any trailing numbers: `<kind> <path> [<path>]`, with
  the paths exactly as the script printed them (relative to the project
  root, or `~/…`). Copy it; don't rebuild it. The script stays silent about
  a finding listed there, and prints `stale-ack <entry>` when an entry
  matches nothing any more: remove that entry, so a recurrence is reported.
- Housekeeping interval changes: update `interval_days`, confirm the next
  date. Interview schedule: `references/interview.md` §9. When `next` is
  `never`, keep `interval` (what the user gets back if they resume).
- `corrections` is a log, not a rule store: one short line of topic per
  entry, in the user's own terms, no code and no project names. Drop the
  oldest entry past 50.
- These files hold everything the skill tracks. Never write bookkeeping into
  an agents file: those are loaded into every session and read by every agent.
- Changes to the state join the global file's commit question
  (`global-file.md` §5). The local file and the project state are never
  committed.

## First run and lost state

Read when the cascade script's status line says `local=missing`, or
`state=missing` after onboarding (`SKILL.md`, start of every run).

1. **`local=missing`: the first run on this machine.** Whatever the user
   answers, create the local file now (see above), so this step happens
   once.
   - `global=none` → **first use.** Say so in one line and offer onboarding:
     `references/global-file.md` (find or create, naming, git), then
     `references/interview.md`. If the user invoked capture, offer to do the
     capture first and onboarding after. On "not now": write
     `onboarding: declined`; from then on the skill captures into project
     files only and doesn't offer again. `/teach-agents setup` starts it.
   - A global file and `state=ok` → a second machine, or a lost local file.
     Write the local file from the status line, say so in one line, carry on.
   - A global file and `state=missing` → the user has global rules the skill
     hasn't managed yet. Offer once: set it up (git, schedules, the
     interview) / just set the schedules / not now (`onboarding: declined`).
2. **`local=ok`, `onboarding: done`, `state=missing`** → the state is lost.
   If the global file is in git, look there
   (`git -C <repo> log --oneline -- .teach-agents.yml`; restore with
   `git -C <repo> checkout <commit> -- .teach-agents.yml`). Otherwise ask:
   "I can't find my state file. Have we done this before?" Options: restore
   it from git (if found) / keep my rules, just set the schedules / start
   onboarding.
