-- Made by tools/make_digits.py; don't edit by hand.
-- The counts' image: cells of 32 px in a 512 x 32 image, 0-9 then +.
-- width: each glyph's ink width (outline included), as a share of its cell.
-- height: a digit's ink height, as a share of its cell.

local _, ns = ...

ns.Digits = {
    file = "Interface\\AddOns\\DaylightUI_GuildPins\\Media\\digits",
    cells = 16,
    order = '0123456789+',
    height = 0.7812,
    width = {
        ["0"] = 0.6406,
        ["1"] = 0.4062,
        ["2"] = 0.5859,
        ["3"] = 0.6172,
        ["4"] = 0.6406,
        ["5"] = 0.5938,
        ["6"] = 0.6172,
        ["7"] = 0.5781,
        ["8"] = 0.6172,
        ["9"] = 0.6172,
        ["+"] = 0.5703,
    },
}
