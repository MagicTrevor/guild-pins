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

ns.PREFIX = ns.Sources.native.prefix   -- addon message prefix (Sources.lua)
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
    others    = true,     -- read other guild map addons' messages (Sources.lua)
    shareOpenMap = false, -- also send my position in OpenMap's format
}

------------------------------------------------------------------------
-- The dots' style, read from the settings at most once a second (the
-- minimap asks 20 times a second). "version" goes up when it changes.
------------------------------------------------------------------------
local style = { version = 0 } ---@type table<string, any>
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

---@param key string a key of ns.DEFAULTS
---@return any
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
--                  seen, cont, world, stamp, source }
-- "source" is the Sources.lua entry they were last heard through.
-- "key" (and "name") is ns.Key(sender), the name without its realm; "full"
-- is the sender as the game gave it. "stamp" goes up each time the position changes.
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
        local unitName = ns.Logic.FirstName(name)   -- unit names have no surname
        v = (UnitInParty(unitName) or UnitInRaid(unitName)) and true or false
        inGroup[name] = v
    end
    return v
end

local function groupChanged()
    wipe(inGroup)
end

-- A character's name as shown, without a realm: "First Surname" on
-- WoW Forever (Logic.lua). The roster often has no realm.
ns.Short = ns.Logic.ShortName

-- One form for every name, for matching addon senders with roster rows.
-- The realm is left out because the two sources don't agree on it; a
-- guild sharing a name between two connected realms is rare enough to accept.
ns.Key = ns.Short

-- My own messages come back to me, and I am in the roster: both are skipped.
-- "First Surname", from UnitName's two values; the first name alone also
-- counts, for a client that gives no surname.
local myName, myFirst
local function isMe(name)
    if not myFirst then return false end
    local short = ns.Short(name)
    return short == myName or short == myFirst
end
ns.IsMe = isMe

------------------------------------------------------------------------
-- Sending my position.
------------------------------------------------------------------------
local last = { mapID = nil, x = 0, y = 0, t = 0 }

-- True when the game took the message. A throttled or refused one is
-- retried on the next tick instead of waiting for the heartbeat.
local SUCCESS = Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success or 0
local function sendAs(prefix, text)
    if not IsInGuild() then return false end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, prefix, text, "GUILD")
    return ok and (result == nil or result == true or result == SUCCESS)
end
local function send(text) return sendAs(ns.PREFIX, text) end

-- Other addons' formats spoken as well (Sources.lua: a source with
-- "share"), each while its setting is on. spoken[source] = time of the
-- last position sent in it, or nil when its users have no dot of mine.
local spoken = {}

local function speakLeave(all)
    for source, _ in pairs(spoken) do
        if all or not ns.Get(source.share) then
            if sendAs(source.prefix, source.leave) then spoken[source] = nil end
        end
    end
end

local function speak(mapID, x, y, class, level, force)
    local now = GetTime()
    for _, source in ipairs(ns.Sources.list) do
        if source.share and ns.Get(source.share) then
            local t = spoken[source]
            if force or not t or now - t >= source.gap then
                if sendAs(source.prefix, source.format(mapID, x, y, class, level)) then
                    spoken[source] = now
                end
            end
        end
    end
    speakLeave(false)   -- a format just turned off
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
    speakLeave(true)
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
    local level = UnitLevel("player")
    local text = Logic.FormatPosition(mapID, x, y, class, level, ns.VERSION, { dead = dead })
    if send(text) then
        last.mapID, last.x, last.y, last.t, last.dead = mapID, x, y, now, dead
    end
    speak(mapID, x, y, class, level, force)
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
    local source = ns.Sources.byPrefix[prefix]
    if not source or not source.channels[channel] then return end
    if issecret(text) or issecret(sender) or not text or not sender then return end
    if isMe(sender) then return end
    if source.setting and not ns.Get(source.setting) then return end

    local key = ns.Key(sender)
    local kind, p = source.parse(text, parsed)
    if kind == "Q" then
        if source == ns.Sources.native then onHello() end
        return
    end
    local m = members[key]
    if kind == "L" then
        if m and m.source == source then
            members[key] = nil
            ns.RosterChanged()   -- they move back to the zone counts
        end
        return
    end
    if kind ~= "P" then return end    -- unknown or malformed: a later version's, or junk
    -- Only maps this client knows.
    if not C_Map.GetMapInfo(p.mapID) then return end

    local now = GetTime()
    -- Someone heard through Guild Pins itself (or another better source)
    -- isn't moved by a second addon's news while the first is fresh.
    if m and m.source ~= source and m.source.rank < source.rank
        and now - m.seen < m.source.stale then
        return
    end
    local mapID, x, y, class, level, version = p.mapID, p.x, p.y, p.class, p.level, p.version

    if not m then
        -- "full" is the sender as the game gave it, for whispers and invites.
        m = { name = key, full = sender, stamp = 0 }
        members[key] = m
        ns.RosterChanged()       -- they leave the zone counts
    end
    if source == ns.Sources.native and m.version ~= version then noteVersion(version) end
    local moved = m.source ~= source
    m.source = source
    m.seen, m.version = now, version
    -- A heartbeat from someone standing still changes nothing on the map.
    if not moved and m.mapID == mapID and m.x == x and m.y == y and m.class == class
        and m.level == level and m.dead == p.dead then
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
        if now - m.seen > m.source.stale then
            members[key] = nil
            removed = true
        end
    end
    if removed then ns.RosterChanged() end
    ns.Refresh()   -- older dots fade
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
    if key == "share" or key == "afk" or key == "pvp" or key == "shareOpenMap" then try(tick, true) end
    -- A source turned off: its dots go now, not when they go stale.
    local dropped = false
    for k, m in pairs(members) do
        if m.source.setting and not ns.Get(m.source.setting) then
            members[k] = nil
            dropped = true
        end
    end
    if dropped then ns.RosterChanged() end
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
        local via = m.source ~= ns.Sources.native and ("  " .. m.source.name) or ""
        print(string.format("  %s%s|r %s%s (%.0f, %.0f)|r%s", Look.Hex(C.VALUE), m.name, Look.Hex(C.LABEL),
            info and info.name or "?", m.x * 100, m.y * 100, via))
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

    local first, second = UnitName("player")
    myFirst = first
    myName = (second and second ~= "") and (first .. " " .. second) or first

    for _, source in ipairs(ns.Sources.list) do
        C_ChatInfo.RegisterAddonMessagePrefix(source.prefix)
    end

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
