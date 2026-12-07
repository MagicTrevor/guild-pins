-- Guild Pins: what goes on the world map.
--   Dots     guildmates who run Guild Pins, at their exact spot (any map).
--   Markers  the others, one count badge per zone (continent and world maps).
--   Banner   the others in the zone on show, in the map's corner (zone maps).

local _, ns = ...
local Look = ns.Look
local try = ns.try

local TEMPLATE      = "DaylightUIGuildPinsPinTemplate"
local ZONE_TEMPLATE = "DaylightUIGuildPinsZonePinTemplate"
local TOOLTIP_MAX   = 20

local Provider   -- the world map data provider, once the map is loaded
local banner     -- the zone map banner, made on first use

------------------------------------------------------------------------
-- Redraw, at most twice a second, and only while the map is open. With
-- the map closed nothing is queued: the map redraws everything on show.
-- With many guildmates sharing, redraws are spaced further apart (up to
-- one every 1.5 seconds at 60 or more).
------------------------------------------------------------------------
local refreshQueued = false
function ns.Refresh()
    if refreshQueued or not (Provider and WorldMapFrame:IsShown()) then return end
    refreshQueued = true
    C_Timer.After(0.5 + math.min(1, ns.MemberCount() / 60), function()
        refreshQueued = false
        if Provider and Provider:GetMap() and WorldMapFrame:IsShown() then
            try(Provider.RefreshAllData, Provider)
        end
    end)
end

------------------------------------------------------------------------
-- Sample guildmates for test mode.
------------------------------------------------------------------------
local SAMPLES = {
    { name = "Brightmane",   class = "PALADIN", level = 42, dx =  0.03, dy = -0.02 },
    { name = "Quillfeather", class = "MAGE",    level = 38, dx = -0.04, dy =  0.01 },
    { name = "Stonejaw",     class = "WARRIOR", level = 60, dx =  0.01, dy =  0.05 },
}
local SAMPLE_ZONE = {   -- in tooltip order, like the roster's lists
    { name = "Thistlewick", level = 31, class = "DRUID" },
    { name = "Emberglow",   level = 27, class = "WARLOCK" },
}

function ns.SampleDots()
    local mapID, x, y = ns.MyPosition()
    if not mapID then return {} end
    local list = {}
    for i, s in ipairs(SAMPLES) do
        local sx, sy = x + s.dx, y + s.dy
        local cont, world = ns.ToWorld(mapID, sx, sy)
        list[i] = {
            name = s.name, class = s.class, level = s.level, mapID = mapID,
            x = sx, y = sy, cont = cont, world = world, seen = GetTime(), sample = true, stamp = 0,
        }
    end
    return list
end

------------------------------------------------------------------------
-- Settings the pins read, taken once per redraw instead of once per pin.
------------------------------------------------------------------------
local opt = { size = 14, names = false }

local function readOptions()
    local size = ns.Get("size")
    opt.size  = size - size % 2   -- even, so the dot's middle lines up with the edge's
    opt.names = ns.Get("names")
    opt.font  = Look.Font()
end

