-- Guild Pins: settings, the guild messages and the guild roster.
--
-- Each player with this addon sends their map position to the guild's addon
-- channel every few seconds. Everyone else draws a pin for them on the world
-- map (Map.lua). The game gives no positions for guildmates outside your
-- group, so guildmates without the addon show by zone only, from the roster.
--
-- Runs as a Daylight UI plugin when Daylight UI is there (Options.lua), and
-- on its own otherwise. Uses only DaylightUI.API and the game's own API.

local ADDON, ns = ...
local Logic = ns.Logic
local L = ns.L

ns.PREFIX = "DUIGuildPins"          -- addon message prefix (16 characters at most)
local STALE     = 90                -- seconds without news before a pin goes away
local HEARTBEAT = 30                -- send at least this often, even when standing still
local MOVED     = 0.002             -- smallest change in map position worth sending (a few yards)
local REPLY_GAP = 15                -- seconds: answer a "who is where?" at most this often

ns.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "0"

ns.DEFAULTS = {
    share    = true,   -- send my position to the guild
    show     = true,   -- draw guildmates on the world map
    zones    = true,   -- show the other guildmates by zone, from the roster
    names    = false,  -- write each guildmate's name over their pin
    size     = 14,     -- pin size in pixels
    interval = 5,      -- seconds between position checks
    minimap  = true,   -- draw guildmates on the minimap too
    minimapSize = 10,  -- minimap dot size in pixels
    minimapEdge = true, -- guildmates just off the minimap show on its edge
    afk      = true,   -- stop sharing while AFK
    pvp      = false,  -- stop sharing while flagged for PvP
    notePos   = "TOPLEFT", -- the zone map note's corner (the map's "?" button is bottom right)
    dotShape  = "round",  -- round, square or diamond
    dotBorder = "dark",   -- dark, light or none
    dotColor  = "class",  -- class (each guildmate's class color) or accent (one color)
    dotAlpha  = 1,        -- 0.4 to 1
    fade      = true,     -- fade dots whose news is getting old
}

------------------------------------------------------------------------
-- The dots' style, read from the settings at most once a second (the
-- minimap asks 20 times a second). "version" goes up when it changes.
------------------------------------------------------------------------
local style = { version = 0 }
local styleRead = -math.huge
local STYLE_KEYS = { shape = "dotShape", border = "dotBorder", color = "dotColor", alpha = "dotAlpha", fade = "fade" }

function ns.Style(now)
    if now or GetTime() - styleRead >= 1 then
        styleRead = GetTime()
        local changed = false
        for field, key in pairs(STYLE_KEYS) do
            local value = ns.Get(key)
            if style[field] ~= value then
                style[field] = value
                changed = true
            end
        end
        if changed then style.version = style.version + 1 end
    end
    return style
end

-- Every setting, plus "test" (sample pins shown), read at most once a
-- second, for code that runs many times a second (the minimap). A setting
-- change reads them at once; a profile switch shows within a second.
local snapshot = {}
local snapshotRead = -math.huge

function ns.Settings(now)
    if now or GetTime() - snapshotRead >= 1 then
        snapshotRead = GetTime()
        for key in pairs(ns.DEFAULTS) do snapshot[key] = ns.Get(key) end
        snapshot.test = ns.TestShown() and true or false
    end
    return snapshot
end

-- The look around the dots changed (Daylight UI's accent): paint them again.
function ns.BumpStyle()
    style.version = style.version + 1
end

local issecret = issecretvalue or function() return false end
ns.issecret = issecret

-- Errors go to the game's error handler (BugSack, or the game's own error
-- window), with their stack, so one broken piece can't stop the rest.
-- Each distinct error is reported once per session: a fault in something
-- that runs 20 times a second must not flood the handler. With the debug
-- flag set, every error is reported.
local reported = {}
local function report(err)
    local key = tostring(err)
    if reported[key] and not GuildPinsDebug then return end
    reported[key] = true
    local handler = geterrorhandler and geterrorhandler()
    if handler then
        handler(err)
    else
        ns.Print(key)
    end
end

-- Calls fn(...). Returns true and fn's results, or false after an error.
function ns.try(fn, ...)
    return xpcall(fn, report, ...)
end
local try = ns.try

------------------------------------------------------------------------
-- Settings: in Daylight UI's profile with Daylight UI, else in our own
-- saved variable (GuildPinsDB).
------------------------------------------------------------------------
local db

function ns.Get(key)
    local value
    if ns.API then
        value = ns.API.GetSetting(ADDON, key)
    elseif db then
        value = db[key]
    end
    if value == nil then return ns.DEFAULTS[key] end
    return value
end

function ns.DB() return db end

-- Map.lua replaces this with its redraw.
function ns.Refresh() end

