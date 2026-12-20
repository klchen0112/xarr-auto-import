#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/_common.sh"
xarr_mcp_init "${BASH_SOURCE[0]}" "$@"

services=()

for entry in \
  "sonarr:SONARR" \
  "radarr:RADARR" \
  "prowlarr:PROWLARR" \
  "bazarr:BAZARR" \
  "overseerr:OVERSEERR" \
  "sabnzbd:SABNZBD" \
  "tautulli:TAUTULLI" \
  "jellyfin:JELLYFIN"; do
  svc="${entry%%:*}"
  prefix="${entry##*:}"
  url_var="${prefix}_URL"
  key_var="${prefix}_API_KEY"
  if has_pair "${!url_var:-}" "${!key_var:-}"; then
    export "YARR_${prefix}_URL=${!url_var}"
    export "YARR_${prefix}_API_KEY=${!key_var}"
    services+=("$svc")
  else
    unset "YARR_${prefix}_URL" "YARR_${prefix}_API_KEY"
  fi
done

if [ -n "${QBITTORRENT_URL:-}" ] && [ -n "${QBITTORRENT_USER:-}" ] && [ -n "${QBITTORRENT_PASS:-}" ]; then
  export YARR_QBITTORRENT_URL="$QBITTORRENT_URL"
  export YARR_QBITTORRENT_USERNAME="$QBITTORRENT_USER"
  export YARR_QBITTORRENT_PASSWORD="$QBITTORRENT_PASS"
  services+=("qbittorrent")
else
  unset YARR_QBITTORRENT_URL YARR_QBITTORRENT_USERNAME YARR_QBITTORRENT_PASSWORD
fi

if has_pair "${PLEX_URL:-}" "${PLEX_TOKEN:-}"; then
  export YARR_PLEX_URL="$PLEX_URL"
  export YARR_PLEX_TOKEN="$PLEX_TOKEN"
  services+=("plex")
else
  unset YARR_PLEX_URL YARR_PLEX_TOKEN
fi

if [ "${#services[@]}" -gt 0 ]; then
  YARR_SERVICES="$(IFS=,; echo "${services[*]}")"
  export YARR_SERVICES
else
  unset YARR_SERVICES
fi

export YARR_MCP_TOOL_MODE="${YARR_MCP_TOOL_MODE:-codemode}"
export RUST_LOG="${YARR_RUST_LOG:-warn}"

exec "$PROJECT_ROOT/mcp/node/node_modules/.bin/yarr" mcp "$@"
