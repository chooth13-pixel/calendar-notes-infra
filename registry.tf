# The link between the cluster and the local image registry. The registry container itself is set up by hand (see README.md, Before the first apply).
# Reason: the registry stays outside Terraform, so its images survive any rebuild of the cluster.

locals {
  registry_container = "calendar-notes-registry"
  # The address the desired state uses for images, such as localhost:5001/calendar-notes-web.
  registry_address = "localhost:5001"
  node_container   = "${var.cluster_name}-control-plane"
}

resource "terraform_data" "registry_link" {
  # Reason: a new node starts without the link, so this runs again whenever the cluster is rebuilt.
  triggers_replace = [kind_cluster.this.id]

  provisioner "local-exec" {
    # Joins the registry to the kind network if it isn't joined yet, then tells the node's container runtime to fetch images named localhost:5001/... from the registry container.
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
