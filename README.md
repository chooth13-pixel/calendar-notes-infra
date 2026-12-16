# calendar-notes-infra

The infrastructure for calendar-notes as Terraform code: the local cluster, the image registry's link to it, the sync agent and what it follows, and the pipelines' access. Terraform builds the infrastructure, and the sync agent alone manages the web app that runs on it, described in `calendar-notes-gitops`. The observability stack, the shared services beside it, is installed by `calendar-notes-platform`'s own pipeline, not by the sync agent.

## Contents

- [What it builds](#what-it-builds)
- [Getting started](#getting-started)
- [Before the first apply](#before-the-first-apply)
- [Settings](#settings)
- [Applying](#applying)
- [After an apply](#after-an-apply)
- [Upgrading the sync agent](#upgrading-the-sync-agent)
- [Rebuilding the cluster](#rebuilding-the-cluster)
- [Rebuilding everything](#rebuilding-everything)
- [State](#state)
- [Pipeline](#pipeline)
  - [Script tests](#script-tests)
- [Commit messages](#commit-messages)
  - [Changelog](#changelog)

## What it builds

Terraform reads every `.tf` file in the folder as one setup, so each file holds one part. The names follow [HashiCorp's style guide](https://developer.hashicorp.com/terraform/language/style), with the resources split by topic.

| File | What it builds |
|---|---|
| `versions.tf` | Nothing: it pins Terraform's version and each provider, and sets where the state lives |
| `providers.tf` | Nothing: it tells the providers that work inside the cluster how to reach it, straight from the new cluster's address and certificates, so one apply builds the cluster and everything on it |
| `variables.tf` | Nothing: it holds the settings (see Settings) |
| `outputs.tf` | Nothing: it shows the deploy key's public half after an apply (see After an apply) |
| `cluster.tf` | The [kind](https://kind.sigs.k8s.io/) cluster, built by the [tehcyx/kind](https://registry.terraform.io/providers/tehcyx/kind/latest) provider, with a pinned node image and three addresses on `127.0.0.1`: the real app, the test stack and the dashboards |
| `registry.tf` | The link to the local image registry: the registry joins the cluster's network, and the node learns to fetch images named `localhost:5001/...` from it |
| `flux.tf` | The sync agent, [Flux](https://fluxcd.io/), from `flux/install.yaml`: its namespace, then its types, then its four controllers (source, kustomize, helm and notification) |
| `source-secrets.tf` | The sync agent's two secrets: a read-only deploy key for `calendar-notes-gitops` on GitHub, with GitHub's host keys, and the public half of the key that signs the live tag |
| `sync.tf` | What the sync agent follows, from `flux/sync/`: the signed `live` tag in `calendar-notes-gitops`, and the sync item that applies the web app |
| `access.tf` | The pipelines' own login, from `access/pipeline-access.yaml`, which can only create and wipe the test stack in the `calendar-notes-test` namespace, including its route to the shared https Gateway, its long-lived token, and the pipelines' key file |

The kind provider can't change a running cluster, so a change to the cluster's settings, such as a port, replaces it. Everything inside it starts over, the registry link is made again, the sync agent is installed again and brings back what runs on it, and the pipelines' key file is written again. The registry and its images are outside the cluster, so they stay.

## Getting started

Needs [Terraform](https://developer.hashicorp.com/terraform/install) 1.17 or any newer 1.x. An older or a 2.x Terraform stops at its first command, with a message naming the versions this repo accepts.

Also needs [terraform-docs](https://terraform-docs.io/user-guide/installation/) 0.25.x on the PATH, as the git hooks and the pipeline call it by name. It writes the Settings section's tables from `variables.tf` and `outputs.tf`. Any other version stops with a message naming the versions this repo accepts, as set in `.terraform-docs.yml`. With the git hooks on (see below), each commit off `main` writes the tables again and adds `README.md` to that commit, so they follow the code without a step by hand. As that adds the whole file, a commit stops while `README.md` has changes that aren't staged. The pipeline stops when they are out of date, such as after a commit made with the hooks skipped; run `terraform-docs .` to write them by hand.

After cloning:

1. Fetch the script test tools: `git submodule update --init`
2. Turn on the git hooks, and make a merge on `main` always a merge commit, which they refuse: `git config core.hooksPath .githooks` and `git config branch.main.mergeoptions --no-ff`
3. Set the state file's path (see State): `git config pipeline.stateFile <state-file>`
4. Write the settings file (see Settings), and set its path: `git config pipeline.varFile <settings-file>`

Changes are made on `dev`, where a commit starts nothing. When a change is ready, put it on a `test/<name>` branch, such as `test/registry-port`: a commit, merge or rebase there starts the pipeline in that terminal, and waits for it. Making a branch alone starts nothing, so make the test branch from `main`, then merge `dev` into it: that merge starts the run. A run that passes commits its changelog section and moves `main` forward to that commit, right after the tested one, deletes the test branch and leaves the folder on `main`. A failed run keeps its branch, to look into. A commit or merge on `main` is refused, because `main` only moves when a run passes. Other ways of moving `main` by hand, such as `git reset` or `git branch -f`, are not blocked, so only the pipeline should move `main`. See Pipeline.

## Before the first apply

- **Docker** is running. The cluster runs in it, and the registry link uses the `docker` command.
- **The release signing key** exists, the one that signs the live tag in `calendar-notes-gitops`. Only its public half is read, from the path in the settings file.
- **The image registry** exists: a container named `calendar-notes-registry`, at `localhost:5001`. Terraform never creates, changes or deletes it, so its images survive any rebuild of the cluster. Without it, the apply stops at the registry link with Docker's "No such object" error. Create it once, by hand:

```sh
docker run -d --restart=always -p 127.0.0.1:5001:5000 -e REGISTRY_STORAGE_DELETE_ENABLED=true --name calendar-notes-registry registry:3
```

`REGISTRY_STORAGE_DELETE_ENABLED=true` lets the `calendar-notes-gitops` pipeline's image cleanup remove images. Without it, the registry refuses every delete.

Reference: https://hub.docker.com/_/registry

> **Side note: moving from a setup made by hand.** Earlier, the cluster, the sync agent and its secrets were set up by hand, from the `calendar-notes-gitops` README. To move such a machine to Terraform:
>
> 1. Delete the old cluster first, because kind refuses a name already in use: `kind delete cluster --name <cluster-name>`. Everything inside it is lost, and the apply brings back what runs on it.
> 2. After the first apply, also remove the old deploy key on GitHub (see After an apply), since the sync agent now uses the one Terraform made.
> 3. If the registry was created without `REGISTRY_STORAGE_DELETE_ENABLED=true`, recreate it with the setting, keeping its images: rename the old container, start the new one on the old one's storage, then remove the old one.
>
>    ```sh
>    docker rename calendar-notes-registry calendar-notes-registry-old
>    docker stop calendar-notes-registry-old
>    docker run -d --restart=always -p 127.0.0.1:5001:5000 -e REGISTRY_STORAGE_DELETE_ENABLED=true --volumes-from calendar-notes-registry-old --name calendar-notes-registry registry:3
>    docker rm calendar-notes-registry-old
>    ```
>
>    A recreated registry isn't a change Terraform can see, so link it again by hand: `terraform apply -replace=terraform_data.registry_link -var-file="<settings-file>"`.

## Settings

The settings are in `variables.tf`. Where there is a default, it is the real infrastructure's value. The two file paths have none, because they differ on every machine, so every apply, and the pipeline, takes a settings file outside the repo.

<!-- BEGIN_TF_DOCS -->
### Inputs

| Name | Description | Default |
| ---- | ----------- | ------- |
| cluster\_name | Name of the kind cluster. Its node container is named after it, `<cluster_name>-control-plane`. | `"calendar-notes"` |
| host\_ports | Ports on 127.0.0.1 for the real app, the test stack and the dashboards. They must all differ. | <pre>{<br/>  "app": 8080,<br/>  "dashboards": 8082,<br/>  "test": 8081<br/>}</pre> |
| kubeconfig\_path | File where kind merges the cluster's login, next to any other clusters' logins in it. A path starting with `~` works. | `"~/.kube/config"` |
| pipeline\_kubeconfig\_path | Path where the pipelines' key file is written, outside the repos. A path starting with `~` works. It can only create and wipe the test stack. | n/a |
| signing\_key\_pub\_path | Path to the public half of the key that signs the live tag. A path starting with `~` works. The sync agent applies only a live tag signed by it. | n/a |

### Outputs

| Name | Description |
| ---- | ----------- |
| deploy\_key\_public | The deploy key's public half. Add it on GitHub, in the calendar-notes-gitops repo's Settings, then Deploy keys, with write access off. Until then the sync agent can't read the repo. |
<!-- END_TF_DOCS -->

The real settings file, such as `<settings-file>`:

```hcl
signing_key_pub_path     = "<signing-key>.pub"
pipeline_kubeconfig_path = "<key-file>"
```

The real app's port must never change on the real infrastructure: the browser keeps its data per address, so a new port hides the saved events.

### Trying a change

To try a change without touching the real infrastructure, build a trial cluster next to it, with its own name, ports, login file, key file and state file. Put the trial values in a settings file outside the repo, such as `<trial-dir>/trial.tfvars`:

```hcl
cluster_name             = "calendar-notes-trial"
host_ports               = { app = 18080, test = 18081, dashboards = 18082 }
kubeconfig_path          = "<trial-dir>/trial.kubeconfig"
signing_key_pub_path     = "<signing-key>.pub"
pipeline_kubeconfig_path = "<trial-dir>/trial-pipeline.kubeconfig"
```

Then apply it with the trial state, and destroy it when done:

```sh
terraform init -reconfigure -backend-config="path=<trial-dir>/trial.tfstate"
terraform apply -var-file="<trial-dir>/trial.tfvars"
terraform destroy -var-file="<trial-dir>/trial.tfvars"
```

The trial makes its own deploy key, so its sync agent can't read `calendar-notes-gitops` until that key's public half is added on GitHub too (see After an apply). Remove it there after the destroy. The trial shares the registry with the real cluster, and its destroy leaves the registry as it is. Run `terraform init -reconfigure` with the real state's path afterwards, so the next command works on the real infrastructure again.

## Applying

An apply is always run by hand, never by the pipeline, from `main`, which holds only changes whose run passed. The same command builds the infrastructure from nothing, and changes it later:

```sh
terraform init -reconfigure -backend-config="path=<state-file>"
terraform apply -var-file="<settings-file>"
```

The plan it shows first is the same one the pipeline shows. Type `yes` only once it shows what you expect.

## After an apply

### Add the deploy key on GitHub

The first apply makes a new deploy key. Until its public half is on GitHub, the sync agent can't read `calendar-notes-gitops`, and keeps trying every minute. Show it:

```sh
terraform output -raw deploy_key_public
```

On GitHub, in the `calendar-notes-gitops` repo's Settings, then Deploy keys, add it with write access off. GitHub may ask you to confirm your identity first, and the key is saved only after that.

A later apply, or a rebuild, keeps the same key as long as the state is kept, so this step is needed only once. A lost state makes a new key, and this step again.

### Check the infrastructure

Check that the sync agent runs, reads the signed `live` tag, and has applied the sync item:

```sh
flux check
flux get sources git
flux get kustomizations
```

The source should be ready on the `live` tag, and the sync item, `calendar-notes-prod`, ready.

The observability stack isn't part of the apply. Once the web app runs, install it with a `calendar-notes-platform` pipeline run (see its README).

Check what the pipelines' key file can do:

```sh
kubectl --kubeconfig <key-file> --context kind-calendar-notes auth whoami
kubectl --kubeconfig <key-file> --context kind-calendar-notes -n calendar-notes-test auth can-i create deployments
kubectl --kubeconfig <key-file> --context kind-calendar-notes -n calendar-notes-test auth can-i create httproutes.gateway.networking.k8s.io
kubectl --kubeconfig <key-file> --context kind-calendar-notes -n calendar-notes auth can-i create httproutes.gateway.networking.k8s.io
kubectl --kubeconfig <key-file> --context kind-calendar-notes -n calendar-notes auth can-i patch deployments
kubectl --kubeconfig <key-file> --context kind-calendar-notes auth can-i create namespaces
```

The first line should name `system:serviceaccount:calendar-notes-test:pipeline`. The second and third should say `yes`, and the last three `no`.

## Upgrading the sync agent

`flux/install.yaml` is Flux's own install file for one version, with the same four controllers as `flux install`. To upgrade, replace it with the new version's file from the new flux tool, then apply:

```sh
flux install --version=<new version> --export > flux/install.yaml
```

The desired state stays as it is, and the sync agent keeps running what it last applied while it is updated.

## Rebuilding the cluster

The kind provider can't change a running cluster, so a change to the cluster itself, such as a port or the node image, means a rebuild. A broken cluster is rebuilt the same way.

Don't apply a plan that shows `kind_cluster.this` must be replaced. The new cluster would come up empty, while Terraform still counts the sync agent and everything else on the old one as in place. Remove the cluster and everything on it first, then apply:

```sh
terraform destroy -target=kind_cluster.this -var-file="<settings-file>"
terraform apply -var-file="<settings-file>"
```

The first command removes the cluster and everything Terraform put on it, and Terraform warns that it was told to act on part of the infrastructure only. The deploy key doesn't depend on the cluster, so it stays in the state and on GitHub, and the rebuild needs no GitHub step. The second command builds the cluster again from the settings file, and everything on it.

What a rebuild keeps and loses:

- **Kept:** the image registry and its images, the deploy key, `calendar-notes-gitops` and its promoted release set, so the sync agent brings back the web app that ran before. The web app's saved events live in the browser, not the cluster, so they stay too, as long as the real app's port doesn't change.
- **Lost:** the observability stack, with the numbers, logs and scan findings it had kept. Install it again with a `calendar-notes-platform` pipeline run (see its README); its data starts again from empty.
- **Changed:** the cluster's admin login in `kubeconfig_path`, and the pipelines' key file, which the apply writes again.
- **While it runs:** the real app is down. A fresh cluster downloads every image at once, so the first start can take about ten minutes.

Then check the infrastructure as in After an apply, and install the observability stack again.

## Rebuilding everything

Rebuilding everything is a cluster rebuild that also makes a new deploy key, such as when the old key may have leaked. It needs the GitHub step again.

1. Remove everything Terraform built:

   ```sh
   terraform destroy -var-file="<settings-file>"
   ```

   This removes the cluster and everything on it, the pipelines' key file, the cluster's entries in `kubeconfig_path`, and the deploy key. The image registry and its images stay. So does the state file, now empty, so no new init is needed.
2. On GitHub, delete the old deploy key, whose private half is now gone.
3. Build everything again:

   ```sh
   terraform apply -var-file="<settings-file>"
   ```

4. Add the new deploy key on GitHub, as in After an apply.
5. Make the sync agent read the repo now, rather than at its next retry:

   ```sh
   flux reconcile source git calendar-notes-gitops
   ```

6. Check the infrastructure as in After an apply, and install the observability stack again. A fresh cluster can take about ten minutes to start.

If the state is lost, there is nothing to destroy. Delete the cluster with `kind delete cluster --name <cluster-name>`, because kind refuses a name already in use, then follow steps 2 to 6.

## State

Terraform's state is its record of what it built. It holds the infrastructure's secrets in plain text: the sync agent's deploy key, the pipelines' login and the cluster's admin login. Terraform hides them only on screen, so the state is kept on this machine, outside the repo folder, in a folder only its owner can open (`chmod 700 <state-dir>`). Terraform creates the state and its backup with the usual file permissions, so it is the folder that keeps them private, including backups made later.

The repo's backend is a local one with no path. The path is given at init, with `-backend-config="path=<state-file>"`. The pipeline takes it from `TF_STATE`, and the settings file from `TF_VARS`. The git hooks fill both in from `git config pipeline.stateFile` and `git config pipeline.varFile` when they are not already set, and the pipeline stops with a message when either is missing.

As a second guard, `.gitignore` leaves out state files and their backups, Terraform's working folder, `.tfvars` files and saved plans. Terraform's lock file, `.terraform.lock.hcl`, is committed, so every run uses the same provider versions.

## Pipeline

`./scripts/pipeline.sh` runs the stages below, fastest first, and a failing stage stops the run. It never applies. It runs only on a `test/<name>` branch, and the git hooks start it there (see Getting started).

```mermaid
flowchart TD
  dev["Work on dev: commits start nothing"] -- "finished work" --> start(["Commit, merge or rebase on a test/* branch"])
  start --> check{"Branch check"}
  check -- "other branch, uncommitted file, or main moved past it" --> refused(["Refused: nothing else runs"])
  check -- "ok" --> s1["Stage 1: quick checks"]
  s1 --> s2["Stage 2: plan"]
  s2 --> move["Move main forward, delete the test branch"]
  move --> passed(["Passed: the folder is on main"])
  s1 & s2 -- "fails" --> failed(["Failed: the branch is kept, main stays put"])
  passed -. "by hand" .-> apply["Apply, from main (see Applying)"]
```

| Stage | What runs | What stops the run |
|---|---|---|
| Branch check | Checks that the run is on a test branch, that every file is committed, that `main` has not moved since the branch began, and that every commit on the branch has a typed message (see Commit messages) | A commit message without a type; Any other branch, such as `dev`; an uncommitted or untracked file; or `main` having moved, because the two changes were never tested together. Bring the branch up to date with `main`, which starts a fresh run |
| 1. Quick checks | The script tests, checks that the state file's and the settings file's paths are set, `terraform fmt -check -recursive -diff`, `terraform-docs --output-check .`, `terraform init` with the state file's path, then `terraform validate` | A failing script test or missing bats submodules, no state file or settings file path, a badly formatted file, settings tables that don't match the code or an unsupported terraform-docs version, an unsupported Terraform version, or invalid Terraform code |
| 2. Plan | `terraform plan` with the settings file, which shows what an apply would change | A plan that can't be made |
| Move main | Adds the run's changelog section and commits it (see Changelog), then moves `main` forward to that commit, which only ever fast-forwards it, switches the folder to `main`, and deletes the test branch | `main` can't be fast-forwarded |

### Script tests

The script tests use [bats](https://github.com/bats-core/bats-core), a test runner for bash scripts, with its `bats-support` and `bats-assert` helpers. All three are git submodules, copies of their own git repos kept inside this one: bats in `scripts/tests/bats/`, and the helpers in `scripts/tests/test_helper/`. Each is pinned to a release tag. Fetch them after cloning with `git submodule update --init`. To move to a newer one, check out its new tag in the submodule and commit the change.

#### Bats submodules installation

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

#### Layout and behavioral tests

All scripts live in `scripts/`: the pipeline and the script test runner, with the tests, their helpers and mock tools in `scripts/tests/`. The git hooks stay in `.githooks/`: `pre-commit` and `pre-merge-commit` refuse a commit on `main`, `pre-commit` also writes the Settings section's tables and adds `README.md` to every other commit, and `post-commit`, `post-merge` and `post-rewrite` start the pipeline through `start-pipeline`, on a test branch only.

`./scripts/script-tests.sh` tests `pipeline.sh` itself, with no real Terraform. Stage 1 runs them, so a failing script test stops the run. Without the bats submodules, a run by hand skips them with a warning and passes, but a pipeline run fails, naming how to fetch them.

The behavioral tests run in a throwaway git repo. `scripts/tests/pipeline-run.bats` runs the whole pipeline there: the paths given to Terraform, that it never applies, that a pass moves `main` forward and deletes the test branch, that a failed plan leaves `main` and the branch alone, and the branch check's refusals. A mock `terraform` in `scripts/tests/fakes/` comes first on each test's own `PATH`, records each call and passes, or fails its plan when a test asks it to, and the throwaway repo's `scripts/script-tests.sh` is a mock too, so a test run never starts the script tests inside itself.

The tests follow [TESTS.md](TESTS.md), and the scripts follow [SCRIPTS.md](SCRIPTS.md).

## Commit messages

Every commit message follows [Conventional Commits](https://www.conventionalcommits.org/): a type, then `: ` and a short summary, such as `feat: add the week view`. A scope in brackets and a `!` for a breaking change are optional, such as `fix(form): keep the date on edit` or `feat!: drop the old storage`. Only the first line is checked; the body below it is free.

| Type | Use it for | Changelog heading |
|---|---|---|
| `fix(security)` | A security fix | Security |
| `feat` | A new feature | Added |
| `fix` | A bug fix | Fixed |
| `refactor`, `perf` | A code change that adds no feature and fixes no bug, or one that makes it faster | Changed |
| `docs`, `test`, `ci`, `chore`, `build`, `style`, `revert` | Docs, tests, the pipeline and other upkeep | Other |

`scripts/commit-message.sh` holds the rule. The `commit-msg` hook refuses a message without a type as you commit, and the pipeline's branch check refuses a test branch holding one, which also catches commits made with the hooks off. Git's own merge messages, which start with `Merge `, are let through. To check a branch before its run: `./scripts/commit-message.sh --range main..HEAD`.

### Changelog

`CHANGELOG.md` gets a section for each passed run, named by its date and the tested commit, such as `2026-12-06 (abc1234)`, newest first. The pipeline writes it as its last step before `main` moves: [git-cliff](https://git-cliff.org/) builds it from the commit messages since the last changelog commit, grouped under the headings above, as `cliff.toml` sets out. The pipeline commits it as `docs: changelog for <name>` with the hooks off, so it starts no run, and `main` then moves forward to that commit, right after the tested one. A failed run adds no section.

The pipeline needs git-cliff 2.14 or later. Download it from its [releases page](https://github.com/orhun/git-cliff/releases) and point this copy at it once; the setting stays in `.git/config`, which is never committed:
```sh
git config pipeline.gitCliff <tools-dir>/git-cliff
```
A run started by a hook takes `CLIFF` from that setting when it is not already set. Without either, the pipeline uses the git-cliff on the PATH.
