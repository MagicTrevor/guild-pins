-- Guild Pins: guildmates without the addon, from the guild roster.
-- The roster gives each online member's zone name but no position, so they
-- show by zone: a count on each zone (Map.lua) and the zone map's note.

local _, ns = ...
local issecret = ns.issecret

------------------------------------------------------------------------
-- Zone fallback: guildmates without the addon.
-- The guild roster gives each online member's zone name, but no position.
------------------------------------------------------------------------
local ROOT_GUESSES = { 947, 1414, 1415 }   -- Azeroth, Kalimdor, Eastern Kingdoms
local zoneIndex                            -- place name -> zone map ID (negative: a place under it), once final
local partialIndex = {}                    -- the best index so far, until then
local indexTried = -math.huge              -- GetTime() of the last build
local indexTries = 0
local INDEX_TRIES = 6                      -- builds before a partial index is kept

-- The top map above mapID (the world or a continent with no parent).
local function topOf(mapID)
    local info = mapID and C_Map.GetMapInfo(mapID)
    for _ = 1, 10 do
        if not (info and info.parentMapID and info.parentMapID ~= 0) then break end
        local parent = C_Map.GetMapInfo(info.parentMapID)
        if not parent then break end
        info = parent
    end
    return info and info.mapID
end

-- The nearest Zone map at or above mapID.
local function zoneOf(mapID)
    local info = mapID and C_Map.GetMapInfo(mapID) ---@type UiMapDetails?
    for _ = 1, 10 do
        if not info or info.mapType == Enum.UIMapType.Zone then break end
        info = (info.parentMapID and info.parentMapID ~= 0) and C_Map.GetMapInfo(info.parentMapID) or nil
    end
    return info and info.mapType == Enum.UIMapType.Zone and info.mapID or nil
end