------------------------------------------------------------------------
-- Guildmates we have heard from.
-- members[key] = { name, full, mapID, x, y, class, level, version, dead,
--                  seen, cont, world, stamp }
-- "key" (and "full") is ns.Key(name), always Name-Realm; "name" is the
-- short form. "stamp" goes up each time the position changes.
------------------------------------------------------------------------
local members = {}
ns.members = members

function ns.MemberCount()
    local n = 0
    for _ in pairs(members) do n = n + 1 end
    return n
end

-- Turns a map position into a world position, so it can be drawn on any map
-- that covers the same spot (the zone, its continent, the world).
function ns.ToWorld(mapID, x, y)
    local ok, cont, world = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
    if ok and cont and world then return cont, world end
end

-- Asked for every guildmate on each minimap move, so answers are kept
-- until the group changes (GROUP_ROSTER_UPDATE clears them).
local inGroup = {}
function ns.InMyGroup(name)
    local v = inGroup[name]
    if v == nil then
        v = (UnitInParty(name) or UnitInRaid(name)) and true or false
        inGroup[name] = v
    end
    return v
end

local function groupChanged()
    wipe(inGroup)
end

local myFullName, myRealm

-- One form for every name: "Name-Realm". Addon senders always carry the
-- realm; roster names may not, so a bare name gets my realm.
function ns.Key(name)
    if name:find("-", 1, true) then return name end
    return name .. "-" .. (myRealm or "")
end

local function isMe(name)
    return ns.Key(name) == myFullName
end

------------------------------------------------------------------------
-- Sending my position.
------------------------------------------------------------------------
local last = { mapID = nil, x = 0, y = 0, t = 0 }

-- True when the game took the message. A throttled or refused one is
-- retried on the next tick instead of waiting for the heartbeat.
local SUCCESS = Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success or 0
local function send(text)
    if not IsInGuild() then return false end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, ns.PREFIX, text, "GUILD")
    return ok and (result == nil or result == true or result == SUCCESS)
end

function ns.MyPosition()
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID or issecret(mapID) then return end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return end
    local x, y = pos:GetXY()
    if not x or issecret(x) or issecret(y) or (x == 0 and y == 0) then return end
    return mapID, x, y
end

-- Tells the guild to take my pin off their maps.
local function sendLeave()
    if last.mapID and send(Logic.FormatLeave()) then
        last.mapID = nil
    end
end

-- Why my position is not shared right now, or nil when it is.
local function holdReason()
    if not ns.Get("share") then return "off" end
    -- No positions in dungeons and raids, and the game limits addon messages there.
    if IsInInstance() then return "instance" end
    if ns.Get("afk") and UnitIsAFK("player") then return "afk" end
    if ns.Get("pvp") and UnitIsPVP("player") then return "pvp" end
end
ns.HoldReason = holdReason

local function tick(force)
    if not IsInGuild() then return end
    if holdReason() then sendLeave() return end

    local mapID, x, y = ns.MyPosition()
    if not mapID then return end

    local now = GetTime()
    local dead = UnitIsDeadOrGhost("player") and true or false
    local changed = mapID ~= last.mapID
        or math.abs(x - last.x) > MOVED
        or math.abs(y - last.y) > MOVED
        or dead ~= last.dead
    if not (force or changed or now - last.t >= HEARTBEAT) then return end

    local _, class = UnitClass("player")
    local text = Logic.FormatPosition(mapID, x, y, class, UnitLevel("player"), ns.VERSION, { dead = dead })
    if send(text) then
        last.mapID, last.x, last.y, last.t, last.dead = mapID, x, y, now, dead
    end
end

-- A zone change, a loading screen and a level often come together: one
-- send a second after the last of them, not one each.
local soonQueued = false
local function tickSoon()
    if soonQueued then return end
    soonQueued = true
    C_Timer.After(1, function()
        soonQueued = false
        try(tick, true)
    end)
end

local ticker, tickerInterval
local function startTicker()
    if ticker then ticker:Cancel() end
    tickerInterval = math.max(1, ns.Get("interval"))
    ticker = C_Timer.NewTicker(tickerInterval, function()
        -- A profile switch can change the interval without a SettingChanged.
        if math.max(1, ns.Get("interval")) ~= tickerInterval then startTicker() return end
        try(tick)
    end)
end

------------------------------------------------------------------------
-- "Who is where?": sent once after login, so guildmates standing still show
-- at once instead of at their next heartbeat. Each answer waits a random
-- moment, so a big guild doesn't answer all at once.
------------------------------------------------------------------------
local lastReply = -math.huge
local function onHello()
    if GetTime() - lastReply < REPLY_GAP or holdReason() then return end
    lastReply = GetTime()
    C_Timer.After(0.5 + math.random() * 2.5, function() try(tick, true) end)
