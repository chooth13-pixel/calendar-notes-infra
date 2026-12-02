# The platform as Terraform code: the Terraform version, the providers it uses and where its state lives.
terraform {
  # Terraform 1.17 or any newer 1.x. An older or a 2.x Terraform stops at its first command, with its own message.
  required_version = "~> 1.17"

  required_providers {
    # Builds the kind cluster. Pinned exactly, because a provider upgrade can change how the cluster is built. This release carries kind v0.33.0 inside it.
    kind = {
      source  = "tehcyx/kind"
      version = "0.13.0"
    }
  }

  # The state is kept on this machine, outside the repo, because it can hold secrets. Its path is given at init (see README.md, State).
  backend "local" {}
}
