#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"

# If not running inside the Nix devShell yet, enter it automatically.
if [ -z "${IN_NIX_SHELL:-}" ] || [ ! -f "$PROJECT_ROOT/.mcp/nix-env.sh" ]; then
  if command -v nix >/dev/null 2>&1; then
    exec nix develop "$PROJECT_ROOT" --no-warn-dirty --command "$0" "$@"
  else
    echo "Error: nix is required to initialize the environment." >&2
    exit 1
  fi
fi

# shellcheck source=/dev/null
source "$PROJECT_ROOT/.mcp/nix-env.sh"
export PATH="${NIX_PATH_PREFIX}:$PATH"
if [ -n "${NIX_LD_LIBRARY_PATH:-}" ]; then
  export LD_LIBRARY_PATH="${NIX_LD_LIBRARY_PATH}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
export UV_PYTHON_DOWNLOADS="never"

echo "==> Project root: $PROJECT_ROOT"
echo "==> Node: $("$NIX_NODE_BIN" --version), uv: $("$NIX_UV_BIN" --version), Python 3.12: $("$NIX_PYTHON312_BIN" --version)"

if [ ! -f "$PROJECT_ROOT/.env" ] && [ -f "$PROJECT_ROOT/.env.example" ]; then
  cp "$PROJECT_ROOT/.env.example" "$PROJECT_ROOT/.env"
  echo "==> Created .env from .env.example"
fi

echo "==> Installing Node MCP servers (mcp-arr-server, @dinglebear/yarr)..."
"$NIX_NPM_BIN" --prefix "$PROJECT_ROOT/mcp/node" install --no-fund --no-audit mcp-arr-server @dinglebear/yarr

echo "==> Installing Knuckles-Team/arr-mcp (PyPI: arr-mcp)..."
mkdir -p "$PROJECT_ROOT/.mcp/venvs"
"$NIX_UV_BIN" venv --no-project --clear --python "$NIX_PYTHON312_BIN" "$PROJECT_ROOT/.mcp/venvs/knuckles-arr-mcp"
"$NIX_UV_BIN" pip install --python "$PROJECT_ROOT/.mcp/venvs/knuckles-arr-mcp/bin/python" "arr-mcp"

echo "==> Installing sandraschi/arr-mcp (GitHub master archive)..."
curl -fsSL --retry 2 "https://github.com/sandraschi/arr-mcp/archive/refs/heads/master.zip" -o "$PROJECT_ROOT/.mcp/sandraschi-arr-mcp.zip"
"$NIX_UV_BIN" venv --no-project --clear --python "$NIX_PYTHON312_BIN" "$PROJECT_ROOT/.mcp/venvs/sandraschi-arr-mcp"
"$NIX_UV_BIN" pip install --python "$PROJECT_ROOT/.mcp/venvs/sandraschi-arr-mcp/bin/python" "$PROJECT_ROOT/.mcp/sandraschi-arr-mcp.zip"

echo "==> Installing jaredtrent/jellyfin-mcp (GitHub release binary)..."
mkdir -p "$PROJECT_ROOT/.mcp/bin"
case "$(uname -s):$(uname -m)" in
  Linux:x86_64)   jf_asset="jellyfin-mcp_linux_x64.tar.gz" ;;
  Linux:aarch64)  jf_asset="jellyfin-mcp_linux_arm64.tar.gz" ;;
  Darwin:arm64)   jf_asset="jellyfin-mcp_macOS_apple-silicon.tar.gz" ;;
  Darwin:x86_64)  jf_asset="jellyfin-mcp_macOS_intel.tar.gz" ;;
  *)
    echo "Error: unsupported platform $(uname -s)/$(uname -m) for jellyfin-mcp" >&2
    exit 1
    ;;
esac
curl -fsSL --retry 2 "https://github.com/jaredtrent/jellyfin-mcp/releases/latest/download/${jf_asset}" \
  | tar -xz -C "$PROJECT_ROOT/.mcp/bin" jellyfin-mcp
chmod +x "$PROJECT_ROOT/.mcp/bin/jellyfin-mcp"

echo "==> Installed binaries:"
ls -1 "$PROJECT_ROOT/mcp/node/node_modules/.bin"
echo "knuckles-arr-mcp: $PROJECT_ROOT/.mcp/venvs/knuckles-arr-mcp/bin/arr-mcp"
echo "sandraschi-arr-mcp: $PROJECT_ROOT/.mcp/venvs/sandraschi-arr-mcp/bin/arr-mcp"
echo "jellyfin-mcp: $PROJECT_ROOT/.mcp/bin/jellyfin-mcp"
echo "==> Initialization complete."
