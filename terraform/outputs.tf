output "control_node_ip" {
  value = var.control_node_ip
}

output "managed_node_ip" {
  value = var.managed_node_ip
}

output "ssh_private_key_path" {
  description = "Path to the private key generated for Ansible -> Managed Node auth."
  value       = local_sensitive_file.private_key.filename
}

output "ssh_public_key_path" {
  value = local_file.public_key.filename
}

output "generated_inventory_path" {
  value = local_file.inventory.filename
}

output "ssh_public_key" {
  description = "Public key to authorize on the Managed Node (also saved to generated/ansible_ed25519.pub)."
  value       = tls_private_key.ansible_key.public_key_openssh
}
