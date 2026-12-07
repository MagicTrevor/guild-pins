-- Guild Pins: the look.
-- With Daylight UI (API 1.3 or newer) every font, color and shell comes from
-- DaylightUI.API, so the map pieces follow the player's Daylight UI choices.
-- Without it, the same calls give a plain look built from the game's own font
-- and class colors. The rest of the addon only talks to ns.Look.

local _, ns = ...

local API = DaylightUI and DaylightUI.API
if API and (API.major ~= 1 or (API.minor or 0) < 3) then
    -- Too old or too new to plug into: run on our own, and say why once.
    ns.Print(ns.L["this Daylight UI version can't take the plugin; running on its own."])
    API = nil
end
ns.API = API            -- nil when running on its own

local Look = {}
ns.Look = Look

-- Text sizes, matching Daylight UI's ("tiny" ... "title").
local SIZES = { tiny = 10, small = 12, body = 13, head = 15, title = 18 }

-- The plain look's colors, close to Daylight UI's defaults.
local PLAIN_ACCENT = { 0.40, 0.75, 0.95 }
local PLAIN_COLORS = {
    TITLE = { 1.00, 1.00, 1.00 },
    VALUE = { 1.00, 1.00, 1.00 },
    TEXT  = { 0.90, 0.90, 0.88 },
    LABEL = { 0.85, 0.76, 0.58 },
    OFF   = { 0.55, 0.55, 0.55 },
    GOOD  = { 0.45, 0.85, 0.45 },
    WARN  = { 1.00, 0.72, 0.25 },
    BAD   = { 1.00, 0.35, 0.35 },
}

function Look.Font()
    return API and API.Font() or STANDARD_TEXT_FONT
end

-- Anchors a frame, then moves it by less than a pixel so its middle falls
-- on a whole screen pixel. Map pins sit at any fraction of a pixel; the
-- circles are drawn unsnapped (to stay round) but text always snaps to
-- whole pixels, so the same digit would sit differently in each badge.
-- With every badge's middle on a pixel, each digit sits the same way.
-- Frames snapped this way should have an even size in pixels.
function Look.Snap(frame, point, rel, relPoint, x, y)
    x, y = x or 0, y or 0
    frame:ClearAllPoints()
    frame:SetPoint(point, rel, relPoint, x, y)
    local cx, cy = frame:GetCenter()
    local _, height = GetPhysicalScreenSize()
    if not (cx and height and height > 0) then return end
    local k = frame:GetEffectiveScale() * height / 768   -- screen pixels per unit
    local px, py = cx * k, cy * k
    local dx, dy = (math.floor(px + 0.5) - px) / k, (math.floor(py + 0.5) - py) / k
    frame:ClearAllPoints()
    frame:SetPoint(point, rel, relPoint, x + dx, y + dy)
end

-- A count in a badge or a stack: digits from Media/digits.tga (made by
-- tools/make_digits.py), not a font. The game never tells an addon where a
-- font draws a digit's ink, only its text box, so font digits need hand
-- offsets per font and size. In the image each glyph's ink is centered in
-- its cell, so a count is centered by plain math, at any size.
local Count = {}
local D = ns.Digits

function Look.Count(parent)
    local c = setmetatable({ parent = parent, tex = {} }, { __index = Count })
    for i = 1, 2 do
        local t = parent:CreateTexture(nil, "OVERLAY")
        t:SetTexture(D.file)
        t:SetSnapToPixelGrid(false)    -- placed to a fraction of a pixel, like the circles
        t:SetTexelSnappingBias(0)
        t:Hide()
        c.tex[i] = t
    end
    return c
end

