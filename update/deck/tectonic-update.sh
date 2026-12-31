#!/bin/bash
# Pokemon Tectonic+ updater that runs on the Steam Deck itself, so the Mac isn't needed.
# The iPhone's Shortcuts app starts it over SSH ("Run Script Over SSH"):
#
#   curl -fsSL https://raw.githubusercontent.com/IconicRaven/tectonic-plus/testing/update/deck/tectonic-update.sh -o ~/.tectonic-update.sh && bash ~/.tectonic-update.sh testing
#
# The last word is where Tectonic+ comes from: "testing" (new builds, before they're released)
# or "main" (the released version, the same one the game's own updater uses).
#
# What it does, in order. Nothing is changed unless something is new.
#   1. Checks for a new Pokemon Tectonic, and downloads it next to the game.
#   2. Checks GitHub for new Tectonic+ files, by each file's checksum.
#   3. If anything is new: has the game save itself and close (if it's open), backs up the
#      saves (the last 10 backups are kept in ~/Tectonic Deck Saves), puts it all in place
#      and adds the mod to the game.
#   4. Makes sure Steam lists the game once, and opens the game again if it was open.
# Each run is added to "Tectonic Change Log.txt", next to the game folder.

set -u -o pipefail

BRANCH="${1:-main}"
case "$BRANCH" in main|testing) ;; *) echo "Use main or testing, not \"$BRANCH\"."; exit 1;; esac
REPO="${TECTONIC_REPO:-https://raw.githubusercontent.com/IconicRaven/tectonic-plus/$BRANCH/update}"
VERSION_URL="https://tectonicstorage.blob.core.windows.net/tectonicstorage/version_order.txt"
PAGE_URL="https://www.tectonic-game.com/downloads"
SAVES="$HOME/Tectonic Deck Saves"
KEEP=10
MOD="Plugins/Tectonic Plus"
ART="$MOD/Steam Library"
ART_URL="https://cdn2.steamgriddb.com"
ART_FILES="Cover.png=grid/eed44561fd71c36265b9d1df7fbb080d.png
Banner.png=grid/5faa1b19ac67ab52d5562010df6dab58.png
Background.png=hero/306259d3e8f5080046a8bc3edeb97e46.png
Logo.png=logo/5bc707a696918ba05daf7b25b968cb29.png
Icon.png=icon/633cc4cf037f7d8f2460777b0910d431.png"
LINUX_GAME="Game Linux.x86_64"
NAME="$(hostname 2>/dev/null || echo "This Deck")"
WORK=""
ENTRY=""

say()  { printf '%s\n' "$*"; }
note() { printf '  %s\n' "$*"; }
log()  { ENTRY="$ENTRY$*"$'\n'; }
quote() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }
deck() { bash -c "$1"; }   # The Mac's script ran these over SSH; here they run right here

write_log() { # result
  [ -n "${GAME:-}" ] || return 0
  local file; file="$(dirname "$GAME")/Tectonic Change Log.txt"
  {
    printf 'Pokemon Tectonic+ change log (newest first)\n\n'
    printf '=== %s, on %s (%s) ===\n' "$(date '+%a %b %e, %Y at %l:%M %p' | tr -s ' ')" "$NAME" "$BRANCH"
    printf 'Result: %s\n%s' "$1" "$ENTRY"
    if [ -f "$file" ]; then printf '\n'; sed '1,2d' "$file"; fi
  } > "$file.tmp" 2>/dev/null && mv "$file.tmp" "$file"
}

stop() {
  local why="$1"
  say ""; say "Stopped: $why"; shift; for l in "$@"; do note "$l"; done
  write_log "Stopped: $(printf '%s' "$why" | sed 's/^./\U&/')"   # Why, so the change log says
  exit 1
}

game_version() { sed -n 's/^[[:space:]]*GAME_VERSION[[:space:]]*=[[:space:]]*"\([0-9.]*\)".*/\1/p' "$1/Plugins/_Settings/GameSettings.rb" 2>/dev/null | head -1; }
mod_version()  { sed -n 's/^Version[[:space:]]*=[[:space:]]*\([^[:space:]]*\).*/\1/p' "$1/$MOD/meta.txt" 2>/dev/null | head -1; }
is_game() { [ -f "$1/$LINUX_GAME" ] && [ -f "$1/Data/PluginScripts.rxdata" ] && [ -f "$1/Data/Scripts.rxdata" ]; }
running() { pgrep -f "Game Linux" >/dev/null 2>&1; }
newer_game() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)" = "$1" ]; }

