# The secret the sync agent needs to follow the promoted desired state on GitHub: the trusted signing key, to check the live tag. It lives in the flux-system namespace, where the source looks for it.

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
