# ---------------------------------------------------------------------------
# 1. SSH trust bootstrap: Terraform generates the keypair used by Ansible to
#    manage the Managed Node. The private key never leaves this machine.
# ---------------------------------------------------------------------------
resource "tls_private_key" "ansible_key" {
  algorithm = "ED25519"
}

resource "local_sensitive_file" "private_key" {
  content         = tls_private_key.ansible_key.private_key_openssh
  filename        = "${path.module}/generated/ansible_ed25519"
  file_permission = "0600"
}

resource "local_file" "public_key" {
  content         = tls_private_key.ansible_key.public_key_openssh
  filename        = "${path.module}/generated/ansible_ed25519.pub"
  file_permission = "0644"
}

# ---------------------------------------------------------------------------
# 2. Infrastructure-as-code inventory: the logical topology (who is control,
#    who is managed, how to reach them) is declared here and rendered for
#    Ansible to consume. This is the single source of truth for the lab.
# ---------------------------------------------------------------------------
resource "local_file" "inventory" {
  content = templatefile("${path.module}/templates/inventory.tpl", {
    control_ip   = var.control_node_ip
    control_user = var.control_node_user
    managed_ip   = var.managed_node_ip
    managed_user = var.managed_node_user
    ssh_port     = var.ssh_port
    ssh_key_path = abspath(local_sensitive_file.private_key.filename)
  })
  filename = var.inventory_output_path
}

# ---------------------------------------------------------------------------
# 3. Connectivity gate: fails fast (with a clear error) if the generated key
#    has not yet been authorized on the Managed Node. Run
#    scripts/02-copy-ssh-key-to-managed.sh once, then re-run `terraform apply`.
# ---------------------------------------------------------------------------
resource "null_resource" "verify_ssh_managed" {
  depends_on = [local_sensitive_file.private_key]

  triggers = {
    managed_ip = var.managed_node_ip
    key_fp     = tls_private_key.ansible_key.public_key_fingerprint_sha256
  }

  connection {
    type        = "ssh"
    host        = var.managed_node_ip
    user        = var.managed_node_user
    port        = var.ssh_port
    private_key = tls_private_key.ansible_key.private_key_openssh
    timeout     = var.ssh_connect_timeout
  }

  provisioner "remote-exec" {
    inline = [
      "echo '[terraform] SSH OK -> '$(hostname)' ('$(hostnamectl --static 2>/dev/null || true)')'"
    ]
  }
}

# ---------------------------------------------------------------------------
# 4. Optional one-shot orchestration: let `terraform apply` hand off to
#    Ansible once connectivity is proven.
# ---------------------------------------------------------------------------
resource "null_resource" "run_ansible" {
  count = var.run_ansible_on_apply ? 1 : 0

  depends_on = [null_resource.verify_ssh_managed, local_file.inventory]

  triggers = {
    always_run = timestamp()
  }

  provisioner "local-exec" {
    working_dir = path.module
    command     = "ansible-playbook -i ${var.inventory_output_path} ${var.ansible_playbook_path}"
  }
}
