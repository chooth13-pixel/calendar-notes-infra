# The pipelines' access: their own login, which can only create and wipe the test stack, its long-lived token, and the key file the pipelines use. access/pipeline-access.yaml holds the namespace, the login and what it may do.

data "kubectl_file_documents" "pipeline_access" {
  content = file("${path.module}/access/pipeline-access.yaml")
}

locals {
  access_documents  = data.kubectl_file_documents.pipeline_access.manifests
  access_namespaces = { for key, doc in local.access_documents : key => doc if yamldecode(doc).kind == "Namespace" }
  access_rules      = { for key, doc in local.access_documents : key => doc if yamldecode(doc).kind != "Namespace" }
}

# Reason: the login and its rules live in the test namespace, so it comes first.
resource "kubectl_manifest" "access_namespaces" {
  for_each  = local.access_namespaces
  yaml_body = each.value
}

# The login, its role and the binding between them.
resource "kubectl_manifest" "access_rules" {
  for_each   = local.access_rules
  yaml_body  = each.value
  depends_on = [kubectl_manifest.access_namespaces]
}

# The login's long-lived token. The cluster fills it in; Terraform waits for it, then reads it back for the key file. It works until this secret is deleted.
resource "kubernetes_secret_v1" "pipeline_token" {
  metadata {
    name      = "pipeline-token"
    namespace = "calendar-notes-test"
    annotations = {
      "kubernetes.io/service-account.name" = "pipeline"
    }
  }

  type                           = "kubernetes.io/service-account-token"
  wait_for_service_account_token = true

  depends_on = [kubectl_manifest.access_rules]
}

locals {
  # Reason: the key file's cluster and context are named like kind's own, kind-<cluster name>, which the pipeline scripts expect.
  pipeline_context = "kind-${var.cluster_name}"
}

# The pipelines' key file, outside the repos and readable only by its owner. It holds the cluster's address and certificate, and the login's token, so it changes whenever the cluster is rebuilt.
resource "local_sensitive_file" "pipeline_kubeconfig" {
  filename             = pathexpand(var.pipeline_kubeconfig_path)
  file_permission      = "0600"
  directory_permission = "0700"

  content = yamlencode({
    apiVersion      = "v1"
    kind            = "Config"
    current-context = local.pipeline_context
    clusters = [{
      name = local.pipeline_context
      cluster = {
        server                     = kind_cluster.this.endpoint
        certificate-authority-data = base64encode(kind_cluster.this.cluster_ca_certificate)
      }
    }]
    users = [{
      name = "pipeline"
      user = { token = kubernetes_secret_v1.pipeline_token.data.token }
    }]
    contexts = [{
      name = local.pipeline_context
      context = {
        cluster   = local.pipeline_context
        user      = "pipeline"
        namespace = "calendar-notes-test"
      }
    }]
  })
}
