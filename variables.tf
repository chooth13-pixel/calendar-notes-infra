# The values that can change between machines or for a trial run. Where there is a default, it is the real infrastructure's value. The two file paths have none, because they differ on every machine, so every apply needs a settings file that gives them.

variable "cluster_name" {
  description = "Name of the kind cluster. Its node container is named after it, `<cluster_name>-control-plane`."
  type        = string
  default     = "calendar-notes"
}

variable "host_ports" {
  description = "Ports on 127.0.0.1 for the real app, the test stack and the dashboards. They must all differ."
  type = object({
    app        = number
    test       = number
    dashboards = number
  })
  # Reason: the browser keeps its data per address, so a new port hides the saved events, and the real app's port must never change on the real infrastructure.
  default = {
    app        = 8080
    test       = 8081
    dashboards = 8082
  }

  validation {
    condition     = length(distinct([var.host_ports.app, var.host_ports.test, var.host_ports.dashboards])) == 3
    error_message = "The three host ports must all be different, so the real app, the test stack and the dashboards never share browser storage."
  }
}

variable "kubeconfig_path" {
  description = "File where kind merges the cluster's login, next to any other clusters' logins in it. A path starting with `~` works."
  type        = string
  default     = "~/.kube/config"
}

variable "signing_key_pub_path" {
  description = "Path to the public half of the key that signs the live tag. A path starting with `~` works. The sync agent applies only a live tag signed by it."
  type        = string
}

variable "pipeline_kubeconfig_path" {
  description = "Path where the pipelines' key file is written, outside the repos. A path starting with `~` works. It can only create and wipe the test stack."
  type        = string
}
