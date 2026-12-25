# Pokémon Tectonic+

An unofficial fan version of [Pokémon Tectonic](https://www.tectonic-game.com) 3.4.2, with a new look for every menu, side art, fast-forward and lots of quality-of-life features. Made by IconicRaven, with the Tectonic team's permission.

**Not made or supported by the Tectonic team.** Please report Tectonic+ problems here, not to them.

**How it was made:** Tectonic+ was planned, played and tested by IconicRaven on a Steam Deck. Much of its code and art was made with help from AI (Claude). If something looks or plays wrong, please [tell me](#problems).

<!-- Screenshots: put the pictures in a screenshots/ folder and list them here, e.g. ![Menus](screenshots/menus.png) -->

## Install

There are three ways to get Tectonic+. They all give you the same game; pick the one you're comfortable with. Each release lists them under **Assets**, with checksums.

### 1. Installer (easiest, Steam Deck)
The installer downloads the official Pokémon Tectonic 3.4.2 from the Tectonic team's own link, then adds Tectonic+ to it and puts it in your Steam library. Your Tectonic saves aren't touched.

1. Press the Steam button, then Power, then **Switch to Desktop**.
2. Open this page in the Deck's browser and download **[Install Tectonic+.desktop](https://github.com/IconicRaven/tectonic-plus/releases/latest/download/Install-Tectonic-Plus.desktop)** from the latest release.
3. Double-click it in Downloads, and choose **Execute** if asked.
4. Choose where to install, and wait for it to finish.
5. Go back to Gaming Mode. **Pokemon Tectonic+** is in your library, under Non-Steam.

### 2. Full game (no installer)
**Tectonic-Plus-x.x.x-full.zip** is Pokémon Tectonic 3.4.2 with Tectonic+ already in it. Nothing runs to install it.

1. Unzip it where you keep games.
2. In Desktop Mode, open Steam > Games > **Add a Non-Steam Game** > Browse, and pick `Game Linux.x86_64` in the folder.

### 3. Mod only (for your own copy of Tectonic)
**Tectonic-Plus-x.x.x-mod.zip** is just the Tectonic+ files, for the Pokémon Tectonic 3.4.2 you already have.

1. Make a copy of your Tectonic 3.4.2 folder first.
2. Copy everything in the zip into it, replacing what's there.
3. Optional: run `Optional - turn on screen filters.py` from the game folder to turn on the screen filters. It's short and easy to read. Without it everything else works.

`SHA256SUMS.txt` inside lists every file, so you can check nothing changed on the way.

Windows and Mac aren't supported yet. They are planned.

## Updates

Tectonic+ checks for updates when you first load into the overworld(with zero lag). When there's a new version, it offers it on the map, shows what's new and downloads only the files that changed.

To look right away, use **Check Now** in Settings > Game > More. **Check for Updates** in the same place turns the checks off.

## Main Features

1. Absolutely no lag or frame rate issues. Tectonic+ runs buttery smooth every time, all the time.
2. NOTHING in Tectonic+ touches the perfect balance attained by the original Tectonic team. No type changes, no move pool alterations, different abilities.
3. Fully customizable UI with color, buttons, side bar options.
4. Character customization
5. Support for external controllers with matching glyphs. Tectonic+ currently has glyphs for:
Steam Deck, Playstation, Xbox, Nintendo Switch, and Keyboard.
6. Many, many settings with toggles
7. Screen filters that emulate handheld consoles of the past with a few modern ones. You can combine two filters, adjusting the strength of each filter independently.
8. Overall cleaner, more minimal UI
9. Improved DexNav (mapped to RB) with Pokemon, Trainers, and Items checklists to complete. Any one of these DexNav tabs can be disabled in the settings.
10. Update from the Deck: In Options -> Game -> More settings, you'll find your current Tectonic+ version number, along with the ability to download and install future updates.
11. MasterDex reworked into a grid UI, as there are over 1000 entries. Vertical scrolling isn't your friend in this case.
12. A NEW FONT APPEARED! Borrow from Rangi42's Pokemon Crystal ROM Hack, Pokemon Polished Crystal, the beautiful Chicago font comes to Tectonic's region, Makya.
## Pokemon Tectonic+ is NOT associated with Pokemon Polished Crystal in any way. Do not contact Rangi42 or anyone else on the Polished Crystal team about Pokemon Tectonic+.
12. Tectonic+ is compatible with modern monitors with the official Steam dock, with filters scaling automatically so pixels are always perfect.
13. Prime Pokemon: like an involved Pokemon more than it's evolved form? In Tectonic+, involved Pokemon are still viable with its Prime system, where once involved Pokemon meets its evolution requirements (level, happiness, use of an item), it can keep its form while taking the stats of its evolved brethren. For balance reasons, Prime Pokemon taking on its final stage's stats do not interact with Eviolite. If a Pokemon has multiple evolutions, you can select at will whose stats the base Pokemon takes (like Eeevee!)
14. Local WiFi Trading and battling is in. You can connect with either your ID or Steam Deck will automatically pair you with a deck in your immediate vicinity.
15. QoL: Level up from the party menu, drawing the exact EXP needed from the EXP-EZ Dispenser. You can still make candies if you want.
16. QoL: Catch chance displayed when selecting a ball in battle. Toggleable in the settings if you prefer the mystery.
17. Side Art: Tectonic+ is aimed at the Steam Deck and only supports one viewing resolution - Max.
To compensate for this, I've added many different side bar pictures, most of which are animated! Animations can disabled, along with the Side Bar art, too.
18. Donation System: Instead of releasing Pokemon back into the wild, Tectonic+ incentives a more humane approach: donating them anonymously to trainers, done via the PC or right after a catch. In exchange for your kindness, you'll be rewarded with a chance at varying rarities of Pokeball and species-flavored items (E.g. Milktank gives Moo Moo Milk; Persian Gold Nuggets). Exact drop rates are listed in the PC in and in the MasterDex. 
19. Markings are GONE, replaced by a more useful system: custom tags (maximum of 12), which are sortable in the PC!
20. All new features are listed in-game via the Documents tab in the Start Menu. It also tracks the last ten game updates.

## Problems

Open a [bug report](../../issues/new/choose) and say what happened and what you were doing. The form asks for your Tectonic+ version (Settings > Game > More shows it) and the file `Save Game/Tectonic Plus notes.txt` from the game folder, which helps the most.

## Credits and license

See [CREDITS.txt](CREDITS.txt). Tectonic+ is licensed under [CC BY-NC-SA 4.0](LICENSE.txt), the same as Pokémon Tectonic. It is free and may never be sold. Pokémon is a trademark of Nintendo, Creatures Inc. and GAME FREAK inc.

## For developers

- `update/` is what the in-game updater and the installers read: `manifest.txt` lists every file with its size and CRC-32, and `files/` holds them.
- `install/install-deck.sh` is the Steam Deck installer that `Install Tectonic+.desktop` downloads and runs. It's built from `source/install-deck.template.sh` and `source/steam_library.py`.
- `source/windows/` is a Windows installer that's on hold. It builds with NSIS: `makensis installer.nsi`, with Tectonic+'s files in a `files` folder next to it.
