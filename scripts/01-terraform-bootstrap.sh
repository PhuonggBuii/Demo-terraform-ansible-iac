#!/usr/bin/env bash
# Run this ON Node 0 (Control Node), inside terraform/ with terraform.tfvars
# already filled in. Generates the SSH keypair + inventory, then stops
# (by design) at the connectivity check if the key is not authorized yet.
set -euo pipefail
cd "$(dirname "$0")/../terraform"

if [ ! -f terraform.tfvars ]; then
  echo "!! terraform.tfvars not found. Copy terraform.tfvars.example -> terraform.tfvars and edit it first."
  exit 1
fi

terraform init
terraform apply -auto-approve

echo
echo ">> If the apply above failed on null_resource.verify_ssh_managed, run:"
echo "   ../scripts/02-copy-ssh-key-to-managed.sh <managed_ip> <managed_user>"
echo "   then re-run this script."
