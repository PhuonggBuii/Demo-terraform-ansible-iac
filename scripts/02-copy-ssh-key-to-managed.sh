#!/usr/bin/env bash
# Run this ON Node 0 (Control Node), after `terraform apply` has generated
# terraform/generated/ansible_ed25519(.pub). Authorizes that key on Node 1.
# Requires password SSH login on the managed node for this one-time step.
set -euo pipefail

MANAGED_IP="${1:?Usage: $0 <managed_node_ip> <managed_node_user>}"
MANAGED_USER="${2:?Usage: $0 <managed_node_ip> <managed_node_user>}"

cd "$(dirname "$0")/.."
PUBKEY="terraform/generated/ansible_ed25519.pub"

if [ ! -f "$PUBKEY" ]; then
  echo "!! $PUBKEY not found. Run 'terraform apply' in terraform/ first."
  exit 1
fi

ssh-copy-id -i "$PUBKEY" "${MANAGED_USER}@${MANAGED_IP}"

echo
echo ">> Key authorized. Test with:"
echo "   ssh -i terraform/generated/ansible_ed25519 ${MANAGED_USER}@${MANAGED_IP}"
