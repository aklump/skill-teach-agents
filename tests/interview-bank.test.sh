#!/usr/bin/env bash
# Tests for references/interview-bank.yml and scripts/detect.sh.
# Run: bash tests/interview-bank.test.sh
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
BANK=$DIR/references/interview-bank.yml
DETECT=$DIR/scripts/detect.sh
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); printf 'FAIL %s\n' "$*"; }

# Flatten the bank (a fixed-indentation YAML subset) into tab-separated records:
#   Q <id>                 K <id> <key> <value>
#   O <id> <label> <rule>  D <id> <fact> <label>
#   S <id> <fact> <value>  X <id> <label> <value>   (settles, obvious)
flat=$(awk '
  function val(s) { sub(/^[^:]*:[[:space:]]*/, "", s); if (s ~ /^".*"$/) s = substr(s, 2, length(s) - 2); return s }
  /^  - id: /            { id = val($0); list = ""; print "Q\t" id; next }
  /^    [a-z_]+:/        { k = $1; sub(/:$/, "", k); list = k; if ($0 !~ /:[[:space:]]*$/) print "K\t" id "\t" k "\t" val($0); next }
  /^      - label: /     { label = val($0); next }
  /^      - fact: /      { fact = val($0); next }
  /^        rule: /      { print "O\t" id "\t" label "\t" val($0); next }
  /^        label: /     { print "D\t" id "\t" fact "\t" val($0); next }
  /^        settles: /   { print "S\t" id "\t" fact "\t" val($0); next }
  /^        obvious: /   { print "X\t" id "\t" label "\t" val($0); next }
' "$BANK")
ids() { awk -F'\t' '$1 == "Q" { print $2 }' <<<"$flat"; }
key() { awk -F'\t' -v i="$1" -v k="$2" '$1 == "K" && $2 == i && $3 == k { print $4 }' <<<"$flat"; }
labels() { awk -F'\t' -v i="$1" '$1 == "O" && $2 == i { print $3 }' <<<"$flat"; }
# Does detect.sh print this fact name?
prints() { grep -v '^[[:space:]]*#' "$DETECT" | grep -qE "(^|[;&{ ])fact $1( |\$|;)"; }

[ -n "$(ids)" ] && ok || bad "bank parsed to no questions"

# Ids are unique.
d=$(ids | sort | uniq -d); [ -z "$d" ] && ok || bad "duplicate ids: $d"

seen=""
while IFS= read -r id; do
  ask=$(key "$id" ask); [ -n "$ask" ] && ok || bad "$id: no ask"
  case $(key "$id" section) in setup|front-end|back-end|testing|workflow|cadence) ok ;; *) bad "$id: bad section" ;; esac
  case $(key "$id" priority) in 1|2) ok ;; *) bad "$id: priority must be 1 or 2" ;; esac
  case $(key "$id" scope) in global|project|ask) ok ;; *) bad "$id: bad scope" ;; esac
  [ -n "$(awk -F'\t' -v i="$id" '$1 == "K" && $2 == i && $3 == "other_rule"' <<<"$flat")" ] && ok || bad "$id: no other_rule"
  sh=$(key "$id" short)
  { [ -n "$sh" ] && [ ${#sh} -le 12 ]; } && ok || bad "$id: short must be 1 to 12 characters (\"$sh\")"

  n=$(labels "$id" | grep -c .)
  vf=$(key "$id" value_fact)
  if [ "$(key "$id" free_text)" = true ]; then
    [ "$n" -eq 0 ] && ok || bad "$id: free_text question has options"
    if [ -n "$vf" ]; then
      prints "$vf" && ok || bad "$id: value_fact $vf isn't printed by detect.sh"
      grep -q '{answer}' <<<"$(key "$id" other_rule)" && ok || bad "$id: a value_fact question needs {answer} in other_rule"
      case $(key "$id" scope) in project|ask) ok ;; *) bad "$id: a global question can't be settled by one project" ;; esac
    fi
  else
    [ -z "$vf" ] && ok || bad "$id: value_fact needs free_text"
    { [ "$n" -ge 2 ] && [ "$n" -le 4 ]; } && ok || bad "$id: $n options (need 2 to 4)"
    e=$(awk -F'\t' -v i="$id" '$1 == "O" && $2 == i && $4 == ""' <<<"$flat")
    [ -z "$e" ] && ok || bad "$id: an option has an empty rule (use null)"
    # Alphabetical, so the order recommends nothing (unless the order is a scale).
    if [ "$(key "$id" order)" != fixed ]; then
      [ "$(labels "$id")" = "$(labels "$id" | LC_ALL=C sort -f)" ] && ok || bad "$id: options aren't in alphabetical order"
    fi
  fi

  # A gate names a section and offers "No"; it comes before that section's other questions.
  g=$(key "$id" gates)
  if [ -n "$g" ]; then
    [ "$(key "$id" section)" = "$g" ] && ok || bad "$id: gates $g but isn't in that section"
    labels "$id" | grep -qxF No && ok || bad "$id: a gate needs a \"No\" option"
    first=$(awk -F'\t' -v s="$g" '$1 == "K" && $3 == "section" && $4 == s { print $2; exit }' <<<"$flat")
    [ "$first" = "$id" ] && ok || bad "$id: a gate must be the first question of its section"
  fi

  # `when` names only earlier ids, and only labels they offer; `has` goes with
  # multi-select questions and `is` with single ones.
  w=$(key "$id" when)
  if [ -n "$w" ]; then
    while IFS= read -r clause; do
      if ! grep -qE '^ *[a-z0-9_.]+ (has|is|not) ".*" *$' <<<"$clause"; then bad "$id: can't read when: $clause"; continue; fi
      ref=$(sed -E 's/^ *([a-z0-9_.]+) (has|is|not) "(.*)" *$/\1/' <<<"$clause")
      op=$(sed -E 's/^ *([a-z0-9_.]+) (has|is|not) "(.*)" *$/\2/' <<<"$clause")
      lab=$(sed -E 's/^ *([a-z0-9_.]+) (has|is|not) "(.*)" *$/\3/' <<<"$clause")
      grep -qxF "$ref" <<<"$seen" && ok || bad "$id: when names $ref, which isn't above it"
      labels "$ref" | grep -qxF "$lab" && ok || bad "$id: when names \"$lab\", not an option of $ref"
      case $op:$(key "$ref" multi) in has:true|is:|not:*) ok ;; *) bad "$id: \"$op\" doesn't fit $ref (has: multi-select; is: single)" ;; esac
    done < <(sed 's/ or /\n/g' <<<"$w")
  fi
  seen="$seen"$'\n'"$id"
