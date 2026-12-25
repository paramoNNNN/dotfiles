{
  services.rustdesk-server = {
    enable = true;
    signal = {
      relayHosts = [ "100.64.0.3" ];
      extraArgs = [
        "-k"
        "_"
      ];
    };
    relay.extraArgs = [
      "-k"
      "_"
    ];
  };

  networking.firewall.interfaces.tailscale0 = {
    allowedTCPPorts = [
      21115
      21116
      21117
    ];
    allowedUDPPorts = [ 21116 ];
  };
}
