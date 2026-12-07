# Guild Pins message format

Guild Pins talks over the guild's hidden addon channel (`C_ChatInfo.SendAddonMessage`, channel `GUILD`) with the prefix `DUIGuildPins`. Fields are separated by `;`. Format version 1 is frozen from 1.0 on: later versions only add fields at the end of a message, or new flag letters, and every version ignores what it doesn't know.

| Message | Meaning |
|---|---|
| `P1;mapID;x;y;CLASS;level;version;flags` | My position. |
| `L1` | Take my dot off your maps (sharing stopped, an instance, logging out). |
| `Q1` | Who is where? Everyone sharing answers with a `P`, after a random wait of 0.5 to 3 seconds, at most once every 15 seconds. Sent once after login. |

Fields of `P`:

- `mapID`: the sender's best map (`C_Map.GetBestMapForUnit`). Receivers drop maps their client doesn't know.
- `x`, `y`: position on that map, 0 to 1, four decimals.
- `CLASS`: class token (`PALADIN`), capital letters only, or empty.
- `level`: 1 to 100, or 0 when unknown.
- `version`: the sender's Guild Pins version (`1.0.0`). Missing from 0.2.
- `flags`: letters. `d`: dead or a ghost. Missing before 1.0.

When `P` is sent: when the sender moves a few yards (checked every few seconds, a setting), when the map or the dead flag changes, after a zone change, a loading screen or a new level, and at least every 30 seconds while standing still. Receivers drop a dot after 90 seconds without a message.

Unknown message kinds, other format versions (`P2...`) and malformed messages are ignored.
