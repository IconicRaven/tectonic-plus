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
    name = field(entry, b"appname")
    # This copy, or an older Tectonic+ entry. The official Tectonic, if it's in Steam too, is left alone
    return os.path.dirname(exe) == dest or bool(name and name[2].decode("utf-8", "replace") == "Pokemon Tectonic+")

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
