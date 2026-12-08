# Cascade check: what the agent actually reads

Runs at the start of every run. Purpose: the user should never be unknowingly
missing rules. Report only problems; say nothing when all is well (except in
`/teach-agents check`, §7).

## 1. What the script prints

`scripts/cascade.sh` (see SKILL.md, "Start of every run") inventories the
global entry files and their imports, every folder from the project up to
`/`, the agents files inside the project (tracked or not), other tools'
files, Claude Code's version and "Project instructions" setting, and applies
the rules in §2. Paths are short: relative to the project root, or `~/…`.

| Line | Meaning |
|---|---|
| `status global=… state=… local=…` | Always, first. Where the global file is; whether the state and the local file exist |
| `finding <kind> <path> [<path>] [<number>…]` | A problem (§2, §5). Never printed for a finding listed under `acknowledged` |
| `stale-ack <entry>` | An acknowledged finding that no longer occurs: remove that entry from the state file it is in |
| `offer convert-project <path>` | §6. Not printed once the project state has `convert_declined: true` |
| `overrides present` | The state holds corrected rules: see below |
| `file loaded\|ignored <path>` | With `--all`, or with overrides |
| `fact <key> <value>` | Version, mode, root, other tools' files; alongside any of the above |
| `docs unchanged\|changed <hash>`, `docs changed missing-section`, `docs offline` | The weekly docs check ran (§4) |

This file is read only for a `finding`, `stale-ack`, `offer`, `overrides` or
`docs changed` line.

**Overrides.** The script can't apply a corrected rule (it is a sentence, in
`cascade.overrides` in the state). When it prints `overrides present`, judge
again from the `file` lines and the table in §2: drop a finding the override
makes wrong, and report a problem the override implies that the script
didn't print.

## 2. Rules

What the script checks, and why. Claude Code rules verified on 2.1.339,
2026-12-07, against https://code.claude.com/docs/en/memory (sections
`## CLAUDE.md files` and `## AGENTS.md`, hashed together: `de64af5d784df8d7`,
the script's `VERIFIED_DOCS_HASH`).