end

local function sendHello()
    send(Logic.FormatHello())
end

------------------------------------------------------------------------
-- Version: one line in chat when a guildmate runs a newer version.
------------------------------------------------------------------------
local toldNewer = false
local function noteVersion(v)
    if toldNewer or not Logic.IsVersion(v) or not Logic.IsVersion(ns.VERSION) then return end
    if Logic.IsNewer(v, ns.VERSION) then
        toldNewer = true
        ns.Print(string.format(L["a guildmate runs version %s; you have %s."], v, ns.VERSION))
    end
end

------------------------------------------------------------------------
-- Hearing guildmates.
------------------------------------------------------------------------
local parsed = {}   -- reused for every message: nothing is kept from it

local function onMessage(prefix, text, channel, sender)
    if prefix ~= ns.PREFIX or channel ~= "GUILD" then return end
    if issecret(text) or issecret(sender) or not text or not sender then return end
    if isMe(sender) then return end

    local key = ns.Key(sender)
    local kind, p = Logic.Parse(text, parsed)
    if kind == "Q" then
        onHello()
        return
    end
    if kind == "L" then
        if members[key] then
            members[key] = nil
            ns.RosterChanged()   -- they move back to the zone counts
        end
        return
    end
    if kind ~= "P" then return end    -- unknown or malformed: a later version's, or junk
    -- Only maps this client knows.
    if not C_Map.GetMapInfo(p.mapID) then return end

    local now = GetTime()
    local mapID, x, y, class, level, version = p.mapID, p.x, p.y, p.class, p.level, p.version

    local m = members[key]
    if not m then
        m = { name = Ambiguate(sender, "none"), full = key, stamp = 0 }
        members[key] = m
        noteVersion(version)
        ns.RosterChanged()       -- they leave the zone counts
    end
    m.seen, m.version = now, version
    -- A heartbeat from someone standing still changes nothing on the map.
    if m.mapID == mapID and m.x == x and m.y == y and m.class == class and m.level == level
        and m.dead == p.dead then
        return
    end
    m.dead = p.dead
    m.mapID, m.x, m.y = mapID, x, y
    m.class = class
    m.level = level
    m.cont, m.world = ns.ToWorld(mapID, x, y)
    m.stamp = m.stamp + 1
    ns.Refresh()
end

local function sweep()
    local now, removed = GetTime(), false
    for key, m in pairs(members) do
        if now - m.seen > STALE then
            members[key] = nil
            removed = true
        end
    end
    if removed then ns.RosterChanged() end
    ns.Refresh()   -- older dots fade
end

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
    local info = mapID and C_Map.GetMapInfo(mapID)
    for _ = 1, 10 do
        if not info or info.mapType == Enum.UIMapType.Zone then break end
        info = info.parentMapID and info.parentMapID ~= 0 and C_Map.GetMapInfo(info.parentMapID)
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
        if isMe(name) or members[ns.Key(name)] or ns.InMyGroup(short) then return end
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

------------------------------------------------------------------------
-- Test mode: sample pins, so the look can be checked alone.
-- /dui test with Daylight UI, /guildpins test without.
------------------------------------------------------------------------
ns.testMode = false

function ns.TestShown()
    if ns.API then
        return DaylightUI.TestPartShown and DaylightUI.TestPartShown("plugin." .. ADDON .. ".pins")
    end
    return ns.testMode
end

------------------------------------------------------------------------
-- A setting changed (from either options page).
------------------------------------------------------------------------
function ns.OnSettingChanged(key)
    ns.Style(true)
    ns.Settings(true)
    if key == "interval" then startTicker() end
    if key == "share" or key == "afk" or key == "pvp" then try(tick, true) end
    ns.Refresh()
end

