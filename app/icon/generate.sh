#!/bin/sh
# Rebuilds every flat PNG of the app icon from logo.svg. Needs rsvg-convert and magick.
# The Liquid Glass layers and the Android adaptive layers are written by hand.
set -eu

cd "$(dirname "$0")"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

IOS=../ios/Runner/Assets.xcassets/AppIcon.appiconset
ANDROID=../android/app/src/main/res

# iOS refuses transparency: the corners are cut by the system.
for name in 20x20@1x:20 20x20@2x:40 20x20@3x:60 29x29@1x:29 29x29@2x:58 29x29@3x:87 \
  40x40@1x:40 40x40@2x:80 40x40@3x:120 60x60@2x:120 60x60@3x:180 76x76@1x:76 \
  76x76@2x:152 83.5x83.5@2x:167 1024x1024@1x:1024; do
  rsvg-convert -w "${name#*:}" -h "${name#*:}" logo.svg -o "$TMP/icon.png"
  magick "$TMP/icon.png" -alpha off "$IOS/Icon-App-${name%:*}.png"
done

# Android 7 has no adaptive icon: its launcher shows this rounded square as it is.
rsvg-convert -w 1024 -h 1024 logo.svg -o "$TMP/full.png"
magick -size 1024x1024 xc:black -fill white \
  -draw "roundrectangle 0,0,1023,1023,180,180" "$TMP/mask.png"
magick "$TMP/full.png" -alpha off "$TMP/mask.png" -alpha off \
  -compose CopyOpacity -composite "$TMP/rounded.png"
for name in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  magick "$TMP/rounded.png" -resize "${name#*:}x${name#*:}" \
    "$ANDROID/mipmap-${name%:*}/ic_launcher.png"
done
