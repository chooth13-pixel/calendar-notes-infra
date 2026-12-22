locals {
  registry_container = "calendar-notes-registry"
  registry_address   = "localhost:5001"
  node_container     = "${var.cluster_name}-control-plane"
}

resource "terraform_data" "registry_link" {
  # Reason: a new node starts without the link, so this runs again whenever the cluster is rebuilt.
  triggers_replace = [kind_cluster.this.id]

  provisioner "local-exec" {
    # Reason: the join is skipped when the registry is already on the kind network, because it stays joined across rebuilds, and joining twice fails.
    command = <<-EOT
      set -e
      if [ "$(docker inspect -f '{{if index .NetworkSettings.Networks "kind"}}joined{{end}}' ${local.registry_container})" != joined ]; then
        docker network connect kind ${local.registry_container}
      fi
      docker exec ${local.node_container} mkdir -p /etc/containerd/certs.d/${local.registry_address}
      docker exec ${local.node_container} sh -c 'echo "[host.\"http://${local.registry_container}:5000\"]" > /etc/containerd/certs.d/${local.registry_address}/hosts.toml'
    EOT
  }
}