------------------------------------------------------------------------
-- The tooltip for a zone's group, shared by the markers and the banner.
-- The lists come sorted (ns.ByLevel).
------------------------------------------------------------------------
local function zoneTooltip(owner, g)
    local C = Look.Colors()

    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local info = C_Map.GetMapInfo(g.mapID)
    GameTooltip:AddDoubleLine(info and info.name or UNKNOWN, #g.list .. " online",
        C.VALUE[1], C.VALUE[2], C.VALUE[3], C.LABEL[1], C.LABEL[2], C.LABEL[3])

    for i, p in ipairs(g.list) do
        if i > TOOLTIP_MAX then
            GameTooltip:AddLine("+" .. (#g.list - TOOLTIP_MAX) .. " more", C.OFF[1], C.OFF[2], C.OFF[3])
            break
        end
        local r, gg, b = Look.ClassColor(p.class)
        -- A dungeon goes on the right, dimmed, before the level.
        local right = p.level and tostring(p.level) or ""
        if p.sub then right = Look.Hex(C.OFF) .. p.sub .. "|r  " .. right end
        GameTooltip:AddDoubleLine(p.name, right, r, gg, b, C.LABEL[1], C.LABEL[2], C.LABEL[3])
    end
    if g.sample then
        GameTooltip:AddLine("Sample", C.OFF[1], C.OFF[2], C.OFF[3])
    else
        -- Guildmates in places the zone list doesn't know (no map spot).
        local _, elsewhere = ns.RosterByZone()
        if #elsewhere > 0 then
            local names = {}
            for i = 1, math.min(#elsewhere, 5) do
                local p = elsewhere[i]
                names[i] = p.name .. " (" .. p.sub .. ")"
            end
            if #elsewhere > 5 then names[#names + 1] = "+" .. (#elsewhere - 5) .. " more" end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Also online: " .. table.concat(names, ", "), C.OFF[1], C.OFF[2], C.OFF[3], true)
        end
    end
    GameTooltip:Show()
end

------------------------------------------------------------------------
-- What a click on a dot does: left whispers, right opens a small menu.
------------------------------------------------------------------------
local function whisper(m)
    if ChatFrameUtil and ChatFrameUtil.SendTell then
        ChatFrameUtil.SendTell(m.full)
    elseif ChatFrame_SendTell then
        ChatFrame_SendTell(m.full)
    end
end

local function canWaypoint(m)
    return C_Map.SetUserWaypoint and UiMapPoint and C_Map.CanSetUserWaypointOnMap
        and C_Map.CanSetUserWaypointOnMap(m.mapID)
end

local function setWaypoint(m)
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(m.mapID, m.x, m.y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
end

local function dotMenu(owner, m)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(m.name)
        root:CreateButton(WHISPER or "Whisper", function() whisper(m) end)
        if C_PartyInfo and C_PartyInfo.InviteUnit then
            root:CreateButton(INVITE or "Invite", function() C_PartyInfo.InviteUnit(m.full) end)
        end
        if canWaypoint(m) then
            root:CreateButton("Set map pin here", function() setWaypoint(m) end)
        end
    end)
end
ns.DotClick = function(owner, m, button)
    if m.sample or not m.full then return end
    if button == "RightButton" then
        dotMenu(owner, m)
    else
        whisper(m)
    end
end


------------------------------------------------------------------------
-- Dot: a round dot in the guildmate's class color, with a dark edge that
-- turns the accent color on hover.
--
-- Pin methods are mixed onto MapCanvasPinMixin in StartMap(), once the
-- game's map code is loaded. The map canvas calls OnLoad itself, and calls
-- OnMouseEnter/OnMouseLeave for pins with mouse motion (Pins.xml).
------------------------------------------------------------------------
local Pin = {}

function Pin:OnLoad()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_GROUP_MEMBER")
    self:SetScalingLimits(1, 1.0, 1.3)

    self.edge = self:CreateTexture(nil, "BACKGROUND")
    self.edge:SetAllPoints()
    Look.Round(self, self.edge)

    self.dot = self:CreateTexture(nil, "ARTWORK")
    self.dot:SetPoint("TOPLEFT", 2, -2)
    self.dot:SetPoint("BOTTOMRIGHT", -2, 2)
    Look.Round(self, self.dot)

    self.label = Look.Text(self, "tiny", "CENTER")
    self.label:SetPoint("BOTTOM", self, "TOP", 0, 2)
end

-- Dots fade once news gets old: full until 45 seconds, then down to 35%
-- when they go away (90 seconds).
local function freshness(m)
    if m.sample then return 1 end
    local age = GetTime() - m.seen
    if age <= 45 then return 1 end
    return math.max(0.35, 1 - (age - 45) / 45 * 0.65)
end
ns.Freshness = freshness

function Pin:Paint()
    local m = self.member
    self:SetSize(opt.size, opt.size)
    self:SetAlpha(self.hover and 1 or freshness(m))

    if self.hover then
        local r, g, b = Look.Accent()
        self.edge:SetColorTexture(r, g, b, 1)
    else
        self.edge:SetColorTexture(0, 0, 0, 0.85)
    end
    self.dot:SetColorTexture(Look.ClassColor(m.class))

    local shown = opt.names or self.hover
    self.label:SetShown(shown)
    if shown then
        if self.font ~= opt.font then   -- pins are pooled: set the font only when it changed
            self.font = opt.font
            Look.Refont(self.label)
        end
        local C = Look.Colors()
        self.label:SetText(m.name)
        self.label:SetTextColor(C.VALUE[1], C.VALUE[2], C.VALUE[3])
    end
end

function Pin:OnAcquired(member, x, y)
    self.member = member
    self.hover = false
    self:SetPosition(x, y)
    self:Paint()
end

function Pin:OnMouseEnter()
    self.hover = true
    self:Paint()

    local m, C = self.member, Look.Colors()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local r, g, b = Look.ClassColor(m.class)
    GameTooltip:AddDoubleLine(m.name, m.level and m.level > 0 and tostring(m.level) or "",
        r, g, b, C.LABEL[1], C.LABEL[2], C.LABEL[3])

    local info = C_Map.GetMapInfo(m.mapID)
    local where = info and info.name or UNKNOWN
    local when
    if m.sample then
        when = "Sample"
    else
        local ago = math.floor(GetTime() - m.seen)
        when = ago < 10 and "now" or (ago .. "s ago")
    end
    GameTooltip:AddDoubleLine(where, when, C.TEXT[1], C.TEXT[2], C.TEXT[3], C.OFF[1], C.OFF[2], C.OFF[3])
    if not m.sample then
        GameTooltip:AddLine("Click: whisper.  Right-click: menu.", C.OFF[1], C.OFF[2], C.OFF[3])
    end
    GameTooltip:Show()
end

function Pin:OnMouseClickAction(button)
    ns.DotClick(self, self.member, button)
end

function Pin:OnMouseLeave()
    self.hover = false
    self:Paint()
    GameTooltip:Hide()
end

------------------------------------------------------------------------
-- Zone marker: a count badge on a zone, on continent and world maps.
-- It grows a little with the count, so busy zones stand out without labels.
------------------------------------------------------------------------
local ZonePin = {}

-- Diameter for a count: the dot size plus 6, then a step up at 3, 6 and 10.
local function badgeSize(count)
    local size = opt.size + 6
    if count >= 10 then size = size + 6
    elseif count >= 6 then size = size + 4
    elseif count >= 3 then size = size + 2 end
    return size - size % 2   -- even, so the middle falls between two pixels on both axes
end

function ZonePin:OnLoad()
    -- Just under the dots, so a guildmate standing at a zone's middle stays visible.
    self:UseFrameLevelType("PIN_FRAME_LEVEL_VEHICLE_BELOW_GROUP_MEMBER")
    self:SetScalingLimits(1, 1.0, 1.3)
    self.badge = Look.Badge(self)
    self.badge:SetPoint("CENTER")
end

function ZonePin:Paint()
    local n = #self.group.list
    local size = badgeSize(n)
    self:SetSize(size, size)
    self.badge:Paint(n, size, self.hover)
end

function ZonePin:OnAcquired(group, x, y)
    self.group = group
    self.hover = false
    self:SetPosition(x, y)
    self:Paint()
end

function ZonePin:OnMouseEnter()
    self.hover = true
    self:Paint()
    zoneTooltip(self, self.group)
end

function ZonePin:OnMouseLeave()
    self.hover = false
    self:Paint()
    GameTooltip:Hide()
end

-- Clicks do what a click on the map does: left zooms into the zone, right
-- goes up a level.
function ZonePin:OnMouseClickAction(button)
    local map = self:GetMap()
    if button == "RightButton" then
        map:NavigateToParentMap()
    elseif self.group.mapID then
        map:SetMapID(self.group.mapID)
    end
end

------------------------------------------------------------------------
-- Banner: on a zone map, the guildmates in that zone without exact spots.
-- A small plate in the map's bottom-left corner: the count badge and the
-- words "in this zone". Hover lists them.
------------------------------------------------------------------------
local BANNER_HEIGHT = 28
local BANNER_BADGE  = 20
local BANNER_PAD    = 6     -- left and right
local BANNER_GAP    = 7     -- badge to text

local function makeBanner()
    local container = WorldMapFrame:GetCanvasContainer()
    local f = CreateFrame("Frame", nil, container)
    f:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 10, 10)
    f:SetHeight(BANNER_HEIGHT)
    -- Above the canvas's topmost pin range. Our own frame: nothing of the
    -- game's is moved or changed.
    local levels = WorldMapFrame.GetPinFrameLevelsManager and WorldMapFrame:GetPinFrameLevelsManager()
    local top = levels and levels:GetValidFrameLevel("PIN_FRAME_LEVEL_TOPMOST", 9999)
    f:SetFrameLevel(math.min((top or container:GetFrameLevel() + 3000) + 1, 9000))
    f:SetMouseMotionEnabled(true)
    f:SetMouseClickEnabled(false)   -- clicks still reach the map

    f.badge = Look.Badge(f)
    f.badge:SetPoint("LEFT", BANNER_PAD, 0)
    f.text = Look.Text(f, "small", "LEFT")
    f.text:SetPoint("LEFT", f.badge, "RIGHT", BANNER_GAP, 0)

    f:SetScript("OnEnter", function(self)
        self.hover = true
        self:Paint()
        zoneTooltip(self, self.group)
    end)
    f:SetScript("OnLeave", function(self)
        self.hover = false
        self:Paint()
        GameTooltip:Hide()
    end)

    function f:Paint()
        local n = #self.group.list
        local C = Look.Colors()
        self.badge:Paint(n, BANNER_BADGE, self.hover)
        Look.Refont(self.text)
        self.text:SetText(n == 1 and "guildmate in this zone" or "guildmates in this zone")
        self.text:SetTextColor(C.LABEL[1], C.LABEL[2], C.LABEL[3])
        local width = math.ceil(BANNER_PAD + BANNER_BADGE + BANNER_GAP + self.text:GetStringWidth() + BANNER_PAD)
        if width ~= self.width then
            self.width = width
            self:SetWidth(width)
            Look.Plate(self)   -- Daylight UI's shell is laid out again after a resize
        end
    end

    f:Hide()
    return f
end

-- Shows the banner for a group, or hides it (nil or empty). A redraw while
-- the mouse is on it keeps the hover look and refreshes the tooltip.
local function showBanner(group)
    if not group or #group.list == 0 then
        if banner and banner:IsShown() then
            if banner.hover then GameTooltip:Hide() end
            banner.hover = false
            banner:Hide()
        end
        return
    end
    banner = banner or makeBanner()
    banner.group = group
    banner.width = nil       -- the font or look may have changed
    banner:Paint()
    banner:Show()
    if banner.hover then zoneTooltip(banner, group) end
end

------------------------------------------------------------------------
-- The world map data provider.
------------------------------------------------------------------------
-- Where a guildmate falls on the map now on show, or nil when off it.
local function project(m, mapID)
    if m.mapID == mapID then return m.x, m.y end
    if not (m.cont and m.world) then return end
    local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, m.cont, m.world, mapID)
    if not ok or not pos then return end
    local x, y = pos:GetXY()
    if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
end

-- The middle of a zone on the map now on show, or nil when it isn't on it.
-- Map shapes never change, so each answer is kept (false for "not on it").
local spots = {}   -- spots[mapID][zoneID] = { x, y } or false
local function zoneSpot(zoneID, mapID)
    local onMap = spots[mapID]
    if not onMap then
        onMap = {}
        spots[mapID] = onMap
    end
    local spot = onMap[zoneID]
    if spot == nil then
        spot = false
        local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, zoneID, mapID)
        if ok and minX then
            local x, y = (minX + maxX) / 2, (minY + maxY) / 2
            if x >= 0 and x <= 1 and y >= 0 and y <= 1 then spot = { x, y } end
        end
        onMap[zoneID] = spot
    end
    if spot then return spot[1], spot[2] end
