#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/_common.sh"
xarr_mcp_init "${BASH_SOURCE[0]}" "$@"

bin="$PROJECT_ROOT/.mcp/bin/jellyfin-mcp"
if [ ! -x "$bin" ]; then
  echo "Error: $bin not found. Run ./scripts/init-mcps.sh first." >&2
  exit 1
fi

if ! has_pair "${JELLYFIN_URL:-}" "${JELLYFIN_API_KEY:-}"; then
  echo "Error: JELLYFIN_URL and JELLYFIN_API_KEY must be set in .env for jellyfin-mcp." >&2
  exit 1
fi

flags=()
if [ -n "${JELLYFIN_MCP_TOOLSETS:-}" ]; then
  flags+=(--toolsets "$JELLYFIN_MCP_TOOLSETS")
fi
case "${JELLYFIN_MCP_READ_ONLY:-false}" in
  true|TRUE|1|yes|YES)
    flags+=(--read-only)
    ;;
esac
case "${JELLYFIN_MCP_DISABLE_DESTRUCTIVE:-false}" in
  true|TRUE|1|yes|YES)
    flags+=(--disable-destructive)
    ;;
esac

exec "$bin" "${flags[@]}" "$@"