| # | Situation | What happens | Kind |
|---|---|---|---|
| R1 | Project `AGENTS.md` (or `.claude/AGENTS.md`), and a `CLAUDE.md`/`.claude/CLAUDE.md`/`CLAUDE.local.md` at the project root **or any folder above** that neither imports it (directly or through other files, up to four hops) nor is a symlink to it; default setting | Claude Code reads the `CLAUDE.md` and **ignores `AGENTS.md`** | `shadowed-agents-md` |
| R2 | R1 where the `CLAUDE.md` is above the project root (e.g. `~/Code/CLAUDE.md`) | Same, for **every project under that folder** | `shadowed-agents-md` (say "parent folder") |
| R3 | Subfolder with both `AGENTS.md` and `CLAUDE.md`, no import or symlink | That subfolder's `AGENTS.md` is ignored | `shadowed-agents-md` |
| R4 | Setting `claude-md`, or the built-in plugin that reads `AGENTS.md` switched off with `/plugin` (`fact mode-source` says which) | Every `AGENTS.md` is ignored | `agents-md-disabled` |
| R5 | Setting `claude-md-and-agents-md` and the two files overlap | Both load: duplicated tokens, possible contradictions | `double-load` |
| R6 | Claude Code older than 2.1.277 | `AGENTS.md` never read without an `@AGENTS.md` import | `agents-md-unsupported` |
| R7 | `~/.config/agents/AGENTS.md` exists, not reached from `~/.claude/CLAUDE.md`. The same for `~/.claude/AGENTS.md` **only if probe P1 says it's ignored** | **Not loaded by Claude Code** | `unloaded-global` |
| R8 | `~/.claude/CLAUDE.md` is a symlink, **only if probe P2 says it's ignored**. Otherwise a symlinked entry file is fine: its target is the global file. (Cowork desktop sessions skip it either way; say so if the user works there) | Not loaded | `symlinked-entry` |
| R9 | An `@` import that names a file (it has an extension) that doesn't exist. `@types/node` or `@someone` in prose isn't one | Silently nothing loads | `broken-import` |
| R10 | Imports inside a code fence or code span; imports more than four hops away | Ignored: the script doesn't count them as imports, so R1 or R11 may fire | (no kind of its own) |
| R11 | The global file isn't reached from any entry file | The skill would edit a file no tool reads | `orphan-global` |
| R12 | Two global files with their own content (Claude's and Codex's) | They drift; each tool gets different rules | `split-global` |
| R13 | Other tools' files present | Not affected by these files; may duplicate or contradict them | `fact other-tool-file` (mention once) |
| R14 | Project has a `CLAUDE.md` only (no `AGENTS.md`, not a symlink) and `convert_declined` isn't set | Works for Claude Code only | `offer convert-project` (§6), not a warning |
| R15 | A file Claude Code loads on demand (subfolder `CLAUDE.md`/`CLAUDE.local.md`, `.claude/rules/` files in the project or `~/.claude/rules/`) is over 40,000 characters (200K context; 1M context allows 150,000–200,000) | Claude gets only the start, plus a note to read the rest; later rules are missing until it does | `cut-off` |
| R16 | Any agents file over 4 MiB | Claude Code skips it | `skipped-file` |
| R17 | Codex: `AGENTS.override.md` next to an `AGENTS.md` (in `~/.codex` or any project folder). Claude Code never reads `AGENTS.override.md` | Codex reads the override and ignores that `AGENTS.md` | `codex-override` |
| R18 | Codex: the project's root file, or the global file, over `project_doc_max_bytes` (32 KiB unless `~/.codex/config.toml` raises it) | Codex stops adding text at the limit | `codex-cut-off` |
| R19 | `claudeMdExcludes` is set in the user's or the project's settings, and the project has agents files | Any of them may be excluded; the script doesn't evaluate the patterns | `excludes-set` |
| R20 | `CLAUDE_CONFIG_DIR` points somewhere other than `~/.claude` | Claude Code keeps its user-level files there; this check looked in `~/.claude` | `config-dir-set` |

Claude rows are checked only when Claude Code is installed or `~/.claude`
exists; Codex rows (R17, R18) only when Codex is installed or `~/.codex`
exists. The Codex rows come from OpenAI's docs,
https://developers.openai.com/codex/guides/agents-md, checked 2026-12-07, not
live tested and not checked for drift. Whether a symlinked
`~/.codex/AGENTS.md` is followed isn't documented.

**Probes** (plan D14; filled in by the developer before release):

| Probe | Question | Result | Date, version |
|---|---|---|---|
| P1 | Is `~/.claude/AGENTS.md` loaded for a project under the home folder? | | |
| P2 | Is a symlinked `~/.claude/CLAUDE.md` loaded in an ordinary session? | | |
| P3 | Do writes to `.git/teach-agents.yml` prompt, and in which modes? | Auto mode: no prompt for Write or Edit. Default and accept-edits: not yet tested | 2026-12-07, 2.1.339 |
| P4 | Codex: symlinked global file followed; global file and `.git` writable? | | |
| P5 | Does a `~/.claude/rules/` file with `paths:` frontmatter load only once a matching file is read? | | |

**Not checked by the script** (§3 is what catches these): which files a
`claudeMdExcludes` pattern actually excludes; the files inside another
`CLAUDE_CONFIG_DIR`; the first session after upgrading from 2.1.276 or
earlier; a `CLAUDE.local.md` that git ignores, in a subfolder with no other
agents file; outside a git repository, anything deeper than four folders.

The "Project instructions" mode can also come from an MDM profile, the Windows
registry or server-managed settings, which the script can't read: when it reports
`fact mode-source default` and a finding depends on the mode, say the mode was
assumed and suggest checking `/config`. §3's own-context check settles it.

## 3. Check against what you see

