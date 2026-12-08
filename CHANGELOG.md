# Changelog

Versions follow [semantic versioning](https://semver.org/). From 1.0 on, the message format (PROTOCOL.md) only grows at the end, so every 1.x reads every other 1.x.

## 0.4.0 (2026-12-08)

- Tooltips color guildmate names by class and levels by difficulty relative to you, on the world map, zone badges and minimap.
- Your own dot no longer shows: names are matched without the realm, which this client writes after a space ("Name Realm"). Guildmates who share their spot are no longer also counted in zone badges.
- The addon folder is now `GuildPins` (was `DaylightUI_GuildPins`): it runs on its own, and Daylight UI is optional. Delete the old folder when updating; settings start from defaults once.
- Zone badges are smaller and a little see-through, so the zone names and levels under them stay readable.
- The zone map note's corner is a setting (default top left), to keep clear of the map's own buttons and other addons' map text.
- The zone map note slides clear of the map's own buttons (the quest log toggle, the coordinates, the floor menu, the tracking buttons) in whichever corner it sits.
- Less memory churn: the zone list holds plain numbers, and incoming messages, minimap position caches and world map redraws reuse their tables.
- Counts in badges and stacks are drawn from a small digit image instead of a font, each digit centered by construction, so they sit in the middle at any size, font or UI scale. Badges and dots line up on whole screen pixels. The plain note panel gets a faint edge.
- A logo: the addon's icon in the AddOns list and in front of its chat lines.
- Dot styles: round, square or diamond; dark, light or no edge; class colors or one accent color; opacity; fading on or off.
- Overlapping dots become one stack with the count in it; click for a menu per guildmate.
- Overlapping zone badges on continent maps merge into one.
- Dead or ghost guildmates show as a gray dot.
- Minimap: guildmates up to 1500 yards off the edge show as a fainter dot on it; separate minimap dot size.
- One-time chat note that your position is shared, and how to turn it off.
- Message format frozen at version 1, with a flags field; unknown messages are ignored and unknown maps dropped.
- Errors go to the game's error handler (BugSack), each once per session.
- Every text goes through a translation table (no translations yet).
- The settings page without Daylight UI gets section headers.
- The minimap slows to twice a second when no guildmate is near.
- Tests for the message format, versions, stacks and minimap math (busted).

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