#---------------------------------------------------------------- where the game is
find_game() {
  local d found=""
  for d in /run/media/* /run/media/*/* "$HOME"; do
    [ -d "$d" ] || continue
    found="$(find "$d" -xdev -maxdepth 6 -name "$LINUX_GAME" -not -path '*/.Trash*' -not -path '*/Trash/*' -not -path '* - previous version/*' 2>/dev/null | head -1)"
    [ -n "$found" ] && break
  done
  GAME="${found%/*}"
  [ -n "$found" ] && is_game "$GAME"
}

#---------------------------------------------------------------- from the Mac's script
add_mod() {
  perl - "$1" "$2" <<'PERL'
use strict; use warnings; use Compress::Zlib;
my ($game, $mod) = @ARGV;
sub slurp { open(my $f, '<:raw', $_[0]) or die "Can't read $_[0]: $!\n"; local $/; my $d = <$f>; close $f; $d }
my $out  = "$game/Data/PluginScripts.rxdata";
my $orig = "$game/Data/PluginScripts.original.rxdata";
my $data = slurp(-e $orig ? $orig : $out);
my $code = slurp("$mod/TectonicPlus.rb");
die "This copy already contains the mod, but the original file is missing.\n" if $data =~ /"\x17Steam Deck Edition|"\x12Tectonic Plus/;

# Unpack every script so the mod can be checked against this version.
my $all = '';
for my $d ($data, slurp("$game/Data/Scripts.rxdata")) {
  while ($d =~ /\x78[\x01\x5e\x9c\xda]/g) {
    my $at = $-[0];
    my ($z) = inflateInit(); my $rest = substr($d, $at);
    my ($text, $st) = $z->inflate($rest);
    if ($st == Z_STREAM_END) { $all .= "$text\n"; pos($d) = length($d) - length($rest); }
  }
}
my @need = (
  ['class Scene_Map', 'the map screen'], ['class Scene_Intro', 'the title screen'],
  ['class IntroEventScene', 'the title screen'], ['def open_title_screen', 'the title screen'],
  ['TITLE_START_IMAGE_X', 'the title screen'], ['class PokemonEntryScene2', 'name entry'],
  ['def pbDoUpdateOverlay2', 'name entry'], ['class ButtonEventScene', 'the controls guide'],
  ['def showControlsHelper', 'the controls guide'], ['def pbEventScreen', 'the controls guide'],
  ['def addLabelForScreen', 'the controls guide'], ['def _INTL', 'game text'],
  ['def draw_text', 'game text'], ['def getFormattedText', 'game text'],
  ['def pbSetResizeFactor', 'the display'], ['def self.delta_s', 'the clock'],
  ['def storeOptions', 'options'], ['def pbCallTitle', 'the soft reset'],
  ['def self.set_up_system', 'the soft reset'], ['class AchievementsTracker', 'achievements'],
  ['def showAchievementPopup', 'achievements'], ['class PokemonOption_Scene_Base', 'options'],
  ['def pbAddOnOptions', 'options'], ['class EnumOption', 'options'], ['class PokemonOptionScreen', 'options'], ['AUX1', 'the controls'], ['SPECIAL', 'the controls']);
my %bad; index($all, $_->[0]) < 0 and $bad{$_->[1]} = 1 for @need;
if (%bad) { print "   Changed in this version: ", join(', ', sort keys %bad), "\n"; exit 3 }

my ($table) = $code =~ /TEXT = \{(.*?)\n  \} unless/s;
my @lost = grep { index($all, "\"$_\"") < 0 } (defined $table ? $table =~ /^    "((?:[^"\\]|\\.)*)" =>/mg : ());
if (@lost) {
  print "   Heads up: ", scalar(@lost), " prompt(s) were reworded in this version and may show keyboard keys:\n";
  print "     - ", (length > 70 ? substr($_, 0, 70) . "..." : $_), "\n" for @lost;
}

# Append the mod as one more plugin to the game's compiled (Ruby Marshal) list.
sub num { my $n = shift;
  return chr(0) if $n == 0; return chr($n + 5) if $n < 123;
  my $b = ''; while ($n) { $b .= chr($n & 255); $n >>= 8 } return chr(length $b) . $b }
sub bin { '"' . num(length $_[0]) . $_[0] }
sub str { 'I' . bin($_[0]) . num(1) . ':' . num(1) . 'E' . 'T' }
sub sym { ':' . num(length $_[0]) . $_[0] }
sub arr { '[' . num(scalar @_) . join('', @_) }
my ($version) = slurp("$mod/meta.txt") =~ /^Version\s*=\s*(\S+)/mi;
my $plugin = arr(str('Tectonic Plus'),
  '{' . num(3) . sym('name') . str('Tectonic Plus') . sym('version') . str($version || '1.0')
      . sym('dependencies') . arr(str('Chasm Modding Base')),
  arr(arr(str('TectonicPlus.rb'), bin(compress($code)))));