end

-- The roster's zone groups, plus a sample group on my zone in test mode.
-- The roster's table is shared with its cache, so samples go in a copy.
local function zoneGroups()
    local groups = ns.RosterByZone()
    if ns.TestShown() then
        local zoneID = ns.MyZone()
        if zoneID and not groups[zoneID] then
            local copy = {}
            for k, v in pairs(groups) do copy[k] = v end
            copy[zoneID] = { mapID = zoneID, sample = true, list = SAMPLE_ZONE }
            groups = copy
        end
    end
    return groups
end

-- The group for the banner on a zone or dungeon map.
local function groupHere(groups, info)
    if info.mapType == Enum.UIMapType.Zone then
        return groups[info.mapID]
    end
    if info.mapType == Enum.UIMapType.Dungeon then
        local parent = groups[info.parentMapID]
        if not parent then return end
        if parent.sample then return parent end
        local list = {}
        for _, p in ipairs(parent.list) do
            if p.sub == info.name then list[#list + 1] = p end
        end
        return { mapID = info.mapID, list = list, sample = parent.sample }
    end
end

local function refreshAll(self)
    self:RemoveAllData()
    local map = self:GetMap()
    local mapID = map:GetMapID()
    local info = mapID and C_Map.GetMapInfo(mapID)
    if not (info and ns.Get("show")) then showBanner(nil) return end
    readOptions()

    -- Exact dots. The game already draws group members.
    for _, m in pairs(ns.members) do
        if not ns.InMyGroup(m.name) then
            local x, y = project(m, mapID)
            if x then map:AcquirePin(TEMPLATE, m, x, y) end
        end
    end
    if ns.TestShown() then
        for _, m in ipairs(ns.SampleDots()) do
            local x, y = project(m, mapID)
            if x then map:AcquirePin(TEMPLATE, m, x, y) end
        end
    end

    if not ns.Get("zones") then showBanner(nil) return end
    local groups = zoneGroups()

    if info.mapType < Enum.UIMapType.Zone then
        showBanner(nil)
        for zoneID, g in pairs(groups) do
            local x, y = zoneSpot(zoneID, mapID)
            if x then map:AcquirePin(ZONE_TEMPLATE, g, x, y) end
        end
    else
        showBanner(groupHere(groups, info))
    end
end

function ns.StartMap()
    if Provider then return true end
    if not (WorldMapFrame and WorldMapFrame.AddDataProvider and MapCanvasPinMixin
        and MapCanvasDataProviderMixin) then
        -- The map isn't loaded yet: try again when it is.
        local wait = CreateFrame("Frame")
        wait:RegisterEvent("ADDON_LOADED")
        wait:SetScript("OnEvent", function(self)
            if try(ns.StartMap) and Provider then self:UnregisterAllEvents() end
        end)
        return false
    end

    DaylightUIGuildPinsPinMixin = CreateFromMixins(MapCanvasPinMixin, Pin)
    DaylightUIGuildPinsZonePinMixin = CreateFromMixins(MapCanvasPinMixin, ZonePin)

    Provider = CreateFromMixins(MapCanvasDataProviderMixin)

    function Provider:RemoveAllData()
        self:GetMap():RemoveAllPinsByTemplate(TEMPLATE)
        self:GetMap():RemoveAllPinsByTemplate(ZONE_TEMPLATE)
        -- The banner is left to refreshAll, so a redraw keeps its hover.
    end

    function Provider:RefreshAllData()
        try(refreshAll, self)
    end

    -- The map opened: ask for a fresh roster (GUILD_ROSTER_UPDATE redraws).
    -- The map hands RefreshAllData no "from OnShow" flag in this client.
    function Provider:OnShow()
        ns.RequestRoster()
    end

    WorldMapFrame:AddDataProvider(Provider)
    return true
end
