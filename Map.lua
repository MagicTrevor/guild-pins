-- Guild Pins: what goes on the world map.
--   Dots     guildmates who run Guild Pins, at their exact spot (any map).
--   Markers  the others, one count badge per zone (continent and world maps).
--   Banner   the others in the zone on show, in the map's corner (zone maps).

local _, ns = ...
local Look = ns.Look
local L = ns.L
local try = ns.try

local TEMPLATE      = "GuildPinsPinTemplate"
local ZONE_TEMPLATE = "GuildPinsZonePinTemplate"
local TEMPLATES     = { TEMPLATE, ZONE_TEMPLATE }
local TOOLTIP_MAX   = 20

local Provider   -- the world map data provider, once the map is loaded
local banner     -- the zone map banner, made on first use
local placeBanner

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
-- A name in its class color, as a color code in the text itself: a line's
-- color can be changed afterwards by tooltip skins, the code can't.
local function classed(name, r, g, b)
    return string.format("|cff%02x%02x%02x%s|r", r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5, name)
end

-- A level colored by how it compares with mine, the way the game colors
-- quest and creature levels: red above me, yellow near, green and gray below.
local function leveled(level)
    if not level then return "" end
    local color = GetQuestDifficultyColor and GetQuestDifficultyColor(level)
    if not color then return tostring(level) end
    return string.format("|cff%02x%02x%02x%d|r", color.r * 255 + 0.5, color.g * 255 + 0.5, color.b * 255 + 0.5, level)
end

