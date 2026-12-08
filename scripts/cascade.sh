#!/usr/bin/env bash
# cascade.sh: which agents files does each tool actually load here?
# Part of the teach-agents skill. Read-only: never writes anything.
#
# Usage: cascade.sh [--global <path>] [--docs | --no-docs] [--all]
#   --global <path>  use this global file instead of the one in the local file
#   --docs           check the docs for drift now (default: when the last
#                    attempt in the local file is a week old or missing)
#   --no-docs        never fetch
#   --all            also list every file found and whether it loads (check mode)
#
# Output, one item per line. The first line is always printed:
#   status global=<path|none> state=<ok|missing> local=<ok|missing>
# The rest only when there is something to say:
#   finding <kind> <path> [<path>] [<number>…]   (kinds: references/cascade.md §2)
#   stale-ack <kind> <path> [<path>]   an acknowledged finding that no longer occurs
#   offer convert-project <path>       a project with CLAUDE.md and no AGENTS.md
#   overrides present                  the state holds corrected rules: re-judge
#   file <loaded|ignored> <path>       with --all, or with overrides
#   fact <key> <value>                 alongside any of the above
#   docs unchanged|changed <hash> | docs changed missing-section | docs offline
# Paths are shortened: relative to the project root, or ~/… under the home folder.
# Exit 0 always; the skill reads the lines, not the status.

set -u

# Claude Code rules below verified on 2.1.339, 2026-12-07, against
# https://code.claude.com/docs/en/memory (sections "## CLAUDE.md files" and
# "## AGENTS.md", hashed together, trailing blank lines dropped) and
# https://code.claude.com/docs/en/managed-settings. Codex rules from
# https://developers.openai.com/codex/guides/agents-md (not live-tested, and not
# checked for drift). Runs under bash 3.2+ on macOS, Linux and Git Bash on Windows.
VERIFIED_DOCS_HASH=de64af5d784df8d7
DOCS_URL=${TEACH_AGENTS_DOCS_URL:-https://code.claude.com/docs/en/memory.md}
MIN_AGENTS_MD_VERSION=2.1.277
ON_DEMAND_CHAR_LIMIT=40000      # Claude Code, 200K context; 1M context allows more
SKIP_BYTES=$((4 * 1024 * 1024)) # Claude Code skips files over 4 MiB
CODEX_DEFAULT_MAX_BYTES=32768   # Codex project_doc_max_bytes default

# Results of the pre-flight probes (plan Phase 3.0). A finding is printed only
# for a result of "ignored"; "unknown" and "loaded" print nothing.
P1_HOME_AGENTS_MD=unknown       # ~/.claude/AGENTS.md: loaded | ignored | unknown
P2_SYMLINKED_ENTRY=loaded       # a symlinked ~/.claude/CLAUDE.md: loaded | ignored

H=${TEACH_AGENTS_HOME:-$HOME}
GLOBAL="" DOCS=auto ALL=0
while [ $# -gt 0 ]; do
  case $1 in
    --global) GLOBAL=${2:-}; shift; [ $# -gt 0 ] && shift ;;
    --docs) DOCS=force; shift ;;
    --no-docs) DOCS=off; shift ;;
    --all) ALL=1; shift ;;
    *) shift ;;
  esac
done

short_hash() { if command -v shasum >/dev/null 2>&1; then shasum -a 256; else sha256sum; fi | cut -c1-16; }

