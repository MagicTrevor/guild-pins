-- Guild Pins: settings pages.
-- With Daylight UI: a plugin with its own page in Daylight UI's options
-- window, its settings in Daylight UI's profiles, test mode and /dui guildpins.
-- Without it: a page in the game's Settings window (Options > AddOns), saved
-- in DaylightUI_GuildPinsDB.

local ADDON, ns = ...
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
    { group = "World map" },
    { type = "toggle", key = "show", label = "Show guildmates",
      desc = "A dot in their class color for each guildmate who runs Guild Pins. Group members keep the game's own icons." },
    { type = "toggle", key = "zones", label = "Show everyone else by zone",
      desc = "From the guild roster, which gives zones but no spots: a count on each zone on continent maps, and a note in the corner of a zone's map. Hover either for names.",
      needs = "show" },
    { type = "toggle", key = "names", label = "Show names",
      desc = "Write each name over its dot. Off: the name shows on hover.",
      needs = "show" },
    { type = "slider", key = "size", label = "Dot size", min = 8, max = 24, step = 1, unit = "px",
      needs = "show" },
}

------------------------------------------------------------------------
-- As a Daylight UI plugin.
------------------------------------------------------------------------
if API then
    DaylightUI:RegisterPlugin(ADDON, {
        needs = { 1, 3 },
        color = { 0.40, 0.75, 0.95 },
        short = "Guild",
        blurb = "Shows your guildmates on the world map.",
    })
    local me = API.For(ADDON)

    local groups, current = {}, nil
    for _, row in ipairs(ROWS) do
        if row.group then
            current = { label = row.group, items = {} }
            groups[#groups + 1] = current
        else
            local item = {
                type = row.type, key = row.key, label = row.label, desc = row.desc,
                min = row.min, max = row.max, step = row.step, unit = row.unit,
            }
            if row.needs then
                local needs = row.needs
                item.disabled = function(get) return not get(needs) end
            end
            current.items[#current.items + 1] = item
        end
    end

    me.RegisterTestPart("pins", "Guild Pins samples", true)
    me.RegisterCommand("guildpins", function() try(ns.List) end, "List guildmates on the map")

    me.On("SettingChanged", function(scope, path)
        if scope == ADDON then ns.OnSettingChanged(path) end
    end)
    me.On("StyleChanged", function() ns.Refresh() end)
    me.On("TestModeChanged", function() ns.Refresh() end)

    DaylightUI:RegisterModule(ADDON, {
        plugin = ADDON,
        label = "Guild Pins",
        defaults = ns.DEFAULTS,
        options = { pages = {
            { id = "main", label = "Guild Pins",
              desc = "Guildmates who also run Guild Pins show at their exact spot; everyone else by zone.",
              groups = groups },
        } },
        OnEnable = function() try(ns.Start) end,
    })

    function ns.OpenOptions()
        if API.OpenOptions then
            API.OpenOptions(ADDON .. ".main")
        else
            print("|cff66bff2Guild Pins|r: /dui, then Plugins > Guild.")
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
    category = Settings.RegisterVerticalLayoutCategory("Guild Pins")

    local made = {}
    for _, row in ipairs(ROWS) do
        if row.key then
            local key = row.key
            local varType = row.type == "toggle" and Settings.VarType.Boolean or Settings.VarType.Number
            local setting = Settings.RegisterAddOnSetting(category, "DaylightUI_GuildPins_" .. key, key, db,
                varType, row.label, ns.DEFAULTS[key])
            setting:SetValueChangedCallback(function() try(ns.OnSettingChanged, key) end)

            local init
            if row.type == "toggle" then
                init = Settings.CreateCheckbox(category, setting, row.desc)
            else
                local options = Settings.CreateSliderOptions(row.min, row.max, row.step)
                options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
                    return row.unit and (value .. " " .. row.unit) or (value .. " s")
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

function ns.OpenOptions()
    if category and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    end
end
