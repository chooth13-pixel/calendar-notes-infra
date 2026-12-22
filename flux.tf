data "kubectl_file_documents" "flux_install" {
  content = file("${path.module}/flux/install.yaml")
}

locals {
  flux_documents = data.kubectl_file_documents.flux_install.manifests

  flux_namespaces  = { for key, doc in local.flux_documents : key => doc if yamldecode(doc).kind == "Namespace" }
  flux_types       = { for key, doc in local.flux_documents : key => doc if yamldecode(doc).kind == "CustomResourceDefinition" }
  flux_controllers = { for key, doc in local.flux_documents : key => doc if !contains(["Namespace", "CustomResourceDefinition"], yamldecode(doc).kind) }
}

resource "kubectl_manifest" "flux_namespaces" {
  for_each  = local.flux_namespaces
  yaml_body = each.value
}

resource "kubectl_manifest" "flux_types" {
  for_each   = local.flux_types
  yaml_body  = each.value
  depends_on = [kubectl_manifest.flux_namespaces]
}

resource "kubectl_manifest" "flux_controllers" {
  for_each   = local.flux_controllers
  yaml_body  = each.value
  depends_on = [kubectl_manifest.flux_types]
}
