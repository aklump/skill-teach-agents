#!/usr/bin/env bash
# detect.sh: what the project itself shows, for the interview to pre-select answers.
# Part of the teach-agents skill. Read-only: never writes anything.
#
# Usage: detect.sh            (run from anywhere inside the project)
# Output, nothing if there is nothing to say:
#   fact <name>            something found (a lockfile, a dependency, a habit in the code)
#   fact <name> <value>    the same, carrying a value (a lowest version)
#   conflict <id>          two found things would each settle bank question <id>:
#                          neither does, and the question is asked
# Sources: files (lockfiles, manifests, configs, also in a theme or app
# subfolder), a few fixed searches of tracked text files, and recent git history.
# Each name printed here is used in references/interview-bank.yml, and the
# other way round (tests/interview-bank.test.sh checks both).
# Runs under bash 3.2+ on macOS, Linux and Git Bash on Windows.

set -u
BANK=$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)/references/interview-bank.yml
root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
cd "$root" 2>/dev/null || exit 0
# The home folder, and anything above it, isn't a project: detect nothing
# (and never search a whole home folder).
H=${TEACH_AGENTS_HOME:-$HOME}
case "$(cd "$H" 2>/dev/null && pwd -P)/" in "$(pwd -P)/"*) exit 0 ;; esac
in_git=0
git rev-parse >/dev/null 2>&1 && in_git=1

found=""
fact() { echo "fact $*"; found="$found $1"; }
has() { [ -e "$1" ]; }

# Third-party trees a project often commits: not the project's own choices.
SKIP='(^|/)(node_modules|vendor|bower_components)/|(^|/)(web|docroot|html)/core/|(^|/)(modules|themes|profiles)/contrib/|(^|/)wp-(admin|includes)/|(^|/)wp-content/plugins/'
# Files with one of these exact names, at most four folders down: tracked or
# new in git, a shallow search outside it; third-party trees left out.
named() {
  local n
  for n in "$@"; do
    if [ $in_git = 1 ]; then git ls-files -co --exclude-standard -- "$n" "*/$n" 2>/dev/null
    else find . -maxdepth 5 \( -name node_modules -o -name vendor -o -name .git \) -prune -o -name "$n" -print 2>/dev/null | sed 's|^\./||'
    fi
  done | grep -vE "$SKIP" | awk -F/ 'NF <= 5'
}
# Does any of the listed files (one per line) match?
any_match() {
  local re=$1 f
  while IFS= read -r f; do
    [ -n "$f" ] && grep -qE "$re" "$f" 2>/dev/null && return 0
  done <<<"$2"
  return 1
}
packages=$(named package.json)
# A dependency named in a package.json (the root's, or a theme's or app's) / the root composer.json.
pkg() { any_match "\"$1\"[[:space:]]*:" "$packages"; }
composer() { [ -f composer.json ] && grep -q "\"$1\"[[:space:]]*:" composer.json; }
# The version constraint of a composer.json requirement.
constraint() { grep -o "\"$1\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" composer.json 2>/dev/null | head -1 | sed 's/.*:[[:space:]]*"//; s/"$//'; }
# Lowest major.minor (or major) a constraint names: "^7.4 || ^8.0" → 7.4.
lowest() { grep -oE '[0-9]+(\.[0-9]+)*' <<<"$1" | cut -d. -f1,2 | sort -V | head -1; }
# The majors of a constraint's alternatives: "^10.3 || ^11" → "10, 11".
majors() { tr '|' '\n' <<<"$1" | sed -n 's/^[^0-9]*\([0-9][0-9]*\).*/\1/p' | sort -un | paste -sd, - | sed 's/,/, /g'; }
# Search the project's text files, new ones included (git grep is fast and
# skips ignored files).
# Outside git there is no bounded way to search the code, so those facts are
# left out: the questions are asked instead.
in_code() {
  local re=$1; shift
  [ $in_git = 1 ] || return 1
  git grep --untracked -qIE "$re" -- "$@" ':!*.min.*' ':!vendor/' ':!node_modules/' 2>/dev/null
}

