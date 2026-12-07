-- Guild Pins: guildmates on the minimap.
-- Only guildmates who run Guild Pins (exact spots) show here; the roster's
-- zone counts stay on the world map. The dots are our own frames on the
-- Minimap: nothing of the game's minimap is hooked or changed.

local _, ns = ...
local Look = ns.Look
local try = ns.try
local issecret = ns.issecret

local FAST = 0.05   -- seconds between moves while there is something to draw
local SLOW = 0.5    -- seconds between checks while there is nothing

local pins = {}     -- our dot frames, reused
local driver        -- the frame whose OnUpdate moves the dots
local samples, samplesAt = nil, -math.huge

------------------------------------------------------------------------
-- A guildmate's spot on a map, without the 0..1 limit (a guildmate just
-- over a zone's border still shows), kept until they move or I change map.
------------------------------------------------------------------------
local function spotOn(m, mapID)
    if m.mapID == mapID then return m.x, m.y end
    local c = m.mm
    if c and c.mapID == mapID and c.stamp == m.stamp then return c.x, c.y end
    local x, y
    if m.cont and m.world then
        local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, m.cont, m.world, mapID)
        if ok and pos then x, y = pos:GetXY() end
    end
    m.mm = { mapID = mapID, stamp = m.stamp, x = x, y = y }
    return x, y
end

------------------------------------------------------------------------
-- The dots.
------------------------------------------------------------------------
local function onEnter(self)
    local m, C = self.member, Look.Colors()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local r, g, b = Look.ClassColor(m.class)
    GameTooltip:AddDoubleLine(m.name, m.level and tostring(m.level) or "", r, g, b,
        C.LABEL[1], C.LABEL[2], C.LABEL[3])
    local when = m.sample and "Sample" or (function()
        local ago = math.floor(GetTime() - m.seen)
        return ago < 10 and "now" or (ago .. "s ago")
    end)()
    GameTooltip:AddDoubleLine(string.format("%d yards", self.yards or 0), when,
        C.TEXT[1], C.TEXT[2], C.TEXT[3], C.OFF[1], C.OFF[2], C.OFF[3])
    GameTooltip:Show()
end

local function getPin(i)
    local p = pins[i]
    if p then return p end
    p = CreateFrame("Frame", nil, Minimap)
    p:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    p.edge = p:CreateTexture(nil, "BACKGROUND")
    p.edge:SetAllPoints()
    Look.Round(p, p.edge)
    p.dot = p:CreateTexture(nil, "ARTWORK")
    p.dot:SetPoint("TOPLEFT", 2, -2)
    p.dot:SetPoint("BOTTOMRIGHT", -2, 2)
    Look.Round(p, p.dot)
    p:SetMouseMotionEnabled(true)
    p:SetMouseClickEnabled(true)
    p:SetScript("OnEnter", function(self) try(onEnter, self) end)
    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p:SetScript("OnMouseUp", function(self, button)
        if self.member then try(ns.DotClick, self, self.member, button) end
    end)
    pins[i] = p
    return p
end

local function hideFrom(i)
    for j = i, #pins do
        local p = pins[j]
        if p:IsShown() then
            p:Hide()
            p.member = nil
        end
    end
end

------------------------------------------------------------------------
-- Placing them. Map positions run east (x) and south (y); the minimap's
-- offsets run right and up. A rotating minimap turns the world so the way
-- I face points up.
------------------------------------------------------------------------
local function update()
    if not (ns.Get("show") and ns.Get("minimap")) or IsInInstance() or not Minimap:IsVisible() then
        hideFrom(1)
        return false
    end

    local test = ns.TestShown()
    if not next(ns.members) and not test then hideFrom(1) return false end

    local mapID, px, py = ns.MyPosition()
    if not mapID then hideFrom(1) return false end
    local wide, high = C_Map.GetMapWorldSize(mapID)
    local radius = C_Minimap and C_Minimap.GetViewRadius and C_Minimap.GetViewRadius()
    if not (wide and high and wide > 0 and radius and radius > 0) then hideFrom(1) return false end

    local sin, cos = 0, 1
    if GetCVarBool("rotateMinimap") then
        local facing = GetPlayerFacing()
        if not facing or issecret(facing) then hideFrom(1) return false end
        sin, cos = math.sin(facing), math.cos(facing)
    end

    local half = Minimap:GetWidth() / 2
    local scale = half / radius
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    local round = shape == "ROUND"
    local size = ns.Get("size")
    size = math.max(8, size - 4)
    size = size - size % 2
    local limit = radius - (size / 2 + 1) / scale   -- keep the whole dot inside the map

    local n = 0
    local function place(m)
        if ns.InMyGroup(m.name) then return end
        local x, y = spotOn(m, mapID)
        if not x then return end
        local east, north = (x - px) * wide, (py - y) * high
        local right = east * cos + north * sin
        local up = -east * sin + north * cos
        local inside
        if round then
            inside = right * right + up * up <= limit * limit
        else
            inside = math.abs(right) <= limit and math.abs(up) <= limit
        end
        if not inside then return end

        n = n + 1
        local p = getPin(n)
        p.member = m
        p.yards = math.sqrt(east * east + north * north)
        p:ClearAllPoints()
        p:SetPoint("CENTER", Minimap, "CENTER", right * scale, up * scale)
        -- The look only changes with the guildmate, their class or the size.
        if p.size ~= size or p.class ~= m.class or not p.painted then
            p.size, p.class, p.painted = size, m.class, true
            p:SetSize(size, size)
            p.edge:SetColorTexture(0, 0, 0, 0.85)
            p.dot:SetColorTexture(Look.ClassColor(m.class))
        end
        p:SetAlpha(ns.Freshness(m))
        p:Show()
    end

    for _, m in pairs(ns.members) do place(m) end
    if test then
        -- Sample spots are next to me; worked out again each second.
        if not samples or GetTime() - samplesAt > 1 then
            samples, samplesAt = ns.SampleDots and ns.SampleDots() or {}, GetTime()
        end
        for _, m in ipairs(samples) do place(m) end
    end
    hideFrom(n + 1)
    return true
end

function ns.StartMinimap()
    if driver or not Minimap then return end
    driver = CreateFrame("Frame")
    local wait = 0
    local busy = false
    driver:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - elapsed
        if wait > 0 then return end
        local ok, result = try(update)
        busy = ok and result
        wait = busy and FAST or SLOW
    end)
end
