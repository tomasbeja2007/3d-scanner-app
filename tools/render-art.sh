#!/usr/bin/env bash
# Renders design/svg/*.svg to design/renders/ and builds an icon contact sheet (1024/180/60, masked).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p design/renders
for f in design/svg/*.svg; do
  n=$(basename "$f" .svg)
  case "$n" in icon*) rsvg-convert -w 1024 -h 1024 "$f" -o "design/renders/$n-1024.png" ;;
    format-*) rsvg-convert -w 112 -h 112 "$f" -b '#171B21' -o "design/renders/$n.png" ;;
    *) rsvg-convert -z 2 "$f" -b '#0A0C0F' -o "design/renders/$n.png" ;; esac
done
# Icon contact sheet with an iOS-like squircle mask at 1024 → 180 → 60
convert -size 1024x1024 xc:black -fill white -draw "roundrectangle 0,0 1023,1023 230,230" /tmp/mask.png
for v in icon icon-light icon-tinted; do
  convert "design/renders/$v-1024.png" /tmp/mask.png -alpha off -compose CopyOpacity -composite /tmp/$v-m.png
  for s in 180 60; do convert /tmp/$v-m.png -resize ${s}x${s} /tmp/$v-$s.png; done
done
convert -size 1500x700 xc:'#2a2f36' \
  \( /tmp/icon-m.png -resize 400x400 \) -geometry +40+40 -composite \
  \( /tmp/icon-light-m.png -resize 400x400 \) -geometry +480+40 -composite \
  \( /tmp/icon-tinted-m.png -resize 400x400 \) -geometry +920+40 -composite \
  /tmp/icon-180.png -geometry +40+480 -composite /tmp/icon-60.png -geometry +260+540 -composite \
  /tmp/icon-light-60.png -geometry +360+540 -composite /tmp/icon-tinted-60.png -geometry +460+540 -composite \
  design/renders/icon-sheet.png
echo rendered
