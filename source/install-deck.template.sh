#!/bin/bash
# Installs Pokémon Tectonic+ on a Steam Deck (or any Linux PC with Steam):
#   1. Downloads the official Pokémon Tectonic 3.4.2 from the Tectonic team's own link.
#   2. Adds Tectonic+ to it from GitHub.
#   3. Adds it to Steam, with its library artwork, so it's in Gaming Mode.
# Running it again updates an existing copy, and leaves its saves alone.

set -u -o pipefail

TECTONIC="3.4.2"
PAGE_URL="https://www.tectonic-game.com/downloads"
LINK="https://bit.ly/tectonic_342"
BASE="${TP_BASE:-https://raw.githubusercontent.com/IconicRaven/tectonic-plus/main/update}"
TITLE="Pokemon Tectonic+"
FOLDER_NAME="Pokemon Tectonic+"
MOD="Plugins/Tectonic Plus"
GAME_BIN="Game Linux.x86_64"
ART_URL="https://cdn2.steamgriddb.com"
ART_COPY="${TP_ART:-https://raw.githubusercontent.com/IconicRaven/tectonic-plus/main/install/art}"  # used if SteamGridDB can't be reached
ART_FILES="Cover.png=grid/eed44561fd71c36265b9d1df7fbb080d.png
Banner.png=grid/5faa1b19ac67ab52d5562010df6dab58.png
Background.png=hero/306259d3e8f5080046a8bc3edeb97e46.png
Logo.png=logo/5bc707a696918ba05daf7b25b968cb29.png
Icon.png=icon/633cc4cf037f7d8f2460777b0910d431.png"

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
note() { printf '   %s\n' "$*"; }
stop() {
  printf '\n\033[1;31mNot installed:\033[0m %s\n' "$1"
  shift; for line in "$@"; do note "$line"; done
  exit 1
}
ask() { # question -> 0 for yes
  local answer
  if command -v kdialog >/dev/null && [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && [ -z "${TP_TEXT:-}" ]; then kdialog --title "$TITLE" --yesno "$1"; return; fi
  read -r -p "   $1 (y/n) " answer; case "$answer" in y|Y|yes|Yes) return 0;; esac; return 1
}

WORK="$(mktemp -d "${TMPDIR:-/tmp}/tectonic-plus.XXXXXX")" || stop "couldn't make a work folder."
trap 'rm -rf "$WORK"' EXIT

command -v python3 >/dev/null || stop "this needs Python 3, which every Steam Deck has."
command -v curl >/dev/null || stop "this needs curl, which every Steam Deck has."

#---------------------------------------------------------------- where
say "Pokémon Tectonic+ installer"
note "An unofficial fan version of Pokémon Tectonic $TECTONIC, by IconicRaven."
note "Not made or supported by the Tectonic team."

HOME_DIR="${TP_HOME:-$HOME}"
USER="${USER:-$(id -un)}"
INTERNAL="$HOME_DIR/Games/$FOLDER_NAME"
CARD=""
for d in /run/media/"$USER"/* /run/media/*; do
  [ -d "$d" ] && [ -w "$d" ] && case "$d" in */"$USER") continue;; esac && { CARD="$d/Games/$FOLDER_NAME"; break; }
done
[ -n "${TP_DEST:-}" ] && { INTERNAL="$TP_DEST"; CARD=""; }

DEST="$INTERNAL"
for d in "$INTERNAL" "$CARD"; do   # Already installed: update it where it is
  [ -n "$d" ] && [ -f "$d/$MOD/meta.txt" ] && { DEST="$d"; break; }
done
if [ ! -f "$DEST/$MOD/meta.txt" ] && [ -n "$CARD" ]; then
  if ask "Install on the SD card? (No installs it on the Deck's own storage.)"; then DEST="$CARD"; fi
fi
UPDATE=0; [ -f "$DEST/$MOD/meta.txt" ] && UPDATE=1
note "Folder: $DEST"
mkdir -p "$DEST" || stop "couldn't make $DEST."

#---------------------------------------------------------------- the official game
have_game() { [ -f "$1/$GAME_BIN" ] && [ -f "$1/Data/Scripts.rxdata" ] && [ -f "$1/Plugins/_Settings/GameSettings.rb" ]; }
game_version() { sed -n 's/^[[:space:]]*GAME_VERSION[[:space:]]*=[[:space:]]*"\([0-9.]*\)".*/\1/p' "$1/Plugins/_Settings/GameSettings.rb" 2>/dev/null | head -1; }