The agent running this skill can see its own context. For a finding about
the running tool, confirm it: does a distinctive line from the file in
question appear in the instructions you were given? (No tool call needed.)
A file created or changed during this session isn't a contradiction: it
loads from the next session. If what you see contradicts the finding for a
file that existed when the session started, report what you see, and start
self-healing (§4) for that rule.

## 4. Self-healing: keep the rules current

Triggers:
- the script printed `docs changed <hash>` or `docs changed missing-section`
  (weekly check); or
- §3 found a contradiction.

Whenever a `docs` line was printed, set `docs_attempted` to today in the
local file, also for `docs offline`: the next attempt is in a week, not on
the next run.

Steps:
1. Say in one line: "Claude Code's docs about loading agents files changed;
   I'm checking whether my rules still hold, in the background."
2. Background subagent (inline if the tool has none). Its brief: fetch
   https://code.claude.com/docs/en/memory.md, extract the `## CLAUDE.md files`
   and `## AGENTS.md` sections (for `missing-section`: find where that
   content went), compare them with the rules table in §2 (paste the table),
   and return each rule that changed: rule id, old behaviour, new behaviour,
   the quoted docs sentence. Tell it not to edit anything.
3. If the docs are ambiguous on a rule that matters, ask the user before a
   live probe (it costs about 50k tokens): a canary `AGENTS.md`/`CLAUDE.md`
   in a temp folder inside a trusted project, and
   `claude -p "Without using tools, what canary word is in your project instructions?"`.
4. Record the look: set `docs_seen` to the new hash in the local file,
   whether or not a rule changed, so this edit isn't verified again.
5. Apply locally at once: add each changed rule to `cascade.overrides` in
   the state (rule, behaviour, source, `claude --version`, the new docs hash,
   date). Re-judge the current findings (§1, Overrides).
6. Heal for everyone, only if a rule changed. Issues only, never pull
   requests from users: one report per docs change is the least work for the
   maintainer, who writes the fix once (below).
   - The repository is `.claude-plugin/plugin.json`'s `repository` field;
     if that file is missing, `https://github.com/aklump/skill-teach-agents`.
   - Title: `Loading rule changed: <rule ids> (docs <first 8 of new hash>)`.
   - Duplicate check first:
     `gh issue list -R <repo> --state open --search "docs <hash8> in:title"`.
     If one exists, say "Already reported: <url>" and stop.
   - Otherwise show the issue text (rule, old and new behaviour, the quoted
     docs sentence, tool version, old and new hash) and open it only on a
     yes (`gh issue create -R <repo> --title … --body …`). Without `gh`, give
     the user the text and the repository's new-issue URL.
   - If the skill folder is a git checkout the user can write to (they
     develop the skill), offer instead to make the fix on a new branch:
     the rule in `scripts/cascade.sh`, a test in `tests/cascade.test.sh`,
     the row in this file, `VERIFIED_DOCS_HASH` updated; run
     `bash tests/cascade.test.sh`; don't push or merge. If an open issue
     matches the hash, mention it so the fix can close it.
7. Drop overrides once the installed script's `VERIFIED_DOCS_HASH` equals the
   override's `docs_hash`: a release has caught up.

Never edit the skill's installed files in place: a plugin folder is replaced
on update and may be shared or read-only.

## 5. Report

Before the mode's work:

