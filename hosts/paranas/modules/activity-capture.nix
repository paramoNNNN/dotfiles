{ config, pkgs, ... }:
let
  captures = "/storage/activity-captures";
  albumConfig = "/var/lib/activity-capture-secrets/immich.json";
in
{
  # Only the uploader and Immich can read this external library.
  users.groups.activity-captures.members = [
    "paranas"
    config.services.immich.user
  ];
  systemd.services.immich-server.serviceConfig.ReadOnlyPaths = [ captures ];
  services.immich.settings.library.scan = {
    enabled = true;
    cronExpression = "*/10 * * * *";
  };

  systemd.services.activity-capture-album = {
    description = "Add scanned activity captures to the Immich album and archive them";
    after = [ "immich-server.service" ];
    unitConfig.ConditionPathExists = albumConfig;
    serviceConfig = {
      Type = "oneshot";
      DynamicUser = true;
      LoadCredential = "immich.json:${albumConfig}";
      ExecStart = "${pkgs.python3}/bin/python3 ${./activity-capture-album.py} http://127.0.0.1:${toString config.services.immich.port}/api ${captures} %d/immich.json";
    };
  };
  systemd.timers.activity-capture-album = {
    wantedBy = [ "timers.target" ];
    timerConfig.OnCalendar = "*-*-* *:05/10:00";
  };

  # On the large Btrfs storage volume, outside public shares and managed uploads.
  # Fail rather than silently filling the root filesystem if /storage is unavailable.
  systemd.services.systemd-tmpfiles-setup.unitConfig.RequiresMountsFor = [ "/storage" ];
  systemd.tmpfiles.rules = [
    "d ${captures} 2750 paranas activity-captures -"
    "d ${captures}/taha-pc 2750 paranas activity-captures -"
    "d ${captures}/taha-mac 2750 paranas activity-captures -"
    "d /var/lib/activity-capture-secrets 0700 root root -"
  ];
}
