# How the providers reach the cluster: its address and certificates come straight from the cluster resource, not from a login file.
# Reason: one apply can then build the cluster and everything on it.

provider "kubectl" {
  host                   = kind_cluster.this.endpoint
  client_certificate     = kind_cluster.this.client_certificate
  client_key             = kind_cluster.this.client_key
  cluster_ca_certificate = kind_cluster.this.cluster_ca_certificate
  # Reason: a wrong login file could point at another cluster, so there is never a fallback to one.
  load_config_file = false
}

provider "kubernetes" {
  host                   = kind_cluster.this.endpoint
  client_certificate     = kind_cluster.this.client_certificate
  client_key             = kind_cluster.this.client_key
  cluster_ca_certificate = kind_cluster.this.cluster_ca_certificate
}