substr($data, 0, 3) eq "\x04\x08[" or die "PluginScripts.rxdata isn't in the expected format.\n";
my $c = ord substr($data, 3, 1); my ($count, $len);
if ($c > 5 && $c < 128)    { ($count, $len) = ($c - 5, 1) }
elsif ($c >= 1 && $c <= 4) { $len = 1 + $c; $count = 0; $count |= ord(substr($data, 4 + $_, 1)) << (8 * $_) for 0 .. $c - 1 }
else { die "PluginScripts.rxdata isn't in the expected format.\n" }
my $new = "\x04\x08[" . num($count + 1) . substr($data, 3 + $len) . $plugin;

sub put { open(my $f, '>:raw', "$_[0].tmp") or die "Can't write $_[0]: $!\n"; print $f $_[1]; close $f or die "Disk full?\n"; rename "$_[0].tmp", $_[0] or die "$!\n" }
put($orig, $data) unless -e $orig;
put($out, $new) if slurp($out) ne $new;
PERL
}

add_screen() {
  perl - "$1/$LINUX_GAME" "$2" "$1/mkxp.json" <<'PERL'
use strict; use warnings;
my ($engine, $mod, $config) = @ARGV;
sub slurp { open(my $f, '<:raw', $_[0]) or die "Can't read $_[0]: $!\n"; local $/; my $d = <$f>; close $f; $d }
sub put { my $mode = -e $_[0] ? (stat $_[0])[2] & 07777 : 0644;
  open(my $f, '>:raw', "$_[0].tmp") or die "Can't write $_[0]: $!\n"; print $f $_[1]; close $f or die "Disk full?\n";
  chmod $mode, "$_[0].tmp"; rename "$_[0].tmp", $_[0] or die "$!\n" }
my $data = slurp($engine);
my $mine = slurp("$mod/screen.frag");
my $from = index($data, "// TECTONIC SCREEN");
$from = index($data, "// From https://github.com/bsnes-emu/bsnes/tree/") if $from < 0;
my $to = $from < 0 ? -1 : index($data, "\0", $from);
if ($from < 0 || $to - $from < length($mine)) { unlink "$mod/engine.txt"; print "   This engine has no place for the screen filters, so they're off for now.\n"; exit 0 }
my $room = $to - $from;
my $was = substr($data, $from, $room);
put("$mod/engine-original.txt", $was) if $was !~ /^\/\/ TECTONIC SCREEN/;
my $new = $mine . ("\n" x ($room - length($mine)));
if ($was ne $new) { substr($data, $from, $room) = $new; put($engine, $data) }
my $place = "$from\n";
put("$mod/engine.txt", $place) if !-e "$mod/engine.txt" || slurp("$mod/engine.txt") ne $place;
my $set = slurp($config);
my $now = $set;
$now =~ s{^(\s*)(?://\s*)?"enableBlitting"\s*:\s*\w+\s*,}{$1"enableBlitting": false,}m;
put($config, $now) if $now ne $set;
PERL
}

add_fonts() { # game folder, mod folder
  local f
  # Letters an older version used, with the same name as today's, so the game could pick the wrong one
  for f in "deck chicago main.ttf"; do rm -f "$1/Fonts/$f" "$2/Fonts/$f"; done
  for f in "$2"/Fonts/*.ttf; do
    [ -f "$f" ] || continue
    cmp -s "$f" "$1/Fonts/$(basename "$f")" || cp "$f" "$1/Fonts/" || note "Couldn't add the mod's letters. The game uses its own ones instead."
  done
}

drive_id() {
  local url="$1" _
  for _ in 1 2 3 4; do
    case "$url" in
      https://drive.google.com/*|https://drive.usercontent.google.com/*)
        printf '%s\n' "$url" | sed -n -e 's#.*/file/d/\([A-Za-z0-9_-]*\).*#\1#p' -e 's#.*[?&]id=\([A-Za-z0-9_-]*\).*#\1#p' | head -1
        return;;
      https://bit.ly/*) url="$(curl -fsS -m 20 -o /dev/null -w '%{redirect_url}' "$url" 2>/dev/null)" || return;;
      *) return;;
    esac
  done
}

steam_library() {
  deck "python3 - $1 $(quote "$DEST")" <<'PY'
import hashlib, json, os, shutil, subprocess, sys, time, zlib
mode, dest = sys.argv[1], os.path.realpath(sys.argv[2])
game = "Game Linux.x86_64"
users = os.path.expanduser("~/.local/share/Steam/userdata")

def seen(user):
    try: return os.path.getmtime(os.path.join(users, user, "config", "localconfig.vdf"))
    except OSError: return 0
accounts = [u for u in (os.listdir(users) if os.path.isdir(users) else []) if u.isdigit() and u != "0" and seen(u)]
if not accounts:
    print("none"); sys.exit()
path = os.path.join(users, max(accounts, key=seen), "config", "shortcuts.vdf")

# Steam's binary list: each field is a type byte, a name, then its value.
class Reader:
    def __init__(self, data): self.d, self.i = data, 0
    def text(self):
        end = self.d.index(b"\0", self.i); out = self.d[self.i:end]; self.i = end + 1; return out
    def fields(self):
        out = []
        while True:
            kind = self.d[self.i]; self.i += 1
            if kind == 8: return out
            name = self.text()
            if kind == 0: value = self.fields()
            elif kind == 1: value = self.text()
            elif kind in (2, 7):
                size = 4 if kind == 2 else 8
                value = self.d[self.i:self.i + size]; self.i += size
            else: raise ValueError("unknown field")
            out.append([kind, name, value])

def pack(fields):
    out = b""
    for kind, name, value in fields:
        out += bytes([kind]) + name + b"\0"
        out += pack(value) if kind == 0 else value + b"\0" if kind == 1 else value
    return out + b"\x08"

def running():
    return subprocess.call(["pgrep", "-x", "steam"], stdout=subprocess.DEVNULL) == 0

if mode == "fix" and running():
    env = dict(os.environ, XDG_RUNTIME_DIR="/run/user/%d" % os.getuid())
    quiet = dict(env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try: asked = subprocess.call(["systemd-run", "--user", "--collect", "--quiet", "steam", "-shutdown"], **quiet) == 0
    except OSError: asked = False
    start = time.time()
    while running():
        waited = time.time() - start
        if waited > 45:
            print("busy"); sys.exit()
        if not asked or waited > 25:
            subprocess.call(["pkill", "-TERM", "-x", "steam"]); asked = True
        time.sleep(0.05 if waited < 25 else 1)

data = open(path, "rb").read() if os.path.exists(path) else b""
try:
    if data:
        tree = Reader(data).fields()
        # Only touch a list that can be rebuilt byte for byte.
        if pack(tree) != data or [f[1].lower() for f in tree] != [b"shortcuts"]: raise ValueError
    else:
        tree = [[0, b"shortcuts", []]]
except (ValueError, IndexError):
    print("odd"); sys.exit()
entries = tree[0][2]

def field(entry, name):
    for f in entry[2]:
        if f[1].lower() == name: return f
def program(entry):
    f = field(entry, b"exe")
    return os.path.realpath(f[2].decode("utf-8", "replace").strip().strip('"')) if f else ""
def ours(entry):
    exe = program(entry)
    return os.path.dirname(exe) == dest or (os.path.basename(exe) == game and "tectonic" in exe.lower())

mine = [e for e in entries if ours(e)]
right = [e for e in mine if os.path.dirname(program(e)) == dest]
state = "ok" if len(mine) == 1 and right else "missing" if not mine else "tidy"

# The artwork sits next to the list, named after the entry's number.
art = os.path.join(dest, "Plugins", "Tectonic Plus", "Steam Library")
grid = os.path.join(os.path.dirname(path), "grid")
record = os.path.expanduser("~/.local/share/tectonic-steam-art.json")  # what this script put there

def add_artwork(entry):
    """Copies the pictures in and sets the icon. Returns (new pictures, icon changed)."""
    f = field(entry, b"appid")
    if f and f[0] == 2: number = int.from_bytes(f[2], "little")
    else:
        name = field(entry, b"appname")
        number = zlib.crc32(field(entry, b"exe")[2] + (name[2] if name else b"")) | 0x80000000
    try: put_by_us = json.load(open(record))
    except (OSError, ValueError): put_by_us = {}
    if not isinstance(put_by_us, dict): put_by_us = {}
    read = lambda p: open(p, "rb").read()
    mark = lambda data: hashlib.sha256(data).hexdigest()
    new = []
    def place(name, data):
        """True if the picture in this spot is ours."""
        base = os.path.splitext(name)[0]; target = os.path.join(grid, name)
        kinds = (".json",) if name.endswith(".json") else (".png", ".jpg", ".jpeg", ".webp")
        for kind in kinds:
            there = os.path.join(grid, base + kind)
            if not os.path.exists(there): continue
            now = read(there)
            if there == target and now == data:
                put_by_us[name] = mark(data); return True
            if there != target or mark(now) != put_by_us.get(name): return False
        os.makedirs(grid, exist_ok=True)
        with open(target + ".new", "wb") as out: out.write(data)
        os.replace(target + ".new", target)
        put_by_us[name] = mark(data); new.append(name); return True
    before = dict(put_by_us)
    mine_now = {}
    for source, suffix in (("Cover", "p"), ("Banner", ""), ("Background", "_hero"), ("Logo", "_logo"), ("Icon", "_icon")):
        source = os.path.join(art, source + ".png")
        if os.path.exists(source): mine_now[suffix] = place("%d%s.png" % (number, suffix), read(source))
    if mine_now.get("_logo") and mine_now.get("_hero"):
        spot = {"nVersion": 1, "logoPosition": {"pinnedPosition": "BottomLeft", "nWidthPct": 36, "nHeightPct": 56}}
        place("%d.json" % number, json.dumps(spot, separators=(",", ":")).encode())
    if put_by_us != before:
        os.makedirs(os.path.dirname(record), exist_ok=True)
        with open(record, "w") as out: json.dump(put_by_us, out)
    icon = field(entry, b"icon"); changed = False
    if mine_now.get("_icon"):
        want = os.path.join(grid, "%d_icon.png" % number).encode()
        if not icon: entry[2].insert(4 if len(entry[2]) > 4 else len(entry[2]), [1, b"icon", want]); changed = True
        elif icon[0] == 1 and icon[2] != want and not (icon[2] and os.path.exists(icon[2].decode("utf-8", "replace").strip('"'))):
            icon[2] = want; changed = True
    return new, changed

TITLE = "Pokemon Tectonic+"

def to_rename(entry):
    """The game has a new name. It's only given once, so a name of your own stays after that."""
    name = field(entry, b"appname")
    if not name or name[0] != 1 or name[2].decode("utf-8", "replace") == TITLE: return False
    try: return json.load(open(record)).get("title") != TITLE
    except (OSError, ValueError, AttributeError): return True

def rename(entry):
    name = field(entry, b"appname"); old = name[2].decode("utf-8", "replace")
    if not field(entry, b"appid"):   # Steam makes the number out of the name, so this one has to be written down
        number = zlib.crc32(field(entry, b"exe")[2] + name[2]) | 0x80000000
        entry[2].insert(0, [2, b"appid", number.to_bytes(4, "little")])
    name[2] = TITLE.encode()
    try: keep_controls(old.lower(), TITLE.lower())
    except (OSError, ValueError, IndexError): pass   # it can be picked again in Steam
    try: known = json.load(open(record))
    except (OSError, ValueError): known = {}
    if not isinstance(known, dict): known = {}
    known["title"] = TITLE
    os.makedirs(os.path.dirname(record), exist_ok=True)
    with open(record, "w") as out: json.dump(known, out)

def keep_controls(old, new):
    """Steam files a controller layout under the name of the game, so it's copied to the new one."""
    user = os.path.basename(os.path.dirname(os.path.dirname(path)))
    for common in ("steamapps/common", "SteamApps/common"):
        there = os.path.join(os.path.dirname(users), common, "Steam Controller Configs", user, "config")
        if not os.path.isdir(there): continue
        before, after = os.path.join(there, old), os.path.join(there, new)
        if old and os.path.isdir(before) and not os.path.exists(after): shutil.copytree(before, after)
        for listed in os.listdir(there):
            if not (listed.startswith("configset_") and listed.endswith(".vdf")): continue
            file = os.path.join(there, listed); text = open(file, encoding="utf-8").read()
            if '"%s"' % new in text.lower(): continue
            start = text.lower().find('"%s"' % old)
            opening = text.find("{", start)
            if start < 0 or opening < 0 or text[start + len(old) + 2:opening].strip(): continue
            depth, end = 0, opening
            while True:
                depth += {"{": 1, "}": -1}.get(text[end], 0); end += 1
                if depth == 0: break
            line = text.rfind("\n", 0, start) + 1
            copy = text[line:start] + '"%s"' % new + text[start + len(old) + 2:end] + "\n"
            shutil.copy2(file, file + ".before-tectonic")
            with open(file + ".new", "w", encoding="utf-8") as out: out.write(text[:line] + copy + text[line:])
            os.replace(file + ".new", file)

def artwork(entry):
    try: return add_artwork(entry)
    except (OSError, TypeError): return [], False   # never worth failing over

if mode == "appid":   # The number Steam opens it by
    if not right: sys.exit()
    f = field(right[0], b"appid")
    number = int.from_bytes(f[2], "little") if f else zlib.crc32(field(right[0], b"exe")[2] + field(right[0], b"appname")[2]) | 0x80000000
    print((number << 32) | 0x02000000); sys.exit()

if state == "ok":
    new, icon = artwork(right[0])
    named = to_rename(right[0])
    if mode == "check":
        print("ok name" if named else "ok art" if new or icon else "ok"); sys.exit()
    if named: rename(right[0])
    if not icon and not named:
        print("ok"); sys.exit()
elif mode == "check":
    print(state); sys.exit()

exe = '"%s/%s"' % (dest, game)
def put(entry, name, value):
    f = field(entry, name)
    if f: f[2] = value
if state == "ok":
    pass
elif mine:
    # Keep one entry, so its controller layout, artwork and playtime stay too.
    keep = (right or mine)[0]
    if keep not in right:
        put(keep, b"exe", exe.encode()); put(keep, b"startdir", ('"%s/"' % dest).encode())
    entries[:] = [e for e in entries if e is keep or e not in mine]
    if to_rename(keep): rename(keep)
else:
    number = zlib.crc32((exe + TITLE).encode()) | 0x80000000
    text = lambda name, value="": [1, name, value.encode()]
    whole = lambda name, value=0: [2, name, value.to_bytes(4, "little")]
    entries.append([0, b"", [
        whole(b"appid", number), text(b"AppName", TITLE), text(b"Exe", exe),
        text(b"StartDir", '"%s/"' % dest), text(b"icon"), text(b"ShortcutPath"), text(b"LaunchOptions"),
        whole(b"IsHidden"), whole(b"AllowDesktopConfig", 1), whole(b"AllowOverlay", 1), whole(b"OpenVR"),
        whole(b"Devkit"), text(b"DevkitGameID"), whole(b"DevkitOverrideAppID"), whole(b"LastPlayTime"),
        text(b"FlatpakAppID"), text(b"sortas"), [0, b"tags", []]]])
if state != "ok": artwork(next(e for e in entries if ours(e)))
for n, e in enumerate(entries): e[1] = str(n).encode()
if data: shutil.copy2(path, path + ".before-tectonic")
with open(path + ".new", "wb") as f: f.write(pack(tree))
os.replace(path + ".new", path)
print("ok")
PY
}

#---------------------------------------------------------------- Tectonic itself
fetch_game() { # version -> sets NEW to a folder holding the game
  local v="$1" short link id zip html
  short="$(printf '%s' "$v" | tr -d .)"
  NEW=""
  html="$(curl -fsSL -m 30 "$PAGE_URL" 2>/dev/null)"
  link="$(printf '%s' "$html" | grep -oE "https://bit\.ly/tectonic_$short([^0-9A-Za-z_]|\$)" | head -1 | grep -oE 'https://bit\.ly/[a-z0-9_]+')"
  [ -n "$link" ] || { note "Tectonic $v is out, but I couldn't find its download on $PAGE_URL."; return 1; }
  id="$(drive_id "$link")"
  [ -n "$id" ] || { note "Tectonic $v's download isn't on Google Drive as usual."; return 1; }
  zip="$WORK/tectonic.zip"
  note "Downloading Tectonic $v (this takes a few minutes)..."
  curl -fsSL -o "$zip" "https://drive.usercontent.google.com/download?id=$id&export=download&confirm=t" || rm -f "$zip"
  if [ ! -f "$zip" ] || [ "$(head -c 2 "$zip" 2>/dev/null)" != "PK" ]; then
    note "The download didn't work (Google Drive sometimes limits busy files). I'll try again next time."
    return 1
  fi
  mkdir -p "$WORK/new"
  python3 -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$zip" "$WORK/new" \
    || { note "The download is damaged. I'll try again next time."; return 1; }
  rm -f "$zip"
  NEW="$(find "$WORK/new" -maxdepth 3 -name "$LINUX_GAME" -print 2>/dev/null | head -1)"
  NEW="${NEW%/*}"
  is_game "${NEW:-/nonexistent}" || { note "The download isn't a complete copy of Tectonic."; return 1; }
  [ "$(game_version "$NEW")" = "$v" ] || { note "The download says it's version $(game_version "$NEW"), not $v."; return 1; }
  chmod +x "$NEW/$LINUX_GAME"
}

# Moves NEW into place, with the saves, photos and the mod. The old copy is kept beside it.
install_game() {
  local old="$GAME - previous version" keep
  for keep in "Save Game" "Screenshots" "VSRecorder" "$MOD"; do
    [ -e "$GAME/$keep" ] || continue
    rm -rf "${NEW:?}/$keep"
    mkdir -p "$(dirname "$NEW/$keep")"
    cp -Rp "$GAME/$keep" "$NEW/$keep" || stop "couldn't copy \"$keep\" into the new version. Nothing was changed."
  done
  if [ -e "$old" ]; then
    is_game "$old" || stop "\"$old\" isn't a Tectonic backup, so I won't replace it."
    rm -rf "$old"
  fi
  mv "$GAME" "$old" || stop "couldn't move the old version. Nothing was changed."
  mv "$NEW" "$GAME" || { mv "$old" "$GAME"; stop "couldn't put the new version in place, so the old one is back."; }
}

#---------------------------------------------------------------- Tectonic+
# Which of the mod's files are new: compares each file's checksum with GitHub's list.
# Prints "path<TAB>size<TAB>crc" for each one that differs. The game's PluginScripts.rxdata is
# made here from the mod's code, so it's left out, unless this copy has no original to make it from.
mod_changes() { # game folder, list file
  python3 - "$1" "$2" <<'PY'
import os, sys, zlib
game, listing = sys.argv[1], sys.argv[2]
original = os.path.exists(os.path.join(game, "Data", "PluginScripts.original.rxdata"))
lines = open(listing, encoding="utf-8").read().splitlines()
if not lines or not lines[0].startswith("version "): sys.exit(2)
for line in lines[1:]:
    parts = line.split("\t")
    if len(parts) != 3: continue
    path, size, crc = parts
    if path.startswith("/") or ".." in path.split("/"): continue
    if path == "Data/PluginScripts.rxdata" and original: continue
    here = os.path.join(game, path)
    try:
        data = open(here, "rb").read()
        if len(data) == int(size) and zlib.crc32(data) & 0xffffffff == int(crc): continue
    except OSError: pass
    print(line)
PY
}

# Downloads them next to the game, each checked against its checksum. Nothing is put in
# place until all of them have arrived.
download_mod() { # list of changes
  python3 - "$REPO/files" "$WORK/mod" "$1" <<'PY'
import os, sys, urllib.parse, urllib.request, zlib
base, into, changes = sys.argv[1], sys.argv[2], sys.argv[3]
for line in open(changes, encoding="utf-8").read().splitlines():
    path, size, crc = line.split("\t")
    url = base + "/" + urllib.parse.quote(path)
    for attempt in range(3):
        try:
            data = urllib.request.urlopen(url, timeout=60).read()
            if len(data) == int(size) and zlib.crc32(data) & 0xffffffff == int(crc): break
        except OSError: pass
    else:
        print("Couldn't download " + path); sys.exit(1)
    target = os.path.join(into, path)
    os.makedirs(os.path.dirname(target), exist_ok=True)
    open(target, "wb").write(data)
PY
}

back_up_saves() {
  [ -d "$GAME/Save Game" ] || return 0
  local stamp; stamp="$(date '+%Y-%m-%d %H.%M.%S')"
  mkdir -p "$SAVES/$stamp" && cp -Rp "$GAME/Save Game" "$SAVES/$stamp/" \
    || stop "couldn't back up the saves, so I haven't changed anything."
  log "Saves: backed up to \"Tectonic Deck Saves/$stamp\""
  # Only the newest few stay
  ls -1d "$SAVES"/20* 2>/dev/null | sort | head -n -"$KEEP" | while IFS= read -r old; do rm -rf -- "$old"; done
}

# The game saves itself to the slot being played, shows what's coming, and closes. In a battle
# or a menu it waits until you're back on the map. Versions before 1.4.3 wait for A first.
ask_game_to_close() {
  local waited=0 how="" saved="$GAME/$MOD/update_saved.txt"
  running || return 0
  WAS_OPEN=1
  rm -f "$saved"
  { printf 'Version %s\n' "$NEXT_MOD"; sed -n '2,40p' "$WORK/mod/$MOD/CHANGES.txt" 2>/dev/null; } > "$GAME/$MOD/update_waiting.txt" 2>/dev/null
  say "Tectonic is open. It saves your game and closes by itself."
  note "In a battle or a menu? Go back to the map and it happens there."
  case "$HAVE_MOD" in ""|0.*|1.[0-3].*|1.4.[0-2]) note "This one time, press A on its card.";; esac
  while running; do
    sleep 1; waited=$((waited + 1))
    if [ "$waited" -ge 300 ]; then
      rm -f "$GAME/$MOD/update_waiting.txt"
      stop "the game stayed open for 5 minutes, so I left everything as it was." "Run it again when you're ready."
    fi
  done
  how="$(cat "$saved" 2>/dev/null)"; rm -f "$saved"
  case "$how" in
    saved) note "Your game is saved."; log "Game: saved itself before the update";;
    title) note "It was on the title screen, so there was nothing to save.";;
    *)     note "It closed.";;
  esac
}

