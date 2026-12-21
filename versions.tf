terraform {
  # Terraform 1.17 or any newer 1.x. An older or a 2.x Terraform stops at its first command, with its own message.
  required_version = "~> 1.17"

  # The lock file holds their checksums.
  # Reason: an upgrade can change how the infrastructure is built, so each provider is pinned exactly.
  required_providers {
    # Builds the kind cluster. This release carries kind v0.33.0 inside it.
    kind = {
      source  = "tehcyx/kind"
      version = "0.13.0"
    }
    # Applies these as plain Kubernetes files:
    # - the sync agent's install file
    # - its source
    # - its sync items
    # - the pipelines' access
    kubectl = {
      source  = "alekc/kubectl"
      version = "2.1.3"
    }
    # Reads back the token the cluster makes for the pipelines' login.
    # Reason: kubectl files can't return it.
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "3.5.0"
    }
    # Writes the pipelines' key file.
    local = {
      source  = "hashicorp/local"
      version = "2.9.1"
    }
  }

  # Its path is given at init (see README.md, State).
  # Reason: the state holds secrets, so it is kept on this machine, outside the repo.
  backend "local" {}
}
