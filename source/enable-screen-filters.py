#!/usr/bin/env python3
# Turns on Tectonic+'s screen filters (CRT and the handheld screens), for the mod-only download.
#
# The game's engine keeps its screen shader as text inside "Game Linux.x86_64". This swaps that
# text for Tectonic+'s own (Plugins/Tectonic Plus/screen.frag), padded to the same length, so
# nothing else in the file moves. It also turns off "enableBlitting" in mkxp.json, which the
# filters need. It changes nothing else, sends nothing anywhere, and is safe to run twice.
#
# Run it from inside the game folder:   python3 "Optional - turn on screen filters.py"
import os, re, sys

engine = "Game Linux.x86_64"
mod = os.path.join("Plugins", "Tectonic Plus")
config = "mkxp.json"

for need in (engine, os.path.join(mod, "screen.frag"), config):
    if not os.path.exists(need):
        sys.exit("Run this from inside the game folder (couldn't find %s)." % need)

data = open(engine, "rb").read()
mine = open(os.path.join(mod, "screen.frag"), "rb").read()
start = data.find(b"// TECTONIC SCREEN")
if start < 0:
    start = data.find(b"// From https://github.com/bsnes-emu/bsnes/tree/")
end = data.find(b"\0", start) if start >= 0 else -1
if start < 0 or end - start < len(mine):
    sys.exit("This engine has no place for the screen filters, so they stay off. Everything else works.")

new = mine + b"\n" * (end - start - len(mine))
if data[start:end] != new:
    mode = os.stat(engine).st_mode
    with open(engine + ".part", "wb") as f:
        f.write(data[:start] + new + data[end:])
    os.chmod(engine + ".part", mode)
    os.replace(engine + ".part", engine)
open(os.path.join(mod, "engine.txt"), "w").write("%d\n" % start)

text = open(config, encoding="utf-8").read()
now = re.sub(r'^(\s*)(?://\s*)?"enableBlitting"\s*:\s*\w+\s*,', r'\1"enableBlitting": false,', text, flags=re.M)
if now != text:
    open(config, "w", encoding="utf-8").write(now)
print("Screen filters are on. Pick one in Settings > Display.")
