#!/usr/bin/env bash
# Tests for scripts/cascade.sh. Builds scratch homes and projects; touches
# nothing outside a temp folder and uses no network. Run: bash tests/cascade.test.sh
set -u
SCRIPT=$(cd "$(dirname "$0")/.." && pwd)/scripts/cascade.sh
T=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
TODAY=$(date +%F)

# Hermetic: no real Codex home, managed settings, git config or Claude Code.
unset CODEX_HOME CLAUDE_CONFIG_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export TEACH_AGENTS_MANAGED_DIR=$T/managed
mkdir -p "$T/bin"
fake_claude() { printf '#!/bin/sh\necho "%s (Claude Code)"\n' "$1" > "$T/bin/claude"; chmod +x "$T/bin/claude"; }
fake_claude 2.1.339
export PATH=$T/bin:$PATH

fresh() {
  rm -rf "$T/home" "$T/w"
  mkdir -p "$T/home/.claude" "$T/home/.config/teach-agents" "$T/w/p"
  git -C "$T/w/p" init -q
  echo "docs_attempted: $TODAY" > "$T/home/.config/teach-agents/local.yml"
}
# Nothing is staged: untracked files must be seen too.
raw() { (cd "$T/w/p" && TEACH_AGENTS_HOME=$T/home bash "$SCRIPT" "$@"); }
run() { raw "$@" | grep -v '^status '; }
expect() {   # expect <name> <pattern|EMPTY> <output>
  local name=$1 want=$2 got=$3
  if { [ "$want" = EMPTY ] && [ -z "$got" ]; } || { [ "$want" != EMPTY ] && grep -qE "$want" <<<"$got"; }; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1)); printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$name" "$want" "$got"
  fi
}
big() { awk -v n="$2" 'BEGIN { for (i = 0; i < n; i++) printf "xxxxxxxxx\n" }' > "$1"; }

# --- Status line and the global file ---
fresh; echo '# g' > "$T/home/.claude/CLAUDE.md"; echo r > "$T/w/p/AGENTS.md"
out=$(raw)
expect "status line, entry file is the global file" "^status global=~/.claude/CLAUDE.md state=missing local=ok$" "$out"
expect "clean project prints only the status line" EMPTY "$(grep -v '^status ' <<<"$out")"

fresh; rm "$T/home/.config/teach-agents/local.yml"
expect "first run: no local file, no global file, no fetch" "^status global=none state=missing local=missing$" "$(raw)"
expect "first run prints nothing else" EMPTY "$(run)"

fresh; mkdir -p "$T/home/repo"; echo '# g' > "$T/home/repo/AGENTS.md"; echo '@~/repo/AGENTS.md' > "$T/home/.claude/CLAUDE.md"
touch "$T/home/repo/.teach-agents.yml"
expect "a sole import is the global file; state found beside it" "^status global=~/repo/AGENTS.md state=ok local=ok$" "$(raw)"
expect "imported global file is reached" EMPTY "$(run)"

fresh; mkdir -p "$T/home/repo"; echo '# g' > "$T/home/repo/AGENTS.md"; ln -s "$T/home/repo/AGENTS.md" "$T/home/.claude/CLAUDE.md"
if [ -L "$T/home/.claude/CLAUDE.md" ]; then   # Git Bash copies unless native symlinks are on
  expect "symlinked entry: its target is the global file" "^status global=~/repo/AGENTS.md " "$(raw)"
  expect "symlinked entry: no finding, not an orphan" EMPTY "$(run)"
fi

fresh; echo '# g' > "$T/home/.claude/CLAUDE.md"
echo 'global_file: ~/elsewhere/AGENTS.md' >> "$T/home/.config/teach-agents/local.yml"
mkdir -p "$T/home/elsewhere"; echo '# e' > "$T/home/elsewhere/AGENTS.md"
out=$(raw)
expect "local file names the global file" "^status global=~/elsewhere/AGENTS.md " "$out"
expect "global file no tool reaches" "^finding orphan-global ~/elsewhere/AGENTS.md$" "$out"
expect "--global without a value doesn't abort" "^status " "$(raw --global)"

# --- Project: shadowing ---
fresh; echo '# g' > "$T/home/.claude/CLAUDE.md"; echo r > "$T/w/p/AGENTS.md"; echo '# parent' > "$T/w/CLAUDE.md"
expect "parent CLAUDE.md shadows AGENTS.md" "^finding shadowed-agents-md AGENTS.md .*/w/CLAUDE.md$" "$(run)"
echo '@p/AGENTS.md' >> "$T/w/CLAUDE.md"
expect "import from the parent un-shadows it" EMPTY "$(run)"

