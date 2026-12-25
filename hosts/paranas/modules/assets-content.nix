{ private, ... }:
let
  host = "assets.${private.domain}";
in
{
  services.nginx.virtualHosts.${host} = {
    useACMEHost = host;
    forceSSL = true;
    locations."/content" = {
      proxyPass = "http://127.0.0.1:2054";
      recommendedProxySettings = true;
      extraConfig = ''
        proxy_http_version 1.1;
        proxy_set_header Connection "";
        client_max_body_size 0;
        proxy_buffering off;
        proxy_request_buffering off;
        proxy_read_timeout 300s;
        proxy_send_timeout 300s;
      '';
    };
    locations."/".return = "404";
  };
  security.acme.certs.${host} = {
    group = "nginx";
    dnsProvider = "arvancloud";
    dnsResolver = "1.1.1.1:53";
    environmentFile = "/var/lib/acme-secrets/arvancloud.env";
  };
  systemd.services."acme-order-renew-${host}".environment.LEGO_DNS_PROPAGATION_DISABLE_ANS = "true";
}
