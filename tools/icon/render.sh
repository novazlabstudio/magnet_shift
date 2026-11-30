#!/bin/zsh
# Magnet Shift ikonunu üretir (headless Chrome): tools/icon/icon.html → icons/*.png
#   icon_512.png (Play Store), main_192.png (eski Android), adaptive_fg/bg/mono_432.png (Android 8+ / 13 temalı)
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$HERE/../../icons"; mkdir -p "$OUT"
CH="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
TMP=$(mktemp -d)
shot() { # $1 sorgu, $2 çıktı, $3 boyut
  "$CH" --headless=new --disable-gpu --hide-scrollbars --default-background-color=00000000 --force-device-scale-factor=1 \
    --window-size=$3,$3 --screenshot="$TMP/$2" "file://$HERE/icon.html?$1&size=$3" >/dev/null 2>&1
  cp "$TMP/$2" "$OUT/$2"; echo "  $2"
}
shot "layer=full" icon_1024.png 1024
mkdir -p "$HOME/Desktop/MagnetShift_Store_1.4.0" && mv "$OUT/icon_1024.png" "$HOME/Desktop/MagnetShift_Store_1.4.0/icon_1024.png"   # yalnızca mağaza/tanıtım için, projeye girmez
shot "layer=full" icon_512.png 512
shot "layer=full" main_192.png 192
# uyarlanabilir: ön plan güvenli alanda kalsın diye küçültülür (görünen alan ~%66)
shot "layer=fg&fit=0.74" adaptive_fg_432.png 432
shot "layer=bg" adaptive_bg_432.png 432
shot "layer=mono&fit=0.70" adaptive_mono_432.png 432
rm -rf "$TMP"
# Play Store tanıtım görseli (1024x500): ikondaki sahne + başlık (tools/icon/feature.html)
"$CH" --headless=new --disable-gpu --hide-scrollbars --default-background-color=00000000 --window-size=1024,1024 \
  --screenshot="$HERE/_fg1024.png" "file://$HERE/icon.html?layer=fg&size=1024" >/dev/null 2>&1
"$CH" --headless=new --disable-gpu --hide-scrollbars --window-size=1024,500 \
  --screenshot="$HOME/Desktop/MagnetShift_Store_1.4.0/feature_graphic_1024x500.png" "file://$HERE/feature.html" >/dev/null 2>&1
echo "  ~/Desktop/MagnetShift_Store_1.4.0/feature_graphic_1024x500.png"