local function zoneTooltip(owner, g)
    local C = Look.Colors()

    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local title = g.title
    if not title then
        local info = C_Map.GetMapInfo(g.mapID)
        title = info and info.name or UNKNOWN
    end
    GameTooltip:AddDoubleLine(title, string.format(L["%d online"], #g.list),
        C.VALUE[1], C.VALUE[2], C.VALUE[3], C.LABEL[1], C.LABEL[2], C.LABEL[3])

    for i, p in ipairs(g.list) do
        if i > TOOLTIP_MAX then
            GameTooltip:AddLine(string.format(L["+%d more"], #g.list - TOOLTIP_MAX), C.OFF[1], C.OFF[2], C.OFF[3])
            break
        end
        local r, gg, b = Look.ClassColor(p.class)
        -- A dungeon goes on the right, dimmed, before the level.
        local right = leveled(p.level)
        if p.sub then right = Look.Hex(C.OFF) .. p.sub .. "|r  " .. right end
        GameTooltip:AddDoubleLine(classed(p.name, r, gg, b), right, r, gg, b, C.LABEL[1], C.LABEL[2], C.LABEL[3])
    end
    if g.sample then
        GameTooltip:AddLine(L["Sample"], C.OFF[1], C.OFF[2], C.OFF[3])
    else
        -- Guildmates in places the zone list doesn't know (no map spot).
        local _, elsewhere = ns.RosterByZone()
        if #elsewhere > 0 then
            local names = {}
            for i = 1, math.min(#elsewhere, 5) do
                local p = elsewhere[i]
                local r, gg, b = Look.ClassColor(p.class)
                names[i] = Look.Hex({ r, gg, b }) .. p.name .. "|r (" .. p.sub .. ")"
            end
            if #elsewhere > 5 then names[#names + 1] = string.format(L["+%d more"], #elsewhere - 5) end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format(L["Also online: %s"], table.concat(names, ", ")),
                C.OFF[1], C.OFF[2], C.OFF[3], true)
        end
    end
    GameTooltip:Show()
end

------------------------------------------------------------------------
-- What a click on a dot does: left whispers, right opens a small menu.
-- On a stack of dots, either click opens the menu, one entry per guildmate.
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

-- The actions for one guildmate, under a menu entry (the menu itself or a
-- guildmate's submenu).
local function addActions(entry, m)
    entry:CreateButton(WHISPER or L["Whisper"], function() whisper(m) end)
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        entry:CreateButton(INVITE or L["Invite"], function() C_PartyInfo.InviteUnit(m.full) end)
    end
    if canWaypoint(m) then
        entry:CreateButton(L["Set map pin here"], function() setWaypoint(m) end)
    end
end

local function real(list)
    local out = {}
    for _, m in ipairs(list) do
        if not m.sample and m.full then out[#out + 1] = m end
    end
    return out
end

local function dotMenu(owner, list)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        if #list == 1 then
            root:CreateTitle(list[1].name)
            addActions(root, list[1])
        else
            for _, m in ipairs(list) do addActions(root:CreateButton(m.name), m) end
        end
    end)
end

-- list: the guildmates under the click (one dot, or a stack).
function ns.DotClick(owner, list, button)
    list = real(list)
    if #list == 0 then return end
    if button == "RightButton" or #list > 1 then
        dotMenu(owner, list)
    else
        whisper(list[1])
    end
end

-- "now", "40s ago" or "Sample".
local function heard(m)
    if m.sample then return L["Sample"] end
    local ago = math.floor(GetTime() - m.seen)
    return ago < 10 and L["now"] or string.format(L["%ds ago"], ago)
end

local DEAD_COLOR = { 0.45, 0.45, 0.45 }

-- The tooltip for one dot or a stack of them.
function ns.DotTooltip(owner, list, extra)
    local C = Look.Colors()
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if #list == 1 then
        local m = list[1]
        local r, g, b = Look.ClassColor(m.class)
        GameTooltip:AddDoubleLine(classed(m.name, r, g, b), leveled(m.level),
            r, g, b, C.LABEL[1], C.LABEL[2], C.LABEL[3])
        local info = C_Map.GetMapInfo(m.mapID)
        local where = info and info.name or UNKNOWN
        if extra then where = extra end
        GameTooltip:AddDoubleLine(where, heard(m), C.TEXT[1], C.TEXT[2], C.TEXT[3], C.OFF[1], C.OFF[2], C.OFF[3])
        if m.dead then GameTooltip:AddLine(DEAD or L["Dead"], C.BAD[1], C.BAD[2], C.BAD[3]) end
        if m.source and m.source ~= ns.Sources.native then
            GameTooltip:AddLine(string.format(L["Seen through %s"], m.source.name), C.OFF[1], C.OFF[2], C.OFF[3])
        end
        if not m.sample then
            GameTooltip:AddLine(L["Click: whisper.  Right-click: menu."], C.OFF[1], C.OFF[2], C.OFF[3])
        end
    else
        GameTooltip:AddLine(string.format(L["%d guildmates here"], #list), C.VALUE[1], C.VALUE[2], C.VALUE[3])
        for _, m in ipairs(list) do
            local r, g, b = Look.ClassColor(m.class)
            local right = leveled(m.level)
            if m.dead then right = Look.Hex(C.BAD) .. (DEAD or L["Dead"]) .. "|r  " .. right end
            GameTooltip:AddDoubleLine(classed(m.name, r, g, b), right, r, g, b, C.LABEL[1], C.LABEL[2], C.LABEL[3])
        end
        if #real(list) > 0 then
            GameTooltip:AddLine(L["Click: menu."], C.OFF[1], C.OFF[2], C.OFF[3])
        end
    end
    GameTooltip:Show()
end

-- A dot's color: the class color of its guildmate, gray for the dead.
-- Otherwise the accent color, when the player picked one color for all.
function ns.DotColor(m)
    if m.dead then return DEAD_COLOR[1], DEAD_COLOR[2], DEAD_COLOR[3] end
    if ns.Style().color == "accent" then return Look.Accent() end
    return Look.ClassColor(m.class)
end

------------------------------------------------------------------------
-- Dot: a round dot in the guildmate's class color, with a dark edge that
-- turns the accent color on hover. Dots that would overlap become one
-- stack: a bigger dot with the count in it (in the color of the highest
-- level guildmate in it).
--
-- Pin methods are mixed onto MapCanvasPinMixin in StartMap(), once the
-- game's map code is loaded. The map canvas calls OnLoad itself, and calls
-- OnMouseEnter/OnMouseLeave for pins with mouse motion (Pins.xml).
------------------------------------------------------------------------
local Pin = {}

function Pin:OnLoad()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_GROUP_MEMBER")
    self:SetScalingLimits(1, 1.0, 1.3)

    -- The dot and its count sit in "body", which Snap() keeps on whole pixels.
    self.body = CreateFrame("Frame", nil, self)
    self.look = Look.Dot(self.body)

    self.count = Look.Count(self.body)

    self.label = Look.Text(self, "tiny", "CENTER")
    self.label:SetPoint("BOTTOM", self, "TOP", 0, 2)
end

-- Dots fade once news gets old: full until halfway to going away, then
-- down to 35% (Logic.Freshness).
local function freshness(m)
    if m.sample or not ns.Style().fade then return 1 end
    return ns.Logic.Freshness(GetTime() - m.seen, m.source and m.source.stale)
end
ns.Freshness = freshness

function Pin:Paint()
    local list = self.list
    local top = list[1]
    local n = #list
    local size = n > 1 and opt.size + 4 or opt.size
    self:SetSize(size, size)
    self.body:SetSize(size, size)

    -- A stack is as fresh as its freshest guildmate.
    local alpha = 0
    for _, m in ipairs(list) do alpha = math.max(alpha, freshness(m)) end
    local s = ns.Style()
    self:SetAlpha(self.hover and 1 or alpha * s.alpha)
    local r, g, b = ns.DotColor(top)
    self.look:Paint(size, r, g, b, s, self.hover)

    local C = Look.Colors()
    if self.font ~= opt.font then   -- pins are pooled: set fonts only when the font changed
        self.font = opt.font
        Look.Refont(self.label)
    end
    if n > 1 then
        local text = n > 9 and "9+" or tostring(n)
        self.count:Set(text, size * (#text > 1 and 0.42 or 0.5), C.VALUE[1], C.VALUE[2], C.VALUE[3])
    else
        self.count:Hide()
    end

    local shown = opt.names or self.hover
    self.label:SetShown(shown)
    if shown then
        self.label:SetText(n > 1 and (top.name .. " +" .. (n - 1)) or top.name)
        self.label:SetTextColor(C.VALUE[1], C.VALUE[2], C.VALUE[3])
    end
end

function Pin:Snap()
    Look.Snap(self.body, "CENTER", self, "CENTER")
end

function Pin:OnAcquired(list, x, y)
    self.list = list
    self.hover = false
    self:SetPosition(x, y)
    self:Paint()
    self:Snap()
end

function Pin:OnMouseEnter()
    self.hover = true
    self:Paint()
    ns.DotTooltip(self, self.list)
end

function Pin:OnMouseLeave()
    self.hover = false
    self:Paint()
    GameTooltip:Hide()
end

function Pin:OnMouseClickAction(button)
    ns.DotClick(self, self.list, button)
end

------------------------------------------------------------------------
-- Zone marker: a count badge on a zone, on continent and world maps.
-- It grows a little with the count, so busy zones stand out without labels.
------------------------------------------------------------------------
local ZonePin = {}

local function badgeSize(count)
    return ns.Logic.BadgeSize(opt.size, count)
end

function ZonePin:OnLoad()
    -- Just under the dots, so a guildmate standing at a zone's middle stays visible.
    self:UseFrameLevelType("PIN_FRAME_LEVEL_VEHICLE_BELOW_GROUP_MEMBER")
    self:SetScalingLimits(1, 1.0, 1.3)
    self.badge = Look.Badge(self)
end

function ZonePin:Snap()
    Look.Snap(self.badge, "CENTER", self, "CENTER")
end

-- A little see-through, so a zone name under it stays readable; solid on hover.
local BADGE_ALPHA = 0.8

function ZonePin:Paint()
    local n = #self.group.list
    local size = badgeSize(n)
    self:SetSize(size, size)
    self:SetAlpha(self.hover and 1 or BADGE_ALPHA)
    self.badge:Paint(n, size, self.hover)
end

function ZonePin:OnAcquired(group, x, y)
    self.group = group
    self.hover = false
    self:SetPosition(x, y)
    self:Paint()
    self:Snap()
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
        self.text:SetText(n == 1 and L["guildmate in this zone"] or L["guildmates in this zone"])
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

-- A frame's box in screen pixels, or nil before it has one.
local function box(f)
    local l, b, w, h = f:GetRect()
    if not l then return end
    local s = f:GetEffectiveScale()
    return l * s, b * s, (l + w) * s, (b + h) * s
end

-- The game's own buttons and panels on the map (the quest log toggle, the
-- coordinates, the floor menu, the tracking buttons), as the map lists them.
-- Read only: nothing of theirs is touched.
local function mapButtons()
    return WorldMapFrame.overlayFrames or {}
end

-- Puts the banner in the corner the player picked, then slides it along
-- the map's edge (up from a bottom corner, down from a top one) past any of
-- the game's own buttons that it would cover there.
local INSET = 10
placeBanner = function()
    local corner = ns.Get("notePos")
    local container = WorldMapFrame:GetCanvasContainer()
    local x = corner:find("LEFT") and INSET or -INSET
    local fromBottom = corner:find("BOTTOM") ~= nil
    local y = INSET
    local scale = banner:GetEffectiveScale()
    local _, cb, _, ct = box(container)
    local tall = cb and (ct - cb) / 3 or math.huge   -- bigger frames are panels, not buttons
    for _ = 1, 6 do
        banner:ClearAllPoints()
        banner:SetPoint(corner, container, corner, x, fromBottom and y or -y)
        local l, b, r, t = box(banner)
        if not l then return end
        local blocker
        for _, f in ipairs(mapButtons()) do
            if f ~= banner and f:IsVisible() then
                local fl, fb, fr, ft = box(f)
                if fl and ft - fb < tall and fl < r and fr > l and fb < t and ft > b then
                    blocker = { fb, ft }
                    break
                end
            end
        end
        if not blocker then return end
        -- Past the button, with a small gap.
        local shift = fromBottom and (blocker[2] - b) or (t - blocker[1])
        y = y + shift / scale + 4
    end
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
    placeBanner()
    Look.Snap(banner.badge, "LEFT", banner, "LEFT", BANNER_PAD, 0)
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

-- One group for several zones' badges that would overlap. Each guildmate's
-- zone goes on the right of their tooltip line. The roster's own tables
-- are shared with its cache, so this makes new rows.
local function mergeGroups(stack)
    local names, list = {}, {}
    for i, p in ipairs(stack) do
        local info = C_Map.GetMapInfo(p.g.mapID)
        local zone = info and info.name or UNKNOWN
        names[i] = zone
        for _, row in ipairs(p.g.list) do
            list[#list + 1] = { name = row.name, level = row.level, class = row.class, sub = row.sub or zone }
        end
    end
    table.sort(list, ns.ByLevel)
    return { mapID = stack[1].g.mapID, title = table.concat(names, ", "), list = list,
        sample = stack[1].g.sample }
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

-- Spots for one redraw, kept between redraws so a redraw makes few tables.
local pool = { dots = {}, badges = {} }
local function spot(list, i)
    local p = list[i]
    if not p then
        p = {}
        list[i] = p
    end
    return p
end
local function trim(list, n)
    for i = n + 1, #list do list[i] = nil end
end

-- Sort orders, made once.
local function byLevel(a, b) return ns.ByLevel(a.m, b.m) end
local function byCount(a, b)
    if #a.g.list ~= #b.g.list then return #a.g.list > #b.g.list end
    return a.g.mapID < b.g.mapID
end

local function refreshAll(self)
    self:RemoveAllData()
    local map = self:GetMap()
    local mapID = map:GetMapID()
    local info = mapID and C_Map.GetMapInfo(mapID)
    if not (info and ns.Get("show")) then showBanner(nil) return end
    readOptions()

    -- Exact dots. The game already draws group members.
    -- Dots that would overlap at this zoom become one stack.
    local canvas = map:GetCanvas()
    local zoom = map:GetCanvasScale() or 1
    local wide, high = canvas:GetWidth() * zoom, canvas:GetHeight() * zoom
    local points, n = pool.dots, 0
    local function add(m)
        local x, y = project(m, mapID)
        if x then
            n = n + 1
            local p = spot(points, n)
            p.sx, p.sy, p.x, p.y, p.m = x * wide, y * high, x, y, m
        end
    end
    for _, m in pairs(ns.members) do
        if not ns.InMyGroup(m.name) then add(m) end
    end
    if ns.TestShown() then
        for _, m in ipairs(ns.SampleDots()) do add(m) end
    end
    trim(points, n)
    -- Highest level first, so each stack is drawn in its top guildmate's color.
    table.sort(points, byLevel)
    for _, stack in ipairs(ns.Logic.Stack(points, opt.size * 1.15)) do
        local list, sx, sy = {}, 0, 0
        for i, p in ipairs(stack) do
            list[i] = p.m
            sx, sy = sx + p.x, sy + p.y
        end
        map:AcquirePin(TEMPLATE, list, sx / #stack, sy / #stack)
    end

    if not ns.Get("zones") then showBanner(nil) return end
    local groups = zoneGroups()

    if info.mapType < Enum.UIMapType.Zone then
        showBanner(nil)
        -- Badges of small zones side by side would overlap: those merge into
        -- one badge, on the busiest zone's spot, that counts them all.
        local badges, count = pool.badges, 0
        for zoneID, g in pairs(groups) do
            local x, y = zoneSpot(zoneID, mapID)
            if x then
                count = count + 1
                local p = spot(badges, count)
                p.sx, p.sy, p.x, p.y, p.g = x * wide, y * high, x, y, g
            end
        end
        trim(badges, count)
        table.sort(badges, byCount)
        for _, stack in ipairs(ns.Logic.Stack(badges, badgeSize(1) + 2)) do
            local first = stack[1]
            local g = first.g
            if #stack > 1 then
                g = mergeGroups(stack)
            end
            map:AcquirePin(ZONE_TEMPLATE, g, first.x, first.y)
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

    GuildPinsPinMixin = CreateFromMixins(MapCanvasPinMixin, Pin)
    GuildPinsZonePinMixin = CreateFromMixins(MapCanvasPinMixin, ZonePin)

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

    -- Zooming changes which dots overlap.
    -- Panning and zooming move the pins by fractions of a pixel: snap again.
    local function snapAll(map)
        for _, template in ipairs(TEMPLATES) do
            for pin in map:EnumeratePinsByTemplate(template) do pin:Snap() end
        end
    end

    function Provider:OnCanvasPanChanged()
        try(snapAll, self:GetMap())
    end

    function Provider:OnCanvasScaleChanged()
        try(snapAll, self:GetMap())
        ns.Refresh()
    end

    WorldMapFrame:AddDataProvider(Provider)
    return true
end
