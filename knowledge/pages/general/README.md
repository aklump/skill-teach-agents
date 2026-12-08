<!--
id: readme
tags: ''
-->

# Claude Skill: Teach Agents

Keeps your `AGENTS.md` files right, so every coding agent works the way you
do: it captures what a session learned, interviews you about how you like to
work, cleans the files up on a schedule, keeps your global file in git, and
warns you when an agents file isn't actually being read.

## What it does

| Command | What happens |
|---|---|
| `/teach-agents` | Captures durable lessons from this session into the right file, starting with what you corrected |
| `/teach-agents interview` | A short interview about your stack and habits; answers become rules |
| `/teach-agents housekeep` | Finds duplicates, contradictions, stale facts; proposes a slimmer file |
| `/teach-agents setup` | Your global file, git, and schedules |
| `/teach-agents check` | Shows which agents files each tool actually loads, and what they cost in tokens |
| `/teach-agents test` | Runs the probe tests you keep for your most important rules (each is a fresh session; it asks first) |

Nothing is written without your confirmation. Project files are never
committed by the skill; your global file is committed only when you say yes.

## Global and project files

- **Global**: one `AGENTS.md` with your defaults for every project, kept in a
  git repository you choose. Each tool's own global file points to it
  (Claude Code: `~/.claude/CLAUDE.md` holds one `@…/AGENTS.md` line).
- **Project**: the `AGENTS.md` files of the repository you're working in.
  They win where they differ.

## Install

```bash
mkdir -p ~/.claude/skills
git clone https://github.com/aklump/skill-teach-agents.git ~/.claude/skills/teach-agents
```

Start a new Claude Code session and type `/teach-ag`: the skill should be
listed. Keep the clone's `.git` folder: update with
`git -C ~/.claude/skills/teach-agents/ pull`.

## First run

On first use the skill offers to set you up: it finds your existing global
file (or asks which to create, recommending `AGENTS.md`), offers to put it
in git, and offers a short interview, telling you how many questions and
about how long it takes. You can skip the interview and start it any time
with `/teach-agents interview`. At the end it asks when to interview you
again, if ever, and how often to tidy up.

Say "not now" to the setup and the skill only captures lessons into project
files, and doesn't offer again; `/teach-agents setup` starts it later.

## Files it writes

Besides your agents files (only after showing you the change):

- **`~/.config/teach-agents/local.yml`**: where your global file is on this
  machine, reminders you snoozed, and when the docs were last checked. Never
  versioned; delete it any time.
- **`.teach-agents.yml`, next to your global `AGENTS.md`**: your schedules
  and choices. It's in the same git repository as your global file, and it
  names no projects or folders, so it's safe to push.
- **`rule-tests.yml`, next to your global `AGENTS.md`**: only if you keep
  rule tests (`/teach-agents test`); versioned with it.
- **`teach-agents.yml` inside each project's `.git` folder**: what the skill
  remembers about that project (when it was last tidied, answers like "don't
  ask me to convert this project again"). This is harmless: git keeps its own
  data in `.git` and ignores files it doesn't know, so this one is never
  committed, pushed or cloned, never shows up in `git status`, and goes away
  with the project. It's also why nobody else's repository can change what the
  skill remembers for you. Delete it any time; the skill just asks its
  questions again.

In a folder that isn't a git repository the skill can't remember choices
between sessions, and it tells you when that happens.

## Is my AGENTS.md being read?

Every run checks, in a fraction of a second, which agents files your tools
actually load, and warns you only when something's off: for example a
`CLAUDE.md` in a parent folder that makes Claude Code ignore your
`AGENTS.md`. Run `/teach-agents check` for the full picture.

## What leaves your machine

- Once a week, a download of Claude Code's public docs page, to notice when
  its loading rules change.
- An issue on this repository, only if you say yes, when those rules
  changed.
- Your global file's repository, pushed only when you choose "Commit and
  push". Before the first push the skill checks whether the remote is public
  and warns you if it is.

Nothing else. A live check or a rule test starts a session of your own agent,
on your own account, and only after you say yes.

## Not verified yet

These depend on how Claude Code behaves, which its docs don't settle, and
haven't been checked on a live Claude Code yet:

- Whether `~/.claude/AGENTS.md` is loaded. Until it's checked, the skill
  makes no claim about that file.
- Whether a `~/.claude/CLAUDE.md` that is a symlink is loaded. The skill
  assumes it is, as the docs imply; a new entry file is always an import
  line, never a symlink.
- Whether saving the project's `.git/teach-agents.yml` asks for permission.
  It doesn't in auto mode; the default and accept-edits modes are untested.
- Rules files with `paths:` in `~/.claude/rules/`. Until they're checked,
  housekeeping doesn't offer to move a topic into one.

## Requirements

`bash`, `git`; optional: `curl` (weekly docs check), `gh` (reporting a
rule change). On Windows, run your agent from Git Bash (or have Git for
Windows installed, which provides `bash`).

Written for and tested in Claude Code. Codex's files are checked and can
share your global file; running the skill itself inside Codex is untested.

## Development

```bash
bash tests/cascade.test.sh
bash tests/interview-bank.test.sh
bash tests/budget.test.sh
```

`TEACH_AGENTS_HOME=/tmp/scratch-home` makes the skill use a scratch home
folder instead of yours, for trying it without touching your real files.
