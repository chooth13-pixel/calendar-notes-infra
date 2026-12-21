#!/usr/bin/env bash
#
# The calendar-notes-infra pipeline. Stages run fastest first, and a failing stage stops the run. It never applies: an apply is always run by hand, from main.
# It runs only on a test branch, and main moves forward only when a run passes, so main holds only changes whose run passed.
#
#   Branch check:          these all hold:
#     - the run is on a test branch
#     - everything is committed
#     - main has not moved past it
#     - every commit on the branch has a typed message (scripts/commit-message.sh)
#   Stage 1, quick checks: these run, in order:
#     - lint and layout check of the shell scripts (scripts/shell-checks.sh), which fails when ShellCheck or shfmt is missing
#     - a secret scan of every commit (scripts/secret-scan.sh), which fails when gitleaks is missing
#     - script tests, which fail when bats is missing
#     - checks that the state file and the settings file are given
#     - format check
#     - docs check of the settings tables
#     - init and validate of the Terraform code
#   Stage 2, plan:         a plan with the settings file, which shows what an apply would change.
#   Move main:             a CHANGELOG.md section for this run, named by its date and commit, is built by git-cliff from the commit messages and committed with the hooks off. main then moves forward to that commit, the folder switches to main, and the test branch is deleted.

########################
### Pipeline definitions
########################

set -uo pipefail

# The git-cliff to use, which writes the changelog. CLIFF can name another one, such as a copy that is not on the PATH.
readonly cliff="${CLIFF:-git-cliff}"

## Stages and steps

# fail_run: prints which step failed, and ends the whole run.
# Reason: "current_stage" is a local variable of run_stage, and bash lets a function see the local variables of the functions that called it, so every step inside a stage can read it.
# Use it as: fail_run "<step name>"
fail_run() {
  local step_name=$1
  echo
  echo "FAILED: $current_stage, at \"$step_name\". The run stops here."
  exit 1
}

# step_header: prints the name of the step that starts now.
# Use it as: step_header "<name>"
step_header() {
  local name=$1
  echo
  echo "--- $name"
}

# step: runs one step of a stage. A failing step ends the whole run.
# Use it as: step "<name>" <command> <arguments>
step() {
  local name=$1
  shift
  step_header "$name"
  "$@" || fail_run "$name"
}

# run_stage: runs one stage, then prints its result and time. Any arguments after the stage function go to it.
# Use it as: run_stage "<name>" <stage function> <arguments>
run_stage() {
  local current_stage=$1 stage_function=$2
  local stage_start=$SECONDS
  printf '\n%s\n' "=== $current_stage"
  "$stage_function" "${@:3}"
  printf '\n%s\n' "PASSED: $current_stage ($((SECONDS - stage_start))s)"
}

## Branch check

