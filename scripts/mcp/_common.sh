#!/usr/bin/env bash
# Shared helper for *arr MCP stdio wrapper scripts.
# IMPORTANT: Never print anything to stdout — stdout is reserved for MCP JSON-RPC.

xarr_mcp_init() {
  local caller_script="$1"
  shift

  local script_dir
  script_dir="$(cd -- "$(dirname -- "$caller_script")" && pwd)"
  PROJECT_ROOT="$(cd -- "$script_dir/../.." && pwd)"
  export PROJECT_ROOT

  if [ ! -f "$PROJECT_ROOT/.mcp/nix-env.sh" ]; then
    if command -v nix >/dev/null 2>&1; then
      exec nix develop "$PROJECT_ROOT" --no-warn-dirty --command "$caller_script" "$@"
    else
      echo "Error: missing $PROJECT_ROOT/.mcp/nix-env.sh and nix is not available." >&2
      exit 1
    fi
  fi

  # shellcheck source=/dev/null
  source "$PROJECT_ROOT/.mcp/nix-env.sh"

  if [ -n "${NIX_PATH_PREFIX:-}" ]; then
    export PATH="${NIX_PATH_PREFIX}:$PATH"
  fi
  if [ -n "${NIX_LD_LIBRARY_PATH:-}" ]; then
    export LD_LIBRARY_PATH="${NIX_LD_LIBRARY_PATH}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  fi

  if [ -f "$PROJECT_ROOT/.env" ]; then
    set -a
    # shellcheck source=/dev/null
    source "$PROJECT_ROOT/.env"
    set +a
  fi
}

has_pair() {
  [ -n "${1:-}" ] && [ -n "${2:-}" ]
}
