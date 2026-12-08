#!/usr/bin/env bash
# budget.sh: what the agents files cost in every session, and where it goes.
# Part of the teach-agents skill. Read-only: never writes anything.
#
# Usage: budget.sh [<file>…]
#   No arguments: every file cascade.sh reports as loaded here, plus the rules
#   files (.claude/rules, ~/.claude/rules) that have no `paths:` frontmatter.
# Output:
#   total <tokens> <files>
#   file <tokens> <lines> <path>
#   section <tokens> <last changed YYYY-MM-DD|-> <path> :: <heading>   (the 12 largest)
# Tokens are estimated as bytes / 4. "Last changed" is the newest line of the
# section in git; "-" when the file isn't tracked.
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
H=${TEACH_AGENTS_HOME:-$HOME}

files=()
if [ $# -gt 0 ]; then
  files=("$@")
else
  inv=$(bash "$DIR/cascade.sh" --all --no-docs)
  root=$(sed -n 's/^fact root //p' <<<"$inv")
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    case $p in "~/"*) p="$H/${p#\~/}" ;; /*) ;; *) p="$root/$p" ;; esac
    files+=("$p")
  done < <(sed -n 's/^file loaded //p' <<<"$inv")
  # Rules files without `paths:` frontmatter also load at launch; path-scoped
  # ones load only when a matching file is read, so they aren't counted.
  for d in "$H/.claude/rules" ${root:+"$root/.claude/rules"}; do
    [ -d "$d" ] || continue
    while IFS= read -r p; do
      awk 'NR == 1 && !/^---/ { exit 1 } NR > 1 && /^---/ { exit 1 } /^paths:/ { found = 1; exit 0 } END { if (!found) exit 1 }' "$p" || files+=("$p")
    done < <(find -L "$d" -name '*.md' 2>/dev/null)
  done
fi

total=0 n=0 rows="" sections=""
for f in ${files[@]+"${files[@]}"}; do
  [ -f "$f" ] || continue
  b=$(wc -c < "$f" | tr -d ' ')
  total=$((total + b / 4)); n=$((n + 1))
  rows="$rows
file $((b / 4)) $(wc -l < "$f" | tr -d ' ') $f"
  # One date per line, from git blame; nothing when the file isn't tracked.
  dates=$(git -C "$(dirname "$f")" blame --line-porcelain -- "$(basename "$f")" 2>/dev/null | sed -n 's/^author-time //p')
  sections="$sections
$(awk -v path="$f" '
    function flush() { if (head != "") printf "section %d %s %s :: %s\n", bytes / 4, (newest ? newest : "-"), path, head }
    FNR == 1 { part++ }
    part == 1 { d[FNR] = $0 + 0; next }              # the dates, one per line of the file
    /^```/ { fence = !fence }
    !fence && /^## / { flush(); head = substr($0, 4); bytes = 0; newest = 0 }
    { bytes += length($0) + 1; if (d[FNR] > newest) newest = d[FNR] }
    END { flush() }' <(printf '%s\n' "$dates") "$f")"
done

echo "total $total $n"
printf '%s\n' "$rows" | grep . | sort -k2,2nr
# Largest sections first; turn the timestamp into a date.
printf '%s\n' "$sections" | grep . | sort -k2,2nr | head -12 | while read -r _ tok ts rest; do
  if [ "$ts" = - ]; then day=-; else day=$(date -r "$ts" +%F 2>/dev/null || date -d "@$ts" +%F 2>/dev/null || echo -); fi
  echo "section $tok $day $rest"
done
exit 0