-- text: "1" to "9", or "9+". height: the digits' height in the parent's
-- units. r, g, b: the digits' color (the outline stays dark).
function Count:Set(text, height, r, g, b)
    local cell = height / D.height
    local n = math.min(#text, 2)
    -- Two glyphs share the middle; their outlines touch a little.
    local overlap = 0.06 * cell
    local total = -overlap * (n - 1)
    for i = 1, n do total = total + D.width[text:sub(i, i)] * cell end
    local x = -total / 2
    for i = 1, 2 do
        local t = self.tex[i]
        if i <= n then
            local ch = text:sub(i, i)
            local w = D.width[ch] * cell
            local index = D.order:find(ch, 1, true) - 1
            t:SetTexCoord(index / D.cells, (index + 1) / D.cells, 0, 1)
            t:SetSize(cell, cell)
            t:ClearAllPoints()
            t:SetPoint("CENTER", self.parent, "CENTER", x + w / 2, 0)
            t:SetVertexColor(r, g, b)
            t:Show()
            x = x + w - overlap
        else
            t:Hide()
        end
    end
end

function Count:Hide()
    for _, t in ipairs(self.tex) do t:Hide() end
end

function Look.Accent()
    if API then return API.Accent() end
    return PLAIN_ACCENT[1], PLAIN_ACCENT[2], PLAIN_ACCENT[3]
end

function Look.Colors()
    return API and API.Colors() or PLAIN_COLORS
end

function Look.ClassColor(token)
    if not token then return 0.8, 0.8, 0.8 end
    if API then return API.ClassColor(token) end
    local c = (C_ClassColor and C_ClassColor.GetClassColor(token))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[token])
    if c then return c.r, c.g, c.b end
    return 0.8, 0.8, 0.8
end

-- "|cffrrggbb" for one of the Colors() entries.
function Look.Hex(c)
    return string.format("|cff%02x%02x%02x", c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5)
end

-- A font string in the player's font.
function Look.Text(parent, size, justify)
    if API then return API.Text(parent, size, justify) end
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, SIZES[size] or SIZES.body, "OUTLINE")
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

-- Puts the player's current font back on a font string, keeping its size.
function Look.Refont(fs, size, flags)
    local _, oldSize, oldFlags = fs:GetFont()
    fs:SetFont(Look.Font(), size or oldSize or SIZES.small, flags or oldFlags or "OUTLINE")
end

-- A small panel behind a frame of ours: Daylight UI's shell, or a plain
-- dark plate with an accent bar on the left.
function Look.Plate(frame)
    if API then
        API.Skin(frame, { noBevel = true })
        return
    end
    if not frame.plate then
        frame.plate = frame:CreateTexture(nil, "BACKGROUND")
        frame.plate:SetAllPoints()
        frame.bar = frame:CreateTexture(nil, "BORDER")
        frame.bar:SetPoint("TOPLEFT")
        frame.bar:SetPoint("BOTTOMLEFT")
        frame.bar:SetWidth(2)
    end
    frame.plate:SetColorTexture(0.05, 0.05, 0.06, 0.85)
    frame.bar:SetColorTexture(Look.Accent())
    -- A faint 1 px line round it, so the plate holds its shape on dark maps.
    if not frame.lines then
        frame.lines = {}
        for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local line = frame:CreateTexture(nil, "BORDER")
            if side == "TOP" or side == "BOTTOM" then
                line:SetPoint(side .. "LEFT")
                line:SetPoint(side .. "RIGHT")
                line:SetHeight(1)
            else
                line:SetPoint("TOP" .. side)
                line:SetPoint("BOTTOM" .. side)
                line:SetWidth(1)
            end
            frame.lines[i] = line
        end
    end
    for _, line in ipairs(frame.lines) do line:SetColorTexture(1, 1, 1, 0.1) end
end

------------------------------------------------------------------------
-- Round shapes for the pins.
------------------------------------------------------------------------
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- Masks a texture to a circle. Pins scale with the map's zoom, so their size
-- in screen pixels is rarely whole: snapped textures round to different
-- pixels and the inner circle drifts off the middle of the outer one.
-- Unsnapped, circles stay concentric.
function Look.Round(owner, tex)
    local mask = owner:CreateMaskTexture()
    mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(tex)
    tex:AddMaskTexture(mask)
    tex:SetSnapToPixelGrid(false)
    tex:SetTexelSnappingBias(0)
