[control]
control-node ansible_host=${control_ip} ansible_user=${control_user} ansible_connection=local

[managed]
managed-node ansible_host=${managed_ip} ansible_user=${managed_user} ansible_port=${ssh_port} ansible_ssh_private_key_file=${ssh_key_path}

[all:vars]
ansible_python_interpreter=/usr/bin/python3
ansible_ssh_common_args='-o StrictHostKeyChecking=accept-new -o ConnectTimeout=10'
