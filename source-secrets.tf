# The two secrets the sync agent needs to follow the promoted desired state on GitHub: a read-only deploy key to read the repo, and the trusted signing key to check the live tag. They live in the flux-system namespace, where the source looks for them.

# The deploy key pair. Its public half is added on GitHub by hand, once (see outputs.tf and README.md). The private half stays in this state while the state is kept, so a rebuild reuses it and needs no new GitHub step.
resource "tls_private_key" "deploy" {
  algorithm = "ED25519"
}

# GitHub's published host keys.
# Reason: the sync agent then connects only to the real GitHub.
data "http" "github_meta" {
  url             = "https://api.github.com/meta"
  request_headers = { Accept = "application/vnd.github+json" }

  lifecycle {
    postcondition {
      condition     = self.status_code == 200
      error_message = "GitHub's API did not answer with its host keys, so the deploy key secret can't be made. Try again later."
    }
  }
}

locals {
  # One known_hosts line per GitHub host key, in the form ssh expects: "github.com <key type> <key>".
  github_known_hosts = join("\n", [for key in jsondecode(data.http.github_meta.response_body).ssh_keys : "github.com ${key}"])
}

# The deploy key secret, in the shape `flux create secret git` makes: the private key, its public half and GitHub's host keys.
resource "kubernetes_secret_v1" "deploy_key" {
  metadata {
    name      = "calendar-notes-gitops-deploy-key"
    namespace = "flux-system"
  }

  data = {
    "identity"     = tls_private_key.deploy.private_key_openssh
    "identity.pub" = tls_private_key.deploy.public_key_openssh
    "known_hosts"  = local.github_known_hosts
  }

  depends_on = [kubectl_manifest.flux_namespaces]
}

# The trusted signing key: only the public half of the key that signs the live tag. Its name must end in .sshpub.
# Reason: it is not a secret, but Flux reads trusted keys from a secret.
resource "kubernetes_secret_v1" "signers" {
  metadata {
    name      = "calendar-notes-gitops-signers"
    namespace = "flux-system"
  }

  data = {
    "release-signer.sshpub" = file(pathexpand(var.signing_key_pub_path))
  }

  depends_on = [kubectl_manifest.flux_namespaces]
}
