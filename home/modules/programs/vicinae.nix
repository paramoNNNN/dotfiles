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

  mpvCameraInputConf = pkgs.writeText "vicinae-camera-input.conf" ''
    ESC quit
    q quit
    m vf toggle hflip
  '';

  openCameraScript = ''
    #!${pkgs.bash}/bin/bash

    # @vicinae.schemaVersion 1
    # @vicinae.title Open Camera
    # @vicinae.mode silent
    # @vicinae.icon 📷
    # @vicinae.description Preview your webcam in a floating mirror window (Esc/q to close, m to flip)
    # @vicinae.keywords ["camera", "webcam", "mirror", "selfie", "video"]

    set -euo pipefail
    export PATH="${pkgs.coreutils}/bin:$PATH"

    pid_file="''${XDG_RUNTIME_DIR:-''${TMPDIR:-/tmp}}/vicinae-open-camera.pid"
    if [[ -f "$pid_file" ]]; then
      old_pid="$(cat "$pid_file" 2>/dev/null || true)"
      if [[ -n "$old_pid" ]] && kill -0 "$old_pid" 2>/dev/null; then
        kill "$old_pid" 2>/dev/null || true
        for _ in {1..20}; do
          kill -0 "$old_pid" 2>/dev/null || break
          sleep 0.05
        done
      fi
      rm -f "$pid_file"
    fi

    mpv_args=(
      --no-config
      --no-terminal
      --input-conf=${mpvCameraInputConf}
      --profile=low-latency
      --untimed
      --ao=null
      --vf=hflip
      --ontop
      --no-osc
      --no-osd-bar
      --autofit=45%
      --geometry=50%:50%
      --title=Camera
    )

    ${
      if isDarwin then
        ''
          mpv_args+=(
            --demuxer-lavf-o=framerate=30,video_size=1280x720,pixel_format=nv12
            av://avfoundation:default:none
          )
        ''
      else
        ''
          device=""
          for dev in /dev/video*; do
            [[ -e "$dev" ]] || continue
            if ${pkgs.v4l-utils}/bin/v4l2-ctl --device="$dev" --info 2>/dev/null \
              | ${pkgs.gawk}/bin/awk '/Device Caps:/{caps=1} caps && /Video Capture/{ok=1} END{exit !ok}'; then
              device="$dev"
              break
            fi
          done
          if [[ -z "$device" ]]; then
            echo "No camera device found"
            exit 1
          fi
          mpv_args+=(
            --wayland-app-id=vicinae-camera
            --x11-name=vicinae-camera
            "av://v4l2:$device"
          )
        ''
    }

    nohup ${lib.getExe pkgs.mpv} "''${mpv_args[@]}" </dev/null >/dev/null 2>&1 &

    printf '%s\n' "$!" > "$pid_file"
  '';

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
    }
    // lib.optionalAttrs isDarwin {
      global_shortcuts = {
        toggle = "command+space";
      };
      # On macOS Qt swaps Ctrl/Meta, so "super" is physical Control (⌃) and "command" is Command (⌘).
      providers.clipboard.entrypoints.history.shortcut = "super+command+c";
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

  xdg.dataFile."vicinae/scripts/open-camera.sh" = {
    text = openCameraScript;
    executable = true;
  };

  home.activation.installVicinaeMacApp = lib.mkIf isDarwin (
    lib.hm.dag.entryAfter [ "setupLaunchAgents" "writeBoundary" ] ''
      if [[ -z "''${DRY_RUN_CMD:-}" ]]; then
        run ${installMacApp}/bin/vicinae-macos-install
      fi
    ''
  );
}
