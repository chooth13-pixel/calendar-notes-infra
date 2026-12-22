# Reason: "run --separate-stderr" needs bats 1.5.0 or newer.
bats_require_minimum_version 1.5.0

load 'test_helper/bats-support/load'
load 'test_helper/bats-assert/load'

use_fakes() {
  # Reason: a pipeline that runs these tests passes on its own CLIFF, which names the real git-cliff, so it is cleared here.
  unset CLIFF
  export PATH="$BATS_TEST_DIRNAME/fakes:$PATH"
  export FAKE_LOG="$BATS_TEST_TMPDIR/calls.log"
  : > "$FAKE_LOG"
}

isolate_git() {
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid
  export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid
}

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

set_up_repo() {
  isolate_git
  export INFRA="$BATS_TEST_TMPDIR/infra"
  make_infra_repo "$INFRA"
}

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

set_state_file() {
  export TF_STATE=$1
}

set_var_file() {
  export TF_VARS=$1
}

set_plan_result() {
  export FAKE_PLAN_RESULT=$1
}

set_docs_check_result() {
  export FAKE_DOCS_RESULT=$1
}

set_branch() {
  local name=$1
  git -C "$INFRA" switch --quiet -c "$name" main
  echo "change" > "$INFRA/change.tf"
  git -C "$INFRA" add change.tf && git -C "$INFRA" commit --quiet --message "Change on $name"
}

move_main_past_branch() {
  local name
  name=$(git -C "$INFRA" branch --show-current)
  git -C "$INFRA" switch --quiet main && git -C "$INFRA" commit --quiet --allow-empty --message "Later change on main"
  git -C "$INFRA" switch --quiet "$name"
}

add_uncommitted_file() {
  echo "draft" > "$INFRA/draft.tf"
}
