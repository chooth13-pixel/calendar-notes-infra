# Test conventions

Every test in this repo follows these conventions. Today that means the script tests (bats) in `scripts/tests/`.

## Layout

- `scripts/` holds the scripts: `pipeline.sh` and the test runner, `script-tests.sh`.
- `scripts/tests/` holds the script tests: the test files (`*.bats`), their shared setup (`helpers.bash`), the mock tools (`fakes/`), and bats with its helpers as pinned git submodules (`bats/` and `test_helper/`).

## Conventions

- **Arrange, act, assert:** each test's body has three sections, in this order, each opened by a comment: `Arrange` sets up what the test needs, `Act` does the one thing under test, and `Assert` checks the result. When the shared setup already arranges everything, the `Arrange` comment says so.
- **Values set in the test:** shared setup, such as bats' `setup`, builds only the common ground, such as the mock tools and the throwaway repo. Each test sets the values it depends on in its own `Arrange`, with shared helper functions such as `set_state_file <path>`, even when they match the setup's defaults.
- **One act per test:** a test checks one action. Two actions to check are two tests.
- **Gherkin names:** a test's name reads "given <starting state>, when <action>, then <expected result>", in plain words, as one sentence. The starting state is only what holds before the action. Something that happens during the action, such as a tool failing, joins the action with "and": "when the pipeline runs and validate fails". Several expected results are joined with "and" too.
- **Gherkin comment (bats):** above each `@test`, a comment gives the same name with one part per line: `# GIVEN`, `# WHEN` and `# THEN`, each followed by an `# AND` line for every extra part joined with "and" in the name. The comment and the name always say the same thing, so a change to one is made to both.
- **Grouped by feature (bats):** tests are grouped by the feature they check, each group opened by a `# Feature: <name>` comment and a blank line, such as `# Feature: Never applies`. A test belongs to one group.
- **Shared tests for cases that differ only in values:** such cases are one parameterized test, and each case's values fill in its Gherkin name, so every case still reads as its own sentence.

For example, in bats:

```bash
# GIVEN an empty Terraform setup on main
# WHEN the pipeline runs
# THEN apply is never called
@test "given an empty Terraform setup on main, when the pipeline runs, then apply is never called" {
  # Arrange
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  run grep --fixed-strings "terraform apply" "$FAKE_LOG"
  assert_failure
}
```