- Lead with the consequence in plain words ("Your AGENTS.md rules aren't
  reaching Claude Code here"), then the cause, naming the exact files.
- Offer the fixes as options; the last is always "Leave it".
- Fixes, by kind:
  - `shadowed-agents-md`: add `@AGENTS.md` to that `CLAUDE.md` (keeps both
    working); or convert (§6); or, for a parent folder, move its rules and
    remove it.
  - `agents-md-disabled` / `agents-md-unsupported`: show the `/config` change
    or the upgrade; or add `@AGENTS.md` imports. Never edit settings yourself.
  - `double-load`: convert to the stub layout (§6), which loads once.
  - `unloaded-global`: import it from `~/.claude/CLAUDE.md`, or merge it into
    the global file (`global-file.md` §1).
  - `symlinked-entry`: replace with an import line (`global-file.md` §2).
  - `broken-import`, `orphan-global`: fix the line or path.
  - `split-global`: merge, or choose one (`global-file.md` §1).
  - `cut-off`: move part of the file into `.claude/rules/` files (each has its
    own limit), or trim it with housekeeping.
  - `skipped-file`: split or trim it.
  - `codex-override`: merge the override into `AGENTS.md` and delete it, or
    leave it if it's a deliberate temporary override.
  - `excludes-set`: show the setting's patterns (read that settings file)
    and say which of the project's agents files they match; if none, the
    user can leave it, and it stays quiet. Never edit settings yourself.
  - `config-dir-set`: say that the global checks looked in `~/.claude`, not
    in that folder, and settle what loads with §3. If the user's files are
    in that folder, set `global_file` in the local file to the real one.
  - `codex-cut-off`: trim (housekeeping), split into subfolder `AGENTS.md`
    files, or raise `project_doc_max_bytes` in `~/.codex/config.toml` (show
    the line; never edit it yourself).
- "Leave it" adds the finding to `acknowledged`: copy the script's line
  without the word `finding` and without trailing numbers. A line whose
  first path is inside the project goes in the project state; any other in
  the state next to the global file. Not a git project, or the write is
  refused: say the choice can't be saved (`references/state.md`).
- `stale-ack <entry>`: remove that entry from whichever state file holds it.
  Say nothing.
- `offer convert-project`: offer §6.
- Project-file fixes are never committed; global fixes join the commit question.

Before writing in any mode:
- If the target file isn't loaded by the running tool, say so and fix or
  re-target first. Never create an `AGENTS.md` next to a `CLAUDE.md` without
  the import (R1).
- If the target file has a `cut-off` or `codex-cut-off` finding, or the new
  text would push it over a limit: new rules usually go at the end, which is
  the part that isn't read. Say so, and offer: trim first (housekeeping on that
  file), put the rule in a section near the top, or write it to a split-out
  file (a `.claude/rules/` file, a subfolder `AGENTS.md`). Never write a rule
  into the part a tool won't read without saying so.

## 6. Convert a project to `AGENTS.md` (offered once per project)

For a project with `CLAUDE.md` and no `AGENTS.md`. Say first: these files
are shared with everyone on the project, and the change affects them too.
On yes:

1. `git mv CLAUDE.md AGENTS.md` (or `mv` outside git).
2. New `CLAUDE.md`, one line: `@AGENTS.md`. Move Claude-only rules (Claude
   Code slash commands, its settings) below that line, if any.
3. Repeat for subfolder `CLAUDE.md` files if the user wants.
4. Run the script again: it must print no `shadowed-agents-md` for the new
   file. The rules load from the next session. Don't commit.

On no: `convert_declined: true` in the project state (not a git project: say
the choice can't be saved).

## 7. Check mode (`/teach-agents check`)

Run `bash <skill folder>/scripts/cascade.sh --all`. Show, per tool, the
files that load and the ones that don't (the `file` lines), the facts, and
every finding, acknowledged ones included (read `acknowledged` from the two
state files and mark them "left as is"). Nothing is written.

Then run `bash <skill folder>/scripts/budget.sh` and show, under the cascade:

```text
Every session starts with about 15,300 tokens of agents files (1 file).
  ~/.claude/CLAUDE.md   15,300 tokens   1,025 lines
Largest sections:
  1,400   HumanTest                      last changed 2026-11-30
  1,200   Electron on macOS (menus)      last changed 2026-11-21
  1,000   Verifiable claims              last changed 2026-12-05
```

Tokens are an estimate (bytes ÷ 4); say "about". Rules files with `paths:`
frontmatter aren't counted: they load only when a matching file is read.
If a `codex-cut-off` finding exists, say which sections fall past the limit.
One closing line when the total is over 5,000 tokens: "`/teach-agents
housekeep` can slim this."
