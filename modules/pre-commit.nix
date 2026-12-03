{ inputs, ... }:
{
  imports = [
    inputs.pre-commit-hooks.flakeModule
  ];

  perSystem = { config, pkgs, ... }: {
    pre-commit = {
      check.enable = true;

      settings = {
        hooks = {
          nixpkgs-fmt.enable = true;
          deadnix.enable = true;
          statix.enable = true;

          # The same guard `andeee/nixos` runs as `checks.no-redaction-placeholders`,
          # and it lives here too because the incident that produced it happened in
          # *this* repo: `pi-redact` masks `KEY = "…"` shapes in the agent's tool
          # output, and a file rewritten from that view carries the mask as content
          # — `modules/hm/pi-agent.nix` shipped an `example` value carrying a
          # placeholder in PR #20, then again in the cherry-pick to `main`.
          #
          # `language = "system"` with an absolute store path: no Node, no Python,
          # nothing to install. The marker is assembled at run time so that this
          # file is not the hook's own first finding.
          no-redaction-placeholder = {
            enable = true;
            name = "no redaction placeholder";
            language = "system";
            entry = "${pkgs.writeShellScript "no-redaction-placeholder" ''
              marker=$(printf '\133REDACTED')
              status=0
              for file in "$@"; do
                if grep -nF -- "$marker" "$file"; then
                  echo "  ▲ the value was masked in tool output and copied back" >&2
                  status=1
                fi
              done
              exit "$status"
            ''}";
          };

          # Note: detect-private-keys is disabled for pre-commit
          # but you can still run it manually with:
          #   nix develop --command detect-private-keys
        };
      };
    };

    devShells.default = pkgs.mkShell {
      shellHook = ''
        ${config.pre-commit.installationScript}
      '';

      packages = with pkgs; [
        nixpkgs-fmt
        statix
        deadnix
        pre-commit
      ];
    };
  };
}
