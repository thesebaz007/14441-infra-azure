#!/usr/bin/env bash
# Seeds the portal secrets into Key Vault WITHOUT passing them through Terraform state,
# shell history or logs. Run once after `terraform apply`, and again to rotate.
#
#   scripts/seed-secrets.sh <key-vault-name> <path-to-github-app.pem> <path-to-client-secret.txt>
set -euo pipefail
kv="${1:?key vault name}"; pem="${2:?path to GitHub App private key (.pem)}"; cs="${3:?path to client secret file}"

[[ -f "$pem" ]] || { echo "pem not found: $pem" >&2; exit 1; }
[[ -f "$cs"  ]] || { echo "client secret file not found: $cs" >&2; exit 1; }

set_file() { az keyvault secret set --vault-name "$kv" --name "$1" --file "$2" --encoding utf-8 --output none; echo "set $1"; }
set_random() {
  local name="$1" tmp; tmp="$(mktemp)"
  if az keyvault secret show --vault-name "$kv" --name "$name" --output none 2>/dev/null; then echo "keep $name (exists)"; return; fi
  openssl rand -base64 48 | tr -d '\n' > "$tmp"
  az keyvault secret set --vault-name "$kv" --name "$name" --file "$tmp" --output none
  rm -f "$tmp"; echo "set $name (random)"
}

set_file github-app-private-key "$pem"
tmp="$(mktemp)"; tr -d '\r\n' < "$cs" > "$tmp"; set_file github-app-client-secret "$tmp"; rm -f "$tmp"
set_random github-webhook-secret
for env in dev qa prod; do set_random "session-secret-${env}"; done
