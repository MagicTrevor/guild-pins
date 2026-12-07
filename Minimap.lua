-- Guild Pins: guildmates on the minimap.
-- Only guildmates who run Guild Pins (exact spots) show here; the roster's
-- zone counts stay on the world map. Guildmates a little beyond the
-- minimap's edge show as fainter dots on the edge, in their direction. The dots are our own frames on the
-- Minimap: nothing of the game's minimap is hooked or changed.

local _, ns = ...
local Look = ns.Look
local Logic = ns.Logic
local try = ns.try
local issecret = ns.issecret

local FAST = 0.05   -- seconds between moves while there is something to draw
local SLOW = 0.5    -- seconds between checks while there is nothing
local EDGE_RANGE = 1500   -- yards: guildmates further off than this get no edge dot
local EDGE_ALPHA = 0.6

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
    ns.DotTooltip(self, { self.member }, string.format(ns.L["%d yards"], self.yards or 0))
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
        if self.member then try(ns.DotClick, self, { self.member }, button) end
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
-- Placing them (the math is Logic.MinimapOffset).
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

    local facing
    if GetCVarBool("rotateMinimap") then
        facing = GetPlayerFacing()
        if not facing or issecret(facing) then hideFrom(1) return false end
    end

    local half = Minimap:GetWidth() / 2
    local scale = half / radius
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    local round = shape == "ROUND"
    local size = ns.Get("minimapSize")
    size = size - size % 2
    local edgeSize = math.max(6, size - 2)
    local limit = radius - (size / 2 + 1) / scale   -- keep the whole dot inside the map
    local edges = ns.Get("minimapEdge")

    local n = 0
    local function place(m)
        if ns.InMyGroup(m.name) then return end
        local x, y = spotOn(m, mapID)
        if not x then return end
        local right, up, yards = Logic.MinimapOffset(px, py, x, y, wide, high, facing)
        -- Off the minimap: a smaller, fainter dot on its edge, pointing the way.
        local onEdge = not Logic.Inside(right, up, limit, round)
        if onEdge then
            if not edges or yards > EDGE_RANGE then return end
            right, up = Logic.ToEdge(right, up, limit, round)
        end
        local s = onEdge and edgeSize or size

        n = n + 1
        local p = getPin(n)
        p.member = m
        p.yards = yards
        p:ClearAllPoints()
        p:SetPoint("CENTER", Minimap, "CENTER", right * scale, up * scale)
        -- The look only changes with the guildmate, their class or the size.
        if p.size ~= s or p.class ~= m.class or p.dead ~= m.dead or not p.painted then
            p.size, p.class, p.dead, p.painted = s, m.class, m.dead, true
            p:SetSize(s, s)
            p.edge:SetColorTexture(0, 0, 0, 0.85)
            p.dot:SetColorTexture(ns.DotColor(m))
        end
        p:SetAlpha(ns.Freshness(m) * (onEdge and EDGE_ALPHA or 1))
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
