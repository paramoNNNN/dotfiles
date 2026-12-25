{
  config,
  lib,
  pkgs,
  inputs,
  hostname,
  ...
}:
let
  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  flakeDir =
    if isDarwin then "${config.home.homeDirectory}/.config/nix-config" else config.programs.nh.flake;
  flakeTarget = "${config.home.username}@${hostname}";
  tmuxConfig = "${config.xdg.configHome}/tmux/tmux.conf";
  themeStateFile = "${config.xdg.stateHome}/theme";
  savedTheme =
    if builtins ? currentSystem && builtins.pathExists themeStateFile then
      lib.strings.trim (builtins.readFile themeStateFile)
    else
      null;
  defaultVariant =
    if
      builtins.elem savedTheme [
        "dark"
        "light"
      ]
    then
      savedTheme
    else
      "dark";
  switchTheme = pkgs.writeShellApplication {
    name = "switch-theme";
    runtimeInputs = [
      config.programs.home-manager.package
      config.programs.tmux.package
      pkgs.coreutils
    ]
    ++ lib.optionals (!isDarwin) [ pkgs.procps ];
    text = ''
      if [[ $# != 1 || ( $1 != dark && $1 != light ) ]]; then
        printf 'Usage: switch-theme dark|light\n' >&2
        exit 2
      fi

      state_file=${lib.escapeShellArg themeStateFile}
      had_state=0
      previous_state=""
      if [[ -f "$state_file" ]]; then
        had_state=1
        previous_state=$(<"$state_file")
      fi

      mkdir -p -- "$(dirname -- "$state_file")"
      printf '%s\n' "$1" > "$state_file"

      default_flake=${lib.escapeShellArg flakeDir}
      cd -- "''${SWITCH_THEME_FLAKE:-$default_flake}"
      if ! home-manager switch --impure --flake ${lib.escapeShellArg ".#${flakeTarget}"}; then
        if (( had_state )); then
          printf '%s\n' "$previous_state" > "$state_file"
        else
          rm -f -- "$state_file"
        fi
        exit 1
      fi

      reload_failed=0
      socket_dir="''${TMUX_TMPDIR:-/tmp}/tmux-$UID"
      current_socket="''${TMUX-}"
      current_socket="''${current_socket%%,*}"
      shopt -s nullglob
      sockets=("$socket_dir"/*)
      if [[ -S "$current_socket" && ! "''${current_socket%/*}" -ef "$socket_dir" ]]; then
        sockets+=("$current_socket")
      fi
      for socket in "''${sockets[@]}"; do
        if [[ -S "$socket" ]] && tmux -N -S "$socket" has-session 2>/dev/null; then
          if ! tmux -N -S "$socket" source-file ${lib.escapeShellArg tmuxConfig}; then
            printf 'Could not reload tmux at %s.\n' "$socket" >&2
            reload_failed=1
          fi
        fi
      done
    ''
    + (
      if isDarwin then
        ''
          if ! /usr/bin/osascript >/dev/null <<'APPLESCRIPT'
          if application id "com.mitchellh.ghostty" is running then
            tell application id "com.mitchellh.ghostty"
              if (count of terminals) > 0 then
                if not (perform action "reload_config" on terminal 1) then
                  error "Ghostty declined the reload action."
                end if
              end if
            end tell
          end if
          APPLESCRIPT
          then
            printf 'Could not reload Ghostty. Use Command-Shift-comma in Ghostty to reload it.\n' >&2
            reload_failed=1
          fi
        ''
      else
        ''
          # pkill returns 1 when Ghostty is closed.
          ghostty_status=0
          pkill -USR2 -u "$EUID" -x ghostty || ghostty_status=$?
          if (( ghostty_status > 1 )); then
            printf 'Could not reload Ghostty.\n' >&2
            reload_failed=1
          fi
        ''
    )
    + ''
      # Use Neovim's own runtime directory rules to find its local servers.
      nvim_run_dir=$(nvim --headless -u NONE -i NONE +'lua io.write(vim.fn.stdpath("run"))' +qa)
      if [[ "$nvim_run_dir" -ef "''${XDG_RUNTIME_DIR:-}" ]]; then
        nvim_sockets=("$nvim_run_dir"/nvim.[0-9]*.0)
      else
        # Without XDG_RUNTIME_DIR, each instance has its own temporary directory.
        nvim_sockets=("''${nvim_run_dir%/*}"/*/nvim.[0-9]*.0)
      fi
      current_nvim_socket="''${NVIM:-}"
      for socket in "''${nvim_sockets[@]}"; do
        if [[ "$socket" == "$current_nvim_socket" ]]; then
          current_nvim_socket=""
          break
        fi
      done
      if [[ -n "$current_nvim_socket" ]]; then
        nvim_sockets+=("$current_nvim_socket")
      fi
      for socket in "''${nvim_sockets[@]}"; do
        if [[ -S "$socket" && -O "$socket" && ! -L "$socket" ]]; then
          if ! timeout 3 nvim --server "$socket" --remote-expr \
            'filereadable(stdpath("config") .. "/stylix-reload.lua") ? luaeval("dofile(_A) or 0", stdpath("config") .. "/stylix-reload.lua") : 0' >/dev/null; then
            printf 'Could not refresh Neovim at %s.\n' "$socket" >&2
            reload_failed=1
          fi
        fi
      done

      exit "$reload_failed"
    '';
  };
in
{
  options.theme.variant = lib.mkOption {
    type = lib.types.enum [
      "dark"
      "light"
    ];
    default = "light";
    description = "The system-wide Flexoki color variant.";
  };

  config = {
    theme.variant = lib.mkDefault defaultVariant;

    home.packages = [ switchTheme ];

    stylix = {
      enable = true;
      # Temporarily accept this mismatch while upstream Stylix reports 26.11.
      enableReleaseChecks = lib.mkIf (
        hostname == "taha-pc" && config.stylix.release == "26.11" && config.home.version.release == "27.05"
      ) false;
      polarity = config.theme.variant;
      base16Scheme = "${pkgs.base16-schemes}/share/themes/flexoki-${config.theme.variant}.yaml";

      icons = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        enable = true;
        light = "rose-pine-dawn";
        dark = "rose-pine";
        package = pkgs.rose-pine-icon-theme;
      };

      cursor = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        name = "Bibata-Modern-Classic";
        package = pkgs.bibata-cursors;
        size = 24;
      };

      image = ../../assets/moon.jpg;

      targets = {
        river.enable = lib.mkIf (hostname == "taha-pc") false;
        rofi.enable = false; # to silent the rofi deprecated warning
        nixvim = {
          transparentBackground = {
            main = true;
            numberLine = true;
            signColumn = true;
          };
        };
      };

      fonts = lib.mkIf (hostname != "paranas") {
        serif = {
          name = "SF Compact Rounded";
          package = inputs.apple-fonts.packages.${pkgs.stdenv.hostPlatform.system}.sf-compact;
        };
        sansSerif = {
          name = "SF Compact Rounded";
          package = inputs.apple-fonts.packages.${pkgs.stdenv.hostPlatform.system}.sf-compact;
        };
        monospace = {
          name = "CaskaydiaCove Nerd Font";
          package = pkgs.nerd-fonts.caskaydia-cove;
        };
      };
    };
  };
}
