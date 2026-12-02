#!/usr/bin/env bats
# Behavioral tests for pipeline.sh: each test runs the whole script in a throwaway infra repo, with a mock terraform and a mock script-tests.sh. They check the happy path of a run on main. The layout follows TESTS.md.

load helpers

setup() {
  use_fakes
  set_up_repo
}

# Feature: State outside the repo

# GIVEN an empty Terraform setup on main
# AND a state file path outside the repo
# WHEN the pipeline runs
# THEN init is given that path
@test "given an empty Terraform setup on main and a state file path outside the repo, when the pipeline runs, then init is given that path" {
  # Arrange
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  run grep --fixed-strings --line-regexp "terraform init -input=false -reconfigure -backend-config=path=$BATS_TEST_TMPDIR/state/infra.tfstate" "$FAKE_LOG"
  assert_success
}

# Feature: Settings outside the repo

# GIVEN an empty Terraform setup on main
# AND a settings file path outside the repo
# WHEN the pipeline runs
# THEN the plan is given that settings file
@test "given an empty Terraform setup on main and a settings file path outside the repo, when the pipeline runs, then the plan is given that settings file" {
  # Arrange
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  run grep --fixed-strings --line-regexp "terraform plan -input=false -var-file=$BATS_TEST_TMPDIR/settings/infra.tfvars" "$FAKE_LOG"
  assert_success
}

# Feature: Never applies

# GIVEN an empty Terraform setup on main
# WHEN the pipeline runs
# THEN apply is never called
@test "given an empty Terraform setup on main, when the pipeline runs, then apply is never called" {
  # Arrange
  set_state_file "$BATS_TEST_TMPDIR/state/infra.tfstate"
  set_var_file "$BATS_TEST_TMPDIR/settings/infra.tfvars"

  # Act
  run "$INFRA/scripts/pipeline.sh"

  # Assert
  run grep --fixed-strings "terraform apply" "$FAKE_LOG"
  assert_failure
}