done < <(ids)

# Every detect fact is one detect.sh can print, and pre-selects a real option.
while IFS=$'\t' read -r _ id f lab; do
  prints "$f" && ok || bad "$id: detect fact $f isn't printed by detect.sh"
  labels "$id" | grep -qxF "$lab" && ok || bad "$id: detect label \"$lab\" isn't an option"
done < <(awk -F'\t' '$1 == "D"' <<<"$flat")

# And the other way round: nothing detect.sh prints goes unused.
while IFS= read -r f; do
  grep -qE "^      - fact: $f\$|^    value_fact: $f\$" "$BANK" && ok || bad "detect.sh prints \"$f\", which no question uses"
done < <(grep -v '^[[:space:]]*#' "$DETECT" | grep -oE '(^|[;&{ ])fact [a-z][a-z0-9-]*' | awk '{ print $NF }' | sort -u)

# `settles` only on single-select questions scoped to the project (or ask).
while IFS=$'\t' read -r _ id f v; do
  [ "$v" = true ] && ok || bad "$id: settles must be true"
  [ "$(key "$id" multi)" != true ] && ok || bad "$id: a multi-select question can't be settled"
  case $(key "$id" scope) in project|ask) ok ;; *) bad "$id: a global question can't be settled by one project" ;; esac
done < <(awk -F'\t' '$1 == "S"' <<<"$flat")

