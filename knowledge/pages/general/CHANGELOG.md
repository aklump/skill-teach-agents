<!--
id: changelog
tags: ''
-->

# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- `/teach-agents interview`: a short, adaptive interview about how you work
  (front end, back end, workflow); answers become rules in the right file. It asks
  when to interview you again, if ever.
- `/teach-agents housekeep`: finds duplicates, contradictions, stale facts and
  misplaced rules in your global and project files and proposes a slimmer version,
  on a schedule you choose.
- `/teach-agents setup`: finds or creates your global file, puts it in git, and
  sets the schedules.
- `/teach-agents check` and a check on every run (`scripts/cascade.sh`): warns
  when an agents file isn't actually being read, e.g. an `AGENTS.md` ignored
  because a `CLAUDE.md` exists in a parent folder.
- Self-healing loading rules: a weekly check of Claude Code's docs; corrected
  rules apply locally at once, and you can report the change upstream.
- Offers to convert a `CLAUDE.md` (global, or per project) to `AGENTS.md`, keeping
  a one-line `@AGENTS.md` import for Claude Code.
- `.teach-agents.yml` next to your global file holds schedules and choices;
  `~/.config/teach-agents/local.yml` holds what belongs to one machine; reminders
  can be snoozed.
- `/teach-agents check` also shows what your agents files cost in tokens, by file
  and section; housekeeping starts with the largest sections. Moving a topic into
  a path-scoped rules file that loads only where it applies is built, but
  housekeeping doesn't offer it until it's verified on a live Claude Code.
- Capture starts from what you corrected in the session, and tells a missed rule
  from a missing one; the corrections feed the next interview.
- For shared project files, pull-request text on request.
- `/teach-agents test`: probe tests for the rules that matter most to you.
- `tests/`; `TEACH_AGENTS_HOME` to try the skill on a scratch home folder.

### Changed

- Recommended global layout: one `AGENTS.md` in a git repository, imported from
  each tool's own global file. `~/.config/agents/AGENTS.md` is no longer suggested.
- Project rules go to the file the tool actually loads.
- After a change to your global file, the skill asks whether to commit it.
  Project files are still never committed.
- Install: keep the clone's `.git` and update with `git pull`.
