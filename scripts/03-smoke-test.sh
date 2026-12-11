#!/usr/bin/env bash
# Run this ON Node 0 (Control Node), after terraform apply has generated
# ansible/inventory/hosts.ini. Verifies connectivity, then dry-runs the
# full playbook, then shows the deployed demo page.
set -euo pipefail
cd "$(dirname "$0")/../ansible"

echo ">> [1/3] ansible ping"
# ansible.cfg sets become=True globally; the ping module itself needs no
# privilege escalation, so disable become just for this ad-hoc check
# (via extra-var, highest precedence) to avoid an unnecessary password prompt.
ansible -i inventory/hosts.ini all -m ping -e ansible_become=false

echo
echo ">> [2/3] ansible-playbook site.yml --check --diff (dry run)"
# --ask-become-pass prompts interactively for the sudo password (not stored
# or hardcoded anywhere) - required because the managed node's sudo asks
# for a password on every invocation (no NOPASSWD configured).
ansible-playbook -i inventory/hosts.ini playbooks/site.yml --check --diff --ask-become-pass

echo
echo ">> [3/3] curl the managed node's demo page (after a real, non --check run)"
MANAGED_IP="$(ansible-inventory -i inventory/hosts.ini --host managed-node 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["ansible_host"])')"
curl -fsS "http://${MANAGED_IP}/" || echo "(webserver not deployed yet - run playbooks/site.yml without --check first)"
