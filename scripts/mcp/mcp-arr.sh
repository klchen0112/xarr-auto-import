#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/_common.sh"
xarr_mcp_init "${BASH_SOURCE[0]}" "$@"

export MCP_TRANSPORT="stdio"

# Omit incomplete URL/API_KEY pairs so unconfigured services stay cleanly disabled.
for app in SONARR RADARR LIDARR PROWLARR; do
  url_var="${app}_URL"
  key_var="${app}_API_KEY"
  if ! has_pair "${!url_var:-}" "${!key_var:-}"; then
    unset "$url_var" "$key_var"
  fi
done

exec "$PROJECT_ROOT/mcp/node/node_modules/.bin/mcp-arr" "$@"
