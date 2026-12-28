{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  appPath = "${config.home.homeDirectory}/Applications/AerospaceSwipe.app";
  plistPath = "${config.home.homeDirectory}/Library/LaunchAgents/com.acsandmann.swipe.plist";
  aerospace-swipe = pkgs.stdenv.mkDerivation {
    pname = "aerospace-swipe";
    version = "unstable";
    src = inputs.aerospace-swipe;

    postPatch = ''
      substituteInPlace makefile \
        --replace-fail "codesign --entitlements" "/usr/bin/codesign --entitlements"
    '';

    buildPhase = ''
      runHook preBuild
      make bundle
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/Applications"
      cp -R AerospaceSwipe.app "$out/Applications/"
      runHook postInstall
    '';
  };
  installSwipeApp = pkgs.writeShellApplication {
    name = "aerospace-swipe-install";
    text = ''
      exec ${pkgs.python3}/bin/python3 ${./aerospace-swipe-install.py} \
        ${lib.escapeShellArg "${aerospace-swipe}/Applications/AerospaceSwipe.app"} \
        ${lib.escapeShellArg appPath} \
        ${lib.escapeShellArg "${inputs.aerospace-swipe}/accessibility.entitlements"} \
        ${lib.escapeShellArg "${pkgs.openssl}/bin/openssl"} \
        ${lib.escapeShellArg plistPath}
    '';
  };
in
{
  # Homebrew owns the app; Home Manager owns its canonical configuration.
  # The existing ~/.aerospace.toml symlink is backed up on first activation.
  home.file.".aerospace.toml".source = ./aerospace.toml;

  xdg.configFile."aerospace-swipe/config.json".text = builtins.toJSON {
    fingers = 3;
    haptic = false;
    natural_swipe = true;
    skip_empty = true;
    wrap_around = false;
  };

  # Home Manager's launchd module wraps commands in /bin/sh and points into
  # /nix/store, which breaks macOS Accessibility permissions on every rebuild.
  launchd.agents.aerospace-swipe.enable = false;

  home.activation.installAerospaceSwipeApp =
    lib.hm.dag.entryAfter [ "setupLaunchAgents" "writeBoundary" ]
      ''
        if [[ -z "''${DRY_RUN_CMD:-}" ]]; then
          run ${installSwipeApp}/bin/aerospace-swipe-install
        fi
      '';
}
