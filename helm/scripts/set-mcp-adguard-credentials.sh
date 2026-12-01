#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
helm_dir="$(cd -- "$script_dir/.." && pwd)"
repo_root="$(cd -- "$helm_dir/.." && pwd)"
adguard_secret="$helm_dir/secrets/mcp-adguard.sops.yaml"
litellm_secret="$helm_dir/secrets/lightllm.sops.yaml"
age_key_file="${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}"
sops_config="${SOPS_CONFIG:-$repo_root/.sops.yaml}"

for command_name in jq openssl sops; do
  command -v "$command_name" >/dev/null || {
    printf 'Missing required command: %s\n' "$command_name" >&2
    exit 1
  }
done

test -f "$age_key_file" || {
  printf 'Missing SOPS age key: %s\n' "$age_key_file" >&2
  exit 1
}

for secret_file in "$adguard_secret" "$litellm_secret"; do
  test -f "$secret_file" || {
    printf 'Missing SOPS secret: %s\n' "$secret_file" >&2
    exit 1
  }
done

printf 'AdGuard Home URL (for example http://10.10.0.1): '
IFS= read -r adguard_url
printf 'AdGuard Home username: '
IFS= read -r adguard_user
printf 'AdGuard Home password: '
IFS= read -rs adguard_password
printf '\nRepeat password: '
IFS= read -rs adguard_password_confirm
printf '\n'

if [ -z "$adguard_url" ] || [ -z "$adguard_user" ] || [ -z "$adguard_password" ]; then
  printf '%s\n' 'URL, username, and password must not be empty.' >&2
  exit 1
fi

case "$adguard_url" in
  http://*|https://*) ;;
  *)
    printf '%s\n' 'URL must start with http:// or https://.' >&2
    exit 1
    ;;
esac

if [ "$adguard_password" != "$adguard_password_confirm" ]; then
  printf '%s\n' 'Passwords do not match.' >&2
  exit 1
fi

mcp_api_key="$(openssl rand -hex 32)"

set_secret() {
  local secret_file="$1"
  local key="$2"
  local value="$3"

  printf '%s' "$value" | jq -Rs . | SOPS_AGE_KEY_FILE="$age_key_file" sops \
    --config "$sops_config" \
    --filename-override "${secret_file#"$repo_root/"}" \
    set \
    --value-stdin \
    "$secret_file" "[\"stringData\"][\"$key\"]"
}

set_secret "$adguard_secret" url "$adguard_url"
set_secret "$adguard_secret" user "$adguard_user"
set_secret "$adguard_secret" password "$adguard_password"
set_secret "$adguard_secret" mcp_api_key "$mcp_api_key"
set_secret "$litellm_secret" MCP_ADGUARD_API_KEY "$mcp_api_key"

unset adguard_password adguard_password_confirm mcp_api_key
printf 'Updated %s and %s\n' \
  "${adguard_secret#"$repo_root/"}" \
  "${litellm_secret#"$repo_root/"}"
