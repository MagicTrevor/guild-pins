-- Guild Pins: the pure logic, with no calls into the game.
-- Kept apart so the tests in spec/ can run it outside the game (busted).
--
-- Message format, version 1 (frozen at 1.0; see PROTOCOL.md):
--   P1;mapID;x;y;CLASS;level;version;flags   my position
--   L1                                       take my dot off your maps
--   Q1                                       who is where? (answered with a P)
-- Fields after "level" may be missing (older senders). Extra fields at the
-- end, and unknown flag letters, are ignored, so later versions can add
-- to the end without breaking this one. Unknown message kinds are ignored.

local _, ns = ...

local Logic = {}
ns.Logic = Logic

Logic.PROTO = "1"

------------------------------------------------------------------------
-- Messages.
------------------------------------------------------------------------

-- flags: a table of booleans; only "dead" is defined.
function Logic.FormatPosition(mapID, x, y, class, level, version, flags)
    local f = ""
    if flags and flags.dead then f = f .. "d" end
    return string.format("P%s;%d;%.4f;%.4f;%s;%d;%s;%s", Logic.PROTO, mapID, x, y, class or "",
        level or 0, version or "", f)
end

function Logic.FormatLeave() return "L" .. Logic.PROTO end
function Logic.FormatHello() return "Q" .. Logic.PROTO end

-- Returns the kind ("P", "L" or "Q") and, for "P", a table:
-- { mapID, x, y, class, level, version, dead }: "out" when given (filled
-- in, so messages make no new tables), else a new one. Returns nil for
-- anything unknown or malformed.
local fields = {}
local function split(text)
    local n = 0
    for part in (text .. ";"):gmatch("([^;]*);") do
        n = n + 1
        fields[n] = part
    end
    for i = n + 1, #fields do fields[i] = nil end
    return fields
end

function Logic.Parse(text, out)
    if type(text) ~= "string" or #text < 2 or #text > 255 then return end
    local kind = text:sub(1, 1)
    if kind == "L" or kind == "Q" then
        if text:sub(2) == Logic.PROTO then return kind end
        return
    end
    if kind ~= "P" then return end

    local f = split(text:sub(2))
    if f[1] ~= Logic.PROTO then return end
    local mapID, x, y = tonumber(f[2]), tonumber(f[3]), tonumber(f[4])
    if not (mapID and x and y) then return end
    if mapID < 1 or mapID ~= math.floor(mapID) then return end
    if x < 0 or x > 1 or y < 0 or y > 1 then return end

    local class = f[5]
    -- Only a class token (capital letters) is used as a table key later.
    if not class or not class:match("^%u+$") then class = nil end
    local level = tonumber(f[6])
    if level and (level < 1 or level > 100 or level ~= math.floor(level)) then level = nil end
    local version = f[7]
    if version and (version == "" or #version > 12 or not version:match("^[%w%.%-]+$")) then version = nil end
    local flags = f[8] or ""

    out = out or {}
    out.mapID, out.x, out.y, out.class, out.level = mapID, x, y, class, level
    out.version, out.dead = version, flags:find("d", 1, true) ~= nil
    return "P", out
end

------------------------------------------------------------------------
-- Names.
------------------------------------------------------------------------

-- WoW Forever has surnames. Addon message senders and the guild roster
-- give "First Surname" (a whisper needs both), while UnitName gives the
-- first name, with the surname where other clients give the realm. Other
-- clients write a realm after a dash ("Name-Realm").

-- A character's name as shown and matched: "First Surname", without any
-- "-Realm".
function Logic.ShortName(name)
    local short = name:match("^[^%-]+") or name
    return (short:gsub("%s+$", ""))
end

-- The first name alone, as UnitName and the group's unit names give it.
function Logic.FirstName(name)
    return name:match("^[^%s%-]+") or name
end

------------------------------------------------------------------------
-- Versions: "1.2.3", missing parts count as 0, anything after is ignored.
------------------------------------------------------------------------
local function versionParts(v)
    local a, b, c = tostring(v):match("^(%d+)%.?(%d*)%.?(%d*)")
    return tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0
end

function Logic.IsVersion(v)
    return type(v) == "string" and v:match("^%d+%.%d+") ~= nil
end

function Logic.IsNewer(v, than)
    local a1, b1, c1 = versionParts(v)
    local a2, b2, c2 = versionParts(than)
    if a1 ~= a2 then return a1 > a2 end
    if b1 ~= b2 then return b1 > b2 end
    return c1 > c2
end

------------------------------------------------------------------------
-- Looks.
------------------------------------------------------------------------

-- How solid a dot is for news this old: full until half its source's
-- staleness (45 of Guild Pins' 90 seconds), then down to 35% when it goes away.
function Logic.Freshness(age, stale)
    local half = (stale or 90) / 2
    if age <= half then return 1 end
    return math.max(0.35, 1 - (age - half) / half * 0.65)
end

-- A zone badge's diameter for a count: the dot size plus 4, then a step up
-- at 3, 6 and 10. Always even, so its middle falls between two pixels.
-- Kept small: badges sit on zone names and level ranges.
function Logic.BadgeSize(dotSize, count)
    local size = dotSize + 4
    if count >= 10 then size = size + 6
    elseif count >= 6 then size = size + 4
    elseif count >= 3 then size = size + 2 end
    return size - size % 2
end

------------------------------------------------------------------------
-- Stacks: dots closer than "gap" (screen units) become one.
-- points: { { sx, sy, ... }, ... } in screen units. Returns a list of
-- stacks, each a list of the points in it, in the order given; a point
-- joins the first stack whose first point is near enough, so a stack
-- never spreads further than "gap" from where it starts.
------------------------------------------------------------------------
function Logic.Stack(points, gap)
    local stacks = {}
    local gap2 = gap * gap
    for _, p in ipairs(points) do
        local home
        for _, s in ipairs(stacks) do
            local dx, dy = p.sx - s[1].sx, p.sy - s[1].sy
            if dx * dx + dy * dy < gap2 then
                home = s
                break
            end
        end
        if home then
            home[#home + 1] = p
        else
            stacks[#stacks + 1] = { p }
        end
    end
    return stacks
end

------------------------------------------------------------------------
-- The minimap.
------------------------------------------------------------------------

-- Where (x, y) on a map falls on the minimap, from me at (px, py).
-- Map positions run east (x) and south (y), 0 to 1 across a map of
-- wide x high yards; the minimap's offsets run right and up, in yards.
-- facing: radians, 0 = north, counterclockwise (nil: a north-up minimap).
-- A rotating minimap turns the world so the way I face points up.
-- Returns right, up and the distance in yards.
function Logic.MinimapOffset(px, py, x, y, wide, high, facing)
    local east, north = (x - px) * wide, (py - y) * high
    local right, up = east, north
    if facing then
        local s, c = math.sin(facing), math.cos(facing)
        right = east * c + north * s
        up = -east * s + north * c
    end
    return right, up, math.sqrt(east * east + north * north)
end

-- Pulls an offset outside the minimap back onto its edge, same direction.
function Logic.ToEdge(right, up, limit, round)
    local reach
    if round then
        reach = math.sqrt(right * right + up * up)
    else
        reach = math.max(math.abs(right), math.abs(up))
    end
    if reach <= limit or reach == 0 then return right, up end
    return right * limit / reach, up * limit / reach
end

-- True when an offset lies inside a minimap of this radius (yards); round
-- or square.
function Logic.Inside(right, up, limit, round)
    if round then return right * right + up * up <= limit * limit end
    return math.abs(right) <= limit and math.abs(up) <= limit
end
