-- luacheck config for Guild Pins. Run: luacheck .
std = "lua51"
max_line_length = 140
files["Options.lua"] = { max_line_length = false }   -- long help strings
files["spec/"] = { std = "+busted" }
exclude_files = { ".release/" }
ignore = {
    "212/self",   -- unused self in methods
}

-- Globals this addon defines.
globals = {
    "DaylightUI_GuildPinsDB",
    "DaylightUI_GuildPinsDebug",
    "DaylightUIGuildPinsPinMixin",
    "DaylightUIGuildPinsZonePinMixin",
    "SLASH_DAYLIGHTUIGUILDPINS1",
    "SLASH_DAYLIGHTUIGUILDPINS2",
    "SlashCmdList",
}

-- The game's API and Daylight UI's, read only.
read_globals = {
    "DaylightUI",
    "C_AddOns", "C_ChatInfo", "C_Club", "C_ClassColor", "C_CreatureInfo", "C_GuildInfo",
    "C_Map", "C_Minimap", "C_PartyInfo", "C_SuperTrack", "C_Timer",
    "ChatFrame_SendTell", "CreateSettingsListSectionHeaderInitializer", "DEAD", "ChatFrameUtil", "CreateFrame", "CreateFromMixins", "CreateVector2D",
    "Enum", "GameTooltip", "GetCVarBool", "GetGuildRosterInfo", "GetMinimapShape",
    "GetNormalizedRealmName", "GetNumGuildMembers", "GetPlayerFacing", "GetPhysicalScreenSize", "GetQuestDifficultyColor", "LOCALIZED_CLASS_NAMES_MALE", "LOCALIZED_CLASS_NAMES_FEMALE", "GetTime", "INVITE",
    "IsInGuild", "IsInInstance", "IsLoggedIn", "MapCanvasDataProviderMixin", "MapCanvasPinMixin",
    "MenuUtil", "Minimap", "MinimalSliderWithSteppersMixin", "RAID_CLASS_COLORS", "Settings",
    "STANDARD_TEXT_FONT", "UiMapPoint", "UNKNOWN", "UnitClass", "UnitInParty", "UnitInRaid",
    "UnitIsAFK", "UnitIsDeadOrGhost", "UnitIsPVP", "UnitLevel", "UnitName", "WHISPER", "WorldMapFrame",
    "Ambiguate", "GetLocale", "issecretvalue", "strsplit", "geterrorhandler",
}
