variable "control_node_ip" {
  description = "IP address of the Control Node VM (Node 0), reachable from where terraform apply is run."
  type        = string
}

variable "control_node_user" {
  description = "SSH username on the Control Node."
  type        = string
  default     = "ubuntu"
}

variable "managed_node_ip" {
  description = "IP address of the Managed Node VM (Node 1)."
  type        = string
}

variable "managed_node_user" {
  description = "SSH username on the Managed Node."
  type        = string
  default     = "ubuntu"
}

variable "ssh_port" {
  description = "SSH port used on the managed node."
  type        = number
  default     = 22
}

variable "ssh_connect_timeout" {
  description = "Timeout for the SSH connectivity check against the managed node."
  type        = string
  default     = "15s"
}

variable "inventory_output_path" {
  description = "Path (relative to this terraform/ directory) where the generated Ansible inventory is written."
  type        = string
  default     = "../ansible/inventory/hosts.ini"
}

variable "ansible_playbook_path" {
  description = "Path (relative to this terraform/ directory) to the Ansible playbook executed when run_ansible_on_apply = true."
  type        = string
  default     = "../ansible/playbooks/site.yml"
}

variable "run_ansible_on_apply" {
  description = "If true, terraform apply will automatically trigger `ansible-playbook` against the managed node after verifying SSH connectivity. Keep false while you still want to run Ansible manually/iteratively."
  type        = bool
  default     = false
}
