# The values that can change between machines or for a trial run. The defaults are the real platform's values, so a real apply needs no settings file.

variable "cluster_name" {
  description = "Name of the kind cluster. Its node container is named after it, <cluster_name>-control-plane."
  type        = string
  default     = "calendar-notes"
}

variable "host_ports" {
  description = "Ports on 127.0.0.1 for the real app, the test stack and the dashboards."
  type = object({
    app        = number
    test       = number
    dashboards = number
  })
  # The real app's port must never change on the real platform: the browser keeps its data per address, so a new port hides the saved events.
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
  description = "File where the cluster's login is saved. Unset, kind's usual login file is used."
  type        = string
  default     = null
}