get_artwork() {
  local dir="$GAME/$ART" line name
  mkdir -p "$dir" || return 0
  while IFS= read -r line; do
    name="${line%%=*}"
    [ "$(head -c 4 "$dir/$name" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 89504e47 ] && continue
    curl -fsSL -m 60 -o "$dir/$name.part" "$ART_URL/${line#*=}" </dev/null 2>/dev/null && mv -f "$dir/$name.part" "$dir/$name" || rm -f "$dir/$name.part"
  done <<< "$ART_FILES"
}

set_up_steam() {
  DEST="$GAME"
  command -v python3 >/dev/null || return 0
  local state; state="$(steam_library check)"
  case "$state" in
    ok|"ok art"|"ok name") return 0;;   # Pictures and names wait for Steam's next restart
    missing|tidy)
      note "Adding Tectonic+ to the Steam library (Steam restarts, about half a minute)..."
      state="$(steam_library fix)"
      if [ "$state" = ok ]; then
        log "Steam: added to the library as \"Pokemon Tectonic+\""
        note "It's under Non-Steam in your library."
      else
        note "Steam didn't close, so its library is unchanged. Restart the Deck and run this again."
      fi;;
  esac
}

reopen_game() {
  local id
  id="$(steam_library appid)"
  [ -n "$id" ] && pgrep -x steam >/dev/null || return 0
  sleep 3
  export XDG_RUNTIME_DIR="/run/user/$(id -u)"
  systemd-run --user --collect --quiet steam "steam://rungameid/$id" >/dev/null 2>&1 && note "Tectonic is opening again."
}

