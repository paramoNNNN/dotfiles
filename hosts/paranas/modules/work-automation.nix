{ pkgs, ... }:

let
  archiveObsidianNotes = pkgs.writeShellApplication {
    name = "archive-obsidian-notes";
    runtimeInputs = with pkgs; [
      coreutils
      diffutils
      findutils
      gawk
      jq
    ];
    text = builtins.readFile ./work-automation/archive-obsidian-notes.sh;
  };
  briefSource = pkgs.runCommand "work-daily-brief-source" { } ''
    mkdir -p "$out"
    cp ${./work-automation/work-daily-brief.mjs} "$out/work-daily-brief.mjs"
    cp ${./work-automation/render-brief.mjs} "$out/render-brief.mjs"
  '';
  workDailyBrief = pkgs.writeShellApplication {
    name = "work-daily-brief";
    text = ''
      exec ${pkgs.nodejs}/bin/node --max-old-space-size=256 ${briefSource}/work-daily-brief.mjs
    '';
  };
  vaultJob = command: {
    Type = "oneshot";
    User = "work-automation";
    Group = "work-automation";
    SupplementaryGroups = [ "obsidian-vault" ];
    ExecStart = "${pkgs.util-linux}/bin/flock --wait 600 /run/work-automation/vault.lock ${command}";
    TimeoutStartSec = "20min";
    UMask = "0007";
    MemoryHigh = "384M";
    MemoryMax = "512M";
    TasksMax = 64;
    NoNewPrivileges = true;
    PrivateTmp = true;
    ProtectHome = true;
    ProtectSystem = "strict";
    ReadWritePaths = [
      "/var/lib/obsidian-vault"
      "/run/work-automation"
    ];
  };
in
{
  users.groups.work-automation = { };
  users.users.work-automation = {
    isSystemUser = true;
    group = "work-automation";
    extraGroups = [ "obsidian-vault" ];
  };

  systemd.tmpfiles.rules = [
    "d /run/work-automation 0750 work-automation work-automation -"
  ];

  systemd.services.work-daily-brief = {
    description = "Refresh the Obsidian briefing";
    requires = [ "obsidian-vault-permissions.service" ];
    after = [ "obsidian-vault-permissions.service" ];
    serviceConfig = vaultJob "${workDailyBrief}/bin/work-daily-brief";
  };

  systemd.services.obsidian-vault-archive-history = {
    description = "Archive old daily notes and dated Obsidian briefings";
    requires = [ "obsidian-vault-permissions.service" ];
    after = [
      "obsidian-vault-permissions.service"
      "obsidian-livesync-bridge.service"
    ];
    before = [ "work-daily-brief.service" ];
    environment.TZDIR = "${pkgs.tzdata}/share/zoneinfo";
    serviceConfig = vaultJob "${archiveObsidianNotes}/bin/archive-obsidian-notes --cutover";
  };

  systemd.timers.work-daily-brief = {
    description = "Refresh the Obsidian briefing each morning";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*-*-* 06:45:00 Asia/Tehran";
      Persistent = true;
      AccuracySec = "1min";
    };
  };

  environment.systemPackages = [ workDailyBrief ];
}
