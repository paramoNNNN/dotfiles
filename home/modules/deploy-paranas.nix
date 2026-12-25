{
  hostname,
  lib,
  pkgs,
  ...
}:
let
  isBuilder = hostname == "taha-pc";

  remoteRunner = ''
    set -euo pipefail

    # Expand leading ~ when passed from another host.
    # shellcheck disable=SC2088
    if [[ "$flake_dir" == "~" ]]; then
      flake_dir="$HOME"
    elif [[ "$flake_dir" == "~/"* ]]; then
      flake_dir="$HOME/''${flake_dir#\~/}"
    fi

    if [[ ! -f "$flake_dir/flake.nix" ]]; then
      printf 'flake.nix not found in %s\n' "$flake_dir" >&2
      exit 1
    fi
    if [[ ! -f "$flake_dir/private.json" ]]; then
      printf 'private.json not found in %s\n' "$flake_dir" >&2
      exit 1
    fi

    cd "$flake_dir"

    if (( pull )); then
      printf '==> Updating %s via git pull --no-rebase --ff-only\n' "$flake_dir" >&2
      git pull --no-rebase --ff-only
    fi

    printf '==> Building paranas system closure on %s (%s)\n' "$(uname -n)" "$flake_dir" >&2
    toplevel=$(nix build --impure --no-link --print-out-paths ".#nixosConfigurations.paranas.config.system.build.toplevel")
    if [[ "$toplevel" != /nix/store/* ]]; then
      printf 'Unexpected build output: %s\n' "$toplevel" >&2
      exit 1
    fi
    printf 'Built: %s\n' "$toplevel"

    if [[ "$action" == "build" ]]; then
      exit 0
    fi

    printf '==> Copying closure to %s over LAN\n' "$target" >&2
    nix copy --to "ssh://$target" "$toplevel"

    if [[ "$action" == "copy" ]]; then
      exit 0
    fi

    printf '==> Activating (%s) on %s\n' "$action" "$target" >&2
    if [[ "$action" == "test" ]]; then
      # shellcheck disable=SC2016
      ssh -t "$target" -- sh -euc 'sudo "$1/bin/switch-to-configuration" test' _ "$toplevel"
    else
      # shellcheck disable=SC2016
      ssh -t "$target" -- sh -euc 'sudo nix-env -p /nix/var/nix/profiles/system --set "$1" && sudo "$1/bin/switch-to-configuration" "$2"' _ "$toplevel" "$action"
    fi
  '';

  deployParanas = pkgs.writeShellApplication {
    name = "deploy-paranas";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.openssh
    ]
    ++ lib.optionals isBuilder [
      pkgs.git
      pkgs.nix
    ];
    text = ''
      usage() {
        cat >&2 <<'EOF'
      Usage: deploy-paranas [switch|boot|test|build|copy] [options]

      Build the paranas NixOS configuration on taha-pc, copy the closure over LAN
      to paranas, and activate it without evaluating or building on paranas.

      Options:
        --flake DIR     Flake checkout path on taha-pc (default: ~/nixos)
        --pull          Run git pull --ff-only on taha-pc before building
        --target HOST   Target SSH destination (default: paranas@192.168.1.215)
        --builder HOST  Builder SSH destination when run off taha-pc (default: taha@192.168.1.134)
        -h, --help      Show this help
      EOF
      }

      action="switch"
      action_set=0
      target="''${DEPLOY_PARANAS_TARGET:-paranas@192.168.1.215}"
      builder="''${DEPLOY_PARANAS_BUILDER:-taha@192.168.1.134}"
      flake_dir="''${DEPLOY_PARANAS_FLAKE:-~/nixos}"
      pull=0

      while (($# > 0)); do
        case "$1" in
          switch | boot | test | build | copy)
            if (( action_set )); then
              printf 'Multiple actions given: %s and %s\n' "$action" "$1" >&2
              usage
              exit 2
            fi
            action="$1"
            action_set=1
            shift
            ;;
          --flake)
            flake_dir="''${2:?--flake requires a directory}"
            shift 2
            ;;
          --pull)
            pull=1
            shift
            ;;
          --target)
            target="''${2:?--target requires user@host}"
            shift 2
            ;;
          --builder)
            builder="''${2:?--builder requires user@host}"
            shift 2
            ;;
          -h | --help)
            usage
            exit 0
            ;;
          *)
            printf 'Unknown argument: %s\n' "$1" >&2
            usage
            exit 2
            ;;
        esac
      done
    ''
    + (
      if isBuilder then
        ''
          : "$builder"
          ${remoteRunner}
        ''
      else
        ''
          ssh_opts=(-A)
          if [[ "$action" == "switch" || "$action" == "boot" || "$action" == "test" ]]; then
            ssh_opts+=(-t)
          fi
          payload=$(
            {
              printf 'action=%q\n' "$action"
              printf 'target=%q\n' "$target"
              printf 'flake_dir=%q\n' "$flake_dir"
              printf 'pull=%q\n' "$pull"
              cat <<'REMOTE_EOF'
          ${remoteRunner}
          REMOTE_EOF
            } | base64 | tr -d '\n'
          )
          # shellcheck disable=SC2029
          exec ssh "''${ssh_opts[@]}" "$builder" "bash -c 'exec bash <(printf %s $payload | base64 -d)'"
        ''
    );
  };
in
{
  home.packages = [ deployParanas ];
}