-- Maps each place name (as the roster spells it, in the game's language) to
-- its zone's map: zones themselves (the map ID), and dungeons and towns
-- (Micro maps) under a zone (minus the zone's map ID: the roster rows keep
-- the place's own name as "sub"). Plain numbers, not a table each: there
-- are a thousand or so names. A name found on two continents goes to the
-- one I am on.
local function buildZoneIndex()
    local index, complete = {}, true
    local starts = {}
    local function add(id)
        if id and not issecret(id) then starts[#starts + 1] = id end
    end
    add(C_Map.GetBestMapForUnit("player"))   -- first, so my continent wins ties
    if C_Map.GetFallbackWorldMapID then add(C_Map.GetFallbackWorldMapID()) end
    for _, id in ipairs(ROOT_GUESSES) do add(id) end

    local T = Enum.UIMapType
    local done = {}
    for _, start in ipairs(starts) do
        local root = topOf(start)
        if root and not done[root] then
            done[root] = true
            local ok, kids = pcall(C_Map.GetMapChildrenInfo, root, nil, true)
            if not ok or not kids then
                complete = false
            else
                for pass = 1, 2 do       -- zones first, so a zone's own name wins
                    for _, info in ipairs(kids) do
                        local name = info.name
                        if name and not index[name] then
                            if pass == 1 and info.mapType == T.Zone then
                                index[name] = info.mapID
                            elseif pass == 2 and (info.mapType == T.Dungeon or info.mapType == T.Micro) then
                                local zone = zoneOf(info.parentMapID)
                                if zone then index[name] = -zone end
                            end
                        end
                    end
                end
            end
        end
    end
    if next(index) == nil then complete = false end
    -- Map data can be missing right after login: an incomplete index is used
    -- for now and built again (at most every 5 seconds, a few times), then
    -- kept as it is.
    indexTried = GetTime()
    indexTries = indexTries + 1
    if complete or (indexTries >= INDEX_TRIES and next(index) ~= nil) then
        zoneIndex = index
    else
        partialIndex = index
    end
end

-- Builds the index again when it is due. True when it was built.
local function updateIndex()
    if zoneIndex or GetTime() - indexTried < 5 then return false end
    buildZoneIndex()
    return true
end

------------------------------------------------------------------------
-- The roster, read once per change and cached: the map redraws often
-- (each guild message), the roster changes rarely.
------------------------------------------------------------------------
local cache = { groups = {}, unmatched = {}, dirty = true }

function ns.ByLevel(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
    return a.name < b.name
end

function ns.RosterChanged()
    cache.dirty = true
    ns.Refresh()
end

-- The roster's class as a token ("DRUID"). Some clients give only the
-- class's shown name, or put it where the token should be: look it up.
local tokenByName
local function classToken(class, shown)
    if class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] then return class end
    if not tokenByName then
        tokenByName = {}
        for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE, LOCALIZED_CLASS_NAMES_FEMALE }) do
            for token, text in pairs(names or {}) do tokenByName[text] = token end
        end
    end
    return tokenByName[class or ""] or tokenByName[shown or ""] or class
end

-- Online members as name, level, class token, zone. The old roster calls
-- when the client has them, else the Communities API the game's own guild
-- window uses.
local function eachOnline(fn)
    if GetGuildRosterInfo and GetNumGuildMembers then
        for i = 1, GetNumGuildMembers() or 0 do
            local name, _, _, level, shown, zone, _, _, online, _, class = GetGuildRosterInfo(i)
            if online and name then fn(name, level, classToken(class, shown), zone) end
        end
        return
    end
    local clubId = C_Club and C_Club.GetGuildClubId and C_Club.GetGuildClubId()
    if not clubId then return end
    local P = Enum.ClubMemberPresence
    for _, memberId in ipairs(C_Club.GetClubMembers(clubId) or {}) do
        local info = C_Club.GetMemberInfo(clubId, memberId)
        local presence = info and info.presence
        if info and not info.isSelf and info.name
            and (presence == P.Online or presence == P.Away or presence == P.Busy) then
            local classInfo = info.classID and C_CreatureInfo.GetClassInfo(info.classID)
            fn(info.name, info.level, classInfo and classInfo.classFile, info.zone)
        end
    end
end

local function readRoster()
    local groups, unmatched = {}, {}
    if not IsInGuild() then return groups, unmatched end
    local index = zoneIndex or partialIndex
    eachOnline(function(name, level, class, zone)
        if not zone or zone == "" or issecret(name) or issecret(zone) then return end
        local short = Ambiguate(name, "none")
        if ns.IsMe(name) or ns.members[ns.Key(name)] or ns.InMyGroup(short) then return end
        local z = index[zone]   -- the zone's map; negative for a place under it
        if not z then
            unmatched[#unmatched + 1] = { name = short, level = level, class = class, sub = zone }
            return
        end
        local mapID, sub = z, nil
        if z < 0 then mapID, sub = -z, zone end
        local g = groups[mapID]
        if not g then
            g = { mapID = mapID, list = {} }
            groups[mapID] = g
        end
        g.list[#g.list + 1] = { name = short, level = level, class = class, sub = sub }
    end)
    -- Sorted once here, for the tooltips: highest level first, then by name.
    for _, g in pairs(groups) do table.sort(g.list, ns.ByLevel) end
    table.sort(unmatched, ns.ByLevel)
    return groups, unmatched
end

-- Online guildmates shown by zone only: not me, not in my group, and not
-- already drawn as an exact dot. Returns groups by zone map, and a list of
-- those in places that matched no map ("sub" is the place's name). The
-- tables are shared: don't change them.
function ns.RosterByZone()
    if updateIndex() then cache.dirty = true end
    if cache.dirty then
        cache.groups, cache.unmatched = readRoster()
        cache.dirty = false
    end
    return cache.groups, cache.unmatched
end

-- Asks the server for a fresh roster (GUILD_ROSTER_UPDATE follows), at most
-- every 10 seconds.
local lastRequest = -math.huge
function ns.RequestRoster()
    if not IsInGuild() or GetTime() - lastRequest < 10 then return end
    lastRequest = GetTime()
    C_GuildInfo.GuildRoster()
end

-- The zone I am in (walking up from a town or a dungeon map).
function ns.MyZone()
    return zoneOf(C_Map.GetBestMapForUnit("player"))
end
