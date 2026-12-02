# The platform as Terraform code: the Terraform version, the providers it uses and where its state lives.
terraform {
  # Terraform 1.17 or any newer 1.x. An older or a 2.x Terraform stops at its first command, with its own message.
  required_version = "~> 1.17"

  # Each provider is pinned exactly, because an upgrade can change how the platform is built. The lock file holds their checksums.
  required_providers {
    # Builds the kind cluster. This release carries kind v0.33.0 inside it.
    kind = {
      source  = "tehcyx/kind"
      version = "0.13.0"
    }
    # Applies the sync agent's install file, its source, its sync items and the pipelines' access, as plain Kubernetes files.
    kubectl = {
      source  = "alekc/kubectl"
      version = "2.1.3"
    }
    # Reads back the token the cluster makes for the pipelines' login, which kubectl files can't return.
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "3.5.0"
    }
    # Makes the sync agent's read-only deploy key.
    tls = {
      source  = "hashicorp/tls"
      version = "4.4.2"
    }
    # Reads GitHub's published host keys, so the sync agent knows it is talking to GitHub.
    http = {
      source  = "hashicorp/http"
      version = "3.6.3"
    }
    # Writes the pipelines' key file.
    local = {
      source  = "hashicorp/local"
      version = "2.9.1"
    }
  }

  # The state is kept on this machine, outside the repo, because it holds secrets. Its path is given at init (see README.md, State).
  backend "local" {}
}
