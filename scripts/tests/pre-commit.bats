#!/usr/bin/env bats
# Behavioral tests for the pre-commit hook: each test commits in a throwaway repo with the hook turned on and a mock terraform-docs. They check that a commit carries the settings tables, and that a commit on main is refused. The layout follows TESTS.md.

load helpers

setup() {
  use_fakes
  set_up_hooks_repo
}

# Feature: Generated settings tables

# GIVEN a change on dev
# WHEN it is committed
# THEN the settings tables are written into the README
# AND the README is in that commit
@test "given a change on dev, when it is committed, then the settings tables are written into the README and the README is in that commit" {
  # Arrange
  git -C "$INFRA" switch --quiet --create dev
  echo "change" > "$INFRA/change.txt"
  git -C "$INFRA" add change.txt

  # Act
  run git -C "$INFRA" commit --quiet --message "Change"

  # Assert
  assert_success
  run grep --fixed-strings --line-regexp "terraform-docs ." "$FAKE_LOG"
  assert_success
  run git -C "$INFRA" show --name-only --format= HEAD
  assert_line README.md
  assert_line change.txt
}

# Feature: Main moves only through the pipeline

# GIVEN a change on main
# WHEN it is committed
# THEN the commit is refused
# AND the settings tables are not written
@test "given a change on main, when it is committed, then the commit is refused and the settings tables are not written" {
  # Arrange
  git -C "$INFRA" switch --quiet main
  echo "change" > "$INFRA/change.txt"
  git -C "$INFRA" add change.txt
  local before
  before=$(git -C "$INFRA" rev-parse main)

  # Act
  run git -C "$INFRA" commit --quiet --message "Change"

  # Assert
  assert_failure
  assert_equal "$(git -C "$INFRA" rev-parse main)" "$before"
  run grep --fixed-strings "terraform-docs" "$FAKE_LOG"
  assert_failure
}

# Feature: No unseen README edits

# GIVEN a change on dev
# AND a README edit that isn't staged
# WHEN the change is committed
# THEN the commit is refused, naming README.md
# AND the settings tables are not written
@test "given a change on dev and a README edit that isn't staged, when the change is committed, then the commit is refused, naming README.md, and the settings tables are not written" {
  # Arrange
  git -C "$INFRA" switch --quiet --create dev
  echo "change" > "$INFRA/change.txt"
  git -C "$INFRA" add change.txt
  echo "draft" >> "$INFRA/README.md"
  local before
  before=$(git -C "$INFRA" rev-parse HEAD)

  # Act
  run --separate-stderr git -C "$INFRA" commit --quiet --message "Change"

  # Assert
  assert_failure
  assert_equal "$(git -C "$INFRA" rev-parse HEAD)" "$before"
  [[ "$stderr" == *"README.md has changes that aren't staged"* ]]
  run grep --fixed-strings "terraform-docs" "$FAKE_LOG"
  assert_failure
}
