{
  pkgs,
  lib,
  config,
  ...
}:
let
  isMac = pkgs.stdenv.hostPlatform.isDarwin;
  appPath = "${config.home.homeDirectory}/Applications/Activity Capture.app";
  appExecutable = "${appPath}/Contents/MacOS/activity-capture";
  python = pkgs.python3.withPackages (
    ps:
    [
      ps.pillow
      ps.tzdata
    ]
    ++ lib.optionals isMac [
      ps.pyobjc-framework-Quartz
      ps.pyobjc-framework-AVFoundation
    ]
  );
  idleWatch = pkgs.stdenv.mkDerivation {
    pname = "activity-idle-watch";
    version = "1";
    dontUnpack = true;
    nativeBuildInputs = [
      pkgs.pkg-config
      pkgs.wayland-scanner
    ];
    buildInputs = [ pkgs.wayland ];
    buildPhase = ''
      protocol=${pkgs.wayland-protocols}/share/wayland-protocols/staging/ext-idle-notify/ext-idle-notify-v1.xml
      wayland-scanner client-header "$protocol" idle-notify.h
      wayland-scanner private-code "$protocol" idle-notify.c
      $CC -Wall -Wextra -Werror ${./idle-watch.c} idle-notify.c -I. \
        $(pkg-config --cflags --libs wayland-client) -o activity-idle-watch
    '';
    installPhase = ''
      install -Dm755 activity-idle-watch $out/bin/activity-idle-watch
    '';
  };
  capture = pkgs.writeShellApplication {
    name = "activity-capture";
    runtimeInputs = [
      pkgs.ffmpeg
      pkgs.openssh
      pkgs.rsync
    ]
    ++ lib.optionals (!isMac) [
      pkgs.grim
      pkgs.hyprland
      idleWatch
      pkgs.systemd
    ];
    text =
      if isMac then
        ''
          if [[ ! -x ${lib.escapeShellArg appExecutable} ]]; then
            echo "Activity Capture.app is missing; activate the Home Manager configuration first." >&2
            exit 1
          fi
          if [[ "''${1:-}" == permissions ]]; then
            exec /usr/bin/open -W -n ${lib.escapeShellArg appPath} --args permissions
          fi
          exec ${lib.escapeShellArg appExecutable} "$@"
        ''
      else
        ''
          exec ${python}/bin/python3 ${./capture.py} "$@"
        '';
  };
  macApp = pkgs.stdenv.mkDerivation {
    pname = "activity-capture-app";
    version = "1";
    dontUnpack = true;
    buildPhase = ''
      runHook preBuild
      $CC -Wall -Wextra -Werror ${./macos-main.c} -o activity-capture \
        -DPYTHON_HOME='"${pkgs.python3}"' \
        -DPYTHON_ENV='"${python}"' \
        -DPYTHON_PACKAGES='"${python}/${pkgs.python3.sitePackages}"' \
        -DPYTHON_LIBRARY='"${pkgs.python3}/lib/libpython${pkgs.python3.pythonVersion}.dylib"' \
        -DCAPTURE_PATH='"${
          lib.makeBinPath [
            pkgs.ffmpeg
            pkgs.openssh
            pkgs.rsync
          ]
        }:/usr/bin:/bin:/usr/sbin:/sbin"'
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      app="$out/Activity Capture.app/Contents"
      mkdir -p "$app/MacOS" "$app/Resources"
      cp activity-capture "$app/MacOS/"
      cp ${./capture.py} "$app/Resources/capture.py"
      cp ${./macos-info.plist} "$app/Info.plist"
      runHook postInstall
    '';
  };
  installMacApp = pkgs.writeShellApplication {
    name = "activity-capture-install-app";
    text = ''
      exec ${python}/bin/python3 ${./macos-install.py} \
        ${lib.escapeShellArg "${macApp}/Activity Capture.app"} \
        ${lib.escapeShellArg appPath} ${pkgs.openssl}/bin/openssl
    '';
  };
  macAgent = pkgs.writeText "local.activity-capture.plist" (
    lib.generators.toPlist { escape = true; } {
      Label = "local.activity-capture";
      ProgramArguments = [
        appExecutable
        "run"
      ];
      RunAtLoad = true;
      KeepAlive = true;
      LimitLoadToSessionType = "Aqua";
      ProcessType = "Background";
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/activity-capture.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/activity-capture.log";
    }
  );
