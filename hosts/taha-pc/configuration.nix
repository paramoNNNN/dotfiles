# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ pkgs, inputs, ... }:
{
  imports = [
    ../common/textamp.nix
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    inputs.home-manager.nixosModules.default
  ];

  # Keep kernel/OOM evidence through reboots and reduce the unwritten tail.
  services.journald.settings.Journal = {
    Storage = "persistent";
    SystemMaxUse = "1G";
    SyncIntervalSec = "15s";
  };

  # NTFS
  boot.supportedFilesystems = [ "ntfs" ];
  services.gvfs.enable = true;

  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="power_supply", KERNEL=="apple_mfi_fastcharge*", ATTR{charge_type}="Fast"
  '';

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Reserve enough disk-backed swap for hibernation with 32 GiB of RAM.
  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 32 * 1024;
    }
  ];

  # AMD
  boot.initrd.kernelModules = [ "amdgpu" ];
  systemd.tmpfiles.rules = [
    "d /opt/rocm 0755 root root -"
    "L+    /opt/rocm/hip   -    -    -     -    ${pkgs.rocmPackages.clr}"
  ];

  networking.hostName = "nixos"; # Define your hostname.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  nix.settings.trusted-users = [
    "root"
    "taha"
  ];

  # Enable networking
  networking.networkmanager = {
    enable = true;
    plugins = with pkgs; [ networkmanager-openvpn ];
  };

  systemd.services.enable-wake-on-lan = {
    description = "Enable Wake-on-LAN for enp6s0";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-pre.target" ];

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.ethtool}/bin/ethtool --change enp6s0 wol g";
    };
  };

  networking.nameservers = [ "192.168.1.1" ];

  services.resolved = {
    enable = true;
    settings = {
      Resolve = {
        DNSOverTLS = "false";
        DNSSEC = "false";
        Domains = [ "~." ];
        DNS = [ "1.1.1.1" ];
        FallbackDNS = [
          "1.1.1.1#one.one.one.one"
          "1.0.0.1#one.one.one.one"
        ];
      };
    };
  };

  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };

  services.printing = {
    enable = true;
    drivers = with pkgs; [
      cups-filters
      cups-browsed
    ];
  };

  # Set your time zone.
  time.timeZone = "Asia/Tehran";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 7d";
  };

  xdg.portal = {
    enable = true;
    extraPortals = with pkgs; [
      xdg-desktop-portal-wlr
      xdg-desktop-portal-gtk
      xdg-desktop-portal-hyprland
    ];
  };

  services = {
    xserver.enable = false; # disable xorg server
  };

  security.polkit.enable = true;
  services.blueman.enable = true;
  hardware = {
    graphics = {
      enable = true;
      enable32Bit = true;
      extraPackages = with pkgs; [ rocmPackages.clr.icd ];
    };
    bluetooth = {
      enable = true;
      powerOnBoot = true;
      settings = {
        General = {
          Experimental = true;
          ClassicBoundedOnly = true;
          UserspaceHID = false;
        };
      };
    };
    i2c.enable = true;
  };

  services.libinput.enable = true;
  services.touchegg.enable = false;

  services.openssh = {
    enable = true;
    ports = [ 22 ];
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "no";
    };
  };
  programs.ssh = {
    extraConfig = ''
      ServerAliveInterval 15
      ServerAliveCountMax 200
    '';
  };

  # Enable sound with pipewire.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  programs.fish.enable = true;

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.taha = {
    isNormalUser = true;
    description = "Taha";
    shell = pkgs.fish;
    extraGroups = [
      "networkmanager"
      "wheel"
      "docker"
      "input"
      "i2c"
      "dialout"
    ];
    packages = [ ];
  };

  # Workaround for GNOME autologin: https://github.com/NixOS/nixpkgs/issues/103746#issuecomment-945091229
  systemd.services."getty@tty1".enable = false;
  systemd.services."autovt@tty1".enable = false;

  virtualisation.containers.enable = true;

  virtualisation.docker = {
    enable = true;
    daemon.settings = {
      dns = [
        "1.1.1.1"
        "8.8.8.8"
      ];
    };
    rootless = {
      enable = true;
      setSocketVariable = true;
      daemon.settings = {
        dns = [
          "1.1.1.1"
          "8.8.8.8"
        ];
      };
    };
  };

  environment.systemPackages = with pkgs; [
    ungoogled-chromium
    firefox
    telegram-desktop
    discord
    flatpak
    plexamp
    feishin
    pavucontrol
    protonmail-desktop
    nicotine-plus
    spek
    ghostty
    nautilus
    loupe
    haruna
    qalculate-gtk
    libreoffice
    slack
    mattermost-desktop
    qbittorrent
    droidcam
    flacon
    picard
    bitwarden-desktop
    gimp3
    postman
    codex
    codex-acp
    antigravity-cli
    rtk
    codegraph

    docker
    nodejs_22
    deno
    bun
    vim
    gram
    kitty
    tmux
    teamocil
    nil
    cargo
    nixfmt
    lazygit
    lazydocker
    kubectl
    postgresql
    delta
    stylua
    tailwindcss-language-server
    ngrok
    prettierd
    eslint_d
    glab

    openvpn
    xray
    v2rayn
    tinyproxy
    proxychains

    aria2
    wget
    eza
    git
    gnupg
    fuzzel
    fd
    ripgrep
    gotop
    fastfetch
    bat
    unzip
    unrar
    playerctl
    btop
    nvtopPackages.amd
    openssl
    hyprpaper
    hyprshot
    hyprpicker
    hypridle
    mkcert
    wl-clipboard
    wl-screenrec
    slurp
    ncdu
    fzf
    tree-sitter
    imagemagick
    ffmpeg
    gcalcli
    android-tools
    platformio
    rclone
    vulkan-tools

    kooha
    x264
    x265
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gst-plugins-ugly
    gst_all_1.gst-plugins-bad
    gst_all_1.gst-plugins-rs
    gst_all_1.gst-libav

    protonup-ng
    mangohud
    vulkan-tools
    lact
    gamescope
    gamescope-wsi

    ddcui
    ddcutil

    pipewire
    pamixer
    wireplumber
    qt5.qtwayland
    gcc
    libgcc
    gnumake
    nix-prefetch-github
    ntfs3g
    libinput
    libinput-gestures
    libnotify
    libqalculate

    gnome-tweaks
    refine
    gnomeExtensions.appindicator
    gnomeExtensions.just-perfection
    gnomeExtensions.media-controls
    gnomeExtensions.blur-my-shell
    gnomeExtensions.dash-to-dock
    gnomeExtensions.vertical-workspaces
    gnomeExtensions.vicinae
    gnomeExtensions.brightness-control-using-ddcutil
  ];

  environment.etc."xdg/mimeapps.list".text =
    let
      imageTypes = [
        "image/apng"
        "image/avif"
        "image/bmp"
        "image/gif"
        "image/heic"
        "image/jp2"
        "image/jpeg"
        "image/jxl"
        "image/png"
        "image/qoi"
        "image/svg+xml"
        "image/svg+xml-compressed"
        "image/tiff"
        "image/vnd.microsoft.icon"
        "image/webp"
        "image/x-dds"
        "image/x-exr"
        "image/x-portable-anymap"
        "image/x-portable-bitmap"
        "image/x-portable-graymap"
        "image/x-portable-pixmap"
        "image/x-qoi"
        "image/x-tga"
        "image/x-win-bitmap"
        "image/x-xbitmap"
        "image/x-xpixmap"
      ];
    in
    "[Default Applications]\n"
    + pkgs.lib.concatMapStrings (mime: "${mime}=org.gnome.Loupe.desktop;\n") imageTypes;

  environment.variables.GST_PLUGIN_SYSTEM_PATH_1_0 = pkgs.lib.mkForce (
    pkgs.lib.concatStringsSep ":" [
      "${pkgs.gst_all_1.gstreamer}/lib/gstreamer-1.0"
      "${pkgs.gst_all_1.gst-plugins-base}/lib/gstreamer-1.0"
      "${pkgs.gst_all_1.gst-plugins-good}/lib/gstreamer-1.0"
      "${pkgs.gst_all_1.gst-plugins-bad}/lib/gstreamer-1.0"
      "${pkgs.gst_all_1.gst-plugins-ugly}/lib/gstreamer-1.0"
      "${pkgs.gst_all_1.gst-libav}/lib/gstreamer-1.0"
    ]
  );

  services.tailscale = {
    enable = true;
    useRoutingFeatures = "client";
    extraSetFlags = [
      "--operator=taha"
    ];
  };

  services.sunshine = {
    enable = true;
    autoStart = true;
    capSysAdmin = true;
    openFirewall = false;
    settings.capture = "wlr";
    settings.csrf_allowed_origins = "https://100.64.0.1:47990";
  };
  networking.firewall.interfaces."tailscale0" = {
    allowedTCPPorts = [
      47984
      47989
      47990
      48010
    ];
    allowedUDPPorts = [
      47998
      47999
      48000
      48002
      48010
    ];
  };
  networking.firewall.interfaces."enp6s0" = {
    allowedTCPPorts = [
      47984
      47989
      48010
    ];
    allowedUDPPorts = [
      47998
      47999
      48000
      48002
      48010
    ];
  };

  programs._1password.enable = true;
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [ "taha" ];
  };

  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
    dedicatedServer.openFirewall = true;
    protontricks = {
      enable = true;
      package = pkgs.protontricks;
    };
    extraCompatPackages = [ pkgs.proton-ge-bin ];
  };
  environment.sessionVariables = {
    STEAM_EXTRA_COMPAT_TOOLS_PATHS = "/home/taha/.steam/root/compatibilitytools.d";
  };
  programs.gamemode = {
    enable = true;
    settings = {
      general = {
        softrealtime = "auto";
        inhibit_screensaver = 1;
        renice = 15;
      };
      gpu = {
        apply_gpu_optimisations = "accept-responsibility";
        gpu_device = 1; # The DRM device number on the system (usually 0), ie. the number in /sys/class/drm/card0/
        amd_performance_level = "high";
      };
      custom = {
        start = "${pkgs.libnotify}/bin/notify-send 'GameMode started'";
        end = "${pkgs.libnotify}/bin/notify-send 'GameMode ended'";
      };
    };
  };
  systemd.services.lact = {
    description = "AMDGPU Control Daemon";
    after = [ "multi-user.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.lact}/bin/lact daemon";
    };
    enable = true;
  };

  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  fonts = {
    packages = with pkgs; [
      nerd-fonts.caskaydia-cove
      nerd-fonts.space-mono
      nerd-fonts.fantasque-sans-mono
      inputs.apple-fonts.packages.${pkgs.system}.sf-pro
      inputs.apple-fonts.packages.${pkgs.system}.sf-compact
      inputs.apple-fonts.packages.${pkgs.system}.sf-arabic
    ];
    fontconfig = {
      defaultFonts = {
        sansSerif = [
          "SF Compact Rounded"
          "SF Arabic"
        ];
        serif = [
          "SF Compact Rounded"
          "SF Arabic"
        ];
        monospace = [ "CaskaydiaCove Nerd Font" ];
      };
    };
  };

  nixpkgs.config.allowUnfree = true;

  system.stateVersion = "24.11";

  services.displayManager = {
    autoLogin = {
      enable = true;
      user = "taha";
    };
    gdm = {
      enable = true;
      autoSuspend = false;
    };
  };
  services.desktopManager.gnome.enable = true;

  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };

}