# `obvious` is true, and only on questions that detection can settle.
while IFS=$'\t' read -r _ id lab v; do
  [ "$v" = true ] && ok || bad "$id: obvious must be true"
  [ -n "$(awk -F'\t' -v i="$id" '$1 == "S" && $2 == i' <<<"$flat")" ] && ok || bad "$id: \"$lab\" is obvious, but nothing settles $id"
done < <(awk -F'\t' '$1 == "X"' <<<"$flat")
[ "$(awk -F'\t' '$1 == "X"' <<<"$flat" | grep -c .)" -ge 10 ] && ok || bad "obvious options weren't parsed"

# No list of version numbers to go stale: versions are value facts.
v=$(awk -F'\t' '$1 == "O" && $3 ~ /^[0-9]+(\.[0-9]+)?$/' <<<"$flat")
[ -z "$v" ] && ok || bad "an option is a bare version number (use value_fact): $v"

# The open question comes first.
[ "$(ids | head -1)" = open ] && ok || bad "the first question must be 'open'"

# --- detect.sh on fixtures ---
T=$(cd "$(mktemp -d)" && pwd -P); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home"
proj() { rm -rf "$T/p"; mkdir -p "$T/p"; git -C "$T/p" init -q; }
run() { (cd "$T/p" && TEACH_AGENTS_HOME=$T/home bash "$DETECT"); }   # nothing staged: new files count too
expect() { grep -qxF "$2" <<<"$3" && ok || bad "detect: $1 (want: $2; got: $(tr '\n' ' ' <<<"$3"))"; }
refute() { grep -qxF "$2" <<<"$3" && bad "detect: $1 (didn't want: $2)" || ok; }

proj; [ -z "$(run)" ] && ok || bad "detect: empty project prints nothing"
proj; touch "$T/p/pnpm-lock.yaml" "$T/p/tsconfig.json" "$T/p/a.scss"; echo 20 > "$T/p/.nvmrc"
echo '{"dependencies":{"react":"^19","next":"15"},"devDependencies":{"@playwright/test":"1"}}' > "$T/p/package.json"
out=$(run)
for f in pnpm typescript sass react next playwright 'node-min 20'; do expect "JS project" "fact $f" "$out"; done
refute "one lockfile is no conflict" "conflict fe.pkg" "$out"

proj; echo '{"require":{"php":"^8.2","drupal/core-recommended":"^10.3 || ^11"},"require-dev":{"phpunit/phpunit":"^10"}}' > "$T/p/composer.json"; touch "$T/p/.lando.yml"
out=$(run)
for f in php 'php-min 8.2' drupal 'drupal-versions 10, 11' phpunit lando; do expect "Drupal project" "fact $f" "$out"; done
refute "Drupal isn't reported as Symfony" "fact symfony" "$out"

# Version constraints: the lowest version named, whatever the order.
for c in '^7.4 || ^8.0=7.4' '~8.3.0 || ~8.2.0=8.2' '>=8.1 <8.4=8.1' '^8.5=8.5' '^8=8'; do
  proj; echo "{\"require\":{\"php\":\"${c%=*}\"}}" > "$T/p/composer.json"
  expect "php ${c%=*}" "fact php-min ${c##*=}" "$(run)"
done
proj; echo '{"require":{"drupal/core":"^11 || ^12"}}' > "$T/p/composer.json"
expect "Drupal 11 and 12" "fact drupal-versions 11, 12" "$(run)"
proj; echo '{"require":{"laravel/framework":"^12.0"}}' > "$T/p/composer.json"
expect "Laravel" "fact laravel-min 12" "$(run)"

# A module, and a theme with its own package.json: found below the root; core's own files aren't.
proj; mkdir -p "$T/p/web/themes/custom/x" "$T/p/web/core"
printf 'name: m\ntype: module\ncore_version_requirement: ^10 || ^11\n' > "$T/p/m.info.yml"
echo '{"devDependencies":{"sass":"1","typescript":"5"}}' > "$T/p/web/themes/custom/x/package.json"
touch "$T/p/web/themes/custom/x/pnpm-lock.yaml" "$T/p/web/core/yarn.lock"; echo '{"dependencies":{"jquery":"3"}}' > "$T/p/web/core/package.json"
out=$(run)
for f in drupal 'drupal-versions 10, 11' pnpm sass typescript; do expect "module and theme" "fact $f" "$out"; done
refute "core's lockfile isn't the project's" "fact yarn" "$out"
refute "core's dependencies aren't the project's" "fact jquery" "$out"