if have_game "$DEST" && [ "$(game_version "$DEST")" = "$TECTONIC" ]; then
  say "Pokémon Tectonic $TECTONIC is already there"
else
  say "Downloading Pokémon Tectonic $TECTONIC (about 1 GB)"
  ZIP="${TP_GAME_ZIP:-}"
  if [ -z "$ZIP" ]; then
    for z in "$HOME_DIR/Downloads"/*[Tt]ectonic*"$TECTONIC"*.zip "$HOME_DIR/Downloads"/*[Tt]ectonic*.zip; do
      [ -f "$z" ] && [ "$(head -c 2 "$z")" = "PK" ] && { ZIP="$z"; note "Using $(basename "$z") from Downloads."; break; }
    done
  fi
  if [ -z "$ZIP" ]; then
    url="$(curl -fsS -m 20 -o /dev/null -w '%{redirect_url}' "$LINK" 2>/dev/null)"
    id="$(printf '%s\n' "$url" | sed -n -e 's#.*/file/d/\([A-Za-z0-9_-]*\).*#\1#p' -e 's#.*[?&]id=\([A-Za-z0-9_-]*\).*#\1#p' | head -1)"
    if [ -n "$id" ]; then
      ZIP="$WORK/tectonic.zip"
      curl -fL --progress-bar -o "$ZIP" "https://drive.usercontent.google.com/download?id=$id&export=download&confirm=t" || rm -f "$ZIP"
      [ "$(head -c 2 "$ZIP" 2>/dev/null)" = "PK" ] || { rm -f "$ZIP"; ZIP=""; }
    fi
  fi
  if [ -z "$ZIP" ]; then
    command -v xdg-open >/dev/null && xdg-open "$PAGE_URL" >/dev/null 2>&1
    stop "the automatic download didn't work (Google Drive sometimes limits busy files)." \
         "I've opened the official download page. Download Tectonic $TECTONIC there," \
         "leave the zip in Downloads, and run this installer again. It will use that file."
  fi
  note "Unpacking..."
  python3 - "$ZIP" "$WORK/game" <<'PY' || stop "the download is damaged. Run this again to retry."
import sys, zipfile
zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])
PY
  NEW="$(find "$WORK/game" -maxdepth 3 -name "$GAME_BIN" -print | head -1)"; NEW="${NEW%/*}"
  have_game "${NEW:-/nonexistent}" || stop "the download doesn't look like Pokémon Tectonic."
  [ "$(game_version "$NEW")" = "$TECTONIC" ] || stop "the download is Tectonic $(game_version "$NEW"), and Tectonic+ needs $TECTONIC."
  # Into place, keeping any saves and settings that are already there
  (cd "$NEW" && tar -cf - --exclude './Save Game' .) | (cd "$DEST" && tar -xf -) || stop "couldn't copy the game into $DEST."
fi

#---------------------------------------------------------------- Tectonic+
say "Adding Tectonic+"
python3 - "$BASE" "$DEST" <<'PY' || stop "couldn't download Tectonic+. Check the Wi-Fi and run this again."
import os, sys, zlib, urllib.request, shutil
base, dest = sys.argv[1].rstrip("/"), sys.argv[2]
def get(path):
    if base.startswith("/"): return open(os.path.join(base, path), "rb").read()
    url = base + "/" + "/".join(urllib.request.quote(p) for p in path.split("/"))
    with urllib.request.urlopen(url, timeout=60) as r: return r.read()
lines = get("manifest.txt").decode("utf-8").splitlines()
version = lines[0].split()[1]
wanted = [l.split("\t") for l in lines[1:] if l.strip()]
done = 0
for path, size, crc in wanted:
    target = os.path.join(dest, path)
    if os.path.exists(target):
        old = open(target, "rb").read()
        if len(old) == int(size) and zlib.crc32(old) == int(crc): continue
    data = get("files/" + path)
    if len(data) != int(size) or zlib.crc32(data) != int(crc): raise SystemExit("a file arrived damaged: " + path)
    os.makedirs(os.path.dirname(target), exist_ok=True)
    with open(target + ".part", "wb") as f: f.write(data)
    os.replace(target + ".part", target)
    done += 1