#---------------------------------------------------------------- run
main() {
  exec 9>"/tmp/tectonic-update.lock"
  flock -n 9 || { say "An update is already running on this Deck."; exit 1; }
  find_game || stop "Tectonic isn't on this Deck yet." "Send it once from the Mac, then this keeps it up to date."
  WORK="$(mktemp -d "$(dirname "$GAME")/.tectonic-update.XXXXXX")" || stop "couldn't make a working folder next to the game."
  trap 'rm -rf "$WORK"' EXIT
  WAS_OPEN=0
  local have_game have_mod latest listing changes count got_game=0
  have_game="$(game_version "$GAME")"; have_mod="$(mod_version "$GAME")"; HAVE_MOD="$have_mod"
  say "$NAME: Tectonic $have_game, Tectonic+ ${have_mod:-none} ($BRANCH)"

  # 1. Tectonic
  latest="$(curl -fsS -m 20 "$VERSION_URL" 2>/dev/null | tr -d '\r' | grep -E '^[0-9]+(\.[0-9]+)+$' | tail -1)"
  if [ -n "$latest" ] && newer_game "$latest" "$have_game"; then
    say "Tectonic $latest is out."
    fetch_game "$latest" && got_game=1
  fi

  # 2. Tectonic+
  listing="$WORK/manifest.txt"
  curl -fsSL -m 30 -o "$listing" "$REPO/manifest.txt" 2>/dev/null || stop "couldn't reach GitHub. Is the Deck online?"
  NEXT_MOD="$(sed -n '1s/^version //p' "$listing")"
  changes="$WORK/changes.txt"
  # A new Tectonic takes the mod from the copy here, so the files are compared with this copy either way
  mod_changes "$GAME" "$listing" > "$changes" || stop "GitHub's list of files isn't readable right now."
  count="$(wc -l < "$changes" | tr -d ' ')"
  if [ "$count" = 0 ] && [ "$got_game" = 0 ]; then
    say "Already up to date."
    DEST="$GAME"; set_up_steam
    exit 0
  fi
  if [ "$count" -gt 0 ]; then
    note "Downloading $count new Tectonic+ file$( [ "$count" = 1 ] || echo s)..."
    download_mod "$changes" || stop "a download didn't finish. Nothing was changed. Run it again to retry."
  fi

  # 3. Into place
  ask_game_to_close
  back_up_saves
  if [ "$got_game" = 1 ]; then
    install_game
    log "Tectonic: updated from $have_game to $latest (the old copy is \"$(basename "$GAME") - previous version\")"
  fi
  if [ "$count" -gt 0 ]; then
    cp -R "$WORK/mod/." "$GAME/" || stop "couldn't put the new files in place." "Your saves are backed up in \"Tectonic Deck Saves\"."
  fi
  rm -f "$GAME/$MOD/update_waiting.txt"
  if [ -f "$GAME/Data/PluginScripts.original.rxdata" ] || [ "$got_game" = 1 ]; then
    add_mod "$GAME" "$GAME/$MOD"; case $? in
      0) ;;
      3) stop "Tectonic $latest changed parts of the game that Tectonic+ relies on." "Tectonic+ needs an update for it. Ask Claude." ;;
      *) stop "couldn't add Tectonic+ to the game." ;;
    esac
  fi
  add_fonts "$GAME" "$GAME/$MOD"
  add_screen "$GAME" "$GAME/$MOD" >/dev/null || true
  chmod +x "$GAME/$LINUX_GAME" 2>/dev/null
  local now_mod; now_mod="$(mod_version "$GAME")"
  [ "$count" -gt 0 ] && log "Tectonic+: $count file(s) from $BRANCH, now ${now_mod}"

  # 4. Steam
  get_artwork
  set_up_steam
  write_log "Updated"
  say "Done: Tectonic $(game_version "$GAME"), Tectonic+ $now_mod."
  [ "$WAS_OPEN" = 1 ] && reopen_game
  exit 0
}

main "$@"