# Two things that would each settle a question settle nothing.
proj; touch "$T/p/yarn.lock" "$T/p/package-lock.json"; mkdir "$T/p/src"
echo '{"devDependencies":{"sass":"1","tailwindcss":"4","cypress":"1","@playwright/test":"1"}}' > "$T/p/package.json"
printf '// migrate to @use later\n@import "old";\n' > "$T/p/src/a.scss"
printf 'services:\n  db:\n    image: postgres:16\n  # was mysql\n' > "$T/p/docker-compose.yml"
out=$(run)
for q in fe.pkg fe.css t.e2e; do expect "conflicting facts" "conflict $q" "$out"; done
expect "@import is seen" "fact sass-import" "$out"
refute "@use in a comment isn't @use" "fact sass-use" "$out"
refute "a commented-out database isn't the database" "fact db-mysql" "$out"
refute "one database is no conflict" "conflict be.db" "$out"

# Other stacks.
proj; printf 'django>=5\npytest\n' > "$T/p/requirements.txt"
out=$(run); for f in python django pytest; do expect "Python" "fact $f" "$out"; done
proj; printf "source 'https://rubygems.org'\ngem 'rails', '~> 8.0'\n" > "$T/p/Gemfile"
out=$(run); for f in ruby rails; do expect "Ruby" "fact $f" "$out"; done
proj; echo '{"dependencies":{"@nestjs/core":"11","@angular/core":"19"},"devDependencies":{"@biomejs/biome":"2"},"browserslist":["defaults"]}' > "$T/p/package.json"
out=$(run); for f in nestjs node-server angular biome browserslist; do expect "Node and Angular" "fact $f" "$out"; done

# Code and history.
proj
printf 'name: x\nservices:\n  database:\n    type: mariadb:10.6\n' > "$T/p/.lando.yml"
mkdir -p "$T/p/src" "$T/p/tests_playwright"; touch "$T/p/tests_playwright/a.spec.ts"
printf '@use "base";\n.card__title--big { color: red; }\n' > "$T/p/src/a.scss"
printf '<div class="card js-open" data-testid="card"></div>\n' > "$T/p/src/a.html"
printf '{"compilerOptions":{"strict": true}}\n' > "$T/p/tsconfig.json"
printf '# Changelog\n\n## [Unreleased]\n' > "$T/p/CHANGELOG.md"
(cd "$T/p" && git add -A && for i in $(seq 1 12); do git -c user.name=t -c user.email=t@t commit -q --allow-empty -m "feat: change $i"; done)
out=$(run)
for f in db-mysql sass-use bem uses-data-testid separate-hooks ts-strict changelog-unreleased tests-per-tool commits-conventional; do expect "code and history" "fact $f" "$out"; done
refute "@use isn't @import" "fact sass-import" "$out"
refute "a tool's own test folder isn't 'next to the code'" "fact tests-next-to-code" "$out"

# Places that aren't projects.
mkdir -p "$T/home/proj"; touch "$T/home/pnpm-lock.yaml"; echo '<?php' > "$T/home/proj/a.php"
[ -z "$(cd "$T/home" && TEACH_AGENTS_HOME=$T/home bash "$DETECT")" ] && ok || bad "detect: the home folder isn't a project"
rm -rf "$T/p"; mkdir -p "$T/p/a/b/node_modules/x"; touch "$T/p/pnpm-lock.yaml" "$T/p/a/b/c.scss"; echo 'data-testid' > "$T/p/a/x.html"
out=$(run)
expect "outside git: files" "fact pnpm" "$out"; expect "outside git: shallow search" "fact sass" "$out"
refute "no code searches outside git" "fact uses-data-testid" "$out"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
