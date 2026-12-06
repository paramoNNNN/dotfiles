{
  config,
  pkgs,
  private,
  ...
}:

let
  host = "rss.${private.domain}";
  dataDir = config.services.freshrss.dataDir;
  passwordFile = "/var/lib/freshrss-secrets/admin-password";
in
{
  services.freshrss = {
    enable = true;
    virtualHost = host;
    baseUrl = "https://${host}/";
    defaultUser = "paranas";
    passwordFile = "/run/credentials/freshrss-config.service/admin-password";
  };

  services.nginx.virtualHosts.${host} = {
    useACMEHost = private.domain;
    forceSSL = true;
    extraConfig = ''
      allow 192.168.1.0/24;
      allow 100.64.0.0/10;
      allow fd7a:115c:a1e0::/48;
      deny all;
    '';
  };
  security.acme.certs.${private.domain}.extraDomainNames = [ host ];

  systemd.services.freshrss-password = {
    description = "Generate the FreshRSS administrator password";
    unitConfig.ConditionPathExists = "!${passwordFile}";
    serviceConfig = {
      Type = "oneshot";
      StateDirectory = "freshrss-secrets";
      StateDirectoryMode = "0700";
      UMask = "0077";
      ProtectSystem = "strict";
    };
    script = ''
      tempFile=$(mktemp "${passwordFile}.XXXXXXXX")
      trap 'rm -f "$tempFile"' EXIT
      ${pkgs.openssl}/bin/openssl rand -hex 32 > "$tempFile"
      mv -T "$tempFile" "${passwordFile}"
    '';
  };

  systemd.services.freshrss-config = {
    requires = [ "freshrss-password.service" ];
    after = [ "freshrss-password.service" ];
    serviceConfig.LoadCredential = "admin-password:${passwordFile}";
    preStart = ''
      if [ ! -e "${dataDir}/opml.xml" ]; then
        cp ${./freshrss.opml} "${dataDir}/opml.xml"
      fi
    '';
  };

  systemd.services.freshrss-updater.requires = [ "freshrss-config.service" ];
  systemd.services.phpfpm-freshrss = {
    requires = [ "freshrss-config.service" ];
    after = [ "freshrss-config.service" ];
  };
}
