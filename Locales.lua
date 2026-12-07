-- Guild Pins: the words the player sees.
-- Every text goes through ns.L, keyed by its English. A missing translation
-- gives the English back, so a partial translation still works. Texts with
-- %d or %s are format strings: keep the same codes, in the same order.
--
-- To translate, add a block for the game's language, for example:
--   if GetLocale() == "deDE" then
--       L["Sample"] = "Beispiel"
--       L["%d online"] = "%d online"
--   end
-- Zone and dungeon names need no translation: they come from the game.

local _, ns = ...

local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

-- One line in chat, with the addon's icon and name in front.
local ICON = "|TInterface\\AddOns\\DaylightUI_GuildPins\\Media\\icon:0|t "
function ns.Print(text)
    print(ICON .. "|cff66bff2" .. L["Guild Pins"] .. "|r: " .. text)
end