end

-- A guildmate's dot: a fill in an edge, round, square or diamond. Used by
-- the world map and the minimap.
local Dot = {}
local DIAMOND = math.pi / 4

function Look.Dot(owner)
    local d = setmetatable({}, { __index = Dot })
    d.edge = owner:CreateTexture(nil, "BACKGROUND")
    d.edge:SetPoint("CENTER")
    d.fill = owner:CreateTexture(nil, "ARTWORK")
    d.fill:SetPoint("CENTER")
    d.masks = {}
    for _, tex in ipairs({ d.edge, d.fill }) do
        local mask = owner:CreateMaskTexture()
        mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(tex)
        d.masks[tex] = mask
        tex:SetSnapToPixelGrid(false)
        tex:SetTexelSnappingBias(0)
    end
    return d
end

-- size: the dot's width, even. r, g, b: the fill. s: ns.Style().
-- hover: the edge lights up in the accent color (and shows even with no edge).
function Dot:Paint(size, r, g, b, s, hover)
    if s.shape ~= self.shape then
        self.shape = s.shape
        local round = s.shape == "round"
        for tex, mask in pairs(self.masks) do
            if round and not self.masked then tex:AddMaskTexture(mask) end
            if not round and self.masked then tex:RemoveMaskTexture(mask) end
            tex:SetRotation(s.shape == "diamond" and DIAMOND or 0)
        end
        self.masked = round
    end

    -- A diamond is a turned square: smaller sides keep it as wide as a dot.
    local outer = size
    if s.shape == "diamond" then
        outer = math.floor(size * 0.72 + 0.5)
        outer = outer - outer % 2
    end
    local edge = 2
    self.edge:SetSize(outer, outer)
    if hover then
        local ar, ag, ab = Look.Accent()
        self.edge:SetColorTexture(ar, ag, ab, 1)
        self.edge:Show()
    elseif s.border == "none" then
        self.edge:Hide()
        edge = 0
    else
        if s.border == "light" then
            self.edge:SetColorTexture(1, 1, 1, 0.9)
        else
            self.edge:SetColorTexture(0, 0, 0, 0.85)
        end
        self.edge:Show()
    end
    self.fill:SetSize(outer - 2 * edge, outer - 2 * edge)
    self.fill:SetColorTexture(r, g, b, 1)
end

-- The count badge: a dark disc in an accent ring with a number in the middle.
-- Used by the zone markers on continent maps and the banner on zone maps.
local Badge = {}

function Look.Badge(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.ring = b:CreateTexture(nil, "BACKGROUND")
    b.ring:SetPoint("CENTER")
    Look.Round(b, b.ring)

    b.fill = b:CreateTexture(nil, "ARTWORK")
    b.fill:SetPoint("CENTER")
    Look.Round(b, b.fill)

    b.count = Look.Count(b)

    for k, v in pairs(Badge) do b[k] = v end
    return b
end

-- size: diameter, even. hover: lit ring.
-- The ring is 2 px, like the dots' edge, so the fill stays even too.
function Badge:Paint(n, size, hover)
    local edge = 2
    self:SetSize(size, size)
    self.ring:SetSize(size, size)
    self.fill:SetSize(size - 2 * edge, size - 2 * edge)

    local C = Look.Colors()
    if hover then
        self.ring:SetColorTexture(C.VALUE[1], C.VALUE[2], C.VALUE[3], 1)
        self.fill:SetColorTexture(0.14, 0.14, 0.16, 0.95)
    else
        local r, g, b = Look.Accent()
        self.ring:SetColorTexture(r, g, b, 1)
        self.fill:SetColorTexture(0.06, 0.06, 0.07, 0.9)
    end

    -- At most two characters, so the number always fits inside the ring.
    local text = n > 9 and "9+" or tostring(n)
    self.count:Set(text, size * (#text > 1 and 0.42 or 0.5), C.VALUE[1], C.VALUE[2], C.VALUE[3])
end
