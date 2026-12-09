# Changelog

Versions follow [semantic versioning](https://semver.org/). From 1.0 on, the message format (PROTOCOL.md) only grows at the end, so every 1.x reads every other 1.x.

## Unreleased

### New

- **Guildon and OpenMap users show too:** guildmates who share their spot with Guildon: Map & Members or OpenMap instead of Guild Pins appear as dots, read from those addons' own messages. Neither addon is needed, and Guild Pins sends nothing in their formats. Guildon shares only while one of its users is looking, so its users come and go. Their tooltip says "Seen through Guildon" or "Seen through OpenMap". A setting turns it off.
- **Share with OpenMap users** (off by default): your position also goes out in OpenMap's format, so guildmates who use OpenMap see you on its map. OpenMap's guild messages are not a published format, so a later OpenMap version may stop reading them.

### Fixed

- Guildmates' surnames show again ("Nimrod Bullseye", not "Nimrod"). WoW: Forever gives "First Surname"; 0.4.0 took the surname for a realm and cut it off.

### Under the hood

- Messages go through a list of sources (`Sources.lua`), one parser per addon, each tested.

## 0.4.0 (2026-12-08)

> **Updating:** the addon folder is now `GuildPins` (was `DaylightUI_GuildPins`). Delete the old folder. Settings start from defaults once.

### New

- **Colored tooltips:** guildmate names in class colors, levels colored by difficulty relative to you, on the world map, zone badges and minimap.
- **Dot styles:** round, square or diamond; dark, light or no edge; class colors or one accent color; opacity; fading on or off.
- **Stacks:** overlapping dots become one dot with the count in it. Click it for a menu per guildmate.
- **Minimap edge:** guildmates up to 1500 yards past the edge show as a fainter dot on it. The minimap has its own dot size.
- **Dead or ghost** guildmates show as a gray dot.
- **Zone note corner** is a setting (default top left), to keep clear of the map's own buttons and other addons' map text.
- **Icon** in the AddOns list and in front of the addon's chat lines.
- A one-time chat note that your position is shared, and how to turn it off.

### Changed

- Runs on its own; Daylight UI is optional.
- Counts are drawn from a digit image instead of a font, so they sit centered at any size, font or UI scale. Badges and dots line up on whole screen pixels.
- Zone badges are smaller and a little see-through, so zone names and levels under them stay readable. Overlapping badges on continent maps merge into one.
- The zone note slides clear of the map's own buttons in whichever corner it sits. The plain note panel gets a faint edge.
- The settings page without Daylight UI gets section headers.

### Fixed

- Your own dot no longer shows. This client writes a sender's realm after a space ("Name Realm"); names are now matched without the realm.
- Guildmates who share their spot are no longer also counted in zone badges.

### Under the hood

- Message format frozen at version 1, with a flags field. Unknown messages are ignored and unknown maps dropped.
- Errors go to the game's error handler (BugSack), each once per session.
- Every text goes through a translation table (no translations yet).
- Less memory churn: tables are reused, and the minimap slows to twice a second when no guildmate is near.
- Tests for the message format, versions, names, stacks and minimap math (busted).

## 0.3.0

- Renamed from Guild Map to Guild Pins (new folder, saved variable and message prefix: settings start over).
- Minimap dots, following zoom and rotation.
- Click a dot to whisper; right-click for whisper, invite or a map pin. Click a zone badge to open the zone.
- Dots fade once their news is over 45 seconds old.
- A "who is where?" message after login, so still guildmates show within seconds.
- Stop sharing while AFK (on by default) or flagged for PvP.
- Guildmates in places with no map spot listed in zone tooltips.
- Settings carried between standalone and Daylight UI plugin mode.
- A note in chat when a guildmate runs a newer version.

## 0.2.0

- Runs on its own, or as a Daylight UI plugin when Daylight UI is installed.
- Guildmates without the addon show by zone from the guild roster: count badges on continent maps, a note in the corner of zone maps.

## 0.1.0

- First version: dots for guildmates who run the addon on the world map, as a Daylight UI plugin.
