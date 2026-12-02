# calendar-notes-infra

The platform for calendar-notes as Terraform code: the local cluster, the image registry's link to it, the sync agent and what it follows, and the pipelines' access. Terraform builds the platform, and the sync agent alone manages what runs on it.

For now it builds the cluster and the registry's link to it. The sync agent and the pipelines' access are not in it yet.

## Contents

- [What it builds](#what-it-builds)
- [Getting started](#getting-started)
- [Before the first apply](#before-the-first-apply)
- [Settings](#settings)
- [State](#state)
- [Pipeline](#pipeline)
- [Script tests](#script-tests)

## What it builds

| File | What it builds |
|---|---|
| `versions.tf` | Nothing: it pins Terraform's version and the providers, and sets where the state lives |
| `variables.tf` | Nothing: it holds the settings (see Settings) |
| `cluster.tf` | The [kind](https://kind.sigs.k8s.io/) cluster, built by the [tehcyx/kind](https://registry.terraform.io/providers/tehcyx/kind/latest) provider, with a pinned node image and three addresses on `127.0.0.1`: the real app, the test stack and the dashboards |
| `registry.tf` | The link to the local image registry: the registry joins the cluster's network, and the node learns to fetch images named `localhost:5001/...` from it |

The provider can't change a running cluster, so a change to the cluster's settings, such as a port, replaces it. Everything inside it starts over, and the registry link is made again. The registry and its images are outside the cluster, so they stay.

## Getting started

Needs [Terraform](https://developer.hashicorp.com/terraform/install) 1.17 or any newer 1.x. An older or a 2.x Terraform stops at its first command, with a message naming the versions this repo accepts.

After cloning:

1. Fetch the script test tools: `git submodule update --init`
2. Turn on the git hooks: `git config core.hooksPath .githooks`
3. Set the state file's path (see State): `git config pipeline.stateFile <state-file>`

Changes are made on `dev`, where a commit starts nothing. A commit, merge or rebase on `main` starts the pipeline in that terminal, and waits for it.

An apply is always run by hand, never by the pipeline:

```sh
terraform init -backend-config="path=<state-file>"
terraform apply
```

## Before the first apply

- **Docker** is running. The cluster runs in it, and the registry link uses the `docker` command.
- **The image registry** exists: a container named `calendar-notes-registry`, at `localhost:5001`. It is set up by hand, as described in the `calendar-notes-gitops` README (Create the image registry), and Terraform never creates, changes or deletes it, so its images survive any rebuild of the cluster. Without it, the apply stops at the registry link with Docker's "No such object" error.
- **No cluster of the same name** exists outside Terraform. kind refuses a name already in use, so the apply stops. To hand an existing cluster over to Terraform, delete it first with `kind delete cluster --name <cluster-name>`, knowing that everything inside it is lost.

## Settings

The settings are in `variables.tf`. Their defaults are the real platform's values, so a real apply needs no settings file.

| Setting | What it is | Default |
|---|---|---|
| `cluster_name` | The cluster's name; its node container is `<cluster-name>-control-plane` | `calendar-notes` |
| `host_ports` | The ports on `127.0.0.1` for the real app, the test stack and the dashboards; they must all differ | `8080`, `8081`, `8082` |
| `kubeconfig_path` | The file where the cluster's login is saved | kind's usual login file |

The real app's port must never change on the real platform: the browser keeps its data per address, so a new port hides the saved events.

### Trying a change

To try a change without touching the real platform, build a trial cluster next to it, with its own name, ports, login file and state file. Put the trial values in a settings file outside the repo, such as `<trial-dir>/trial.tfvars`:

```hcl
cluster_name    = "calendar-notes-trial"
host_ports      = { app = 18080, test = 18081, dashboards = 18082 }
kubeconfig_path = "<trial-dir>/trial.kubeconfig"
```

Then apply it with the trial state, and destroy it when done:

```sh
terraform init -reconfigure -backend-config="path=<trial-dir>/trial.tfstate"
terraform apply -var-file="<trial-dir>/trial.tfvars"
terraform destroy -var-file="<trial-dir>/trial.tfvars"
```

The trial shares the registry with the real cluster. Its destroy leaves the registry as it is. Run `terraform init -reconfigure` with the real state's path afterwards, so the next command works on the real platform again.

## State

Terraform's state is its record of what it built. It can hold secrets in plain text, and Terraform hides them only on screen, so it is kept on this machine, outside the repo folder, and readable only by its owner (`chmod 600 <state-file>`).

The repo's backend is a local one with no path. The path is given at init, with `-backend-config="path=<state-file>"`. The pipeline takes it from `TF_STATE`, which the git hooks fill in from `git config pipeline.stateFile`, and stops with a message when it is not set.

As a second guard, `.gitignore` leaves out state files and their backups, Terraform's working folder, `.tfvars` files and saved plans. Terraform's lock file, `.terraform.lock.hcl`, is committed, so every run uses the same provider versions.

## Pipeline

`./scripts/pipeline.sh` runs the stages below, fastest first, and a failing stage stops the run. It never applies.

| Stage | What runs | What stops the run |
|---|---|---|
| 1. Quick checks | The script tests, a check that the state file's path is set, `terraform fmt -check -recursive -diff`, `terraform init` with the state file's path, then `terraform validate` | A failing script test, no state file path, a badly formatted file, an unsupported Terraform version, or invalid Terraform code |
| 2. Plan | `terraform plan`, which shows what an apply would change | A plan that can't be made |

## Script tests

The script tests use [bats](https://github.com/bats-core/bats-core), a test runner for bash scripts, with its `bats-support` and `bats-assert` helpers. All three are git submodules, copies of their own git repos kept inside this one: bats in `scripts/tests/bats/`, and the helpers in `scripts/tests/test_helper/`. Each is pinned to a release tag. Fetch them after cloning with `git submodule update --init`. To move to a newer one, check out its new tag in the submodule and commit the change.

### Bats submodules installation

The submodules were added once, with these commands from the repo root. A fresh clone doesn't need them: `git clone --recurse-submodules` or `git submodule update --init` fetches them.

```sh
git submodule add https://github.com/bats-core/bats-core.git scripts/tests/bats
git submodule add https://github.com/bats-core/bats-support.git scripts/tests/test_helper/bats-support
git submodule add https://github.com/bats-core/bats-assert.git scripts/tests/test_helper/bats-assert
```

Each one was then pinned to a release tag, by checking out the tag in the submodule and committing the change:

```sh
git -C scripts/tests/bats checkout v1.14.0
git -C scripts/tests/test_helper/bats-support checkout v0.3.0
git -C scripts/tests/test_helper/bats-assert checkout v2.2.4
```

### Layout and behavioral tests

All scripts live in `scripts/`: the pipeline and the script test runner, with the tests, their helpers and mock tools in `scripts/tests/`. The git hooks stay in `.githooks/`.

`./scripts/script-tests.sh` tests `pipeline.sh` itself, with no real Terraform. Stage 1 runs them, so a failing script test stops the run. A copy without the bats submodules skips them with a warning instead, and stage 1 passes, so a run in such a copy leaves `pipeline.sh` untested.

The behavioral tests (`scripts/tests/pipeline-run.bats`) run the whole script in a throwaway git repo. A mock `terraform` in `scripts/tests/fakes/` comes first on each test's own `PATH`, records each call and passes, and the throwaway repo's `scripts/script-tests.sh` is a mock too, so a test run never starts the script tests inside itself.

The tests follow [TESTS.md](TESTS.md), and the scripts follow [SCRIPTS.md](SCRIPTS.md).
