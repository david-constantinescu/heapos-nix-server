# How dates, times, numbers, paper and units are written: American unless a computer says otherwise.
# (The language is heap.locale, chosen at installation; this is only the "region", as on a Mac.)
{ config, lib, ... }:
let region = config.heap.region;
in {
  i18n.extraLocaleSettings = lib.genAttrs [
    "LC_TIME" "LC_NUMERIC" "LC_MONETARY" "LC_PAPER" "LC_MEASUREMENT" "LC_ADDRESS" "LC_TELEPHONE" "LC_NAME"
  ] (_: region);
}