# check_test_branch: fails unless the run is on a test branch, such as test/registry-port.
# Use it as: check_test_branch "<branch>"
check_test_branch() {
  local name=$1
  [[ "$name" == test/* ]] && return 0
  echo "This run is on \"${name:-no branch}\", not a test branch. Put the change on a test/<name> branch (see README.md, Pipeline)."
  return 1
}

# check_committed: fails when any file is uncommitted or untracked, and names those files.
# Reason: the stages read the files on disk, but main moves to the commit, so the two must match.
check_committed() {
  local changes
  changes=$(git status --porcelain)
  [ -z "$changes" ] && return 0
  printf '%s\n%s\n' "These files are not committed. Commit them on the test branch, or remove them, then run again:" "$changes"
  return 1
}

# check_up_to_date: fails when main has moved past this branch, because the two changes were never tested together.
check_up_to_date() {
  git merge-base --is-ancestor main HEAD && return 0
  echo "main has moved since this branch began. Bring the branch up to date with main, which starts a fresh run."
  return 1
}

## Changelog

# changelog_start: prints where the new section's commits start: the last changelog commit, or main when there is none yet.
changelog_start() {
  local last
  last=$(git log -1 --format=%H --grep='^docs: changelog for ' HEAD)
  echo "${last:-main}"
}

# write_changelog: puts a section, built by git-cliff from the commit messages since the last changelog commit, above the newest section in CHANGELOG.md. A range with no typed commit gets its heading only.
# Use it as: write_changelog "<heading>"
write_changelog() {
  local heading=$1 section
  section=$("$cliff" --config cliff.toml --unreleased --tag "$heading" "$(changelog_start)..HEAD") || return 1
  section="${section:-## $heading}" awk '!done && /^## /{print ENVIRON["section"]; print ""; done=1} {print} END{if(!done){print ""; print ENVIRON["section"]}}' CHANGELOG.md > CHANGELOG.md.new && mv CHANGELOG.md.new CHANGELOG.md
}

# run_name: prints this run's name for the changelog, as this repo has no versions: today's date and the tested commit, such as "2026-12-06 (abc1234)".
run_name() {
  echo "$(date +%F) ($(git rev-parse --short HEAD))"
}

# add_changelog: writes the section and commits it on the test branch as "docs: changelog for <version>", so main moves to that commit. Git hooks are off for the commit, so it starts no run.
# Use it as: add_changelog "<heading>" "<version>"
add_changelog() {
  local heading=$1 version=$2
  write_changelog "$heading" || return 1
  git add CHANGELOG.md && git -c core.hooksPath=/dev/null commit --quiet --message "docs: changelog for $version" || return 1
  echo "CHANGELOG.md has a new section: $heading."
}

## Moving main

# move_main: moves main forward to the current commit.
# Reason: "git fetch . HEAD:main" only fast-forwards main, and refuses anything else.
move_main() {
  git fetch --quiet . HEAD:main || return 1
  echo "main is now at $(git rev-parse --short HEAD)."
}

# drop_test_branch: switches this folder to main, which now holds the same commit, so no file changes, then deletes the test branch that passed.
# Reason: "git branch -d" deletes only a branch that main already holds, and refuses anything else.
# Use it as: drop_test_branch "<branch>"
drop_test_branch() {
  local name=$1
  git switch --quiet main && git branch --quiet -d "$name" || return 1
  echo "Deleted branch $name. This folder is now on main."
}

## Terraform

# state_file_set: checks that the state file's path is given, and says how to give it when it isn't.
state_file_set() {
  [ -n "${TF_STATE:-}" ] && return 0
  echo "TF_STATE is not set. Set the state file's path with: git config pipeline.stateFile <state-file>" >&2
  return 1
}

# var_file_set: checks that the settings file's path is given, and says how to give it when it isn't. The file holds the settings that have no default, such as personal paths.
var_file_set() {
  [ -n "${TF_VARS:-}" ] && return 0
  echo "TF_VARS is not set. Set the settings file's path with: git config pipeline.varFile <settings-file>" >&2
  return 1
}

# init: prepares Terraform's working folder, with the state file outside the repo. "-reconfigure" takes the given path even when an earlier init used another one.
init() {
  terraform init -input=false -reconfigure -backend-config="path=$TF_STATE"
}

## Stages

# Use it as: run_stage "<name>" branch_check "<branch>"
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
  step "Init" init
  step "Validate" terraform validate
}

plan_stage() {
  step "Plan" terraform plan -input=false -var-file="$TF_VARS"
}

# Use it as: run_stage "<name>" main_stage "<branch>"
main_stage() {
  local run_branch=$1
  step "Add the changelog section" add_changelog "$(run_name)" "$(run_name)"
  step "Move main forward" move_main
  step "Delete the test branch" drop_test_branch "$run_branch"
}

# run_stages: runs every stage in order, on the branch the run started on.
# Use it as: run_stages "<branch>"
run_stages() {
  local run_branch=$1
  run_stage "Branch check" branch_check "$run_branch"
  run_stage "Stage 1: quick checks" quick_checks
  run_stage "Stage 2: plan" plan_stage
  run_stage "Move main" main_stage "$run_branch"
}

# main: runs the pipeline from the repo folder, one up from this script's folder, so it works from any folder.
main() {
  local run_start=$SECONDS
  cd "$(dirname "$0")/.." || exit 1
  run_stages "$(git branch --show-current)"
  printf '\n%s\n' "Pipeline passed ($((SECONDS - run_start))s)."
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  # Reason: without "trap ... INT", bash stops on Ctrl-C only when the command running then was killed by it, so a tool that catches Ctrl-C could let the run carry on; with it, the run ends as soon as that command returns, with 130, the usual code for Ctrl-C.
  trap 'exit 130' INT
  main
fi
