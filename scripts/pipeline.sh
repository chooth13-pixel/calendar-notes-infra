#!/usr/bin/env bash

set -uo pipefail

readonly cliff="${CLIFF:-git-cliff}"

# Reason: "current_stage" is a local variable of run_stage, and bash lets a function see the local variables of the functions that called it, so every step inside a stage can read it.
fail_run() {
  local step_name=$1
  echo
  echo "FAILED: $current_stage, at \"$step_name\". The run stops here."
  exit 1
}

step_header() {
  local name=$1
  echo
  echo "--- $name"
}

step() {
  local name=$1
  shift
  step_header "$name"
  "$@" || fail_run "$name"
}

run_stage() {
  local current_stage=$1 stage_function=$2
  local stage_start=$SECONDS
  printf '\n%s\n' "=== $current_stage"
  "$stage_function" "${@:3}"
  printf '\n%s\n' "PASSED: $current_stage ($((SECONDS - stage_start))s)"
}

check_test_branch() {
  local name=$1
  [[ "$name" == test/* ]] && return 0
  echo "This run is on \"${name:-no branch}\", not a test branch. Put the change on a test/<name> branch (see README.md, Pipeline)."
  return 1
}

check_committed() {
  local changes
  changes=$(git status --porcelain)
  [ -z "$changes" ] && return 0
  printf '%s\n%s\n' "These files are not committed. Commit them on the test branch, or remove them, then run again:" "$changes"
  return 1
}

check_up_to_date() {
  git merge-base --is-ancestor main HEAD && return 0
  echo "main has moved since this branch began. Bring the branch up to date with main, which starts a fresh run."
  return 1
}

changelog_start() {
  local last
  last=$(git log -1 --format=%H --grep='^docs: changelog for ' HEAD)
  echo "${last:-main}"
}

write_changelog() {
  local heading=$1 section
  section=$("$cliff" --config cliff.toml --unreleased --tag "$heading" "$(changelog_start)..HEAD") || return 1
  section="${section:-## $heading}" awk '!done && /^## /{print ENVIRON["section"]; print ""; done=1} {print} END{if(!done){print ""; print ENVIRON["section"]}}' CHANGELOG.md > CHANGELOG.md.new && mv CHANGELOG.md.new CHANGELOG.md
}

run_name() {
  echo "$(date +%F) ($(git rev-parse --short HEAD))"
}

add_changelog() {
  local heading=$1 version=$2
  write_changelog "$heading" || return 1
  git add CHANGELOG.md && git -c core.hooksPath=/dev/null commit --quiet --message "docs: changelog for $version" || return 1
  echo "CHANGELOG.md has a new section: $heading."
}

# Reason: "git fetch . HEAD:main" only fast-forwards main, and refuses anything else.
move_main() {
  git fetch --quiet . HEAD:main || return 1
  echo "main is now at $(git rev-parse --short HEAD)."
}

# Reason: "git branch -d" deletes only a branch that main already holds, and refuses anything else.
drop_test_branch() {
  local name=$1
  git switch --quiet main && git branch --quiet -d "$name" || return 1
  echo "Deleted branch $name. This folder is now on main."
}

state_file_set() {
  [ -n "${TF_STATE:-}" ] && return 0
  echo "TF_STATE is not set. Set the state file's path with: git config pipeline.stateFile <state-file>" >&2
  return 1
}

var_file_set() {
  [ -n "${TF_VARS:-}" ] && return 0
  echo "TF_VARS is not set. Set the settings file's path with: git config pipeline.varFile <settings-file>" >&2
  return 1
}

terraform_init() {
  terraform init -input=false -reconfigure -backend-config="path=$TF_STATE"
}

branch_check() {
  local run_branch=$1
  step "Check it is a test branch" check_test_branch "$run_branch"
  step "Check everything is committed" check_committed
  step "Check main has not moved past it" check_up_to_date
  step "Check the commit messages" ./scripts/commit-message.sh --range main..HEAD
}

quick_checks() {
  step "Lint and layout check of the shell scripts" env REQUIRE_SHELL_TOOLS=1 ./scripts/shell-checks.sh
  step "Secret scan of every commit" env REQUIRE_GITLEAKS=1 ./scripts/secret-scan.sh
  step "Script tests" env REQUIRE_BATS=1 ./scripts/script-tests.sh
  step "Check the state file setting" state_file_set
  step "Check the settings file setting" var_file_set
  step "Format check" terraform fmt -check -recursive -diff
  step "Docs check" terraform-docs --output-check .
  step "Init" terraform_init
  step "Validate" terraform validate
}

plan_stage() {
  step "Plan" terraform plan -input=false -var-file="$TF_VARS"
}

main_stage() {
  local run_branch=$1
  step "Add the changelog section" add_changelog "$(run_name)" "$(run_name)"
  step "Move main forward" move_main
  step "Delete the test branch" drop_test_branch "$run_branch"
}

run_stages() {
  local run_branch=$1
  run_stage "Branch check" branch_check "$run_branch"
  run_stage "Stage 1: quick checks" quick_checks
  run_stage "Stage 2: plan" plan_stage
  run_stage "Move main" main_stage "$run_branch"
}

main() {
  local run_start=$SECONDS
  cd "$(dirname "$0")/.." || exit 1
  run_stages "$(git branch --show-current)"
  printf '\n%s\n' "Pipeline passed ($((SECONDS - run_start))s)."
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  # Reason: without "trap ... INT", a tool that catches Ctrl-C could let the run carry on.
  trap 'exit 130' INT
  main
fi
