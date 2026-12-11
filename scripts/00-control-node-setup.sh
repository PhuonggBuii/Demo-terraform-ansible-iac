#!/usr/bin/env bash
# Run this ON Node 0 (Control Node), after copying this repo there.
set -euo pipefail

echo ">> [1/3] Updating apt and installing base tools"
sudo apt-get update -y
sudo apt-get install -y software-properties-common gnupg curl git unzip openssh-client lsb-release

echo ">> [2/3] Installing Ansible"
sudo apt-get install -y ansible
ansible-galaxy collection install -r "$(dirname "$0")/../ansible/requirements.yml"

echo ">> [3/3] Installing Terraform (official HashiCorp apt repo)"
if ! command -v terraform >/dev/null 2>&1; then
  wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
  echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" \
    | sudo tee /etc/apt/sources.list.d/hashicorp.list
  sudo apt-get update -y
  sudo apt-get install -y terraform
fi

echo
echo ">> Versions installed:"
terraform -version | head -1
ansible --version | head -1
