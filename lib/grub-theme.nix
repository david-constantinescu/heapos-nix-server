# The GRUB menu of the installer stick: the wallpaper, softly blurred and dimmed, the logo and name in the
# middle, menu entries as rounded cards with the chosen one in blue, and the countdown as a thin line.
{ pkgs, wallpaper, logo }:
pkgs.runCommand "heap-grub-theme" { nativeBuildInputs = [ pkgs.imagemagick pkgs.grub2 pkgs.librsvg ]; } ''
    mkdir -p $out
    # GRUB reads only plain 8-bit colour PNGs, so every picture is forced to that (small ones would come out
    # as palette PNGs)
    magick ${wallpaper} -resize 1920x1080^ -gravity center -extent 1920x1080 -blur 0x9 -modulate 45,110 \
      PNG24:$out/background.png
    rsvg-convert -w 132 -h 132 ${logo} -o $TMPDIR/logo.png
    magick $TMPDIR/logo.png PNG32:$out/logo.png

    fonts=${pkgs.dejavu_fonts}/share/fonts/truetype
    grub-mkfont -s 22 -o $out/regular.pf2 $fonts/DejaVuSans.ttf
    grub-mkfont -s 22 -o $out/bold.pf2 $fonts/DejaVuSans-Bold.ttf
    grub-mkfont -s 54 -o $out/title.pf2 $fonts/DejaVuSans-Bold.ttf
    grub-mkfont -s 16 -o $out/small.pf2 $fonts/DejaVuSans.ttf
    name() { grep -a -o 'DejaVu Sans[A-Za-z ]* [0-9][0-9]*' "$1" | head -1; }
    regular=$(name $out/regular.pf2); bold=$(name $out/bold.pf2); title=$(name $out/title.pf2); small=$(name $out/small.pf2)
    [ -n "$regular" ] && [ -n "$bold" ] && [ -n "$title" ] && [ -n "$small" ]

    # nine-slice rounded cards (colours are RRGGBBAA): a faint glass one for each entry, a blue one for the chosen entry
    tiles() {
      magick -size 48x48 xc:none -fill "$2" -draw 'roundrectangle 0,0 47,47 15,15' $TMPDIR/card.png
      magick $TMPDIR/card.png -crop 16x16 +repage PNG32:$TMPDIR/tile_%d.png
      i=0
      for part in nw n ne w c e sw s se; do cp $TMPDIR/tile_$i.png $out/$1_$part.png; i=$((i + 1)); done
    }
    tiles item '#ffffff26'
    tiles select '#0a84ffee'

    # (the file has no semicolons or "key: value" tricks: GRUB reads one property per line)
    substitute ${./grub-theme.txt} $out/theme.txt \
      --replace-fail @regular@ "$regular" --replace-fail @bold@ "$bold" \
      --replace-fail @title@ "$title" --replace-fail @small@ "$small"
  ''
