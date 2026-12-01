# The platform as Terraform code. Empty for now: the pipeline is proven before any real resource is added.
terraform {
  # Terraform 1.17 or any newer 1.x. An older or a 2.x Terraform stops at its first command, with its own message.
  required_version = "~> 1.17"

  # The state is kept on this machine, outside the repo, because it can hold secrets. Its path is given at init (see README.md, State).
  backend "local" {}
}
