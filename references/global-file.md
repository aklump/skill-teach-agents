# Global file: find or create, naming, versioning, schedules

## 1. Find

The cascade script's status line names the global file: the local file's
`global_file` if there is one, else a fixed rule (the entry file's target if
it is a symlink; its one import if it holds nothing else; the entry file
itself; Codex's file). Use it, and don't look again. Only on a first run
(`local=missing`), list what exists, to see whether there is more than one:

```bash
H=${TEACH_AGENTS_HOME:-$HOME}
ls -la "$H/.claude/CLAUDE.md" "$H/.claude/AGENTS.md" \
  "${CODEX_HOME:-$H/.codex}/AGENTS.md" "$H/.config/agents/AGENTS.md" \
  "$H/.gemini/GEMINI.md" 2>/dev/null
grep -n '^@' "$H/.claude/CLAUDE.md" 2>/dev/null   # imports, outside fences
```

- **One file with content** (or entry files that all point to one file):
  that's the global file. If it's vendor-named (`CLAUDE.md`, `GEMINI.md`) and
  `convert-global` isn't in `declined`, offer conversion (§2) once.
- **Several files with their own content** (e.g. `~/.claude/CLAUDE.md` and
  `~/.codex/AGENTS.md` both full): say they're separate and will drift. Offer
  to merge into one `AGENTS.md` (§2), shown as a housekeeping-style review
  of duplicates and conflicts, or to pick one as the global file and leave
  the other alone.
- **Files no tool loads** (`~/.claude/AGENTS.md`, `~/.config/agents/AGENTS.md`
  not imported from an entry file): the cascade check reports them; treat
  their content as a candidate for the global file, not as loaded.
- **Nothing**: ask which to create:
  1. **`AGENTS.md` in a folder you keep in git, with each tool pointing to
     it (Recommended)**: the vendor-neutral name; one file for every tool.
  2. **`~/.claude/CLAUDE.md` only**: simplest if Claude Code is the only tool.
  3. **Another path**: the user names it; tell them which tools will and
     won't load it (`references/cascade.md` §2).

Record `global_file` and the entry files in the local file
(`references/state.md`).

## 2. Convert a vendor-named global file to `AGENTS.md`

Explain in two sentences: `AGENTS.md` is the name most tools now read;
there's no shared user-level path, so each tool keeps its own entry file
pointing at one `AGENTS.md`. Then, on yes:

1. Create `<folder>/AGENTS.md` (folder from §3) with the file's content,
   unchanged.
2. Replace the entry file's content with the pointer. Claude Code:
   `~/.claude/CLAUDE.md` becomes
   ```markdown
   @~/Code/agents-global/AGENTS.md
   ```
   (an import, not a symlink: an import works everywhere, while the
   Edit/Write tools refuse to write through a symlink, Cowork sessions skip a
   symlinked user file, and Windows often can't make one. An entry file that
   is *already* a symlink is fine: leave it, and treat its target as the
   global file.)
   Keep any Claude-only lines below the import if the user wants them.
3. Check it live (§4) before saying it's done.

On no: add `convert-global` to `declined`; don't offer again unless asked.

## 3. Versioned?

```bash
real=$(realpath "<global_file>")
dir=$(dirname "$real")
git -C "$dir" rev-parse --show-toplevel 2>/dev/null &&
  git -C "$dir" ls-files --error-unmatch "$real"
```

Tracked → note the repo and its remote (`git -C "$dir" remote -v`); done.
Not tracked → one sentence on why ("so every change to your global rules can
be reviewed and undone; I'll ask before each commit"), then ask:

1. **A dedicated repo (Recommended)**: the user names a folder (suggest
   `~/Code/agents-global`); `git init`; the global file lives there as
   `AGENTS.md` (this is the conversion in §2, if accepted) or under its
   current name; entry files point to it (§2 step 2).
2. **An existing dotfiles repo**: the same, in the folder the user gives.
3. **Track it where it is**: `git init` in its folder with a whitelist
   `.gitignore`, because that folder (e.g. `~/.claude`) holds history,
   sessions and settings that must never be committed:
   ```gitignore
   /*
   !/.gitignore
   !/CLAUDE.md
   !/.teach-agents.yml
   ```

Before the first push to any remote, check its visibility
(`gh repo view <remote> --json visibility -q .visibility` for GitHub; ask
otherwise). If it's public, warn that the global file may hold private details
(your preferences, tools, sometimes names); recommend a private repository. The
state file names no projects, so it adds nothing private. Push to a public one only after a
clear yes.

Then: create the state next to the global file (`housekeeping.last_run`
today), record the global file's new place in the local file, and first
commit the file as it was before any edit (`chore: Track global agent rules`); ask about a remote
(none / existing URL / new private repo via `gh repo create <name> --private
--source <dir>`), creating or pushing only on an explicit yes.

Pointing an entry file at a versioned file isn't "moving the global path":
each tool still loads the path it always did.

## 4. Check that entry files still load

After creating or changing any entry file, set `entry_check: pending` in the
local file and tell the user in one line: "I'll confirm this loads at the
start of your next session." That check is free:

- **Next run, in a new session**: look at your own instructions. Is the
  global file's first heading there? Yes → remove `entry_check`; say nothing.
  No → say so, show the entry file's content, and offer to put the previous
  content back (it's in git, or in the diff you showed). This checks the
  tool the skill is running in; another tool's entry file is checked the
  first time the skill runs there.
- **Now, if the user wants certainty**: offer a live probe and name its cost
  ("a fresh session, about 50k tokens"). On yes, from the user's home folder:
  `claude -p "Without using tools, quote the first heading of your user-level instructions, nothing else."`
  A wrong heading is a failure: offer to undo. No answer, an error or a
  login prompt is *not* a failure of the entry file: say the check couldn't
  run, keep the change, leave `entry_check: pending`.
- Skip the probe when `TEACH_AGENTS_HOME` is set: the tools load the real
  home folder's files, not the test home's. Say "Live check skipped (test
  home)".
- Codex: only point `~/.codex/AGENTS.md` at the global file by symlink if a
  live check (`codex exec "…same question…"`) returns the heading through the
  symlink. If it doesn't, or Codex can't be run, leave Codex's file alone and
  say so.

## 5. Commit question (after any change to the global file or the state)

`<file>` is the global file's own name (`AGENTS.md`, or `CLAUDE.md` if the
user kept that name), relative to its repository.

1. `git -C <repo> status --short -- <file> .teach-agents.yml`, plus `rules`
   when that folder exists beside the global file (this shows new, untracked
   files too; `diff --stat` wouldn't). In a repository with other files, such
   as dotfiles, never show or touch anything else.
2. Propose a message in the user's own commit style (read their commit rules
   in the global file; otherwise a plain conventional `docs:` message; no AI
   attribution unless their rules ask for it).
3. Ask: Commit / Commit and push / Don't commit. With `commit: always`, commit
   and say so; never push unasked.
4. Commit only those files, adding them first, because a path git doesn't
   know yet can't be committed by name:
   `git -C <repo> add -- <file> .teach-agents.yml && git -C <repo> commit -m "…" -- <file> .teach-agents.yml`.
   When `rules/` or `rule-tests.yml` exists beside the global file, add and
   commit it too (`-- <file> .teach-agents.yml rules rule-tests.yml`, naming
   only what exists).

The state changes only when a mode finishes, so this question comes with real
work, not weekly. The local file is never part of it.

Project files are never committed by this skill unless the user asks.

## 6. Housekeeping interval

Asked at the end of the first interview, right after when to interview again
(`interview.md` §9), or whenever the user wants to change it: every 14 / 30
(Recommended) / 90 days / only when I ask (`interval_days: never`). Write it to
the state; confirm the next date.