print("   Tectonic+ %s: %d of %d files new or changed." % (version, done, len(wanted)))
PY

# Its letters go in the game's own Fonts folder, and the screen filters into the engine
for f in "$DEST/$MOD/Fonts"/*.ttf; do [ -f "$f" ] && cp -f "$f" "$DEST/Fonts/"; done
python3 - "$DEST/$GAME_BIN" "$DEST/$MOD" "$DEST/mkxp.json" <<'PY' || note "Couldn't set up the screen filters, so they're off. Everything else works."
import os, re, sys
engine, mod, config = sys.argv[1:]
data = open(engine, "rb").read()
mine = open(os.path.join(mod, "screen.frag"), "rb").read()
start = data.find(b"// TECTONIC SCREEN")
if start < 0: start = data.find(b"// From https://github.com/bsnes-emu/bsnes/tree/")
end = data.find(b"\0", start) if start >= 0 else -1
if start < 0 or end - start < len(mine):
    print("   This engine has no place for the screen filters, so they're off.")
    sys.exit()
room = end - start
new = mine + b"\n" * (room - len(mine))
if data[start:end] != new:
    mode = os.stat(engine).st_mode
    with open(engine + ".part", "wb") as f: f.write(data[:start] + new + data[end:])
    os.chmod(engine + ".part", mode); os.replace(engine + ".part", engine)
open(os.path.join(mod, "engine.txt"), "w").write("%d\n" % start)
text = open(config, encoding="utf-8").read()
now = re.sub(r'^(\s*)(?://\s*)?"enableBlitting"\s*:\s*\w+\s*,', r'\1"enableBlitting": false,', text, flags=re.M)
if now != text: open(config, "w", encoding="utf-8").write(now)
PY
chmod +x "$DEST/$GAME_BIN" 2>/dev/null
[ -x "$DEST/$GAME_BIN" ] || note "Warning: this drive's format doesn't let games run. Format the SD card in the Deck's Settings > System."

#---------------------------------------------------------------- Steam
if [ -n "${TP_NO_STEAM:-}" ]; then say "Done"; note "Installed in $DEST"; exit 0; fi
say "Adding it to Steam"
art="$DEST/$MOD/Steam Library"; mkdir -p "$art"
while IFS= read -r line; do
  name="${line%%=*}"
  [ -s "$art/$name" ] && continue
  for from in "$ART_URL/${line#*=}" "$ART_COPY/$name"; do
    curl -fsSL -m 60 -A "Mozilla/5.0 (X11; Linux x86_64) TectonicPlus" -o "$art/$name.part" "$from" </dev/null 2>/dev/null \
      && [ "$(head -c 4 "$art/$name.part" | od -An -tx1 | tr -d ' ')" = 89504e47 ] \
      && mv "$art/$name.part" "$art/$name" && break
    rm -f "$art/$name.part"
  done
done <<< "$ART_FILES"
got=0; for line in $ART_FILES; do [ -s "$art/${line%%=*}" ] && got=$((got+1)); done
note "Steam artwork: $got of 5 pictures."

steam_library() { # check|fix
  python3 - "$1" "$DEST" <<'PY'
@@STEAM_LIBRARY@@
PY
}

state="$(steam_library check)"
case "$state" in
  ok) note "It's already in your Steam library.";;
  none|odd)
    note "I couldn't read Steam's library, so add it yourself: in Steam, Games >"
    note "Add a Non-Steam Game, then Browse to $DEST/$GAME_BIN";;
  *)
    note "Steam has to close for a moment to add it. Close any game that's open first."
    ask "Close Steam now and add Tectonic+?" || { note "Run this again when you're ready."; exit 0; }
    state="$(steam_library fix)"
    if [ "$state" = busy ]; then
      note "Steam didn't close. Restart the Deck and run this again."
    else
      (command -v steam >/dev/null && setsid steam -silent >/dev/null 2>&1 &)
      note "Added. Steam is starting again."
    fi;;
esac

say "Done"
if [ "$UPDATE" = 1 ]; then note "Tectonic+ is up to date in $DEST."; else note "Tectonic+ is installed in $DEST."; fi
note "Go back to Gaming Mode: it's in your library, under Non-Steam, as $TITLE."
note "Your saves are kept in the game's Save Game folder."
