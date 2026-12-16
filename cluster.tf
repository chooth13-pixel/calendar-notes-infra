# The kind cluster, with its three local-only addresses. The provider can't change a running cluster, so any change here replaces it, and everything inside it starts over.

locals {
  # Reason: pinned with its fingerprint, so neither a kind nor a provider upgrade can change the Kubernetes version.
  node_image = "kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5"

  # Each node port inside the cluster, mapped to its port on 127.0.0.1. The node ports are fixed; the host ports come from var.host_ports.
  port_mappings = {
    30080 = var.host_ports.app
    30081 = var.host_ports.test
    30082 = var.host_ports.dashboards
  }
}

resource "kind_cluster" "this" {
  name           = var.cluster_name
  node_image     = local.node_image
  wait_for_ready = true
  # Reason: left empty, the provider would also drop a copy of the admin login, <cluster-name>-config, into the folder Terraform runs from, so it is always a real path.
  kubeconfig_path = pathexpand(var.kubeconfig_path)

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = "control-plane"

      dynamic "extra_port_mappings" {
        for_each = local.port_mappings
        content {
          container_port = extra_port_mappings.key
          host_port      = extra_port_mappings.value
          # Reason: local only, so nothing outside this machine can reach the infrastructure.
          listen_address = "127.0.0.1"
          protocol       = "TCP"
        }
      }
    }
  }

  # Reason: the provider records the login path when it creates the cluster, and a change would replace it, so a changed path setting takes effect only at the next fresh build.
  lifecycle {
    ignore_changes = [kubeconfig_path]
  }
}
