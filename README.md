# Guild Pins

A small addon for WoW: Forever that shows where your guildmates are on the world map and the minimap. It works on its own, and it becomes a [Daylight UI](https://www.curseforge.com/wow/addons/daylightui) plugin when Daylight UI is installed.

## What it shows

The game gives no positions for guildmates outside your group, so Guild Pins shows two kinds of guildmate:

- **Guildmates who run Guild Pins** show as a round dot in their class color, at their exact spot, on zone, continent and world maps and on the minimap. Each player sends their own map position to the guild's hidden addon channel. A dot fades once its news is more than 45 seconds old.
  - Click a dot to whisper. Right-click for a menu: whisper, invite, or set a map pin on their spot.
- **Everyone else online** shows by zone, from the guild roster (which gives zone names but no position):
  - On continent and world maps, a small count badge sits on each zone. Busy zones get a slightly bigger badge.
  - On a zone's own map, a small note in the bottom-left corner says how many guildmates are in that zone.
  - Hover a badge or the note for names, levels and dungeons. Click a badge to open that zone's map.
  - Guildmates in places with no map spot are listed under "Also online" in those tooltips.

Group members are left out: the game already draws them.

Nothing is sent from dungeons or raids, and by default nothing while you are AFK (you can also stop sharing while flagged for PvP). When sharing stops, or you log out, your dot leaves the other maps. After you log in, Guild Pins asks the guild where everyone is, so guildmates standing still show within a few seconds. A position goes out at most every few seconds while you move, and once every 30 seconds while you stand still. Dots go away after 90 seconds without news.

## With Daylight UI

- Fonts, colors, the accent and the note's panel follow your Daylight UI look.
- Settings: Daylight UI's options window, Plugins > Guild. They are saved in your Daylight UI profile.
- `/dui guildpins` lists the guildmates on the map.
- `/dui test` with "Guild Pins samples" ticked draws sample dots next to you and a sample zone badge on your zone.
- General > Plugins can turn Guild Pins off for a character.

## On its own

- Settings: Options > AddOns > Guild Pins. They are saved in `DaylightUI_GuildPinsDB`.
- `/guildpins` (or `/gpins`) lists the guildmates on the map. `/guildpins test` turns the sample pins on and off. `/guildpins options` opens the settings.

The `/guildpins` command works in both modes. Your settings follow you when you switch between the two: as a plugin, Guild Pins keeps a copy in `DaylightUI_GuildPinsDB`, and the first start as a plugin after running on its own brings that file's settings in.

When a guildmate runs a newer version of Guild Pins, one line in chat says so.

## Settings

Share my location, update interval, stop while AFK, stop while flagged for PvP, show guildmates, show everyone else by zone, show names, dot size, show on the minimap.

## How it stays safe

- With Daylight UI it uses only `DaylightUI.API`. Otherwise it uses only the game's documented API.
- It adds a data provider to the world map, the way other map pin addons do. The zone note and the minimap dots are frames of its own. It never hooks, moves or changes the game's frames or Daylight UI's frames.
- No secure templates, no protected calls.

## Install for development

Symlink the repository into the game's AddOns folder, then `/reload` in game after each change:

```sh
ln -s /var/mnt/Misc/repos/DaylightUI_GuildPins \
  "$HOME/.local/share/Steam/steamapps/compatdata/2698305339/pfx/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/DaylightUI_GuildPins"
```

Run `luacheck .` before a commit (config in `.luacheckrc`). A version tag (`v0.3.0`) builds a release zip through `.github/workflows/release.yml` and `.pkgmeta`, once the repository has a remote and the upload secrets.

Errors go to the game's error handler with their stack, each one once per session. To report repeats too, run `/run DaylightUI_GuildPinsDebug = true`. [BugSack](https://www.curseforge.com/wow/addons/bugsack) shows full Lua errors.
