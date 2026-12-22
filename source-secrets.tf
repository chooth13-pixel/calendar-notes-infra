# Reason: this is only the public key, kept in a secret because Flux reads trusted keys from one, and its name must end in .sshpub.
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
