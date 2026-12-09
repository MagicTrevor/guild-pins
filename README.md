<p align="center">
  <img src="docs/banner.svg" alt="Guild Pins: see where your guildmates are, on the world map and the minimap" width="100%">
</p>

<p align="center">
  <a href="#compatibility"><img src="https://img.shields.io/badge/WoW%3A%20Forever-Interface%2016001-c69b3a" alt="WoW: Forever, Interface 16001"></a>
  <a href="#with-daylight-ui"><img src="https://img.shields.io/badge/Daylight%20UI-plugin-66bff2" alt="Daylight UI plugin"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/MagicTrevor/guild-pins" alt="License: MIT"></a>
</p>

# Guild Pins

Guild Pins puts a dot on your maps for every guildmate who runs it, at their exact spot, and a count on each zone for everyone else online. No setup, no group needed: install it, and the guildmates who have it show up. It runs on its own, and turns into a [Daylight UI](https://www.curseforge.com/wow/addons/daylightui) plugin when Daylight UI is installed.

## Contents

- [Features](#features)
- [Installation](#installation)
- [Getting started](#getting-started)
- [Commands](#commands)
- [Settings](#settings)
- [With Daylight UI](#with-daylight-ui)
- [Privacy: what your guild sees](#privacy-what-your-guild-sees)
- [FAQ](#faq)
- [Compatibility](#compatibility)
- [Reporting bugs](#reporting-bugs)
- [Contributing](#contributing)
- [Credits](#credits)
- [License](#license)

## Features

**Exact spots for guildmates who run Guild Pins**

- A dot in their class color on zone, continent and world maps, and on the minimap.
- Live: positions follow as they move, every few seconds.
- Crowds in a city become one stack with the count in it; zoom in to split it.
- On the minimap, guildmates just off the edge (up to 1500 yards) show as a fainter dot on the rim, pointing their way.
- Old news fades; dead or ghost guildmates turn gray.
- Click a dot to whisper. Right-click to whisper, invite, or set a map pin on their spot.
- Guildmates who share their spot with [Guildon](https://www.curseforge.com/wow/addons/guildon) or [OpenMap](https://www.curseforge.com/wow/addons/openmap) instead show too, read from those addons' own messages (see the FAQ). You don't need either addon.

**Everyone else online, by zone**

The game gives no positions for guildmates outside your group, but the guild roster knows their zone. Guild Pins uses it:

- On continent and world maps: a count badge on each zone, slightly bigger for busy zones. Click it to open that zone.
- On a zone's own map: a small note in a corner you pick, "3 guildmates in this zone".
- Hover either for names, levels and dungeons.

**Made to fit in**

- Dot styles: round, square or diamond; dark, light or no edge; class colors or one color; opacity.
- Follows your Daylight UI fonts, colors and accent when Daylight UI is installed, and looks at home without it.
- Leaves your group alone: the game already shows them.
- Light: the minimap only updates quickly while a guildmate is near, and the world map only redraws while it is open.

## Installation

1. Download the latest release zip from the [Releases page](https://github.com/MagicTrevor/guild-pins/releases).
2. Unzip it into your AddOns folder, for example:
   `World of Warcraft\_forever_\Interface\AddOns\`
3. Check that the folder is named exactly **`GuildPins`**, with the `.toc` file directly inside it.
4. Restart the game, or `/reload` if it is already running, and make sure Guild Pins is ticked in the AddOns list.

> Downloading the repository with **Code > Download ZIP** gives a folder named `guild-pins-main`. Rename it to `GuildPins`, or the game won't load it.

## Getting started

1. Log in. A one-time line in chat says that your position is shared with your guild, and how to turn that off.
2. Open the world map. Guildmates who run Guild Pins appear within a few seconds; everyone else shows by zone.
3. Want to see it before your guildmates install it? Type `/gpins test` (or `/dui test` with Daylight UI) for sample dots next to you and a sample zone badge.

Guild Pins only shows exact spots for guildmates who run it too, so tell your guild about it.

## Commands

| Command | What it does |
|---|---|
| `/gpins` or `/guildpins` | Lists the guildmates sharing their location, and how many more show by zone. |
| `/gpins test` | Turns the sample dots on and off (without Daylight UI). |
| `/gpins options` | Opens the settings. |
| `/dui guildpins` | The list, from Daylight UI's command. |
| `/dui test` | Daylight UI's test mode; tick "Guild Pins samples". |

## Settings

Without Daylight UI: **Options > AddOns > Guild Pins**. With Daylight UI: its options window, **Plugins > Guild**.

| Group | Setting | Default |
|---|---|---|
| Sharing | Share my location | On |
| | Update every (seconds between position checks) | 5 s |
| | Stop while AFK | On |
| | Stop while flagged for PvP | Off |
| | Also share with OpenMap users | Off |
| World map | Show guildmates | On |
| | Show users of other guild map addons (Guildon, OpenMap) | On |
| | Show everyone else by zone | On |
| | Zone note corner | Top left |
| | Show names over dots | Off |
| | Dot size | 14 px |
| Minimap | Show on the minimap | On |
| | Show who is nearby (dots on the edge) | On |
| | Minimap dot size | 10 px |
| Dot style | Shape: round, square or diamond | Round |
| | Edge: dark, light or none | Dark |
| | Color: class color or accent color | Class color |
| | Opacity | 100% |
| | Fade old dots | On |

The game's Settings window has a **Defaults** button for the page; Daylight UI has a reset arrow on each row. Your settings follow you if you add or remove Daylight UI later.

## With Daylight UI

When [Daylight UI](https://www.curseforge.com/wow/addons/daylightui) (1.3 or newer) is installed, Guild Pins plugs into it:

- Fonts, colors, the accent and panels follow your Daylight UI look.
- Settings live in Daylight UI's options window and your Daylight UI profile.
- Test mode, `/dui guildpins`, and the plugin switch in **General > Plugins** all work.

Guild Pins uses only Daylight UI's public API. It isn't made by Daylight UI's author.

## Privacy: what your guild sees

While "Share my location" is on, guildmates who run Guild Pins receive, every few seconds while you move and every 30 seconds while you stand still:

- your map and your position on it, to about a yard;
- your class, level, and whether you are dead;
- your Guild Pins version.

With "Also share with OpenMap users" on (off by default), the same position, class and level also go out in OpenMap's format, at most every 10 seconds, so guildmates who use OpenMap see you too.

That's all: no chat, no target, no gear, no group. It goes only to your guild, over the game's hidden addon channel. Nothing is sent from dungeons, raids, or (by default) while you are AFK. Turning sharing off, entering an instance or logging out takes your dot off their maps at once.

The zone counts for guildmates without Guild Pins come from the guild roster, which every guild member can already see in the guild window.

## FAQ

**Why don't I see some guildmates as dots?**
Exact spots only come from guildmates who run Guild Pins. Everyone else online shows in the zone counts. Group members are left to the game's own icons.

**Which guildmates without Guild Pins show as dots?**
Those who share their spot with Guildon or OpenMap. Guild Pins reads those addons' position messages. It never sends in Guildon's format, so Guildon users don't see you. Turn on "Also share with OpenMap users" (under Sharing) and OpenMap users see you on their map. OpenMap users show once they turn on its "Share where you are". Guildon shares a position only while another Guildon user is looking at a map near it, so Guildon users come and go. Their tooltip says "Seen through Guildon" or "Seen through OpenMap". Turn off "Show users of other guild map addons" to hide them.

**Can I see my guildmates without sharing my own location?**
Yes. Turn off "Share my location"; you still see everyone who shares.

**Does it work in dungeons, raids and battlegrounds?**
No. The game doesn't give map positions there, and Guild Pins sends nothing from inside an instance.

**A dot is faded. Why?**
Its news is more than 45 seconds old (the guildmate may be on a loading screen or a flight). It goes away at 90 seconds (150 for guildmates seen through Guildon or OpenMap, which send less often). Turn off "Fade old dots" to keep them solid.

**Will it slow my game down?**
It is built to stay out of the way: messages are tiny and rare, the world map redraws only while open, and the minimap only updates quickly while someone is near.

**Is it safe? Can it cause "addon action blocked" errors?**
It uses no secure templates and no protected calls, and never hooks or changes the game's frames. Its map pins work the way the game's own pins do.

## Compatibility

- **Game:** World of Warcraft: Forever (Interface 16001).
- **Daylight UI:** optional; 1.3 or newer for the plugin.
- **Other addons:** map pins sit alongside other map addons; the minimap dots work with round and square minimaps, rotating or not.
- **Languages:** every text can be translated (see [Translating](#translating)); zone matching works in any game language.

## Reporting bugs

Open an [issue](https://github.com/MagicTrevor/guild-pins/issues) with:

- what you did and what you expected;
- the full error from [BugSack](https://www.curseforge.com/wow/addons/bugsack), if there was one;
- whether Daylight UI is installed.

Guild Pins reports each error once per session. To report repeats too, run `/run GuildPinsDebug = true`.

## Contributing

Pull requests are welcome. For development, link the repository into your AddOns folder under the addon's name and `/reload` after each change:

```sh
ln -s /path/to/guild-pins "/path/to/World of Warcraft/_forever_/Interface/AddOns/GuildPins"
```

Before a commit, run:

```sh
luacheck .    # lint, config in .luacheckrc
busted        # tests for Logic.lua and Sources.lua, in spec/
```

The GitHub check runs both on every push. For type checking in your editor, install [lua-language-server](https://luals.github.io/) and run `sh tools/fetch-types.sh` once: it fetches the WoW API annotations into `.types/`, which `.luarc.json` points at. `lua-language-server --check=.` should find no problems.

| File | What it holds |
|---|---|
| `Logic.lua` | Pure logic with no game calls: message format, versions, stacking, minimap math. Tested. |
| `Sources.lua` | Where positions come from: Guild Pins' own messages and other addons' (Guildon, OpenMap), one parser each. Tested. |
| `Core.lua` | Settings, sending and hearing positions. |
| `Roster.lua` | Guildmates without the addon: the guild roster, matched to zones. |
| `Map.lua` | The world map: dots, zone badges, the zone note. |
| `Minimap.lua` | The minimap dots. |
| `Look.lua` | Fonts, colors and shapes, from Daylight UI or the plain look. |
| `Options.lua` | Both settings pages. |
| `Locales.lua` | Translations. |
| `Digits.lua`, `Media/digits.tga` | The digits for counts, made by `tools/make_digits.py`. |

The message format between clients is in [PROTOCOL.md](PROTOCOL.md); from 1.0 on it only grows at the end. Changes are listed in [CHANGELOG.md](CHANGELOG.md).

### Translating

Every text goes through `Locales.lua`, keyed by its English. Add a block for your language there (the file shows how) and open a pull request.

## Credits

Written by MagicTrevor with Claude (Anthropic), using Claude Code. The logo and banner (`docs/`, `Media/icon.tga`) are original art made for Guild Pins, under the same MIT license as the code. The digits in counts are drawn from [Inter](https://rsms.me/inter/) by Rasmus Andersson, under the SIL Open Font License 1.1. Commits Claude worked on carry a `Co-Authored-By` line.

Guild Pins reads the guild position messages of [Guildon: Map & Members](https://github.com/WoW-Forever-Addons/guildon) by DonCoohd and of [OpenMap](https://github.com/openmap-world/openmap) by the OpenMap contributors, and can send OpenMap's. Both are MIT licensed. No code is taken from either: their message formats were learned from their source to write Guild Pins' own readers (`Sources.lua`). Guild Pins is not made by or connected with either project.

## License

[MIT](LICENSE).
