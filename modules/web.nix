# Firefox as it arrives: uBlock Origin (ads, including YouTube's) and SponsorBlock (the sponsor parts inside videos),
# installed from the files here so the first start needs no network. Firefox keeps them up to date itself, and either
# can be switched off in its add-ons page. Video is decoded by the graphics chip where it can be.
{ pkgs, ... }:
let
  addons = [
    { id = "uBlock0@raymondhill.net"; slug = "ublock-origin";
      url = "https://addons.mozilla.org/firefox/downloads/file/5316374/ublock_origin-1.77.4.xpi";
      sha256 = "5ffd52b863d5a02a639423e90252f7a7f8866c5599e360970f4d1f69dfc4b74a"; }
    { id = "sponsorBlocker@ajay.app"; slug = "sponsorblock";
      url = "https://addons.mozilla.org/firefox/downloads/file/4897574/sponsorblock-6.1.7.xpi";
      sha256 = "0d50e1632c6f15ee15a543e670e1c572974605a5c02622916e08e026803df83f"; }
  ];
  policies = install: {
    ExtensionSettings = builtins.listToAttrs (map (a: {
      name = a.id;
      value = { installation_mode = "normal_installed"; install_url = install a; };
    }) addons);
    Preferences."media.ffmpeg.vaapi.enabled" = { Value = true; Status = "default"; };
    # no bookmarks on a new profile, DuckDuckGo to search with (both can be changed in Firefox)
    NoDefaultBookmarks = true;
    SearchEngines.Default = "DuckDuckGo";
    # start with the windows and tabs of last time (still a choice in Firefox's own settings)
    Preferences."browser.startup.page" = { Value = 3; Status = "default"; };
  };
  latest = a: "https://addons.mozilla.org/firefox/downloads/latest/${a.slug}/latest.xpi";
  # a Flatpak Firefox cannot see /nix or /etc: it has its own place for these rules
  flatpak = pkgs.writeText "policies.json" (builtins.toJSON { policies = policies latest; });
  arch = pkgs.stdenv.hostPlatform.uname.processor;
  folder = "/var/lib/flatpak/extension/org.mozilla.firefox.systemconfig/${arch}/stable/policies";
in {
  # the bookmarks bar shows only once there is something on it
  programs.firefox.autoConfig = builtins.readFile ../scripts/firefox-autoconfig.js;
  programs.firefox.policies = policies (a: "file://${pkgs.fetchurl { inherit (a) url sha256; }}");
  systemd.tmpfiles.rules = [
    "d ${folder} 0755 root root -"
    "r ${folder}/policies.json"
    "C ${folder}/policies.json 0644 root root - ${flatpak}"
  ];
}
