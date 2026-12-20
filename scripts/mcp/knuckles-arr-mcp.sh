#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/_common.sh"
xarr_mcp_init "${BASH_SOURCE[0]}" "$@"

# Preserve values that share names with target env vars before clearing targets.
_bazarr_url="${BAZARR_URL:-}"
_bazarr_key="${BAZARR_API_KEY:-}"
_seerr_url="${SEERR_URL:-}"
_seerr_key="${SEERR_API_KEY:-}"

unset SONARR_BASE_URL SONARR_TOKEN \
  RADARR_BASE_URL RADARR_TOKEN \
  LIDARR_BASE_URL LIDARR_TOKEN \
  PROWLARR_BASE_URL PROWLARR_TOKEN \
  BAZARR_BASE_URL BAZARR_API_KEY \
  SEERR_BASE_URL SEERR_API_KEY \
  CHAPTARR_BASE_URL CHAPTARR_TOKEN

if has_pair "${SONARR_URL:-}" "${SONARR_API_KEY:-}"; then
  export SONARR_BASE_URL="$SONARR_URL"
  export SONARR_TOKEN="$SONARR_API_KEY"
fi
if has_pair "${RADARR_URL:-}" "${RADARR_API_KEY:-}"; then
  export RADARR_BASE_URL="$RADARR_URL"
  export RADARR_TOKEN="$RADARR_API_KEY"
fi
if has_pair "${LIDARR_URL:-}" "${LIDARR_API_KEY:-}"; then
  export LIDARR_BASE_URL="$LIDARR_URL"
  export LIDARR_TOKEN="$LIDARR_API_KEY"
fi
if has_pair "${PROWLARR_URL:-}" "${PROWLARR_API_KEY:-}"; then
  export PROWLARR_BASE_URL="$PROWLARR_URL"
  export PROWLARR_TOKEN="$PROWLARR_API_KEY"
fi
if has_pair "$_bazarr_url" "$_bazarr_key"; then
  export BAZARR_BASE_URL="$_bazarr_url"
  export BAZARR_API_KEY="$_bazarr_key"
fi

if has_pair "$_seerr_url" "$_seerr_key"; then
  export SEERR_BASE_URL="$_seerr_url"
  export SEERR_API_KEY="$_seerr_key"
elif has_pair "${OVERSEERR_URL:-}" "${OVERSEERR_API_KEY:-}"; then
  export SEERR_BASE_URL="$OVERSEERR_URL"
  export SEERR_API_KEY="$OVERSEERR_API_KEY"
fi

if [ -n "${KNUCKLES_MCP_ENABLED_TOOLS:-}" ]; then
  export MCP_ENABLED_TOOLS="$KNUCKLES_MCP_ENABLED_TOOLS"
fi
if [ -n "${KNUCKLES_MCP_DISABLED_TOOLS:-}" ]; then
  export MCP_DISABLED_TOOLS="$KNUCKLES_MCP_DISABLED_TOOLS"
fi

exec "$PROJECT_ROOT/.mcp/venvs/knuckles-arr-mcp/bin/arr-mcp" -t stdio "$@"