fresh; echo r > "$T/w/p/AGENTS.md"; echo c > "$T/w/p/CLAUDE.md"
expect "untracked AGENTS.md next to CLAUDE.md is seen" "^finding shadowed-agents-md AGENTS.md CLAUDE.md$" "$(run)"

for stub in '@AGENTS.md' '@./AGENTS.md' 'See @AGENTS.md for the rules.' '(@AGENTS.md)'; do
  fresh; echo r > "$T/w/p/AGENTS.md"; echo "$stub" > "$T/w/p/CLAUDE.md"
  expect "import form: $stub" EMPTY "$(run)"
done
fresh; echo r > "$T/w/p/AGENTS.md"; printf '# Rules\r\n@AGENTS.md\r\n' > "$T/w/p/CLAUDE.md"
expect "CRLF stub (Git for Windows default)" EMPTY "$(run)"
fresh; echo r > "$T/w/p/AGENTS.md"; ln -s AGENTS.md "$T/w/p/CLAUDE.md"
[ -L "$T/w/p/CLAUDE.md" ] && expect "CLAUDE.md symlinked to AGENTS.md" EMPTY "$(run)"
fresh; echo r > "$T/w/p/AGENTS.md"; mkdir "$T/w/p/docs"; echo '@docs/a.md' > "$T/w/p/CLAUDE.md"; echo '@../AGENTS.md' > "$T/w/p/docs/a.md"
expect "import through a second file" EMPTY "$(run)"
fresh; echo r > "$T/w/p/AGENTS.md"; echo '@h1.md' > "$T/w/p/CLAUDE.md"
for i in 1 2 3 4; do echo "@h$((i + 1)).md" > "$T/w/p/h$i.md"; done; echo '@AGENTS.md' > "$T/w/p/h4.md"
expect "an import five hops away isn't loaded" "^finding shadowed-agents-md AGENTS.md CLAUDE.md$" "$(run)"
fresh; echo r > "$T/w/p/AGENTS.md"; printf '```\n@AGENTS.md\n```\nUse `@AGENTS.md` here.\n' > "$T/w/p/CLAUDE.md"
expect "import inside a fence or a code span is inert" "^finding shadowed-agents-md " "$(run)"
fresh; echo r > "$T/w/p/NOT_AGENTS.md"; echo r > "$T/w/p/AGENTS.md"
expect "only files named exactly AGENTS.md count" EMPTY "$(run)"
fresh; mkdir "$T/w/p/.claude"; echo r > "$T/w/p/.claude/AGENTS.md"; echo c > "$T/w/p/CLAUDE.md"
expect ".claude/AGENTS.md belongs to its parent folder" "^finding shadowed-agents-md .claude/AGENTS.md CLAUDE.md$" "$(run)"

fresh; mkdir -p "$T/w/p/sub"; echo a > "$T/w/p/sub/AGENTS.md"; echo c > "$T/w/p/sub/CLAUDE.md"
expect "subfolder shadow" "^finding shadowed-agents-md sub/AGENTS.md sub/CLAUDE.md$" "$(run)"
echo '{"pluginConfigs":{"cc-plugin-agents-md@builtin":{"options":{"instructionFiles":"claude-md-and-agents-md"}}}}' > "$T/home/.claude/settings.json"
expect "both-files mode double-loads" "^finding double-load sub/AGENTS.md" "$(run)"
echo '{"pluginConfigs":{"cc-plugin-agents-md@builtin":{"options":{"instructionFiles":"claude-md"}}}}' > "$T/home/.claude/settings.json"
expect "claude-md mode disables AGENTS.md" "^finding agents-md-disabled " "$(run)"
fresh; echo r > "$T/w/p/AGENTS.md"; fake_claude 2.1.200
expect "Claude Code before 2.1.277" "^finding agents-md-unsupported AGENTS.md$" "$(run)"
fake_claude 2.1.339

