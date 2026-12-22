resource "kubectl_manifest" "sync_source" {
  yaml_body = file("${path.module}/flux/sync/source.yaml")

  depends_on = [
    kubectl_manifest.flux_controllers,
    kubernetes_secret_v1.signers,
  ]
}

# Reason: the list keeps its address, sync_items["apply.yaml"], so Terraform never replaces it, which would remove the web app with it.
resource "kubectl_manifest" "sync_items" {
  for_each  = toset(["apply.yaml"])
  yaml_body = file("${path.module}/flux/sync/${each.key}")

  depends_on = [kubectl_manifest.sync_source]
}