------------------------------------------------------------------------
-- /guildpins (and /dui guildpins): who is on the map.
------------------------------------------------------------------------
function ns.List()
    local Look = ns.Look
    local C = Look.Colors()
    local keys = {}
    for key in pairs(members) do keys[#keys + 1] = key end
    table.sort(keys)
    ns.Print(string.format(L["%d guildmate(s) sharing their location."], #keys))
    for _, key in ipairs(keys) do
        local m = members[key]
        local info = C_Map.GetMapInfo(m.mapID)
        print(string.format("  %s%s|r %s%s (%.0f, %.0f)|r", Look.Hex(C.VALUE), m.name, Look.Hex(C.LABEL),
            info and info.name or "?", m.x * 100, m.y * 100))
    end
    if ns.Get("zones") then
        local groups, unmatched = ns.RosterByZone()
        local count = 0
        for _, g in pairs(groups) do count = count + #g.list end
        print("  " .. Look.Hex(C.LABEL) .. string.format(L["%d more online, shown by zone only."], count) .. "|r")
        if #unmatched > 0 then
            print("  " .. Look.Hex(C.OFF) .. string.format(L["%d online in places with no map marker."], #unmatched) .. "|r")
        end
    end
    local why = holdReason()
    if why then
        local WHY = {
            off = L["You are not sharing your own location."],
            instance = L["Your location is not shared inside instances."],
            afk = L["Your location is not shared while you are AFK."],
            pvp = L["Your location is not shared while you are flagged for PvP."],
        }
        print("  " .. Look.Hex(C.WARN) .. WHY[why] .. "|r")
    end
end

local function slash(msg)
    local word = (msg or ""):lower():match("^%s*(%S*)")
    if word == "test" then
        if ns.API then
            ns.Print(L["use /dui test and tick \"Guild Pins samples\"."])
        else
            ns.testMode = not ns.testMode
            ns.Print(ns.testMode and L["sample pins on."] or L["sample pins off."])
            ns.Settings(true)
            ns.Refresh()
        end
    elseif word == "options" or word == "config" then
        ns.OpenOptions()
    elseif word == "" or word == "list" then
        ns.List()
    else
        ns.Print("/guildpins [list | test | options]")
    end
end

SLASH_GUILDPINS1 = "/guildpins"
SLASH_GUILDPINS2 = "/gpins"
SlashCmdList.GUILDPINS = function(msg) try(slash, msg) end

-- Options.lua replaces this.
function ns.OpenOptions() end

------------------------------------------------------------------------
-- Start-up. With Daylight UI it runs from the module's OnEnable, so the
-- plugin switch in General > Plugins (which takes a reload) keeps it from
-- starting; without Daylight UI, at login.
------------------------------------------------------------------------
local started = false
function ns.Start()
    if started then return end
    -- The player's name and realm are only known after login.
    if not IsLoggedIn() then
        local wait = CreateFrame("Frame")
        wait:RegisterEvent("PLAYER_LOGIN")
        wait:SetScript("OnEvent", function(self)
            self:UnregisterAllEvents()
            try(ns.Start)
        end)
        return
    end
    started = true

    myRealm = GetNormalizedRealmName() or ""
    myFullName = UnitName("player") .. "-" .. myRealm

    C_ChatInfo.RegisterAddonMessagePrefix(ns.PREFIX)

    local events = CreateFrame("Frame")
    events:RegisterEvent("CHAT_MSG_ADDON")
    events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_LEVEL_UP")
    events:RegisterEvent("PLAYER_DEAD")        -- dead, ghost and alive again go out at once
    events:RegisterEvent("PLAYER_ALIVE")
    events:RegisterEvent("PLAYER_UNGHOST")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    events:RegisterEvent("GUILD_ROSTER_UPDATE")
    events:RegisterEvent("PLAYER_LOGOUT")
    events:RegisterUnitEvent("PLAYER_FLAGS_CHANGED", "player")   -- AFK on and off
    events:RegisterUnitEvent("UNIT_FACTION", "player")           -- PvP flag on and off
    events:SetScript("OnEvent", function(_, event, ...)
        if event == "CHAT_MSG_ADDON" then
            try(onMessage, ...)
        elseif event == "GROUP_ROSTER_UPDATE" then
            groupChanged()
            ns.RosterChanged()
        elseif event == "GUILD_ROSTER_UPDATE" then
            ns.RosterChanged()
        elseif event == "PLAYER_LOGOUT" then
            sendLeave()
        else
            -- New zone, a loading screen, a new level, dying or coming back:
            -- tell the guild now.
            tickSoon()
        end
    end)

    if ns.StartMap then try(ns.StartMap) end
    if ns.StartMinimap then try(ns.StartMinimap) end
    if ns.OnStarted then try(ns.OnStarted) end

    -- Once per account: say that the location goes to the guild, and how to stop it.
    if db and not db.noticed then
        db.noticed = true
        if ns.Get("share") then
            ns.Print(L["your map position is shared with your guild while you play (not in dungeons, raids or while AFK)."]
                .. " " .. string.format(L["%s to turn it off."], "|cffffffff/gpins options|r"))
        end
    end
    startTicker()
    C_Timer.NewTicker(15, function() try(sweep) end)
    C_Timer.After(3, function()
        try(tick, true)
        if IsInGuild() then sendHello() end
    end)
end

-- Our saved variable, and the start without Daylight UI.
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" and name == ADDON then
        GuildPinsDB = type(GuildPinsDB) == "table" and GuildPinsDB or {}
        db = GuildPinsDB
        if ns.OnDBReady then try(ns.OnDBReady) end
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterAllEvents()
        if not ns.API then try(ns.Start) end
    end
end)
