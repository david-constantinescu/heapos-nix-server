# Start-up without the waits nobody needs.
{ lib, ... }: {
  # waiting for the network held the whole start-up back for seconds; what needs it retries by itself
  systemd.services.NetworkManager-wait-online.enable = lib.mkDefault false;
  boot.loader.timeout = lib.mkDefault 2;
}
