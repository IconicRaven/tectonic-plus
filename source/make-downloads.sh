#!/bin/bash
# Builds the downloads that sit beside the installer on each release:
#   Tectonic-Plus-<version>-mod.zip   Tectonic+ alone, to copy into your own Pokémon Tectonic 3.4.2
#   Tectonic-Plus-<version>-full.zip  Pokémon Tectonic 3.4.2 with Tectonic+ already in it, ready to play
# The full one is made from the official Tectonic zip (pass its path), by the same installer
# everyone else uses, so all three downloads hold exactly the same game.
#   source/make-downloads.sh [official-tectonic.zip] [out-folder]
set -euo pipefail
cd "$(dirname "$0")/.."
GAME_ZIP="${1:-}"
OUT="$(realpath -m "${2:-dist}")"
VERSION="$(head -1 update/manifest.txt | awk '{print $2}')"
mkdir -p "$OUT"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

#---------------------------------------------------------------- mod only
MOD="$WORK/Tectonic+ $VERSION"
mkdir -p "$MOD"
cp -r update/files/. "$MOD/"
mkdir -p "$MOD/Fonts"; cp "update/files/Plugins/Tectonic Plus/Fonts/"*.ttf "$MOD/Fonts/"
cp "source/enable-screen-filters.py" "$MOD/Optional - turn on screen filters.py"
cat > "$MOD/HOW TO INSTALL.txt" <<TXT
Pokémon Tectonic+ $VERSION - mod only
An unofficial fan version of Pokémon Tectonic 3.4.2, by IconicRaven.
Not made or supported by the Tectonic team.

You need Pokémon Tectonic 3.4.2 from https://www.tectonic-game.com/downloads

1. Make a copy of your Pokémon Tectonic 3.4.2 folder, so you can always go back.
2. Copy everything in this folder into it, and choose to replace the files that are there.
   (Data, Fonts, Graphics and Plugins go on top of the game's own folders.)
3. Optional: the screen filters (CRT, handheld screens) need one small change to the
   game's engine. Run "Optional - turn on screen filters.py" with Python 3, from inside
   the game folder. It's short, so you can read every line first. Without it, everything
   else works and the filters are simply off.
4. Play as usual. Your saves aren't touched.

Every file and its SHA-256 is listed in SHA256SUMS.txt, so you can check nothing changed on the way.
Updates: the game offers new versions on the map, or copy the next mod zip in the same way.
TXT
(cd "$MOD" && find . -type f ! -name SHA256SUMS.txt -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS.txt)
(cd "$WORK" && rm -f "$OUT/Tectonic-Plus-$VERSION-mod.zip" && zip -qr -X "$OUT/Tectonic-Plus-$VERSION-mod.zip" "Tectonic+ $VERSION")
echo "Made Tectonic-Plus-$VERSION-mod.zip"

#---------------------------------------------------------------- full game
if [ -n "$GAME_ZIP" ]; then
  FULL="$WORK/Pokemon Tectonic+"
  mkdir -p "$FULL"
  TP_GAME_ZIP="$(realpath "$GAME_ZIP")" TP_DEST="$FULL" TP_BASE="$(pwd)/update" TP_NO_STEAM=1 TP_TEXT=1 TP_HOME="$WORK/home" \
    bash install/install-deck.sh </dev/null
  rm -rf "$FULL/Save Game"
  cat > "$FULL/HOW TO PLAY.txt" <<TXT
Pokémon Tectonic+ $VERSION - ready to play
Pokémon Tectonic 3.4.2 with Tectonic+ already in it. Unofficial, by IconicRaven.
Not made or supported by the Tectonic team. Please support the official game.

Steam Deck or Linux:
1. Unzip this folder where you keep games (for example Games on the Deck or the SD card).
2. In Desktop Mode, open Steam > Games > Add a Non-Steam Game > Browse, and pick
   "Game Linux.x86_64" in this folder.
3. Back in Gaming Mode it's in your library, under Non-Steam.

Your saves from Tectonic aren't in here: copy its "Save Game" folder in if you want them.
TXT
  (cd "$WORK" && rm -f "$OUT/Tectonic-Plus-$VERSION-full.zip" && zip -qr -X -y "$OUT/Tectonic-Plus-$VERSION-full.zip" "Pokemon Tectonic+")
  echo "Made Tectonic-Plus-$VERSION-full.zip"
fi
(cd "$OUT" && sha256sum Tectonic-Plus-"$VERSION"-*.zip > "Tectonic-Plus-$VERSION-SHA256SUMS.txt")
ls -la "$OUT"
