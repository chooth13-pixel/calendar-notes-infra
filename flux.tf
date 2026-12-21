# The sync agent, Flux, at its pinned version. flux/install.yaml is Flux's own install file for that version, with the same four controllers as `flux install`:
# - source
# - kustomize
# - helm
# - notification
# To upgrade Flux, replace the file with the output of `flux install --version=<new version> --export` from the new flux tool, then apply.

# Splits the install file into its separate Kubernetes documents.
# Reason: reading the file needs no cluster, so a plan works before the cluster exists.
data "kubectl_file_documents" "flux_install" {
  content = file("${path.module}/flux/install.yaml")
}

locals {
  flux_documents = data.kubectl_file_documents.flux_install.manifests

  # Reason: each group needs the one before it to exist first, so the install file is applied in three groups, in order.
  flux_namespaces  = { for key, doc in local.flux_documents : key => doc if yamldecode(doc).kind == "Namespace" }
  flux_types       = { for key, doc in local.flux_documents : key => doc if yamldecode(doc).kind == "CustomResourceDefinition" }
  flux_controllers = { for key, doc in local.flux_documents : key => doc if !contains(["Namespace", "CustomResourceDefinition"], yamldecode(doc).kind) }
}

# Group 1: the flux-system namespace, which everything else lives in.
resource "kubectl_manifest" "flux_namespaces" {
  for_each  = local.flux_namespaces
  yaml_body = each.value
}

# Group 2: Flux's own types, such as GitRepository and Kustomization, so the cluster understands them.
resource "kubectl_manifest" "flux_types" {
  for_each   = local.flux_types
  yaml_body  = each.value
  depends_on = [kubectl_manifest.flux_namespaces]
}

# Group 3: the controllers and everything they need, such as their accounts, permissions and network rules. The apply waits until each controller is running.
resource "kubectl_manifest" "flux_controllers" {
  for_each   = local.flux_controllers
  yaml_body  = each.value
  depends_on = [kubectl_manifest.flux_types]
}
