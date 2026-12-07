-- Guild Pins: the look.
-- With Daylight UI (API 1.3 or newer) every font, color and shell comes from
-- DaylightUI.API, so the map pieces follow the player's Daylight UI choices.
-- Without it, the same calls give a plain look built from the game's own font
-- and class colors. The rest of the addon only talks to ns.Look.

local _, ns = ...

local API = DaylightUI and DaylightUI.API
if API and (API.major ~= 1 or (API.minor or 0) < 3) then
    -- Too old or too new to plug into: run on our own, and say why once.
    print("|cff66bff2Guild Pins|r: this Daylight UI version can't take the plugin; running on its own.")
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
    frame.plate:SetColorTexture(0.05, 0.05, 0.06, 0.82)
    frame.bar:SetColorTexture(Look.Accent())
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

    -- No shadow: its 1 px offset pulls a small number down and to the right.
    b.count = Look.Text(b, "small", "CENTER")
    b.count:SetShadowOffset(0, 0)
    b.count:SetWordWrap(false)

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
    local fontSize = math.floor(size * (#text > 1 and 0.42 or 0.5) + 0.5)
    self.count:SetFont(Look.Font(), fontSize, "OUTLINE")
    -- A font string's box holds room below the baseline that digits never
    -- use, so centered digits sit high. Nudge them down by a tenth of the size.
    self.count:ClearAllPoints()
    self.count:SetPoint("CENTER", self, "CENTER", 0, -math.floor(fontSize * 0.1 + 0.5))
    self.count:SetText(text)
    self.count:SetTextColor(C.VALUE[1], C.VALUE[2], C.VALUE[3])
end
