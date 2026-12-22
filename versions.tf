terraform {
  required_version = "~> 1.17"

  required_providers {
    # Reason: this provider release carries kind v0.33.0 inside it, so bumping it changes the kind version.
    kind = {
      source  = "tehcyx/kind"
      version = "0.13.0"
    }
    kubectl = {
      source  = "alekc/kubectl"
      version = "2.1.3"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "3.5.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "2.9.1"
    }
  }

  backend "local" {}
}
