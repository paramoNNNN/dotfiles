{ inputs, ... }:
{
  imports = [
    ../modules/airpods.nix
    inputs.dms.homeModules.dank-material-shell
    ../modules/common.nix
    ../modules/calendar.nix
    ../modules/room-monitor
    ../modules/activity-capture
    ../modules/deploy-paranas.nix
    ../modules/memory-pressure.nix
    ../modules/dms.nix
    ../modules/hyprland/hyprland.nix
    ../modules/gnome/gnome.nix
    ../modules/programs/nixcord.nix
    ../modules/programs/obsidian.nix
    ../modules/programs/obsidian.nix
    ../modules/programs/vicinae.nix
  ];

  # Enable home-manager
  programs.home-manager.enable = true;

  # Nicely reload system units when changing configs
  systemd.user.startServices = "sd-switch";

  # https://nixos.wiki/wiki/FAQ/When_do_I_update_stateVersion
  home.stateVersion = "24.11";
}
