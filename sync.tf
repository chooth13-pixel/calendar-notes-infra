# What the sync agent follows: the source (flux/sync/source.yaml), the signed live tag in calendar-notes-gitops on GitHub, and the sync item that applies the web app (flux/sync/apply.yaml). From here on the sync agent alone manages the web app on the cluster. The observability stack is installed by calendar-notes-platform's own pipeline, not by the sync agent.

# Reason: it needs Flux's controllers running and both secrets in place, so it waits for them.
resource "kubectl_manifest" "sync_source" {
  yaml_body = file("${path.module}/flux/sync/source.yaml")

  depends_on = [
    kubectl_manifest.flux_controllers,
    kubernetes_secret_v1.deploy_key,
    kubernetes_secret_v1.signers,
  ]
}

# Reason: the list keeps its address, sync_items["apply.yaml"], so Terraform never replaces it, which would remove the web app with it.
# Reason: until the deploy key's public half is on GitHub, the source can't read the repo, and the sync agent keeps retrying on its own, so the apply doesn't wait for it to be ready.
resource "kubectl_manifest" "sync_items" {
  for_each  = toset(["apply.yaml"])
  yaml_body = file("${path.module}/flux/sync/${each.key}")

  depends_on = [kubectl_manifest.sync_source]
}
