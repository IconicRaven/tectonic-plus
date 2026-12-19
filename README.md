# Pokémon Tectonic+

An unofficial fan version of [Pokémon Tectonic](https://www.tectonic-game.com) 3.4.2, with a new look for every menu, side art, fast-forward and lots of quality-of-life features. Made by IconicRaven, with the Tectonic team's permission.

**Not made or supported by the Tectonic team.** Please report Tectonic+ problems here, not to them.

**How it was made:** Tectonic+ was planned, played and tested by IconicRaven on a Steam Deck. Much of its code and art was made with help from AI (Claude). If something looks or plays wrong, please [tell me](#problems).

<!-- Screenshots: put the pictures in a screenshots/ folder and list them here, e.g. ![Menus](screenshots/menus.png) -->

## Install

The installer downloads the official Pokémon Tectonic 3.4.2 from the Tectonic team's own link, then adds Tectonic+ to it. Your Tectonic saves aren't touched.

### Steam Deck
1. Press the Steam button, then Power, then **Switch to Desktop**.
2. Open this page in the Deck's browser and download **[Install Tectonic+.desktop](https://github.com/IconicRaven/tectonic-plus/releases/latest/download/Install-Tectonic-Plus.desktop)** from the latest release.
3. Double-click it in Downloads, and choose **Execute** if asked.
4. Choose where to install, and wait for it to finish.
5. Go back to Gaming Mode. **Pokemon Tectonic+** is in your library, under Non-Steam.

Windows and Mac aren't supported yet.

## Updates

Tectonic+ checks for updates while you play. When there's a new version, it offers it on the map, shows what's new and downloads only the files that changed.

To look right away, use **Check Now** in Settings > Game > More. **Check for Updates** in the same place turns the checks off.

## Problems

Open a [bug report](../../issues/new/choose) and say what happened and what you were doing. The form asks for your Tectonic+ version (Settings > Game > More shows it) and the file `Save Game/Tectonic Plus notes.txt` from the game folder, which helps the most.

## Credits and license

See [CREDITS.txt](CREDITS.txt). Tectonic+ is licensed under [CC BY-NC-SA 4.0](LICENSE.txt), the same as Pokémon Tectonic. It is free and may never be sold. Pokémon is a trademark of Nintendo, Creatures Inc. and GAME FREAK inc.

## For developers

- `update/` is what the in-game updater and the installers read: `manifest.txt` lists every file with its size and CRC-32, and `files/` holds them.
- `install/install-deck.sh` is the Steam Deck installer that `Install Tectonic+.desktop` downloads and runs. It's built from `source/install-deck.template.sh` and `source/steam_library.py`.
- `source/windows/` is a Windows installer that's on hold. It builds with NSIS: `makensis installer.nsi`, with Tectonic+'s files in a `files` folder next to it.
