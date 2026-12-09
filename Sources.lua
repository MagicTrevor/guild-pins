-- Guild Pins: where positions come from. Each source is one addon's
-- messages: Guild Pins' own, and other guild map addons' that are read
-- (never sent) so their users show too. Pure: no calls into the game, so
-- the tests in spec/ can run it.
--
-- A source:
--   id        short and stable ("native", "guildon")
--   name      shown in tooltips ("via Guildon")
--   prefix    its addon message prefix
--   channels  the chat types it is read from
--   stale     seconds without news before its dots go away (its own
--             senders' heartbeat, with room to spare)
--   rank      lower wins: a guildmate heard through a lower rank is not
--             moved by a higher one's news while that is fresh
--   setting   a setting that turns it off (nil: always on)
--   parse(text, out)  "P", out (mapID, x, y, class, level, version, dead),
--             "L" (take the dot off), "Q" (who is where?), or nil (ignore)
-- A source Guild Pins also speaks, when the player turns it on, has:
--   share     the setting that turns sending on
--   gap       fewest seconds between two positions sent in its format
--   format(mapID, x, y, class, level)  a position in its format
--   leave     the message that takes the dot off

local _, ns = ...
local Logic = ns.Logic

local Sources = { list = {}, byPrefix = {} }
ns.Sources = Sources

function Sources.Add(source)
    Sources.list[#Sources.list + 1] = source
    Sources.byPrefix[source.prefix] = source
    Sources[source.id] = source
    return source
end

local GUILD = { GUILD = true }

------------------------------------------------------------------------
-- Guild Pins' own messages (Logic.lua, PROTOCOL.md).
------------------------------------------------------------------------
Sources.Add {
    id = "native", name = "Guild Pins", prefix = "DUIGuildPins",
    channels = GUILD, stale = 90, rank = 1,
    parse = function(text, out) return Logic.Parse(text, out) end,
}

------------------------------------------------------------------------
-- Guildon: Map & Members (MIT, github.com/WoW-Forever-Addons/guildon).
--   P:<map>:<x>:<y>:<level>:<class>[:<layer>...]  x, y in ten-thousandths,
--                                                 class an index (below)
--   P:0                                           hidden now
-- Guildon only sends while another Guildon user watches a map near the
-- sender, so its users show only some of the time.
------------------------------------------------------------------------
local GUILDON_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT",
    "SHAMAN", "MAGE", "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER" }

local function parseGuildon(text, out)
    if type(text) ~= "string" or #text > 255 then return end
    if text == "P:0" then return "L" end
    local map, x, y, level, class = text:match("^P:(%d+):(%d+):(%d+):(%d+):(%d+)")
    if not map then return end
    map, x, y, level = tonumber(map), tonumber(x) / 10000, tonumber(y) / 10000, tonumber(level)
    if map < 1 or x > 1 or y > 1 then return end
    if level < 1 or level > 100 then level = nil end
    out = out or {}
    out.mapID, out.x, out.y = map, x, y
    out.class, out.level = GUILDON_CLASSES[tonumber(class)], level
    out.version, out.dead = nil, false
    return "P", out
end

Sources.Add {
    id = "guildon", name = "Guildon", prefix = "Guildon",
    channels = GUILD, stale = 150, rank = 2, setting = "others",
    parse = parseGuildon,
}

------------------------------------------------------------------------
-- OpenMap's guild sharing (MIT, github.com/openmap-world/openmap,
-- Map/Friends.lua), tab-separated:
--   L1 <map> <x> <y> <CLASS> <level>   x, y on the map, 0..1
--   L0                                 stopped sharing
-- (H1, H2 and V1 are hellos and versions: ignored.) Sharing is off in
-- OpenMap until its user turns it on; then it sends every 10 seconds
-- while moving and each minute standing still, and drops a dot after
-- 150 seconds.
------------------------------------------------------------------------
local function parseOpenMap(text, out)
    if type(text) ~= "string" or #text > 255 then return end
    if text == "L0" then return "L" end
    local map, x, y, class, level = text:match("^L1\t(%d+)\t([%d%.]+)\t([%d%.]+)\t(%u*)\t(%d+)")
    if not map then return end
    map, x, y, level = tonumber(map), tonumber(x), tonumber(y), tonumber(level)
    if not (map and x and y) or map < 1 or x > 1 or y > 1 then return end
    if level and (level < 1 or level > 100) then level = nil end
    out = out or {}
    out.mapID, out.x, out.y = map, x, y
    out.class, out.level = class ~= "" and class or nil, level
    out.version, out.dead = nil, false
    return "P", out
end

-- As OpenMap writes it (Friends.lua): no dead flag, and level 0 when unknown.
local function formatOpenMap(mapID, x, y, class, level)
    return ("L1\t%d\t%.4f\t%.4f\t%s\t%d"):format(mapID, x, y,
        type(class) == "string" and class:match("^%u+$") or "", tonumber(level) or 0)
end

Sources.Add {
    id = "openmap", name = "OpenMap", prefix = "OpenMapLoc",
    channels = GUILD, stale = 150, rank = 2, setting = "others",
    parse = parseOpenMap,
    -- OpenMap sends every 10 seconds at most and drops a dot after 150;
    -- Guild Pins' 30 second heartbeat keeps it.
    share = "shareOpenMap", gap = 10, format = formatOpenMap, leave = "L0",
}
