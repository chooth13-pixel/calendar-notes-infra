# Shared setup for the script tests: the bats helpers, the mock tools, and a throwaway repo.

# Reason: "run --separate-stderr" needs bats 1.5.0 or newer.
bats_require_minimum_version 1.5.0

load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

# use_fakes: puts the mock tools in scripts/tests/fakes first on this test's PATH, so the script calls them instead of the real terraform, terraform-docs and git-cliff. Each call is written to a log file. The change ends with the test.
use_fakes() {
  # Reason: a pipeline that runs these tests passes on its own CLIFF, which names the real git-cliff, so it is cleared here.
  unset CLIFF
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

# make_infra_repo: makes a throwaway infra repo with a copy of versions.tf, and of pipeline.sh in its scripts folder, on main with one commit. Its scripts/script-tests.sh, scripts/shell-checks.sh and scripts/secret-scan.sh are mocks that record their call and pass, so a test run never starts the script tests, the shell checks or the secret scan inside itself. Its scripts/commit-message.sh is a mock too, which records its call and passes, so the tests' own commit messages need no type. A CHANGELOG.md with only its title gives the changelog step a file to add to.
# Use it as: make_infra_repo "<folder>"
make_infra_repo() {
  local dir=$1
  git init --quiet --initial-branch=main "$dir"
  mkdir "$dir/scripts"
  cp "$BATS_TEST_DIRNAME/../../versions.tf" "$dir/"
  cp "$BATS_TEST_DIRNAME/../pipeline.sh" "$dir/scripts/"
  printf '#!/usr/bin/env bash\necho "script-tests.sh" >> "$FAKE_LOG"\n' > "$dir/scripts/script-tests.sh"
  chmod +x "$dir/scripts/script-tests.sh"
  printf '#!/usr/bin/env bash\necho "shell-checks.sh" >> "$FAKE_LOG"\n' > "$dir/scripts/shell-checks.sh"
  printf '#!/usr/bin/env bash\necho "secret-scan.sh" >> "$FAKE_LOG"\n' > "$dir/scripts/secret-scan.sh"
  chmod +x "$dir/scripts/secret-scan.sh"
  chmod +x "$dir/scripts/shell-checks.sh"
  printf '#!/usr/bin/env bash\necho "commit-message.sh $*" >> "$FAKE_LOG"\n' > "$dir/scripts/commit-message.sh"
  chmod +x "$dir/scripts/commit-message.sh"
  printf '# Changelog\n' > "$dir/CHANGELOG.md"
  git -C "$dir" add --all && git -C "$dir" commit --quiet --message "Start"
}

# set_up_repo: makes the throwaway infra repo. Each test sets its branch, and the state file and settings file paths, in its own Arrange.
set_up_repo() {
  isolate_git
  export INFRA="$BATS_TEST_TMPDIR/infra"
  make_infra_repo "$INFRA"
}

# set_up_hooks_repo: makes a throwaway repo with a copy of the repo's pre-commit hook turned on, a README.md, and one commit on main, made with the hooks off.
set_up_hooks_repo() {
  isolate_git
  export INFRA="$BATS_TEST_TMPDIR/infra"
  git init --quiet --initial-branch=main "$INFRA"
  mkdir "$INFRA/.githooks"
  cp "$BATS_TEST_DIRNAME/../../.githooks/pre-commit" "$INFRA/.githooks/"
  printf '# Readme\n' > "$INFRA/README.md"
  git -C "$INFRA" add --all && git -C "$INFRA" -c core.hooksPath=/dev/null commit --quiet --message "Start"
  git -C "$INFRA" config core.hooksPath .githooks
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

# set_plan_result: sets what the mock terraform plan ends with: 0 passes, anything else fails.
# Use it as: set_plan_result <exit code>
set_plan_result() {
  export FAKE_PLAN_RESULT=$1
}

# set_docs_check_result: sets what the mock terraform-docs check ends with: 0 passes, anything else fails, as when the README's tables are out of date.
# Use it as: set_docs_check_result <exit code>
set_docs_check_result() {
  export FAKE_DOCS_RESULT=$1
}

# set_branch: makes a branch from main in the throwaway infra repo, with one commit that adds a file, and leaves the repo on it.
# Use it as: set_branch "<branch>"
set_branch() {
  local name=$1
  git -C "$INFRA" switch --quiet -c "$name" main
  echo "change" > "$INFRA/change.tf"
  git -C "$INFRA" add change.tf && git -C "$INFRA" commit --quiet --message "Change on $name"
}

# move_main_past_branch: commits on main after the current branch began, then switches back to that branch, so main has moved since it began.
move_main_past_branch() {
  local name
  name=$(git -C "$INFRA" branch --show-current)
  git -C "$INFRA" switch --quiet main && git -C "$INFRA" commit --quiet --allow-empty --message "Later change on main"
  git -C "$INFRA" switch --quiet "$name"
}

# add_uncommitted_file: leaves a file in the throwaway infra repo that is not committed.
add_uncommitted_file() {
  echo "draft" > "$INFRA/draft.tf"
}
