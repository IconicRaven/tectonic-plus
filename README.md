# Pokémon Tectonic+

An unofficial fan version of [Pokémon Tectonic](https://www.tectonic-game.com) 3.4.2, with a new look for every menu, side art, fast-forward and lots of quality-of-life features. Made by IconicRaven, with the Tectonic team's permission.

**Not made or supported by the Tectonic team.** Please report Tectonic+ problems here, not to them.

## Install

The installer downloads the official Pokémon Tectonic 3.4.2 from the Tectonic team's own link, then adds Tectonic+ to it. Your Tectonic saves aren't touched.

### Steam Deck
1. Press the Steam button, then Power, then **Switch to Desktop**.
2. Open this page in the Deck's browser and download **[Install Tectonic+.desktop](https://github.com/IconicRaven/tectonic-plus/raw/main/download/Install%20Tectonic+.desktop)**.
3. Double-click it in Downloads, and choose **Execute** if asked.
4. Choose where to install, and wait for it to finish.
5. Go back to Gaming Mode. **Pokemon Tectonic+** is in your library, under Non-Steam.

### Windows
1. Download **[Tectonic+ Setup.exe](https://github.com/IconicRaven/tectonic-plus/raw/main/download/Tectonic+%20Setup.exe)**.
2. Open it. Windows may say "Windows protected your PC", because the installer isn't signed. Choose **More info**, then **Run anyway**.
3. Pick a folder, and wait for it to finish. Tectonic+ is on your desktop and in the Start menu.

Mac isn't supported yet.

## Updates

Tectonic+ checks for updates on the title screen. When there's a new version, it shows what's new and downloads only the files that changed.

## Problems

Open an [issue](../../issues) with what happened, what you were doing, and your platform. The file `Save Game/Tectonic Plus notes.txt` in the game folder helps too.

## Credits and license

See [CREDITS.txt](CREDITS.txt). Tectonic+ is licensed under [CC BY-NC-SA 4.0](LICENSE.txt), the same as Pokémon Tectonic. It is free and may never be sold. Pokémon is a trademark of Nintendo, Creatures Inc. and GAME FREAK inc.

## For developers

- `update/` is what the in-game updater and the installers read: `manifest.txt` lists every file with its size and CRC-32, and `files/` holds them.
- `install/install-deck.sh` is the Steam Deck installer that `Install Tectonic+.desktop` downloads and runs. It's built from `source/install-deck.template.sh` and `source/steam_library.py`.
- `source/windows/` builds `Tectonic+ Setup.exe` with NSIS: `makensis installer.nsi`, with Tectonic+'s files in a `files` folder next to it.
