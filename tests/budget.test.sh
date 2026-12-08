#!/usr/bin/env bash
# Tests for scripts/budget.sh. Run: bash tests/budget.test.sh
set -u
SCRIPT=$(cd "$(dirname "$0")/.." && pwd)/scripts/budget.sh
T=$(cd "$(mktemp -d)" && pwd -P); trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
pass=0 fail=0
expect() { if grep -qE "$2" <<<"$3"; then pass=$((pass + 1)); else fail=$((fail + 1)); printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$1" "$2" "$3"; fi; }

mkdir -p "$T/home/.claude" "$T/p"; git -C "$T/p" init -q
{ echo '# Rules'; echo '## Small'; echo 'one line'; echo '## Big'; awk 'BEGIN { for (i = 0; i < 100; i++) print "xxxxxxxxxxxxxxxxxxx" }'
  echo '```'; echo '## not a heading'; echo '```'; } > "$T/p/AGENTS.md"
echo '# g' > "$T/home/.claude/CLAUDE.md"
(cd "$T/p" && git add AGENTS.md && GIT_AUTHOR_DATE=2026-03-01T12:00:00 GIT_COMMITTER_DATE=2026-03-01T12:00:00 git -c user.name=t -c user.email=t@t commit -qm x)
out=$(cd "$T/p" && TEACH_AGENTS_HOME=$T/home bash "$SCRIPT")
expect "total counts both loaded files" '^total [0-9]+ 2$' "$out"
expect "the project file is listed with its lines" "^file [0-9]+ 107 $T/p/AGENTS.md$" "$out"
expect "largest section first, dated from git" "^section 5[0-9][0-9] 2026-03-01 $T/p/AGENTS.md :: Big$" "$(grep '^section' <<<"$out" | head -1)"
expect "a heading inside a fence isn't a section" '^0$' "$(grep -c 'not a heading' <<<"$out")"
expect "an untracked file has no date" "^section [0-9]+ - $T/x.md :: A$" "$(printf '## A\nb\n' > "$T/x.md"; bash "$SCRIPT" "$T/x.md")"
mkdir -p "$T/home/.claude/rules/php" "$T/p/.claude/rules"
printf -- '---\npaths:\n  - "**/*.php"\n---\nscoped\n' > "$T/home/.claude/rules/php/php.md"
echo 'always' > "$T/home/.claude/rules/always.md"; echo 'project rule' > "$T/p/.claude/rules/x.md"
out=$(cd "$T/p" && TEACH_AGENTS_HOME=$T/home bash "$SCRIPT")
expect "rules without paths count at launch" '^total [0-9]+ 4$' "$out"
expect "a path-scoped rule doesn't" '^0$' "$(grep -c 'php.md' <<<"$out")"
printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
