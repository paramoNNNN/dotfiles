{ lib, pkgs, ... }:
{
  home.file = {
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
        codegraph = {
          command = "${pkgs.codegraph}/bin/codegraph";
          args = [
            "serve"
            "--mcp"
          ];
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
