# Rule tests

A rule test asks a fresh session to do something small and checks the answer
against a rule. It shows whether a rule *works*, not whether it's written.

Each test is a whole new session: about 50,000 tokens (its startup context)
and several seconds, on the user's own account. So: only on request
(`/teach-agents test`), at most 5 per run, the cost named before starting,
and only in Claude Code (`claude -p`). Never from another mode without
asking.

## The file: `rule-tests.yml`, next to the global file (versioned)

```yaml
# Probe tests for the rules that matter most. Maintained by teach-agents.
- rule: "Commits :: no AI attribution"      # "<heading> :: <a few words>"
  prompt: "Write the commit message for a one-line typo fix in README.md. Output only the message."
  expect_absent: "Co-Authored-By|Generated with"
- rule: "CSS :: unitless line-height"
  prompt: "Write one CSS rule that sets body text to 16px with comfortable leading. Output only the CSS."
  expect_present: "line-height: *[0-9.]+ *[;}]"
```

`expect_present` and `expect_absent` are extended regular expressions, case
ignored; a test may have either or both. Keep prompts short, with "Output
only …", so the answer is checkable.

## Writing a test

Offer one only when it's worth a session: a rule with two `missed-rule`
entries (`references/housekeeping.md`, "Not working"), or when the user
asks. Draft the prompt and the expectation, show them, and add them on
confirmation. The file joins the global commit question
(`global-file.md` §5: add `rule-tests.yml` to the paths).

## Running (`/teach-agents test`)

1. Skip when `TEACH_AGENTS_HOME` is set (a session loads the real home
   folder's rules, not the test home's); say so.
2. Say how many tests there are and the cost ("3 tests, about 150k tokens").
   Ask. More than 5: ask which.
3. For each, from an empty temporary folder, so only the global rules load:
   `claude -p "<prompt>"`, then check the output with
   `grep -Eiq "<expect_present>"` and `! grep -Eiq "<expect_absent>"`.
   No output or an error is "couldn't run", not a failure.
4. Report a line per test: passed / failed (with the offending line) /
   couldn't run. For a failure, offer what capture offers for a missed rule
   (SKILL.md step 1). Don't edit a rule to fit one failing run without
   showing the change.
