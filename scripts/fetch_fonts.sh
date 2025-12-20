#!/usr/bin/env bash
set -euo pipefail

DEST="assets/fonts"
mkdir -p "$DEST"

# Téléchargement des polices depuis le repo Google Fonts (licences SIL OFL)
curl -L -o "$DEST/PatrickHand-Regular.ttf" \
  https://github.com/google/fonts/raw/main/ofl/patrickhand/PatrickHand-Regular.ttf

curl -L -o "$DEST/Caveat-VariableFont_wght.ttf" \
  https://github.com/google/fonts/raw/main/ofl/caveat/Caveat-VariableFont_wght.ttf

curl -L -o "$DEST/ShadowsIntoLight-Regular.ttf" \
  https://github.com/google/fonts/raw/main/ofl/shadowsintolight/ShadowsIntoLight-Regular.ttf

curl -L -o "$DEST/HomemadeApple-Regular.ttf" \
  https://github.com/google/fonts/raw/main/ofl/homemadeapple/HomemadeApple-Regular.ttf

curl -L -o "$DEST/IndieFlower-Regular.ttf" \
  https://github.com/google/fonts/raw/main/ofl/indieflower/IndieFlower-Regular.ttf

echo "✅ Polices téléchargées dans $DEST"
echo "➡️  Maintenant, exécutez :  flutter pub get"