in
{
  home.packages = [ capture ] ++ lib.optionals isMac [ installMacApp ];

  home.activation.installActivityCaptureApp = lib.mkIf isMac (
    lib.hm.dag.entryBetween [ "setupLaunchAgents" ] [ "writeBoundary" ] ''
      run ${installMacApp}/bin/activity-capture-install-app
    ''
  );
  # Home Manager's launchd module always inserts a shell launcher. Install this
  # plist directly so the signed Mach-O app is the first process launchd starts.
  home.activation.restartActivityCaptureApp = lib.mkIf isMac (
    lib.hm.dag.entryAfter [ "setupLaunchAgents" "installActivityCaptureApp" ] ''
      if [[ -z "''${DRY_RUN_CMD:-}" ]]; then
        activity_capture_domain="gui/$(id -u)"
        activity_capture_service="$activity_capture_domain/local.activity-capture"
        activity_capture_plist="$HOME/Library/LaunchAgents/local.activity-capture.plist"
        mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"

        if cmp -s ${macAgent} "$activity_capture_plist" \
          && /bin/launchctl print "$activity_capture_service" >/dev/null 2>&1; then
          /bin/launchctl kickstart -k "$activity_capture_service"
        else
          if /bin/launchctl print "$activity_capture_service" >/dev/null 2>&1; then
            /bin/launchctl bootout "$activity_capture_service" >/dev/null 2>&1 || true
            for ((i = 0; i < 25; i++)); do
              if ! /bin/launchctl print "$activity_capture_service" >/dev/null 2>&1; then
                break
              fi
              sleep 0.2
            done
          fi

          install -m 644 ${macAgent} "$activity_capture_plist"

          bootstrapped=0
          bootstrap_err=""
          for ((i = 0; i < 10; i++)); do
            if bootstrap_err=$(/bin/launchctl bootstrap "$activity_capture_domain" "$activity_capture_plist" 2>&1); then
              bootstrapped=1
              break
            fi
            if [[ "$bootstrap_err" != *"Bootstrap failed: 5:"* ]]; then
              printf '%s\n' "$bootstrap_err" >&2
              exit 1
            fi
            sleep 0.5
          done
          if [[ "$bootstrapped" -ne 1 ]]; then
            printf '%s\n' "$bootstrap_err" >&2
            exit 1
          fi
        fi
      fi
    ''
  );

  xdg.configFile."activity-capture/defaults.json".text = builtins.toJSON {
    interval_seconds = 1800;
    idle_seconds = 300;
    max_queue_bytes = 1073741824;
    device = if isMac then "0:none" else "/dev/v4l/by-path/pci-0000:00:14.0-usb-0:2.3:1.0-video-index0";
    video_size = "640x480";
    input_format = if isMac then null else "yuyv422";
    framerate = if isMac then 30 else 15;
    remote = "paranas@paranas";
    fallback_remotes = [
      "paranas@100.64.0.3"
      "paranas@192.168.1.215"
    ];
    remote_path = "/storage/activity-captures/${if isMac then "taha-mac" else "taha-pc"}";
    identity_file = "~/.ssh/activity_capture_ed25519";
  };

  systemd.user.services.activity-capture = lib.mkIf (!isMac) {
    Unit = {
      Description = "Screen and webcam archive while the Hyprland session is active";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${capture}/bin/activity-capture run";
      Restart = "on-failure";
      RestartSec = 15;
      RuntimeDirectory = "activity-capture";
      RuntimeDirectoryMode = "0700";
      UMask = "0077";
      TimeoutStopSec = 10;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

}
