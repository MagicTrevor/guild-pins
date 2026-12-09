-- Guild Pins: settings pages.
-- With Daylight UI: a plugin with its own page in Daylight UI's options
-- window, its settings in Daylight UI's profiles, test mode and /dui guildpins.
-- Without it: a page in the game's Settings window (Options > AddOns), saved
-- in GuildPinsDB.
--
-- Moving between the two keeps the player's choices: as a plugin, every
-- setting is copied into GuildPinsDB as well, and the first start
-- as a plugin after running on its own copies that file's settings in.

local ADDON, ns = ...
local L = ns.L
local API = ns.API
local try = ns.try

-- The rows, shared by both pages.
local ROWS = {
    { group = "Sharing" },
    { type = "toggle", key = "share", label = "Share my location",
      desc = "Send your map position to your guild every few seconds. Never sent from dungeons or raids." },
    { type = "slider", key = "interval", label = "Update every", min = 2, max = 30, step = 1,
      desc = "Seconds between position checks. Nothing is sent while you stand still, apart from one message every 30 seconds.",
      needs = "share" },
    { type = "toggle", key = "afk", label = "Stop while AFK",
      desc = "Take your dot off your guild's maps while you are away.",
      needs = "share" },
    { type = "toggle", key = "pvp", label = "Stop while flagged for PvP",
      desc = "Take your dot off your guild's maps while you are flagged for PvP.",
      needs = "share" },
    { type = "toggle", key = "shareOpenMap", label = "Also share with OpenMap users",
      desc = "Send your position in OpenMap's format as well, so guildmates who use OpenMap see you on its map. OpenMap's guild messages are not a published format: a later OpenMap version may stop reading them.",
      needs = "share" },
    { group = "World map" },
    { type = "toggle", key = "show", label = "Show guildmates",
      desc = "A dot in their class color for each guildmate who runs Guild Pins. Group members keep the game's own icons." },
    { type = "toggle", key = "others", label = "Show users of other guild map addons",
      desc = "Guildmates who share their spot with Guildon or OpenMap instead of Guild Pins show too, read from those addons' own messages. Guild Pins sends nothing in their format. Guildon shares a position only while another Guildon user is looking, so its users come and go.",
      needs = "show" },
    { type = "toggle", key = "zones", label = "Show everyone else by zone",
      desc = "From the guild roster, which gives zones but no spots: a count on each zone on continent maps, and a note in the corner of a zone's map. Hover either for names.",
      needs = "show" },
    { type = "dropdown", key = "notePos", label = "Zone note corner",
      desc = "Where the \"guildmates in this zone\" note sits on a zone's map. Pick a corner your other map addons leave free.",
      choices = { { "TOPLEFT", "Top left" }, { "TOPRIGHT", "Top right" },
                  { "BOTTOMLEFT", "Bottom left" }, { "BOTTOMRIGHT", "Bottom right" } },
      needs = "zones" },
    { type = "toggle", key = "names", label = "Show names",
      desc = "Write each name over its dot. Off: the name shows on hover.",
      needs = "show" },
    { type = "slider", key = "size", label = "Dot size", min = 8, max = 24, step = 1, unit = "px",
      needs = "show" },
    { group = "Minimap" },
    { type = "toggle", key = "minimap", label = "Show on the minimap",
      desc = "Guildmates who run Guild Pins show on the minimap too. Click a dot to whisper, right-click for a menu.",
      needs = "show" },
    { type = "toggle", key = "minimapEdge", label = "Show who is nearby",
      desc = "Guildmates just off the minimap (up to 1500 yards) show as a fainter dot on its edge, in their direction.",
      needs = "minimap" },
    { type = "slider", key = "minimapSize", label = "Minimap dot size", min = 6, max = 20, step = 1, unit = "px",
      needs = "minimap" },
    { group = "Dot style" },
    { type = "dropdown", key = "dotShape", label = "Shape",
      desc = "The shape of each guildmate's dot, on the world map and the minimap.",
      choices = { { "round", "Round" }, { "square", "Square" }, { "diamond", "Diamond" } },
      needs = "show" },
    { type = "dropdown", key = "dotBorder", label = "Edge",
      desc = "A dark edge stands out on bright maps, a light one on dark maps.",
      choices = { { "dark", "Dark" }, { "light", "Light" }, { "none", "None" } },
      needs = "show" },
    { type = "dropdown", key = "dotColor", label = "Color",
      desc = "Each guildmate's class color, or one color for everyone (your accent color).",
      choices = { { "class", "Class color" }, { "accent", "Accent color" } },
      needs = "show" },
    { type = "slider", key = "dotAlpha", label = "Opacity", min = 0.4, max = 1, step = 0.05, unit = "%",
      needs = "show" },
    { type = "toggle", key = "fade", label = "Fade old dots",
      desc = "A dot fades once its news is more than 45 seconds old, until it goes away at 90 seconds.",
      needs = "show" },
}

-- In the player's language (Locales.lua).
for _, row in ipairs(ROWS) do
    if row.group then row.group = L[row.group] end
    if row.label then row.label = L[row.label] end
    if row.desc then row.desc = L[row.desc] end
    for _, choice in ipairs(row.choices or {}) do choice[2] = L[choice[2]] end
end