# JavaScript package manager (lockfile wins).
[ -n "$(named pnpm-lock.yaml)" ] && fact pnpm
[ -n "$(named yarn.lock)" ] && fact yarn
[ -n "$(named bun.lockb bun.lock)" ] && fact bun
[ -n "$(named package-lock.json)" ] && fact npm

# Front end.
tsconfigs=$(named tsconfig.json)
{ [ -n "$tsconfigs" ] || pkg typescript; } && fact typescript
{ pkg sass || [ -n "$(named '*.scss' | head -1)" ]; } && fact sass
{ pkg tailwindcss || [ -n "$(named tailwind.config.js tailwind.config.ts tailwind.config.mjs tailwind.config.cjs)" ]; } && fact tailwind
pkg react && fact react
pkg next && fact next
{ pkg @react-router/dev || pkg @remix-run/react; } && fact react-router-fw
pkg vue && fact vue
pkg nuxt && fact nuxt
pkg @angular/core && fact angular
{ pkg prettier || ls .prettierrc* prettier.config.* >/dev/null 2>&1; } && fact prettier
{ pkg eslint || ls .eslintrc* eslint.config.* >/dev/null 2>&1; } && fact eslint
{ pkg @biomejs/biome || has biome.json || has biome.jsonc; } && fact biome
pkg @playwright/test && fact playwright
pkg cypress && fact cypress
pkg vitest && fact vitest
pkg jest && fact jest
pkg express && fact express
pkg fastify && fact fastify
pkg @nestjs/core && fact nestjs
{ pkg express || pkg fastify || pkg @nestjs/core || pkg koa; } && fact node-server
# Lowest Node.js: .nvmrc, else the root package.json's engines.
node=$(sed -n '1s/^v\{0,1\}\([0-9][0-9]*\).*/\1/p' .nvmrc 2>/dev/null)
[ -z "$node" ] && [ -f package.json ] && node=$(lowest "$(grep -o '"node"[[:space:]]*:[[:space:]]*"[^"]*"' package.json | head -1 | sed 's/.*:[[:space:]]*"//; s/"$//')" | cut -d. -f1)
[ -n "$node" ] && fact node-min "$node"

# Back end.
{ has composer.json || [ -n "$(named '*.php' | head -1)" ]; } && fact php
v=$(lowest "$(constraint php)")
[ -n "$v" ] && fact php-min "$v"
# Drupal: a site (composer) or a module or theme (its .info.yml).
info=$(named '*.info.yml' | head -1)
dc=$(constraint drupal/core-recommended); [ -z "$dc" ] && dc=$(constraint drupal/core)
[ -z "$dc" ] && [ -n "$info" ] && dc=$(sed -n 's/^core_version_requirement:[[:space:]]*//p' "$info" | tr -d "'\"" | head -1)
if [ -n "$dc" ]; then
  fact drupal
  [ -n "$(majors "$dc")" ] && fact drupal-versions "$(majors "$dc")"
fi
{ composer johnpbloch/wordpress || composer roots/wordpress || has wp-config.php || has wp-content; } && fact wordpress
if composer laravel/framework; then
  fact laravel
  v=$(lowest "$(constraint laravel/framework)" | cut -d. -f1)
  [ -n "$v" ] && fact laravel-min "$v"
fi
{ composer symfony/framework-bundle || composer symfony/http-kernel; } && ! composer laravel/framework && [ -z "$dc" ] && fact symfony
{ has phpcs.xml || has phpcs.xml.dist || has .phpcs.xml; } && fact phpcs
composer phpunit/phpunit && fact phpunit
composer pestphp/pest && fact pest
pydeps=$(ls pyproject.toml requirements.txt setup.py 2>/dev/null)
[ -n "$pydeps" ] && fact python
py() { any_match "(^|[\"'[:space:]])$1([]\\[>=<~!\"',[:space:]]|\$)" "$pydeps"; }
py '[Dd]jango' && fact django
py fastapi && fact fastapi
py '[Ff]lask' && fact flask
{ has pytest.ini || py pytest || { has pyproject.toml && grep -q '\[tool.pytest' pyproject.toml; }; } && fact pytest
has Gemfile && fact ruby
grep -qE "^[[:space:]]*gem ['\"]rails['\"]" Gemfile 2>/dev/null && fact rails
grep -qE "^[[:space:]]*gem ['\"]sinatra['\"]" Gemfile 2>/dev/null && fact sinatra

# From the code and config (each is one search). Comments don't count.
in_code '^[[:space:]]*@use ' '*.scss' && fact sass-use
in_code '^[[:space:]]*@import ' '*.scss' && fact sass-import
any_match '"strict"[[:space:]]*:[[:space:]]*true' "$tsconfigs" && fact ts-strict
in_code '<script setup' '*.vue' && fact vue-script-setup
{ pkg jquery || in_code 'jQuery\(' '*.js'; } && fact jquery
in_code '\.[a-z0-9-]+__[a-z0-9-]+' '*.scss' '*.css' && fact bem
in_code 'data-testid' && fact uses-data-testid
{ in_code 'data-testid' && in_code 'class="[^"]*js-[a-z]' ; } && fact separate-hooks
in_code 'declare\(strict_types=1\)' '*.php' && fact php-strict-types
[ -n "$(named theme.json)" ] && fact wp-block-theme
for f in phpcs.xml phpcs.xml.dist .phpcs.xml; do
  [ -f "$f" ] || continue
  grep -qi 'name="Drupal' "$f" && fact phpcs-drupal
  grep -qiE 'name="(PSR12|PSR2|PER)' "$f" && fact phpcs-psr12
  grep -qi 'name="WordPress' "$f" && fact phpcs-wordpress
done
{ pkg browserslist || [ -n "$(named .browserslistrc)" ]; } && fact browserslist

# Database, from the local environment's config (comment lines left out).
dbconf=$(cat .lando.yml .ddev/config.yaml docker-compose.yml docker-compose.yaml compose.yml compose.yaml 2>/dev/null | grep -v '^[[:space:]]*#')
grep -qiE 'mariadb|mysql' <<<"$dbconf" && fact db-mysql
grep -qiE 'postgres' <<<"$dbconf" && fact db-postgres

# Tests: where they live and how they're run.
[ -n "$(git ls-files -co --exclude-standard 'tests_*/*' 2>/dev/null | head -1)" ] && fact tests-per-tool
{ [ -d tests ] || [ -d test ]; } && fact tests-folder
[ -n "$(git ls-files -co --exclude-standard '*.test.*' '*.spec.*' '*/__tests__/*' 2>/dev/null | grep -vE '^tests?(_[a-z]+)?/' | head -1)" ] && fact tests-next-to-code
{ { [ -f package.json ] && grep -qE '"test"[[:space:]]*:' package.json; } ||
  ls bin/run-*-tests.sh bin/run-tests.sh >/dev/null 2>&1 ||
  { [ -f composer.json ] && grep -qE '"test"[[:space:]]*:' composer.json; }; } && fact test-command

# Git history: the last 50 commits.
if [ $in_git = 1 ]; then
  subjects=$(git log -50 --format=%s 2>/dev/null)
  n=$(grep -c . <<<"$subjects")
  c=$(grep -cE '^(feat|fix|docs|chore|refactor|test|build|ci|perf|style|revert)(\([^)]*\))?!?: ' <<<"$subjects")
  [ "$n" -ge 10 ] && [ $((c * 10)) -ge $((n * 7)) ] && fact commits-conventional
  git log -50 --format=%B 2>/dev/null | grep -qiE '^co-authored-by: .*(claude|copilot|codex|anthropic|openai|cursor)' && fact ai-trailer
fi
grep -q '^## \[Unreleased\]' CHANGELOG.md 2>/dev/null && fact changelog-unreleased

# Local environment.
has .lando.yml && fact lando
has .ddev && fact ddev
{ has docker-compose.yml || has docker-compose.yaml || has compose.yml || has compose.yaml; } && fact docker-compose

# Two things that would each settle the same question settle nothing.
[ -f "$BANK" ] && awk -v have="$found" '
  BEGIN { n = split(have, h, " "); for (i = 1; i <= n; i++) seen[h[i]] = 1 }
  function flush() { if (c > 1) print "conflict " id }
  /^  - id: / { flush(); id = $3; c = 0; f = "" }
  /^      - fact: / { f = $3 }
  /^        settles: true/ { if (seen[f]) c++ }
  END { flush() }' "$BANK"

exit 0
