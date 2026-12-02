# What the sync agent follows: the source (flux/sync/source.yaml), the signed promoted tag in calendar-notes-gitops on GitHub, and the two sync items that apply it, the web app (flux/sync/apply.yaml) and the observability stack (flux/sync/observability.yaml). From here on the sync agent alone manages what runs on the cluster.

# The source. It needs Flux's controllers running and both secrets in place.
resource "kubectl_manifest" "sync_source" {
  yaml_body = file("${path.module}/flux/sync/source.yaml")

  depends_on = [
    kubectl_manifest.flux_controllers,
    kubernetes_secret_v1.deploy_key,
    kubernetes_secret_v1.signers,
  ]
}

# The two sync items. The apply doesn't wait for them to be ready: until the deploy key's public half is on GitHub, the source can't read the repo, and the sync agent keeps retrying on its own.
resource "kubectl_manifest" "sync_items" {
  for_each  = toset(["apply.yaml", "observability.yaml"])
  yaml_body = file("${path.module}/flux/sync/${each.key}")

  depends_on = [kubectl_manifest.sync_source]
}