------------------------------------------------------------------------
-- As a Daylight UI plugin.
------------------------------------------------------------------------
if API then
    DaylightUI:RegisterPlugin(ADDON, {
        needs = { 1, 3 },
        color = { 0.40, 0.75, 0.95 },
        short = L["Guild"],
        blurb = L["Shows your guildmates on the world map and the minimap."],
    })
    local me = API.For(ADDON)

    local groups = {}
    local current ---@type table   -- ROWS starts with a group
    for _, row in ipairs(ROWS) do
        if row.group then
            current = { label = row.group, items = {} }
            groups[#groups + 1] = current
        else
            local item = {
                type = row.type, key = row.key, label = row.label, desc = row.desc,
                min = row.min, max = row.max, step = row.step, unit = row.unit,
            }
            if row.choices then
                item.values = {}
                for _, choice in ipairs(row.choices) do item.values[choice[1]] = choice[2] end
            end
            if row.needs then
                local needs = row.needs
                item.disabled = function(get) return not get(needs) end
            end
            current.items[#current.items + 1] = item
        end
    end

    me.RegisterTestPart("pins", L["Guild Pins samples"], true)
    me.RegisterCommand("guildpins", function() try(ns.List) end, L["List guildmates on the map"])

    -- Keeps a copy of each setting in our own saved variable, for a start
    -- without Daylight UI.
    local function mirror(key)
        local db = ns.DB()
        if db and ns.DEFAULTS[key] ~= nil then db[key] = API.GetSetting(ADDON, key) end
    end

    me.On("SettingChanged", function(scope, path)
        if scope == ADDON then
            mirror(path)
            ns.OnSettingChanged(path)
        end
    end)

    -- After login: bring settings in from a run without Daylight UI, once,
    -- then copy them all out (a profile may have changed them).
    function ns.OnStarted()
        local db = ns.DB()
        if not db then return end
        if db.lastMode == "standalone" and me.Set then
            for key in pairs(ns.DEFAULTS) do
                if db[key] ~= nil and db[key] ~= API.GetSetting(ADDON, key) then
                    me.Set(ADDON, key, db[key])
                end
            end
        end
        for key in pairs(ns.DEFAULTS) do mirror(key) end
        db.lastMode = "plugin"
    end
    me.On("StyleChanged", function()
        ns.BumpStyle()   -- the accent color may have changed
        ns.Refresh()
    end)
    me.On("TestModeChanged", function()
        ns.Settings(true)
        ns.Refresh()
    end)

    DaylightUI:RegisterModule(ADDON, {
        plugin = ADDON,
        label = L["Guild Pins"],
        defaults = ns.DEFAULTS,
        options = { pages = {
            { id = "main", label = L["Guild Pins"],
              desc = L["Guildmates who also run Guild Pins show at their exact spot; everyone else by zone."],
              groups = groups },
        } },
        OnEnable = function() try(ns.Start) end,
    })

    function ns.OpenOptions()
        if API.OpenOptions then
            API.OpenOptions(ADDON .. ".main")
        else
            ns.Print(L["/dui, then Plugins > Guild."])
        end
    end
    return
end

------------------------------------------------------------------------
-- On its own: the game's Settings window.
------------------------------------------------------------------------
local category

function ns.OnDBReady()
    if category or not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
    local db = ns.DB()
    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory(L["Guild Pins"])

    local made = {}
    for _, row in ipairs(ROWS) do
        if row.group then
            if layout and CreateSettingsListSectionHeaderInitializer then
                layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(row.group))
            end
        elseif row.key then
            local key = row.key
            local varType = Settings.VarType.Number
            if row.type == "toggle" then varType = Settings.VarType.Boolean end
            if row.type == "dropdown" then varType = Settings.VarType.String end
            local setting = Settings.RegisterAddOnSetting(category, "GuildPins_" .. key, key, db,
                varType, row.label, ns.DEFAULTS[key])
            setting:SetValueChangedCallback(function() try(ns.OnSettingChanged, key) end)

            local init
            if row.type == "toggle" then
                init = Settings.CreateCheckbox(category, setting, row.desc)
            elseif row.type == "dropdown" then
                local choices = row.choices
                init = Settings.CreateDropdown(category, setting, function()
                    local container = Settings.CreateControlTextContainer()
                    for _, choice in ipairs(choices) do container:Add(choice[1], choice[2]) end
                    return container:GetData()
                end, row.desc)
            else
                local options = Settings.CreateSliderOptions(row.min, row.max, row.step)
                options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
                    if row.unit == "%" then return string.format("%d%%", math.floor(value * 100 + 0.5)) end
                    return string.format(row.unit and L["%d px"] or L["%d s"], value)
                end)
                init = Settings.CreateSlider(category, setting, options, row.desc)
            end
            -- Tied to the setting it depends on: off while that one is off.
            if row.needs and made[row.needs] and init and init.SetParentInitializer then
                local parentSetting = made[row.needs].setting
                init:SetParentInitializer(made[row.needs].init, function() return parentSetting:GetValue() end)
            end
            made[key] = { setting = setting, init = init }
        end
    end

    Settings.RegisterAddOnCategory(category)
end

function ns.OnStarted()
    local db = ns.DB()
    if db then db.lastMode = "standalone" end
end

function ns.OpenOptions()
    if category and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    end
end