fresh; echo r > "$T/w/p/AGENTS.md"
echo '{"enabledPlugins":{"cc-plugin-agents-md@builtin": false}}' > "$T/home/.claude/settings.json"
expect "the built-in plugin switched off" "^finding agents-md-disabled AGENTS.md$" "$(run)"
echo '{"claudeMdExcludes":["**/AGENTS.md"]}' > "$T/home/.claude/settings.json"
expect "claudeMdExcludes is set" "^finding excludes-set ~/.claude/settings.json$" "$(run)"
rm "$T/w/p/AGENTS.md"
expect "claudeMdExcludes with no agents files here: nothing to say" EMPTY "$(run)"
fresh; echo '# g' > "$T/home/.claude/CLAUDE.md"
expect "CLAUDE_CONFIG_DIR points elsewhere" "^finding config-dir-set $T/elsewhere$" "$(CLAUDE_CONFIG_DIR=$T/elsewhere run)"

# --- Imports ---
fresh; printf 'Types come from @types/node, ask @someone.\n@~/gone.md\n' > "$T/home/.claude/CLAUDE.md"
out=$(run)
expect "broken import" "^finding broken-import ~/.claude/CLAUDE.md ~/gone.md$" "$out"
expect "a package name or a mention isn't a broken import" EMPTY "$(grep -E 'types/node|someone' <<<"$out")"

fresh; echo '# g' > "$T/home/.claude/CLAUDE.md"; mkdir -p "$T/home/.config/agents"; echo x > "$T/home/.config/agents/AGENTS.md"
expect "~/.config/agents/AGENTS.md isn't loaded" "^finding unloaded-global ~/.config/agents/AGENTS.md$" "$(run)"
fresh; echo '# g' > "$T/home/.claude/CLAUDE.md"; echo x > "$T/home/.claude/AGENTS.md"
expect "~/.claude/AGENTS.md: no claim until probe P1 is recorded" EMPTY "$(run)"

fresh; echo '# claude' > "$T/home/.claude/CLAUDE.md"; mkdir -p "$T/home/.codex"; echo '# codex' > "$T/home/.codex/AGENTS.md"
expect "two separate global files" "^finding split-global " "$(run)"

# --- Choices the user made ---
fresh; echo r > "$T/w/p/AGENTS.md"; echo c > "$T/w/p/CLAUDE.md"
printf 'acknowledged:\n  - shadowed-agents-md AGENTS.md CLAUDE.md\n' > "$T/w/p/.git/teach-agents.yml"
expect "an acknowledged finding is silent" EMPTY "$(run)"
[ -z "$(git -C "$T/w/p" status --short -- .git 2>/dev/null)" ] && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL project state shows in git status"; }
echo '@AGENTS.md' > "$T/w/p/CLAUDE.md"
expect "it's reported as stale once it stops occurring" "^stale-ack shadowed-agents-md AGENTS.md CLAUDE.md$" "$(run)"

fresh; echo c > "$T/w/p/CLAUDE.md"
expect "vendor-only project gets a conversion offer" "^offer convert-project CLAUDE.md$" "$(run)"
echo 'convert_declined: true' > "$T/w/p/.git/teach-agents.yml"
expect "a declined conversion is silent" EMPTY "$(run)"

fresh; mkdir -p "$T/home/repo"; echo '# g' > "$T/home/repo/AGENTS.md"; echo '@~/repo/AGENTS.md' > "$T/home/.claude/CLAUDE.md"; echo r > "$T/w/p/AGENTS.md"
printf 'cascade:\n  overrides:\n    - rule: R1\n      behaviour: "x"\n' > "$T/home/repo/.teach-agents.yml"
out=$(run)
expect "overrides are announced" "^overrides present$" "$out"
expect "and the inventory comes with them" "^file loaded AGENTS.md$" "$out"
rm "$T/home/repo/.teach-agents.yml"
expect "--all lists what loads" "^file loaded ~/repo/AGENTS.md$" "$(run --all)"

# --- Size ---
fresh; mkdir -p "$T/w/p/sub"; big "$T/w/p/sub/CLAUDE.md" 4100
expect "subfolder CLAUDE.md over 40,000 characters is cut off" "^finding cut-off sub/CLAUDE.md 41000$" "$(run)"
fresh; mkdir -p "$T/w/p/sub"; echo a > "$T/w/p/sub/AGENTS.md"; big "$T/w/p/sub/CLAUDE.local.md" 4100; echo 'CLAUDE.local.md' > "$T/w/p/.gitignore"
expect "a gitignored CLAUDE.local.md beside an agents file is measured" "^finding cut-off sub/CLAUDE.local.md 41000$" "$(run)"
fresh; big "$T/w/p/CLAUDE.md" 4100
expect "root CLAUDE.md loads at startup, not cut off" EMPTY "$(run | grep '^finding')"

