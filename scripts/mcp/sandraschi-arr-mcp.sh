#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/_common.sh"
xarr_mcp_init "${BASH_SOURCE[0]}" "$@"

export ARR_MCP_TRANSPORT="stdio"
export ARR_LOG_LEVEL="${ARR_LOG_LEVEL:-WARNING}"

for app in RADARR SONARR LIDARR PROWLARR READARR OVERSEERR BAZARR; do
  url_var="${app}_URL"
  key_var="${app}_API_KEY"
  if has_pair "${!url_var:-}" "${!key_var:-}"; then
    export "${app}_ENABLED=true"
  else
    export "${app}_ENABLED=false"
    unset "$url_var" "$key_var"
  fi
done

if ! has_pair "${JELLYFIN_URL:-}" "${JELLYFIN_API_KEY:-}"; then
  unset JELLYFIN_URL JELLYFIN_API_KEY
fi
if ! has_pair "${PLEX_URL:-}" "${PLEX_TOKEN:-}"; then
  unset PLEX_URL PLEX_TOKEN
fi
if ! has_pair "${EMBY_URL:-}" "${EMBY_API_KEY:-}"; then
  unset EMBY_URL EMBY_API_KEY
fi

exec "$PROJECT_ROOT/.mcp/venvs/sandraschi-arr-mcp/bin/arr-mcp" "$@"
