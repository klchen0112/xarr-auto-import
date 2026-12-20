{
  description = "xarr-auto-import development environment and *arr MCP server runtime";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";
  };

  outputs = { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      devShells = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
          linuxLibs = pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [
            pkgs.stdenv.cc.cc.lib
            pkgs.zlib
          ];
          nixLdLibPath = pkgs.lib.makeLibraryPath linuxLibs;
          nixBinPath = pkgs.lib.makeBinPath [
            pkgs.nodejs_22
            pkgs.python312
            pkgs.uv
            pkgs.ffmpeg
            pkgs.jq
            pkgs.curl
            pkgs.git
          ];
        in
        {
          default = pkgs.mkShell {
            packages = [
              pkgs.python312
              pkgs.uv
              pkgs.nodejs_22
              pkgs.ffmpeg
              pkgs.jq
              pkgs.curl
              pkgs.git
            ];

            UV_PYTHON_DOWNLOADS = "never";

            shellHook = ''
              ${pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
              export LD_LIBRARY_PATH="${nixLdLibPath}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
              ''}
              if [ -f "$PWD/flake.nix" ] && [ -f "$PWD/scripts/init-mcps.sh" ]; then
                mkdir -p "$PWD/.mcp"
                cat > "$PWD/.mcp/nix-env.sh" <<'EOF'
              export NIX_NODE_BIN="${pkgs.nodejs_22}/bin/node"
              export NIX_NPM_BIN="${pkgs.nodejs_22}/bin/npm"
              export NIX_NPX_BIN="${pkgs.nodejs_22}/bin/npx"
              export NIX_PYTHON312_BIN="${pkgs.python312}/bin/python3.12"
              export NIX_UV_BIN="${pkgs.uv}/bin/uv"
              export NIX_PATH_PREFIX="${nixBinPath}"
              export NIX_LD_LIBRARY_PATH="${nixLdLibPath}"
              EOF
              fi
            '';
          };
        });
    };
}