# --- Codex ---
fresh; mkdir -p "$T/home/.codex"; echo base > "$T/w/p/AGENTS.md"; echo override > "$T/w/p/AGENTS.override.md"
expect "Codex override shadows AGENTS.md" "^finding codex-override AGENTS.md AGENTS.override.md$" "$(run)"
fresh; mkdir -p "$T/home/.codex"; big "$T/w/p/AGENTS.md" 3300
expect "Codex cuts off past 32 KiB" "^finding codex-cut-off AGENTS.md 33000 32768$" "$(run)"
echo 'project_doc_max_bytes = 65536' > "$T/home/.codex/config.toml"
expect "a raised Codex limit is respected" EMPTY "$(run | grep codex-cut-off)"
if ! command -v codex >/dev/null 2>&1; then
  fresh; big "$T/w/p/AGENTS.md" 3300
  expect "no Codex installed or configured: no Codex findings" EMPTY "$(run | grep codex)"
fi
fresh; rm -rf "$T/home/.claude"; rm "$T/bin/claude"; mkdir -p "$T/home/.codex"; echo r > "$T/w/p/AGENTS.md"; echo c > "$T/w/p/CLAUDE.md"
if ! command -v claude >/dev/null 2>&1; then
  expect "no Claude Code installed or configured: no Claude findings" EMPTY "$(run | grep '^finding')"
fi
fake_claude 2.1.339

# --- Docs drift (a local file stands in for the docs page) ---
docs() { printf '## CLAUDE.md files\n%s\n## AGENTS.md\nb\n## Auto memory\nc\n' "$1" > "$T/docs.md"; }
drift() { (cd "$T/w/p" && TEACH_AGENTS_HOME=$T/home TEACH_AGENTS_DOCS_URL="file://$T/docs.md" bash "$SCRIPT" "$@") | grep '^docs'; }
fresh; docs a
expect "checked today: no fetch" EMPTY "$(drift)"
echo 'docs_attempted: 2020-01-01' > "$T/home/.config/teach-agents/local.yml"
out=$(drift)
expect "a week old: fetched, and the sections differ" "^docs changed [0-9a-f]{16}$" "$out"
echo "docs_seen: ${out##* }" >> "$T/home/.config/teach-agents/local.yml"
expect "a hash already looked at counts as unchanged" "^docs unchanged " "$(drift)"
docs a2
expect "a new edit is a change again" "^docs changed [0-9a-f]{16}$" "$(drift)"
printf '## Something else\n' > "$T/docs.md"
expect "a renamed heading is a change, not offline" "^docs changed missing-section$" "$(drift)"
rm "$T/docs.md"
expect "unreachable page" "^docs offline$" "$(drift)"
expect "--no-docs never fetches" EMPTY "$(drift --no-docs)"

# --- Places that aren't projects ---
watchdog() {   # watchdog <name> <dir> <unwanted pattern>: runs there, gives up after 10 s
  (cd "$2" && TEACH_AGENTS_HOME=$T/home bash "$SCRIPT" > "$T/wd.out" 2>&1) & local pid=$!
  for _ in $(seq 1 100); do kill -0 $pid 2>/dev/null || break; sleep 0.1; done
  if kill -0 $pid 2>/dev/null; then kill $pid; echo hung > "$T/wd.out"; fi
  expect "$1" EMPTY "$(grep -E "hung|$3" "$T/wd.out")"
}
fresh; mkdir -p "$T/w/p/a/b"; echo r > "$T/w/p/AGENTS.md"
watchdog "runs from a subfolder and terminates" "$T/w/p/a/b" '^finding'
fresh; mkdir -p "$T/home/proj"; echo r > "$T/home/proj/AGENTS.md"; echo c > "$T/home/proj/CLAUDE.md"
watchdog "the home folder isn't a project: nothing below it is searched" "$T/home" 'shadowed|^offer'
fresh; rm -rf "$T/w/p/.git"; mkdir -p "$T/w/p/sub/node_modules/x"; echo r > "$T/w/p/sub/AGENTS.md"; echo c > "$T/w/p/sub/CLAUDE.md"; echo r > "$T/w/p/sub/node_modules/x/AGENTS.md"
out=$(run)
expect "outside git: a shallow search still finds agents files" "^finding shadowed-agents-md sub/AGENTS.md sub/CLAUDE.md$" "$out"
expect "outside git: node_modules is skipped" EMPTY "$(grep node_modules <<<"$out")"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