# Canonical path: symlinks followed, in this shell's form (Git Bash: /c/Users/…).
# A path that doesn't exist comes back as it went in.
real() {
  local p=$1 d b n=0
  while [ -L "$p" ] && [ $n -lt 10 ]; do
    d=$(cd "$(dirname "$p")" 2>/dev/null && pwd -P) || break
    b=$(readlink "$p")
    case $b in /*) p=$b ;; *) p=${d%/}/$b ;; esac
    n=$((n + 1))
  done
  if [ -d "$p" ]; then (cd "$p" && pwd -P)
  elif d=$(cd "$(dirname "$p")" 2>/dev/null && pwd -P); then echo "${d%/}/$(basename "$p")"
  else echo "$p"
  fi
}
H=$(real "$H")
REAL_HOME=$(real "$HOME")
expand() { case $1 in "~/"*) echo "$H/${1#\~/}" ;; *) echo "$1" ;; esac; }

# A top-level `key: value` of a state file (comment and quotes removed).
yaml_get() {
  [ -f "$1" ] || return 0
  sed -n "s/^$2:[[:space:]]*//p" "$1" | head -1 | tr -d '\r' | sed 's/[[:space:]]*#.*$//; s/^"\(.*\)"$/\1/'
}
# The entries of a state file's top-level `acknowledged:` list.
read_acks() {
  [ -f "$1" ] || return 0
  awk '{ sub(/\r$/, "") }
       /^acknowledged:/ { f = 1; next }
       f && /^  - / { sub(/^  - /, ""); gsub(/^"|"$/, ""); print; next }
       f && !/^[[:space:]]*(#|$)/ { f = 0 }' "$1"
}

# @imports of one file, one resolved path per line: anywhere on a line, outside
# code fences and code spans, CR removed, trailing punctuation dropped.
imports() {
  local file=$1 dir
  [ -f "$file" ] || return 0
  dir=$(dirname "$(real "$file")")
  awk '{ sub(/\r$/, "") }
       /^[[:space:]]*```/ { f = !f; next }
       f { next }
       { gsub(/`[^`]*`/, "")
         while (match($0, /(^|[[:space:](])@[^[:space:]`)]+/)) {
           t = substr($0, RSTART, RLENGTH); $0 = substr($0, RSTART + RLENGTH)
           sub(/^[[:space:](]*@/, "", t); sub(/[.,;:]+$/, "", t)
           if (t != "") print t
         } }' "$file" |
    while IFS= read -r p; do
      case $p in
        "~/"*) echo "$H/${p#\~/}" ;;
        /*) echo "$p" ;;
        *) echo "$dir/$p" ;;
      esac
    done
}
# Every existing file reached from $1 through imports, up to four hops; canonical.
closure() {
  local frontier=$1 next seen="" hop=0 f t
  while [ -n "$frontier" ] && [ $hop -lt 4 ]; do
    next=""
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      while IFS= read -r t; do
        [ -f "$t" ] || continue
        t=$(real "$t")
        case "
$seen
" in *"
$t
"*) continue ;; esac
        seen="$seen
$t"
        next="$next
$t"
      done < <(imports "$f")
    done <<<"$frontier"
    frontier=$next
    hop=$((hop + 1))
  done
  printf '%s\n' "$seen"
}
# Does reading $1 also load $2? (the same file through a symlink, or an import)
loads() {
  [ -e "$1" ] && [ -e "$2" ] || return 1
  local t
  t=$(real "$2")
  [ "$(real "$1")" = "$t" ] || closure "$1" | grep -qxF "$t"
}
# An import that names a file (it has an extension) that doesn't exist.
# `@types/node` or `@someone` in prose isn't reported.
broken_imports() {
  local t
  while IFS= read -r t; do
    case $(basename "$t") in *.*) [ -e "$t" ] || echo "$t" ;; esac
  done < <(imports "$1")
}

# --- Where things are ---
LOCAL="$H/.config/teach-agents/local.yml"
entry="$H/.claude/CLAUDE.md"
codex_home=${CODEX_HOME:-$H/.codex}
codex="$codex_home/AGENTS.md"
claude_present=0
{ command -v claude >/dev/null 2>&1 || [ -d "$H/.claude" ]; } && claude_present=1
codex_present=0
{ command -v codex >/dev/null 2>&1 || [ -d "$codex_home" ]; } && codex_present=1

# The global file: the argument, else the local file, else a fixed rule:
# the entry file's target if it is a symlink; its one import if it holds
# nothing else; the entry file itself; Codex's file.
own() { awk '{ sub(/\r$/, "") } /^[[:space:]]*@[^[:space:]]+[[:space:]]*$/ { next } NF { n++ } END { print n + 0 }' "$1"; }
g=""
if [ -n "$GLOBAL" ]; then g=$(expand "$GLOBAL")
elif [ -n "$(yaml_get "$LOCAL" global_file)" ]; then g=$(expand "$(yaml_get "$LOCAL" global_file)")
elif [ -L "$entry" ] && [ -f "$entry" ]; then g=$(real "$entry")
elif [ -f "$entry" ]; then
  only=$(imports "$entry")
  if [ "$(own "$entry")" -eq 0 ] && [ -n "$only" ] && [ "$(printf '%s\n' "$only" | grep -c .)" -eq 1 ] && [ -f "$only" ]; then g=$(real "$only")
  else g=$entry
  fi
elif [ -f "$codex" ]; then g=$(real "$codex")
fi
vstate=""
[ -n "$g" ] && vstate="$(dirname "$g")/.teach-agents.yml"

# The project: the git root, else the working folder. The home folder, a folder
# above it, and / aren't projects: nothing below them is searched.
if top=$(git rev-parse --show-toplevel 2>/dev/null); then in_git=1; else in_git=0; top=$(pwd); fi
root=$(real "$top")
is_project=1
case "$H/" in "${root%/}/"*) is_project=0 ;; esac
case "$REAL_HOME/" in "${root%/}/"*) is_project=0 ;; esac
pstate=""
if [ $is_project = 1 ] && [ $in_git = 1 ]; then
  gc=$(git rev-parse --git-common-dir 2>/dev/null) && pstate="$(real "$gc")/teach-agents.yml"
fi

short() {
  if [ $is_project = 1 ]; then case $1 in "$root"/*) echo "${1#"$root"/}"; return ;; esac; fi
  case $1 in "$H"/*) echo "~/${1#"$H"/}" ;; *) echo "$1" ;; esac
}

# --- Findings, minus the ones the user chose to leave ---
acks=$( { [ -n "$vstate" ] && read_acks "$vstate"; [ -n "$pstate" ] && read_acks "$pstate"; } 2>/dev/null)
out=() used="" ignored=""
emit() {   # emit <kind> <path> [<path>] [-- <number>…]
  local kind=$1 key extra=""
  shift
  key=$kind
  while [ $# -gt 0 ]; do
    if [ "$1" = -- ]; then shift; extra=" $*"; break; fi
    key="$key $(short "$1")"
    shift
  done
  if [ -n "$acks" ] && grep -qxF "$key" <<<"$acks"; then
    used="$used
$key"
  else
    out+=("finding $key$extra")
  fi
}

# --- Settings and version (Claude Code) ---
version=$(claude --version 2>/dev/null | awk '{print $1}')
case $(uname -s) in
  Darwin) managed_dir="/Library/Application Support/ClaudeCode" ;;
  MINGW*|MSYS*|CYGWIN*) managed_dir="/c/Program Files/ClaudeCode" ;;
  *) managed_dir="/etc/claude-code" ;;
esac
managed_dir=${TEACH_AGENTS_MANAGED_DIR:-$managed_dir}   # for the tests
mode="" mode_source=default
for f in "$H/.claude/settings.json" "$managed_dir"/managed-settings.d/*.json "$managed_dir/managed-settings.json"; do
  [ -f "$f" ] || continue
  m=$(grep -o '"instructionFiles"[[:space:]]*:[[:space:]]*"[^"]*"' "$f" | sed 's/.*"\([^"]*\)"$/\1/' | tail -1)
  [ -n "$m" ] && { mode=$m; mode_source=$f; }   # later files (managed) win
done
mode=${mode:-claude-md-or-agents-md}
# The built-in plugin that reads AGENTS.md, switched off with /plugin (as far
# as the user's settings file shows it).
if grep -qE '"(cc-plugin-)?agents-md@builtin"[[:space:]]*:[[:space:]]*false' "$H/.claude/settings.json" 2>/dev/null; then
  mode=claude-md; mode_source="plugin switched off in $H/.claude/settings.json"
fi
# MDM profiles, the Windows registry and server-managed settings can also set
# the mode; a script can't read them. mode_source=default says so.

old_version=0
if [ -n "$version" ] && [ "$(printf '%s\n%s\n' "$version" "$MIN_AGENTS_MD_VERSION" | sort -V | head -1)" != "$MIN_AGENTS_MD_VERSION" ]; then
  old_version=1
fi

# --- Global level ---
if [ $claude_present = 1 ]; then
  # Claude Code keeps its user-level files elsewhere: this check looked in ~/.claude.
  [ -n "${CLAUDE_CONFIG_DIR:-}" ] && [ "$(real "$CLAUDE_CONFIG_DIR")" != "$H/.claude" ] && emit config-dir-set "$CLAUDE_CONFIG_DIR"
  [ -L "$entry" ] && [ "$P2_SYMLINKED_ENTRY" = ignored ] && emit symlinked-entry "$entry"

  f="$H/.config/agents/AGENTS.md"
  [ -f "$f" ] && ! loads "$entry" "$f" && emit unloaded-global "$f"
  f="$H/.claude/AGENTS.md"
  [ -f "$f" ] && [ "$P1_HOME_AGENTS_MD" = ignored ] && ! loads "$entry" "$f" && emit unloaded-global "$f"

  while IFS= read -r t; do [ -n "$t" ] && emit broken-import "$entry" "$t"; done < <(broken_imports "$entry")
fi

if [ -f "$entry" ] && [ -f "$codex" ] && ! loads "$entry" "$codex" && ! loads "$codex" "$entry"; then
  # Both hold their own rules (more than import lines)?
  [ "$(own "$entry")" -gt 0 ] && [ "$(own "$codex")" -gt 0 ] && emit split-global "$entry" "$codex"
fi

if [ -n "$g" ] && ! loads "$entry" "$g" && ! loads "$codex" "$g"; then
  emit orphan-global "$g"
fi

# --- Project level ---
# Tracked files and untracked ones that aren't ignored; outside git, a shallow search.
list() {
  if [ $in_git = 1 ]; then
    git -C "$root" ls-files -co --exclude-standard -- "$@" 2>/dev/null | sed "s|^|$root/|"
  fi
}
claude_files=() agents_files=() on_demand=()
if [ $is_project = 1 ]; then
  # CLAUDE files at the root or above (the user-level ~/.claude/CLAUDE.md doesn't count).
  d=$root
  while :; do
    for f in "$d/CLAUDE.md" "$d/.claude/CLAUDE.md" "$d/CLAUDE.local.md"; do
      [ -f "$f" ] || continue
      [ "$f" = "$REAL_HOME/.claude/CLAUDE.md" ] && continue
      [ "$f" = "$H/.claude/CLAUDE.md" ] && continue
      claude_files+=("$f")
    done
    [ "$(dirname "$d")" = "$d" ] && break   # reached the top (/ or a drive)
    d=$(dirname "$d")
  done

  # Every AGENTS.md in the project (the name exactly, at any depth).
  if [ $in_git = 1 ]; then
    while IFS= read -r f; do [ -n "$f" ] && agents_files+=("$f"); done < <(list 'AGENTS.md' '*/AGENTS.md')
  else
    while IFS= read -r f; do agents_files+=("$f"); done < <(find "$root" -maxdepth 4 \( -name node_modules -o -name vendor -o -name .git \) -prune -o -name AGENTS.md -print 2>/dev/null)
  fi
fi

if [ $claude_present = 1 ]; then
  for a in ${agents_files[@]+"${agents_files[@]}"}; do
    adir=$(dirname "$a")
    # <folder>/.claude/AGENTS.md belongs to <folder>.
    [ "$(basename "$adir")" = .claude ] && adir=$(dirname "$adir")
    case $mode in
      claude-md) emit agents-md-disabled "$a"; ignored="$ignored
$a"; continue ;;
      managed-only) ignored="$ignored
$a"; continue ;;
    esac
    [ $old_version = 1 ] && { emit agents-md-unsupported "$a"; ignored="$ignored
$a"; continue; }
    # CLAUDE files that apply to this AGENTS.md's folder: its own folder, or (for the root) the root and above.
    shadows=()
    for f in "$adir/CLAUDE.md" "$adir/.claude/CLAUDE.md" "$adir/CLAUDE.local.md"; do [ -f "$f" ] && shadows+=("$f"); done
    if [ "$adir" = "$root" ]; then shadows=(${claude_files[@]+"${claude_files[@]}"}); fi
    [ ${#shadows[@]} -eq 0 ] && continue
    imported=0
    for f in "${shadows[@]}"; do loads "$f" "$a" && imported=1; done
    [ $imported = 1 ] && continue
    if [ "$mode" = claude-md-and-agents-md ]; then
      emit double-load "$a" "${shadows[0]}"
    else
      emit shadowed-agents-md "$a" "${shadows[0]}"
      ignored="$ignored
$a"
    fi
  done
fi

# claudeMdExcludes can switch off any of the files above; the script doesn't
# evaluate its patterns, it says that some are set.
if [ $claude_present = 1 ] && [ $is_project = 1 ] && [ $(( ${#agents_files[@]} + ${#claude_files[@]} )) -gt 0 ]; then
  for f in "$H/.claude/settings.json" "$root/.claude/settings.json" "$root/.claude/settings.local.json"; do
    grep -q '"claudeMdExcludes"' "$f" 2>/dev/null && emit excludes-set "$f"
  done
fi

# --- Size ---
chars() { wc -m < "$1" | tr -d ' '; }
bytes() { wc -c < "$1" | tr -d ' '; }
# Files Claude Code loads on demand are cut off past the limit: subfolder
# CLAUDE.md / CLAUDE.local.md and .claude/rules files (project and user).
if [ $claude_present = 1 ]; then
  if [ $is_project = 1 ] && [ $in_git = 1 ]; then
    while IFS= read -r f; do
      case ${f#"$root"/} in .claude/CLAUDE.md) ;; */*) on_demand+=("$f") ;; esac   # not the root's own
    done < <(list '*/CLAUDE.md' '*/CLAUDE.local.md')
    while IFS= read -r f; do [ -n "$f" ] && on_demand+=("$f"); done < <(list '.claude/rules/*' '*/.claude/rules/*')
    # CLAUDE.local.md is normally gitignored, so git doesn't list it: look
    # beside every agents file found in a subfolder.
    for a in ${agents_files[@]+"${agents_files[@]}"} ${on_demand[@]+"${on_demand[@]}"}; do
      d=$(dirname "$a")
      [ "$d" != "$root" ] && [ -f "$d/CLAUDE.local.md" ] && on_demand+=("$d/CLAUDE.local.md")
    done
  fi
  for f in "$H"/.claude/rules/*.md; do [ -f "$f" ] && on_demand+=("$f"); done
  for f in $(printf '%s\n' ${on_demand[@]+"${on_demand[@]}"} | sort -u); do
    [ -f "$f" ] && [ "$(chars "$f")" -gt $ON_DEMAND_CHAR_LIMIT ] && emit cut-off "$f" -- "$(chars "$f")"
  done
  for f in "$entry" ${claude_files[@]+"${claude_files[@]}"} ${agents_files[@]+"${agents_files[@]}"}; do
    [ -f "$f" ] && [ "$(bytes "$f")" -gt $SKIP_BYTES ] && emit skipped-file "$f" -- "$(bytes "$f")"
  done
fi

# --- Codex (only if it's installed or configured) ---
if [ $codex_present = 1 ]; then
  # An AGENTS.override.md replaces AGENTS.md in the same folder (global too).
  dirs="$codex_home"
  [ $is_project = 1 ] && dirs="$dirs
$root
$(for a in ${agents_files[@]+"${agents_files[@]}"}; do dirname "$a"; done)"
  while IFS= read -r d; do
    [ -n "$d" ] && [ -s "$d/AGENTS.override.md" ] && [ -s "$d/AGENTS.md" ] && emit codex-override "$d/AGENTS.md" "$d/AGENTS.override.md"
  done < <(printf '%s\n' "$dirs" | sort -u)
  # Codex stops adding project files once they reach project_doc_max_bytes.
  max=$(grep -E '^[[:space:]]*project_doc_max_bytes[[:space:]]*=' "$codex_home/config.toml" 2>/dev/null | grep -oE '[0-9]+' | tail -1)
  max=${max:-$CODEX_DEFAULT_MAX_BYTES}
  if [ $is_project = 1 ]; then
    for f in "$root/AGENTS.override.md" "$root/AGENTS.md"; do
      [ -s "$f" ] || continue
      [ "$(bytes "$f")" -gt "$max" ] && emit codex-cut-off "$f" -- "$(bytes "$f")" "$max"
      break
    done
  fi
  for f in "$codex_home/AGENTS.override.md" "$codex_home/AGENTS.md"; do
    [ -s "$f" ] || continue
    [ "$(bytes "$f")" -gt "$max" ] && emit codex-cut-off "$f" -- "$(bytes "$f")" "$max"
    break
  done
fi

# Broken imports in project CLAUDE files.
if [ $claude_present = 1 ]; then
  for f in ${claude_files[@]+"${claude_files[@]}"}; do
    while IFS= read -r t; do [ -n "$t" ] && emit broken-import "$f" "$t"; done < <(broken_imports "$f")
  done
fi

# --- Acknowledged findings that no longer occur ---
while IFS= read -r k; do
  [ -n "$k" ] || continue
  grep -qxF "$k" <<<"$used" || out+=("stale-ack $k")
done <<<"$acks"

# --- A project with only a CLAUDE.md: conversion is offered once ---
if [ $is_project = 1 ] && [ -f "$root/CLAUDE.md" ] && [ ! -L "$root/CLAUDE.md" ] && [ ! -f "$root/AGENTS.md" ] &&
   [ "$(yaml_get "$pstate" convert_declined)" != true ]; then
  out+=("offer convert-project $(short "$root/CLAUDE.md")")
fi

# --- Overrides: corrected rules the script can't apply itself ---
overrides=0
[ -n "$vstate" ] && [ -f "$vstate" ] && grep -q '^    - rule:' "$vstate" && { overrides=1; out+=("overrides present"); }

# --- Docs drift: when asked, or when the last attempt is a week old ---
docs_line=""
if [ $DOCS = auto ] && [ -f "$LOCAL" ]; then
  last=$(yaml_get "$LOCAL" docs_attempted)
  week_ago=$(date -v-7d +%F 2>/dev/null || date -d '7 days ago' +%F 2>/dev/null)
  { [ -z "$last" ] || { [ -n "$week_ago" ] && [ ! "$last" \> "$week_ago" ]; }; } && DOCS=force
fi
if [ $DOCS = force ]; then
  page=$(curl -sfL --max-time 5 "$DOCS_URL" 2>/dev/null)
  if [ -z "$page" ]; then docs_line="docs offline"
  else
    sec=$(printf '%s\n' "$page" | awk '/^## /{f = ($0 == "## CLAUDE.md files" || $0 == "## AGENTS.md")} f')
    if [ "$(printf '%s\n' "$sec" | grep -c '^## ')" -ne 2 ]; then docs_line="docs changed missing-section"
    else
      h=$(printf '%s\n' "$sec" | short_hash)
      if [ "$h" = "$VERIFIED_DOCS_HASH" ] || [ "$h" = "$(yaml_get "$LOCAL" docs_seen)" ]; then docs_line="docs unchanged $h"
      else docs_line="docs changed $h"
      fi
    fi
  fi
fi

# --- Print ---
state=missing
[ -n "$vstate" ] && [ -f "$vstate" ] && state=ok
loc=missing
[ -f "$LOCAL" ] && loc=ok
echo "status global=$([ -n "$g" ] && short "$g" || echo none) state=$state local=$loc"

if [ ${#out[@]} -gt 0 ] || [ $ALL = 1 ]; then
  printf '%s\n' ${out[@]+"${out[@]}"}
  if [ $ALL = 1 ] || [ $overrides = 1 ]; then
    [ -f "$entry" ] && echo "file loaded $(short "$entry")"
    [ -n "$g" ] && [ "$g" != "$entry" ] && echo "file $(loads "$entry" "$g" && echo loaded || echo ignored) $(short "$g")"
    for f in ${claude_files[@]+"${claude_files[@]}"}; do echo "file loaded $(short "$f")"; done
    for f in ${agents_files[@]+"${agents_files[@]}"}; do
      if grep -qxF "$f" <<<"$ignored"; then echo "file ignored $(short "$f")"; else echo "file loaded $(short "$f")"; fi
    done
  fi
  echo "fact version ${version:-unknown}"
  echo "fact mode $mode"
  echo "fact mode-source $mode_source"
  if [ $is_project = 1 ]; then echo "fact root $root"; else echo "fact not-a-project $root"; fi
  if [ $is_project = 1 ]; then
    for f in .cursor/rules .cursorrules .github/copilot-instructions.md GEMINI.md .windsurfrules; do
      [ -e "$root/$f" ] && echo "fact other-tool-file $f"
    done
  fi
fi
[ -n "$docs_line" ] && echo "$docs_line"
exit 0
