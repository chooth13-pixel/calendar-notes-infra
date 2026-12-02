#!/usr/bin/env bash
#
# The calendar-notes-infra pipeline. Stages run fastest first, and a failing stage stops the run. It never applies: an apply is always run by hand.
#
#   Stage 1, quick checks: script tests, checks that the state file and the settings file are given, format check, then init and validate of the Terraform code.
#   Stage 2, plan:         a plan with the settings file, which shows what an apply would change.

########################
### Pipeline definitions
########################

# (-u) treat an unset variable as an error, and (-o pipefail) treat a chain of commands joined by "|" fail when any command in it fails.
set -uo pipefail

## Stages and steps

# fail_run: prints which step failed, and ends the whole run.
# "current_stage" is a local variable of run_stage. Bash lets a function see the local variables of the functions that called it, so every step inside a stage can read it.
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

# run_stage: runs one stage, then prints its result and time.
# Use it as: run_stage "<name>" <stage function>
run_stage() {
  local current_stage=$1 stage_function=$2
  local stage_start=$SECONDS
  printf '\n%s\n' "=== $current_stage"
  "$stage_function"
  printf '\n%s\n' "PASSED: $current_stage ($((SECONDS - stage_start))s)"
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

quick_checks() {
  step "Script tests" ./scripts/script-tests.sh
  step "Check the state file setting" state_file_set
  step "Check the settings file setting" var_file_set
  step "Format check" terraform fmt -check -recursive -diff
  step "Init" init
  step "Validate" terraform validate
}

plan_stage() {
  step "Plan" terraform plan -input=false -var-file="$TF_VARS"
}

# main: runs the pipeline from the repo folder, one up from this script's folder, so it works from any folder.
main() {
  local run_start=$SECONDS
  cd "$(dirname "$0")/.." || exit 1
  run_stage "Stage 1: quick checks" quick_checks
  run_stage "Stage 2: plan" plan_stage
  printf '\n%s\n' "Pipeline passed ($((SECONDS - run_start))s)."
}

# The run starts only when this file is run, not when it is loaded with "source".
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  # "trap ... INT" ends the run on Ctrl-C as soon as the command running then returns, with 130, the usual code for Ctrl-C.
  trap 'exit 130' INT
  main
fi
