# Shared setup for the script tests: the bats helpers, the mock tools, and a throwaway repo.

# "run --separate-stderr" needs bats 1.5.0 or newer.
bats_require_minimum_version 1.5.0

load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

# use_fakes: puts the mock tools in scripts/tests/fakes first on this test's PATH, so the script calls them instead of the real terraform. Each call is written to a log file. The change ends with the test.
use_fakes() {
  export PATH="$BATS_TEST_DIRNAME/fakes:$PATH"
  export FAKE_LOG="$BATS_TEST_TMPDIR/calls.log"
  : > "$FAKE_LOG"
}

# isolate_git: git ignores this machine's own git settings, such as hooks, and commits under a test name.
isolate_git() {
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid
  export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid
}

# make_infra_repo: makes a throwaway infra repo with a copy of versions.tf, and of pipeline.sh in its scripts folder, on main with one commit. Its scripts/script-tests.sh is a mock that records its call and passes, so a test run never starts the script tests inside itself.
# Use it as: make_infra_repo "<folder>"
make_infra_repo() {
  local dir=$1
  git init --quiet --initial-branch=main "$dir"
  mkdir "$dir/scripts"
  cp "$BATS_TEST_DIRNAME/../../versions.tf" "$dir/"
  cp "$BATS_TEST_DIRNAME/../pipeline.sh" "$dir/scripts/"
  printf '#!/usr/bin/env bash\necho "script-tests.sh" >> "$FAKE_LOG"\n' > "$dir/scripts/script-tests.sh"
  chmod +x "$dir/scripts/script-tests.sh"
  git -C "$dir" add --all && git -C "$dir" commit --quiet --message "Start"
}

# set_up_repo: makes the throwaway infra repo. Each test sets the state file and settings file paths in its own Arrange.
set_up_repo() {
  isolate_git
  export INFRA="$BATS_TEST_TMPDIR/infra"
  make_infra_repo "$INFRA"
}

## Values a test depends on, set in its Arrange section

# set_state_file: gives the pipeline the state file's path, as the git hooks do from git config pipeline.stateFile.
# Use it as: set_state_file "<path>"
set_state_file() {
  export TF_STATE=$1
}

# set_var_file: gives the pipeline the settings file's path, as the git hooks do from git config pipeline.varFile.
# Use it as: set_var_file "<path>"
set_var_file() {
  export TF_VARS=$1
}
