{
  config,
  inputs,
  pkgs,
  lib,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isLinux isDarwin;
  macAppPath = "${config.home.homeDirectory}/Applications/Vicinae.app";
  macPlistPath = "${config.home.homeDirectory}/Library/LaunchAgents/org.vicinae.server.plist";
  jsonFormat = pkgs.formats.json { };
  macSettingsFile = jsonFormat.generate "vicinae-settings.json" config.programs.vicinae.settings;

  # Expose only the CLI on macOS PATH; the signed ~/Applications/Vicinae.app
  # bundle avoids duplicate unsigned app copies and preserves macOS TCC access.
  darwinVicinaeCli = pkgs.writeShellApplication {
    name = "vicinae";
    text = ''
      if [[ -x ${lib.escapeShellArg "${macAppPath}/Contents/MacOS/vicinae-cli"} ]]; then
        exec ${lib.escapeShellArg "${macAppPath}/Contents/MacOS/vicinae-cli"} "$@"
      fi
      exec ${lib.escapeShellArg "${pkgs.vicinae}/bin/vicinae"} "$@"
    '';
  };

  installMacApp = pkgs.writeShellApplication {
    name = "vicinae-macos-install";
    text = ''
      exec ${pkgs.python3}/bin/python3 ${./vicinae-macos-install.py} \
        ${lib.escapeShellArg "${pkgs.vicinae}/Applications/Vicinae.app"} \
        ${lib.escapeShellArg macAppPath} \
        ${lib.escapeShellArg "${macSettingsFile}"} \
        ${lib.escapeShellArg "${pkgs.openssl}/bin/openssl"} \
        ${lib.escapeShellArg macPlistPath}
    '';
  };
in
{
  programs.vicinae = {
    enable = true;
    package = if isDarwin then darwinVicinaeCli else pkgs.vicinae;
    systemd = lib.mkIf isLinux {
      enable = true;
      autoStart = true;
      environment = {
        QT_SCALE_FACTOR = 1.25;
      };
    };
    # Home Manager's launchd module always wraps commands in /bin/sh, which
    # causes macOS TCC to attribute Accessibility to bash instead of Vicinae.
    launchd.enable = false;
    settings = {
      close_on_focus_loss = true;
      font = {
        normal = lib.mkForce {
          size = if isDarwin then 14 else 11;
          family = "SF Compact Rounded";
        };
      };
      launcher_window = lib.mkForce (
        {
          opacity = 1;
        }
        // lib.optionalAttrs isDarwin {
          size = {
            width = 820;
            height = 520;
          };
        }
      );
    };
    extensions =
      with inputs.vicinae-extensions.packages.${pkgs.stdenv.hostPlatform.system};
      [
        nix
      ]
      ++ lib.optionals isDarwin [
        (inputs.vicinae.lib.${pkgs.stdenv.hostPlatform.system}.mkRayCastExtension {
          name = "cleanshotx";
          rev = "2c39eafb3966a5aeaf2e3c52891b9c40cde2e1b4";
          hash = "sha256-vhNQYwI3bCGOjZYw5fVFwLhHTTaLuc/d5bP+XDU6fv8=";
        })
      ]
      ++ lib.optionals isLinux [
        hypr-keybinds
        gnome-dnd
      ];
  };

  home.activation.installVicinaeMacApp = lib.mkIf isDarwin (
    lib.hm.dag.entryAfter [ "setupLaunchAgents" "writeBoundary" ] ''
      if [[ -z "''${DRY_RUN_CMD:-}" ]]; then
        run ${installMacApp}/bin/vicinae-macos-install
      fi
    ''
  );
}
