#!/usr/bin/env bats
# Behavioral tests for pipeline.sh: each test runs the whole script in a throwaway infra repo, with a mock terraform, a mock terraform-docs and a mock script-tests.sh. They check:
# - a run on a test branch
# - the shell checks and secret scan it runs
# - the branch check's refusals
# - how main moves
# The layout follows TESTS.md.

load helpers

setup() {
  use_fakes
  set_up_repo
}

# Feature: Pipeline checks

# GIVEN a test branch
# WHEN the pipeline runs
# THEN the shell checks run, with ShellCheck and shfmt
# AND the secret scan runs, with gitleaks
@test "given a test branch, when the pipeline runs, then the shell checks run, with ShellCheck and shfmt, and the secret scan runs, with gitleaks" {
  # Arrange
  set_branch test/change
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  run grep --fixed-strings --line-regexp "shell-checks.sh" "$FAKE_LOG"
  assert_success
  run grep --fixed-strings --line-regexp "secret-scan.sh" "$FAKE_LOG"
  assert_success
}
# Feature: State outside the repo

# GIVEN a test branch
# AND a state file path outside the repo
# WHEN the pipeline runs
# THEN init is given that path
@test "given a test branch and a state file path outside the repo, when the pipeline runs, then init is given that path" {
  # Arrange
  set_branch test/change
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  run grep --fixed-strings --line-regexp "terraform init -input=false -reconfigure -backend-config=path=$BATS_TEST_TMPDIR/state/infra.tfstate" "$FAKE_LOG"
  assert_success
}

# Feature: Settings outside the repo

# GIVEN a test branch
# AND a settings file path outside the repo
# WHEN the pipeline runs
# THEN the plan is given that settings file
@test "given a test branch and a settings file path outside the repo, when the pipeline runs, then the plan is given that settings file" {
  # Arrange
  set_branch test/change
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  run grep --fixed-strings --line-regexp "terraform plan -input=false -var-file=$BATS_TEST_TMPDIR/settings/infra.tfvars" "$FAKE_LOG"
  assert_success
}

# Feature: Never applies

# GIVEN a test branch
# WHEN the pipeline runs
# THEN apply is never called
@test "given a test branch, when the pipeline runs, then apply is never called" {
  # Arrange
  set_branch test/change
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  run grep --fixed-strings "terraform apply" "$FAKE_LOG"
  assert_failure
}

# Feature: Main moves only after a pass

# GIVEN a test branch
# WHEN the pipeline runs
# THEN main moves forward to the changelog commit after the tested commit
# AND the test branch is deleted
# AND the folder is on main
@test "given a test branch, when the pipeline runs, then main moves forward to the changelog commit after the tested commit and the test branch is deleted and the folder is on main" {
  # Arrange
  set_branch test/change
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"
  local tested
  tested=$(git -C "$INFRA" rev-parse HEAD)

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  assert_success
  assert_equal "$(git -C "$INFRA" rev-parse main^)" "$tested"
  assert_equal "$(git -C "$INFRA" branch --list test/change)" ""
  assert_equal "$(git -C "$INFRA" branch --show-current)" "main"
}

# GIVEN a test branch
# WHEN the pipeline runs
# AND the plan fails
# THEN main stays where it was
# AND the test branch is kept
@test "given a test branch, when the pipeline runs and the plan fails, then main stays where it was and the test branch is kept" {
  # Arrange
  set_branch test/change
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"
  set_plan_result 1
  local before
  before=$(git -C "$INFRA" rev-parse main)

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  assert_failure
  assert_equal "$(git -C "$INFRA" rev-parse main)" "$before"
  assert_equal "$(git -C "$INFRA" branch --show-current)" "test/change"
}

# Feature: Generated settings tables

# GIVEN a test branch
# AND a README whose settings tables are out of date
# WHEN the pipeline runs
# THEN it fails before the plan
# AND main stays where it was
# AND the test branch is kept
@test "given a test branch and a README whose settings tables are out of date, when the pipeline runs, then it fails before the plan and main stays where it was and the test branch is kept" {
  # Arrange
  set_branch test/change
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"
  set_docs_check_result 1
  local before
  before=$(git -C "$INFRA" rev-parse main)

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  assert_failure
  run grep --fixed-strings "terraform-docs --output-check ." "$FAKE_LOG"
  assert_success
  run grep --fixed-strings "terraform plan" "$FAKE_LOG"
  assert_failure
  assert_equal "$(git -C "$INFRA" rev-parse main)" "$before"
  assert_equal "$(git -C "$INFRA" branch --show-current)" "test/change"
}

# Feature: Branch check

# GIVEN a commit on dev
# WHEN the pipeline runs
# THEN it is refused before Terraform runs
@test "given a commit on dev, when the pipeline runs, then it is refused before Terraform runs" {
  # Arrange
  set_branch dev
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  assert_failure
  assert_output --partial 'not a test branch'
  run grep --fixed-strings "terraform" "$FAKE_LOG"
  assert_failure
}

# GIVEN a test branch with a file that is not committed
# WHEN the pipeline runs
# THEN it is refused, naming the file
@test "given a test branch with a file that is not committed, when the pipeline runs, then it is refused, naming the file" {
  # Arrange
  set_branch test/change
  add_uncommitted_file
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  assert_failure
  assert_output --partial 'draft.tf'
}

# GIVEN a test branch that main has moved past
# WHEN the pipeline runs
# THEN it is refused
# AND main stays where it was
@test "given a test branch that main has moved past, when the pipeline runs, then it is refused and main stays where it was" {
  # Arrange
  set_branch test/change
  move_main_past_branch
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"
  local before
  before=$(git -C "$INFRA" rev-parse main)

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  assert_failure
  assert_output --partial 'main has moved'
  assert_equal "$(git -C "$INFRA" rev-parse main)" "$before"
}
