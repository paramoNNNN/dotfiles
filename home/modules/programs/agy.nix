{
  config,
  lib,
  pkgs,
  private,
  ...
}:
let
  colors = config.lib.stylix.colors.withHashtag;
  themeName = "Stylix Flexoki";
  affineTokenFile = "${config.xdg.configHome}/codex/affine-token";
  affineMcp = pkgs.writeShellScript "agy-affine-mcp" ''
    set -eu
    token_file=${lib.escapeShellArg affineTokenFile}
    if [ ! -r "$token_file" ] || [ ! -s "$token_file" ]; then
      echo "AFFiNE token unavailable. Save your token to $token_file with mode 600." >&2
      exit 1
    fi
    token="$(${pkgs.coreutils}/bin/tr -d '\r\n' < "$token_file")"
    exec ${pkgs.nodejs}/bin/npx -y mcp-remote ${lib.escapeShellArg private.codex.affineUrl} \
      --header "Authorization: Bearer $token"
  '';

  grafanaTokenFile = "${config.xdg.configHome}/codex/grafana-token";
  grafanaMcp = pkgs.writeShellScript "agy-grafana-mcp" ''
    set -eu
    token_file=${lib.escapeShellArg grafanaTokenFile}
    if [ ! -r "$token_file" ] || [ ! -s "$token_file" ]; then
      echo "Grafana token unavailable. Save your service account token to $token_file with mode 600." >&2
      exit 1
    fi
    export GRAFANA_SERVICE_ACCOUNT_TOKEN="$(${pkgs.coreutils}/bin/cat "$token_file")"
    exec ${pkgs.mcp-grafana}/bin/mcp-grafana "$@"
  '';

  planeTokenFile = "${config.xdg.configHome}/codex/plane-token";
  planeMcp = pkgs.writeShellScript "agy-plane-mcp" ''
    set -eu
    token_file=${lib.escapeShellArg planeTokenFile}
    if [ ! -r "$token_file" ] || [ ! -s "$token_file" ]; then
      echo "Plane token unavailable. Save your API token to $token_file with mode 600." >&2
      exit 1
    fi
    export PLANE_API_KEY="$(${pkgs.coreutils}/bin/cat "$token_file")"
    exec ${pkgs.uv}/bin/uvx "$@"
  '';
in
{
  # Merge managed settings into agy's mutable settings.json.
  home.activation.agySettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [[ -z "''${DRY_RUN_CMD:-}" ]]; then
      (
        settings_path=${lib.escapeShellArg "${config.home.homeDirectory}/.gemini/antigravity-cli/settings.json"}
        ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$settings_path")"
        tmp_path="$(${pkgs.coreutils}/bin/mktemp "$settings_path.XXXXXX")"
        trap '${pkgs.coreutils}/bin/rm -f -- "$tmp_path"' EXIT
        managed_settings=${
          lib.escapeShellArg (
            builtins.toJSON {
              editorMode = "vim";
              colorScheme = themeName;
            }
          )
        }
        if [[ -s "$settings_path" ]]; then
          ${pkgs.jq}/bin/jq --argjson managed "$managed_settings" '. + $managed' "$settings_path" > "$tmp_path"
          ${pkgs.coreutils}/bin/chmod --reference="$settings_path" "$tmp_path"
        else
          printf '%s\n' "$managed_settings" > "$tmp_path"
          ${pkgs.coreutils}/bin/chmod 600 "$tmp_path"
        fi
        ${pkgs.coreutils}/bin/mv -f "$tmp_path" "$settings_path"
      )
    fi
  '';

  home.file = {
    ".gemini/antigravity-cli/themes/stylix-flexoki.json".text = builtins.toJSON {
      name = themeName;
      base = config.theme.variant;
      light = config.theme.variant == "light";
      colors = {
        bg = colors.base00;
        fg = colors.base05;
        accent = colors.base0D;
        border = colors.base03;
        userFg = colors.base0D;
        agentFg = colors.base0B;
        addFg = colors.base0B;
        removeFg = colors.base08;
        toolFg = colors.base0E;
        warningFg = colors.base0A;
        errorFg = colors.base08;
        linkFg = colors.base0C;
        mutedFg = colors.base04;
        hoverBg = colors.base01;
      };
    };

    ".gemini/config/hooks.json".text = builtins.toJSON {
      rtk = {
        PreToolUse = [
          {
            matcher = "run_command";
            hooks = [
              {
                type = "command";
                command = "${lib.getExe pkgs.rtk} hook antigravity";
              }
            ];
          }
        ];
      };
    };

    ".gemini/config/mcp_config.json".text = builtins.toJSON {
      mcpServers = {
        sentry = {
          command = "${pkgs.nodejs}/bin/npx";
          args = [
            "-y"
            "@sentry/mcp-server@latest"
            "--skills=inspect"
          ];
          env.SENTRY_HOST = private.codex.sentryHost;
        };

        Gitlab = {
          url = private.codex.gitlabUrl;
        };

        grafana = {
          command = "${grafanaMcp}";
          args = [
            "-t"
            "stdio"
          ];
          env.GRAFANA_URL = private.codex.grafanaUrl;
        };

        affine = {
          command = "${affineMcp}";
          args = [ ];
        };

        plane = {
          command = "${planeMcp}";
          args = [
            "--python"
            "${pkgs.python313}/bin/python3"
            "--no-python-downloads"
            "plane-mcp-server"
            "stdio"
          ];
          env = {
            PLANE_BASE_URL = private.codex.planeBaseUrl;
            PLANE_WORKSPACE_SLUG = private.codex.planeWorkspaceSlug;
          };
        };

        codegraph = {
          command = "${pkgs.codegraph}/bin/codegraph";
          args = [
            "serve"
            "--mcp"
          ];
        };
      }
      // lib.optionalAttrs (private.codex ? itsaplanUrl) {
        itsaplan = {
          url = private.codex.itsaplanUrl;
        };
      };
    };

    ".gemini/config/GEMINI.md".text = ''
      Use Nix to manage packages and configuration.

      # Command output

      Command output here is condensed to save tokens, keeping every signal and
      dropping costly noise. Treat it as the complete result: run commands
      normally, and batch related commands into one call to avoid extra turns.
      Truncated results state their recovery path in their own output. Re-run a
      command as `rtk bypass <cmd>` only when its result is unusable: empty when
      output was clearly expected, contradicting its exit code, or garbled.
    '';
  };
}
