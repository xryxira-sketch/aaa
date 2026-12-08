--==============================================================
-- UNFOUND CRIMSON v3.2.6 | CLAUDE GUI REDESIGN INTEGRATION + v3.2.5 SCANNER CORE
-- Crimson interface + incremental LocalScript scanner
-- Incremental continuation of the integrated Crimson scanner; preserves existing streaming, location, preset, profile, and visual systems.
-- Integrates the Claude GUI redesign: responsive page headers, clearer section hierarchy, refined controls, dashboard and scanner navigation.
-- Preserves the v3.2.5 scanner engine, wiki-backed recognition, Aim Lab, crafting guide, presets and category APIs.
-- Adds a named preset library with import/export and grouped quick controls while preserving standalone world-object categories.
-- World visuals use native Roblox UI primitives and text, not bitmap textures.
--
--   F1       Black-hole close / reopen
--   MINUS    Minimize into a draggable squircle
--   Hooks    Hooks.Master / Hooks.Category / Hooks.Setting
--   API      shared.UnfoundGUI   (see "PUBLIC INTERFACE" at the bottom)
--   Metadata examples:
--     Model:SetAttribute("ShieldType", "Riot Shield")
--     Model:SetAttribute("FurnitureType", "Wardrobe")
--     Model:SetAttribute("TrapType", "Bear Trap")
--     Model:SetAttribute("BarricadeType", "Wooden Barricade")
--     Model:SetAttribute("PalletType", "Wooden Pallet")
--     Model:SetAttribute("BackpackSize", "Large") -- Small / Medium / Large
--     CollectionService:AddTag(Model, "ESP_RiotShield")
--     CollectionService:AddTag(Model, "ESP_Wardrobe")
--     CollectionService:AddTag(Model, "ESP_Backpack")
--==============================================================

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TS = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

--==============================================================
-- SINGLE INSTANCE (safe to re-run the script)
--==============================================================

if shared.UnfoundGUI and shared.UnfoundGUI.Destroy then
    pcall(shared.UnfoundGUI.Destroy)
end

do
    local old = PlayerGui:FindFirstChild("UnfoundCrimsonGUI")

    if old then
        old:Destroy()
    end
end

-- Only global signals (UserInputService / camera) are tracked here.
-- Everything else is destroyed together with the ScreenGui.
local Connections = {}

local function Connect(signal,callback)
    local connection = signal:Connect(callback)
    Connections[#Connections+1] = connection
    return connection
end

--==============================================================
-- THEME
--==============================================================

local T = {
    -- Obsidian Crimson field-terminal palette.
    Background = Color3.fromRGB(10,12,17),
    Panel = Color3.fromRGB(14,17,23),
    Sidebar = Color3.fromRGB(12,15,21),
    Card = Color3.fromRGB(21,26,35),
    Hover = Color3.fromRGB(27,32,43),
    Border = Color3.fromRGB(48,55,68),

    Red = Color3.fromRGB(227,38,62),
    BrightRed = Color3.fromRGB(255,62,82),
    DarkRed = Color3.fromRGB(104,20,33),

    White = Color3.fromRGB(240,238,233),
    Muted = Color3.fromRGB(144,154,171),
    Dim = Color3.fromRGB(102,111,128),

    -- Additions used by the revised interface.
    Track = Color3.fromRGB(50,56,70),
    Knob = Color3.fromRGB(245,245,250),
    KnobOff = Color3.fromRGB(170,175,186),
    Amber = Color3.fromRGB(232,170,84),
    Green = Color3.fromRGB(52,214,128),
    Blue = Color3.fromRGB(48,178,255),
}

local BASE_W = 800
local BASE_H = 530
local HEADER_H = 54
local SIDEBAR_W = 178
local FOOTER_H = 30
local CORNER = 14
local MINI_SIZE = 62
local EDGE_MARGIN = 8

--==============================================================
-- PRESET STORAGE
-- Prefer executor file APIs when available; fall back to `shared` for the
-- current client session. A normal Roblox LocalScript has no file access.
--==============================================================

local PRESET_FILE = "Unfound_Crimson_Preset.json"

local function GetExecutorFunction(name)
    local environments = {}

    pcall(function()
        if type(getgenv) == "function" then
            local environment = getgenv()
            if environment then
                environments[#environments + 1] = environment
            end
        end
    end)

    pcall(function()
        if type(getfenv) == "function" then
            local environment = getfenv(0)
            if environment then
                environments[#environments + 1] = environment
            end
        end
    end)

    pcall(function()
        if _G then
            environments[#environments + 1] = _G
        end
    end)

    for _, environment in ipairs(environments) do
        local ok, value = pcall(function()
            return environment[name]
        end)
        if ok and type(value) == "function" then
            return value
        end
    end
    return nil
end

local function ReadPersistentPreset()
    local read = GetExecutorFunction("readfile")
    if not read then
        return nil, "File storage unavailable; session storage only."
    end

    local isfile = GetExecutorFunction("isfile")
    if isfile then
        local ok, exists = pcall(isfile, PRESET_FILE)
        if not ok or not exists then
            return nil, "No saved preset file found."
        end
    end

    local ok, contents = pcall(read, PRESET_FILE)
    if not ok or type(contents) ~= "string" or contents == "" then
        return nil, "Could not read the preset file."
    end

    local decodeOK, preset = pcall(function()
        return HttpService:JSONDecode(contents)
    end)
    if decodeOK and type(preset) == "table" then
        return preset, "Persistent preset found."
    end
    return nil, "Preset file is invalid JSON."
end

local function WritePersistentPreset(preset)
    local write = GetExecutorFunction("writefile")
    if not write then
        return false, "This environment has no writefile(); saved for this session only."
    end

    local encodeOK, contents = pcall(function()
        return HttpService:JSONEncode(preset)
    end)
    if not encodeOK then
        return false, "Could not encode the preset."
    end

    local writeOK, writeResult = pcall(write, PRESET_FILE, contents)
    if not writeOK or writeResult == false then
        return false, "File write failed: " .. tostring(writeResult)
    end
    return true, "Saved to " .. PRESET_FILE
end

local PROFILE_LIBRARY_FILE = "Unfound_Crimson_Profiles.json"
local MAX_NAMED_PROFILES = 16

local function NormalizeProfileLibrary(value)
    if type(value) ~= "table" then
        return nil
    end
    if type(value.Profiles) ~= "table" then
        return nil
    end

    local normalized = {
        Version = 1,
        ActiveProfile = type(value.ActiveProfile) == "string" and value.ActiveProfile or nil,
        AutoLoad = value.AutoLoad ~= false,
        Profiles = {},
    }

    local count = 0
    for name, preset in pairs(value.Profiles) do
        if type(name) == "string" and #name > 0
            and type(preset) == "table"
            and type(preset.Categories) == "table"
            and type(preset.Settings) == "table" then
            normalized.Profiles[name] = preset
            count += 1
            if count >= MAX_NAMED_PROFILES then
                break
            end
        end
    end

    if normalized.ActiveProfile and not normalized.Profiles[normalized.ActiveProfile] then
        normalized.ActiveProfile = nil
    end
    return normalized
end

local CachedServerProfileRemote = nil

local function GetServerProfileRemote(waitSeconds)
    local remote = CachedServerProfileRemote
    if remote and remote.Parent == ReplicatedStorage and remote:IsA("RemoteFunction") then
        return remote
    end

    remote = ReplicatedStorage:FindFirstChild("UnfoundCrimsonPresetRemote")
    if not remote and (tonumber(waitSeconds) or 0) > 0 then
        -- Replication order is not guaranteed. A failed early lookup must not
        -- permanently disable the DataStore bridge for this client session.
        local ok, found = pcall(function()
            return ReplicatedStorage:WaitForChild(
                "UnfoundCrimsonPresetRemote",
                math.clamp(tonumber(waitSeconds) or 0, 0, 10)
            )
        end)
        if ok then remote = found end
    end

    if remote and remote:IsA("RemoteFunction") then
        CachedServerProfileRemote = remote
        return remote
    end
    CachedServerProfileRemote = nil
    return nil
end

local BootProfileServerReadStatus = nil

local function ReadPersistentProfileLibrary()
    -- Preferred path: an owner/admin-validated server RemoteFunction backed by DataStore.
    -- The companion Script is optional; when absent, continue to file/session fallbacks.
    local serverRemote = GetServerProfileRemote(4)
    if serverRemote then
        local serverOK, response = pcall(function()
            return serverRemote:InvokeServer({Action = "LoadLibrary"})
        end)
        if serverOK and type(response) == "table" and response.Success == true then
            local serverLibrary = NormalizeProfileLibrary(response.Library)
            if serverLibrary then
                return serverLibrary, response.Message or "Server DataStore preset library loaded."
            end
        elseif serverOK and type(response) == "table" and response.Message then
            -- Keep the server response for diagnostics, then try local fallbacks.
            BootProfileServerReadStatus = tostring(response.Message)
        elseif not serverOK then
            BootProfileServerReadStatus = "Server preset service unavailable: " .. tostring(response)
        end
    end

    local read = GetExecutorFunction("readfile")
    if not read then
        return nil, "Named preset file storage unavailable; session library only."
    end

    local isfile = GetExecutorFunction("isfile")
    if isfile then
        local ok, exists = pcall(isfile, PROFILE_LIBRARY_FILE)
        if not ok or not exists then
            return nil, "No named preset library file found yet."
        end
    end

    local ok, contents = pcall(read, PROFILE_LIBRARY_FILE)
    if not ok or type(contents) ~= "string" or contents == "" then
        return nil, "Could not read the named preset library."
    end

    local decodedOK, decoded = pcall(function()
        return HttpService:JSONDecode(contents)
    end)
    if not decodedOK then
        return nil, "Named preset library contains invalid JSON."
    end

    local normalized = NormalizeProfileLibrary(decoded)
    if not normalized then
        return nil, "Named preset library has an unsupported structure."
    end
    return normalized, "Named preset library loaded."
end

local function WritePersistentProfileLibrary(library)
    local normalized = NormalizeProfileLibrary(library)
    if not normalized then
        return false, "Profile library failed validation."
    end

    local encodeOK, contents = pcall(function()
        return HttpService:JSONEncode(normalized)
    end)
    if not encodeOK then
        return false, "Could not encode named presets."
    end

    local serverRemote = GetServerProfileRemote(3)
    if serverRemote then
        local serverOK, response = pcall(function()
            return serverRemote:InvokeServer({
                Action = "SaveLibrary",
                Library = normalized,
            })
        end)
        if serverOK and type(response) == "table" and response.Success == true then
            shared.UnfoundCrimsonProfileLibrary = normalized
            return true, response.Message or "Saved to the game's server DataStore."
        end
        local serverMessage = serverOK and type(response) == "table"
            and tostring(response.Message or "Server rejected the profile library.")
            or ("Server save failed: " .. tostring(response))
        shared.UnfoundCrimsonProfileLibrary = normalized
        -- Continue to file storage when a server save is unavailable or rejected.
        local write = GetExecutorFunction("writefile")
        if not write then
            return false, serverMessage .. " Session copy retained."
        end
        local encodeOK, contents = pcall(function()
            return HttpService:JSONEncode(normalized)
        end)
        if not encodeOK then
            return false, "Could not encode named presets after server save failure. " .. serverMessage
        end
        local writeOK, writeResult = pcall(write, PROFILE_LIBRARY_FILE, contents)
        if writeOK and writeResult ~= false then
            return true, "Saved to local profile file; server save unavailable. " .. serverMessage
        end
        return false, serverMessage .. " Local file fallback also failed; session copy retained."
    end

    local write = GetExecutorFunction("writefile")
    if not write then
        shared.UnfoundCrimsonProfileLibrary = normalized
        return false, "Saved to this live client session only; add the server preset service or use an environment with writefile()."
    end

    local writeOK, writeResult = pcall(write, PROFILE_LIBRARY_FILE, contents)
    if not writeOK or writeResult == false then
        shared.UnfoundCrimsonProfileLibrary = normalized
        return false, "File write failed; a session copy was retained: " .. tostring(writeResult)
    end

    shared.UnfoundCrimsonProfileLibrary = normalized
    return true, "Saved named presets to " .. PROFILE_LIBRARY_FILE
end

local BootProfileLibrary, BootProfileLibraryStatus = ReadPersistentProfileLibrary()
if not BootProfileLibrary and BootProfileServerReadStatus then
    BootProfileLibraryStatus = BootProfileServerReadStatus .. " File/session fallback will be used."
end
local ProfileLibrary = NormalizeProfileLibrary(
    BootProfileLibrary or shared.UnfoundCrimsonProfileLibrary
) or {
    Version = 1,
    ActiveProfile = nil,
    AutoLoad = true,
    Profiles = {},
}
shared.UnfoundCrimsonProfileLibrary = ProfileLibrary
local BootNamedProfileName = ProfileLibrary.AutoLoad ~= false
    and ProfileLibrary.ActiveProfile or nil
local BootNamedPreset = BootNamedProfileName
    and ProfileLibrary.Profiles[BootNamedProfileName] or nil

local BootPreset, BootPresetStatus = ReadPersistentPreset()

--==============================================================
-- PREVIEW STATE
--==============================================================

local State = {
    Master = true,

    Categories = {
        Creatures = true,
        Weapons = false,
        Ammo = false,
        Armor = false,
        Hazmat = false,
        Shields = false,
        Backpacks = false,
        Terminals = false,
        ["Old PCs"] = false,
        Drinks = false,
        Food = false,
        Medical = false,
        MycoStim = false,
        Resources = false,
        Upgrades = false,
        Flames = false,
        Furniture = false,
        Beartraps = false,
        Barricades = false,
        Pallets = false,
        Vents = false,
        Players = false,
    },

    Settings = {
        Names = true,
        Distance = true,
        AlwaysOnTop = true,
        IgnoreFurniture = true,
        LocationText = true,
        LocationMarkers = true,
        LocationXray = true,
        LocationDistance = true,
        LocationLabelSize = 17,
        LocationMaxDistance = 6000,

        -- Previously created lazily by the Entities page.
        HumanoidValidation = true,
        ExcludePlayers = true, -- legacy compatibility; self-exclusion remains mandatory
        PlayerHealthText = true,
        CreatureDirectionMode = "Behind Only", -- Off / Behind Only / 4-Way / 8-Way
        CreatureBehindAlert = true,
        EntityDetectorEnabled = true,
        EntityDetectorRange = 125,
        EntityDetectorOccludedOnly = false,
        EntityDetectorRequireAggro = false,

        -- Developer camera-assist controls; projectile guidance stays server-authoritative.
        AimAssistEnabled = false,
        AimAssistTargetEntity = "All Creatures",
        AimAssistTargetPart = "Head",
        AimAssistPriority = "Screen Center",
        AimAssistRange = 250,
        AimAssistFOV = 150,
        AimAssistShowFOV = true,
        AimAssistSmoothness = 12,
        AimAssistRequireLOS = true,

        -- Crafting recipe/material guide. This is a local reference and finder;
        -- the game's authoritative CRAFT interaction remains server-owned.
        CraftingFocusEnabled = true,
        CraftingFocusRange = 800,
        CraftingGuideLine = true,

        -- New in this revision.
        MaxDistance = 2000,
        RefreshRate = 8,
        ReducedMotion = false,
        AutoLoadPreset = true,
        PerformanceProfile = "Medium",
        AdaptiveThrottle = true,
        StreamBurstGuard = true,
        PairHighlightsWithLabels = true,
        ShowHelperDiagnostics = false,

        -- Visual clarity and workload controls.
        OutlineOnly = false,
        ShowCategory = false,
        ShowConfidence = false,
        HealthBars = true,
        HealthPercentage = true,
        LabelSize = 13,
        LabelOffset = 27,
        FillOpacity = 16,
        MaxLabels = 120,
        MaxHighlights = 120,
        ScanBatchSize = 24,
        ScanDelayMs = 30,
        ScanBudgetMs = 2.8,
        UpdateBatchSize = 32,
    },
}

-- File persistence is supplied by executor file APIs when available. Without
-- those APIs, `shared` remains the fallback for this live client session.
do
    local saved = BootNamedPreset or BootPreset or shared.UnfoundCrimsonPreset
    if type(saved) == "table" then
        shared.UnfoundCrimsonPreset = saved
        State.Settings.AutoLoadPreset = saved.AutoLoad ~= false

        if saved.AutoLoad ~= false then
            if type(saved.Master) == "boolean" then
                State.Master = saved.Master
            end

            if type(saved.Categories) == "table" then
                for name, current in pairs(State.Categories) do
                    local value = saved.Categories[name]
                    if type(value) == "boolean" then
                        State.Categories[name] = value
                    end
                end
                -- Backward compatibility: the retired Cabinets category becomes Furniture.
                -- Beartraps, Barricades and Pallets are restored independently whenever
                -- those keys exist in an older preset; never fold them into Furniture.
                if saved.Categories.Furniture == nil then
                    State.Categories.Furniture = saved.Categories.Cabinets == true
                end
                -- v3.1.0 preset schema v4 used one combined Furniture switch for
                -- storage furniture, traps, barricades and pallets. Restore that
                -- old combined behavior across the four new standalone toggles.
                if tonumber(saved.Version) == 4 and type(saved.Categories.Furniture) == "boolean" then
                    for _, categoryName in ipairs({"Beartraps", "Barricades", "Pallets"}) do
                        if type(saved.Categories[categoryName]) ~= "boolean" then
                            State.Categories[categoryName] = saved.Categories.Furniture
                        end
                    end
                end
            end

            if type(saved.Settings) == "table" then
                for name, current in pairs(State.Settings) do
                    if name ~= "AutoLoadPreset" then
                        local value = saved.Settings[name]
                        if type(value) == type(current) then
                            State.Settings[name] = value
                        end
                    end
                end
            end

            State.Settings.MaxDistance = math.clamp(
                tonumber(State.Settings.MaxDistance) or 2000, 50, 5000
            )
            State.Settings.LocationMaxDistance = math.clamp(
                tonumber(State.Settings.LocationMaxDistance) or 6000, 250, 10000
            )
            State.Settings.LocationLabelSize = math.clamp(
                math.floor(tonumber(State.Settings.LocationLabelSize) or 17), 12, 22
            )
            State.Settings.EntityDetectorRange = math.clamp(
                math.floor(tonumber(State.Settings.EntityDetectorRange) or 125), 25, 250
            )
            if type(State.Settings.EntityDetectorRequireAggro) ~= "boolean" then
                State.Settings.EntityDetectorRequireAggro = false
            end
            State.Settings.AimAssistRange = math.clamp(
                math.floor(tonumber(State.Settings.AimAssistRange) or 250), 50, 800
            )
            State.Settings.AimAssistFOV = math.clamp(
                math.floor(tonumber(State.Settings.AimAssistFOV) or 150), 30, 500
            )
            if type(State.Settings.AimAssistShowFOV) ~= "boolean" then
                State.Settings.AimAssistShowFOV = true
            end
            State.Settings.AimAssistSmoothness = math.clamp(
                tonumber(State.Settings.AimAssistSmoothness) or 12, 1, 24
            )
            local validAimParts = {Head = true, UpperTorso = true, Root = true, Auto = true}
            if not validAimParts[State.Settings.AimAssistTargetPart] then
                State.Settings.AimAssistTargetPart = "Head"
            end
            local validAimPriorities = {["Screen Center"] = true, Nearest = true, Threat = true}
            if not validAimPriorities[State.Settings.AimAssistPriority] then
                State.Settings.AimAssistPriority = "Screen Center"
            end
            local validAimEntities = {
                ["All Creatures"] = true, Infected = true, Husk = true, Watcher = true,
                Bacteria = true, Skinwalker = true, Worker = true, Mourner = true,
                ["Small Spider"] = true, Spider = true, ["Big Spider"] = true,
                Arachia = true, Broodmother = true, Swarmling = true,
            }
            if not validAimEntities[State.Settings.AimAssistTargetEntity] then
                State.Settings.AimAssistTargetEntity = "All Creatures"
            end
            State.Settings.RefreshRate = math.clamp(
                tonumber(State.Settings.RefreshRate) or 8, 1, 30
            )
            State.Settings.LabelSize = math.clamp(
                math.floor(tonumber(State.Settings.LabelSize) or 13), 10, 18
            )
            State.Settings.MaxLabels = math.clamp(
                math.floor(tonumber(State.Settings.MaxLabels) or 120), 30, 160
            )
            State.Settings.MaxHighlights = math.clamp(
                math.floor(tonumber(State.Settings.MaxHighlights) or 120), 20, 160
            )
            State.Settings.ScanBatchSize = math.clamp(
                math.floor(tonumber(State.Settings.ScanBatchSize) or 24), 10, 100
            )
            State.Settings.ScanBudgetMs = math.clamp(
                tonumber(State.Settings.ScanBudgetMs) or 2.5, 1, 8
            )
            State.Settings.ScanDelayMs = math.clamp(
                math.floor(tonumber(State.Settings.ScanDelayMs) or 20), 10, 150
            )
            State.Settings.UpdateBatchSize = math.clamp(
                math.floor(tonumber(State.Settings.UpdateBatchSize) or 40), 10, 80
            )
            State.Settings.LabelOffset = math.clamp(
                math.floor(tonumber(State.Settings.LabelOffset) or 27), 10, 50
            )
            State.Settings.FillOpacity = math.clamp(
                math.floor(tonumber(State.Settings.FillOpacity) or 16), 5, 35
            )
            local directionMode = State.Settings.CreatureDirectionMode
            if directionMode ~= "Off" and directionMode ~= "Behind Only"
                and directionMode ~= "4-Way" and directionMode ~= "8-Way" then
                State.Settings.CreatureDirectionMode = "Behind Only"
            end
            if type(State.Settings.PlayerHealthText) ~= "boolean" then
                State.Settings.PlayerHealthText = true
            end
            if type(State.Settings.CreatureBehindAlert) ~= "boolean" then
                State.Settings.CreatureBehindAlert = true
            end
            local profile = State.Settings.PerformanceProfile
            if type(saved.Settings) == "table" and saved.Settings.PerformanceProfile == nil then
                -- Older saved presets did not include a named profile.
                State.Settings.PerformanceProfile = "Custom"
            elseif profile ~= "Light" and profile ~= "Medium" and profile ~= "High"
                and profile ~= "Extreme" and profile ~= "Custom" then
                State.Settings.PerformanceProfile = "Medium"
            end
        end
    end
end

-- Hard project invariants: the local character is never eligible for ESP;
-- other players appear only through their dedicated Players category. Creature
-- health readouts remain enabled irrespective of legacy preset values.
State.Settings.ExcludePlayers = true
State.Settings.HealthBars = true
State.Settings.HealthPercentage = true
State.Settings.PairHighlightsWithLabels = true
State.Settings.EntityDetectorRequireAggro = State.Settings.EntityDetectorRequireAggro == true

-- Connect these callbacks to the ESP engine later.
local ApplyingPreset = false

local Hooks = {
    Master = function(value) end,
    Category = function(name,value) end,
    Setting = function(name,value) end,
}

-- Filled in at the bottom of the script and published as shared.UnfoundGUI.
local Interface = {
    State = State,
    Hooks = Hooks,
}

--==============================================================
-- REFERENCE DATABASE
--==============================================================

-- Unified, high-contrast palette. Each category keeps a distinct hue so
-- simultaneous ESP remains easy to read without changing any toggle behavior.
local Categories = {
    -- Saturated, color-blind-conscious hue spacing keeps simultaneous ESP
    -- categories visually distinct at distance and against dark environments.
    {"Creatures","◉",Color3.fromRGB(245,248,255),"Entity detection"},
    {"Weapons","⌁",Color3.fromRGB(255,54,86),"Weapons and melee"},
    {"Ammo","▤",Color3.fromRGB(0,210,255),"Ammunition"},
    {"Armor","⬡",Color3.fromRGB(255,190,45),"Helmets, vests and body armor"},
    {"Hazmat","☣",Color3.fromRGB(190,240,55),"Hazmat and chemical-protection suits"},
    {"Shields","◈",Color3.fromRGB(103,132,255),"Riot and defensive shields"},
    {"Backpacks","▣",Color3.fromRGB(190,108,255),"Small, medium and large backpacks"},
    {"Terminals","▤",Color3.fromRGB(255,162,38),"Admin and interactive terminals"},
    {"Old PCs","▣",Color3.fromRGB(76,190,235),"Legacy computers and workstations"},
    {"Drinks","◒",Color3.fromRGB(55,112,255),"Beverages"},
    {"Food","◈",Color3.fromRGB(239,153,83),"Consumables"},
    {"Medical","+",Color3.fromRGB(55,220,150),"Medical supplies"},
    {"MycoStim","✣",Color3.fromRGB(160,220,105),"MycoStim and symbiosis-related items"},
    {"Resources","◆",Color3.fromRGB(20,180,160),"Materials"},
    {"Upgrades","✧",Color3.fromRGB(245,91,185),"Equipment"},
    {"Flames","♨",Color3.fromRGB(255,104,43),"Fire"},
    {"Furniture","▦",Color3.fromRGB(30,215,196),"Wardrobes, closets, lockers and storage furniture"},
    {"Beartraps","⌑",Color3.fromRGB(255,92,72),"Bear traps, ground traps and snares"},
    {"Barricades","▥",Color3.fromRGB(160,176,196),"Barricades, blockades and defensive barriers"},
    {"Pallets","▤",Color3.fromRGB(190,139,86),"Wooden, cargo and stacked pallets"},
    {"Vents","▤",Color3.fromRGB(120,183,190),"Air vents, ducts, grilles and ventilation shafts"},
    {"Players","♟",Color3.fromRGB(255,105,180),"Other players — name and HP text, no health bar"},
}

local Entities = {
    -- Current ten-entity roster from the newer Lore Archive snapshot.
    "Infected", "Husk", "Watcher", "Bacteria", "Skinwalker", "Worker",
    "Mourner", "Small Spider", "Spider", "Big Spider",
}

local Events = {
    "Crimson Hours","Mutated Forms","Lights Out",
    "Extermination Order","Bloodhunt","Forehead Growth",
}

local Locations = {
    "Industrial Zone","Concrete Zone","Crooked Pillar Room",
    "House","House Inside","Ramps","Small Pillars",
    "Sparta Hole","Staircase","Stop Hole","The Holes",
    "The Middle","The Black Pillars","Windowed Room",
    "Parking Lot",
}

local CategoryColor = {}

for _,entry in ipairs(Categories) do
    CategoryColor[entry[1]] = entry[3]
end

--==============================================================
-- CRAFTING REFERENCE DATABASE
-- Recipes are transcribed from the user's supplied Crafting reference.
-- This tab is a recipe/material finder; actual crafting remains in the game's
-- own server-authoritative CRAFT interaction.
--==============================================================

local function CraftIngredient(name, amount, aliases, anyOf)
    return {
        Name = name,
        Amount = amount,
        Aliases = aliases or {name},
        AnyOf = anyOf == true,
    }
end

local function CraftRecipe(id, name, gives, ingredients, description)
    return {
        Id = id,
        Name = name,
        Gives = gives,
        Ingredients = ingredients,
        Description = description or "",
    }
end

local CraftingRecipes = {
    BAG = {
        CraftRecipe("bag_barbed_wire", "Barbed Wire", "1 Barbed Wire", {
            CraftIngredient("Scrap Metal", 2, {"Scrap Metal", "Scrap"}),
            CraftIngredient("Nails", 1),
        }),
        CraftRecipe("bag_molotov", "Molotov", "1 Molotov", {
            CraftIngredient("Glass Bottle", 1),
            CraftIngredient("Fuel Can", 1, {"Fuel Can", "Fuel Canister"}),
        }),
        CraftRecipe("bag_repair_kit", "Repair Kit", "1 Repair Kit", {
            CraftIngredient("Scrap Metal", 1, {"Scrap Metal", "Scrap"}),
            CraftIngredient("Nails", 1),
            CraftIngredient("Electronic Wire", 1, {"Electronic Wire", "Wire"}),
        }),
        CraftRecipe("bag_noise_grenade", "Noise Grenade", "1 Noise Grenade", {
            CraftIngredient("Glass Bottle", 1),
            CraftIngredient("Nails", 1),
            CraftIngredient("Electronic Wire", 1, {"Electronic Wire", "Wire"}),
        }),
        CraftRecipe("bag_nail_bat", "Nail Bat", "1 Nail Bat", {
            CraftIngredient("Baseball Bat", 1),
            CraftIngredient("Nails", 3),
        }),
        CraftRecipe("bag_crafting_bench", "Crafting Bench", "1 Crafting Bench blueprint", {
            CraftIngredient("Wood Planks", 4, {"Wood Planks", "Wood Plank", "Planks"}),
            CraftIngredient("Scrap Metal", 3, {"Scrap Metal", "Scrap"}),
            CraftIngredient("Nails", 2),
        }, "Creates a placeable blueprint. Hold to build it like furniture. Up to 5 benches; outdoor benches decay after about 10 minutes, while base benches last."),
    },
    BENCH = {
        CraftRecipe("bench_bear_trap", "Bear Trap", "1 Bear Trap", {
            CraftIngredient("Scrap Metal", 3, {"Scrap Metal", "Scrap"}),
            CraftIngredient("Nails", 2),
        }),
        CraftRecipe("bench_heavy_ammo", "Heavy Ammo", "10 Heavy Ammo rounds", {
            CraftIngredient("Gunpowder", 1),
            CraftIngredient("Scrap Metal", 1, {"Scrap Metal", "Scrap"}),
        }),
        CraftRecipe("bench_spike_grenade", "Spike Grenade", "1 Spike Grenade", {
            CraftIngredient("Gunpowder", 1),
            CraftIngredient("Nails", 4),
            CraftIngredient("Scrap Metal", 1, {"Scrap Metal", "Scrap"}),
        }),
        CraftRecipe("bench_pipe_bomb", "Pipe Bomb", "1 Pipe Bomb", {
            CraftIngredient("Gunpowder", 2),
            CraftIngredient("Scrap Metal", 1, {"Scrap Metal", "Scrap"}),
            CraftIngredient("Electronic Wire", 1, {"Electronic Wire", "Wire"}),
        }),
        CraftRecipe("bench_flashbang", "Flashbang", "1 Flashbang", {
            CraftIngredient("Gunpowder", 1),
            CraftIngredient("Scrap Metal", 1, {"Scrap Metal", "Scrap"}),
            CraftIngredient("Light Bulb", 1, {"Light Bulb", "Bulb"}),
        }),
        CraftRecipe("bench_emp_grenade", "EMP Grenade", "1 EMP Grenade", {
            CraftIngredient("Circuit Board", 1),
            CraftIngredient("Battery", 1),
            CraftIngredient("Electronic Wire", 1, {"Electronic Wire", "Wire"}),
        }),
        CraftRecipe("bench_gas_grenade", "Gas Grenade", "1 Gas Grenade", {
            CraftIngredient("Gunpowder", 1),
            CraftIngredient("Scrap Metal", 1, {"Scrap Metal", "Scrap"}),
            CraftIngredient("Fuel Can", 1, {"Fuel Can", "Fuel Canister"}),
        }),
        CraftRecipe("bench_medkit", "Medkit", "1 Medkit", {
            CraftIngredient("Bandages", 2, {"Bandage", "Bandages"}),
            CraftIngredient("Syringe", 1),
        }),
        CraftRecipe("bench_mini_turret", "Mini Turret", "1 Mini Turret", {
            CraftIngredient("Electronic Wire", 1, {"Electronic Wire", "Wire"}),
            CraftIngredient("Battery", 1),
            CraftIngredient("Scrap Metal", 3, {"Scrap Metal", "Scrap"}),
            CraftIngredient("Light Gun (choose one)", 1, {
                "GP X-Calibur", "Glock 19", "Para Ordnance 1911", "1911", "Mac-10", "MP5",
            }, true),
        }, "Consumes the chosen light gun. The turret uses light ammo, holds 100 rounds and has a 45-stud range."),
        CraftRecipe("bench_auto_turret", "Auto Turret", "1 Auto Turret", {
            CraftIngredient("Circuit Board", 1),
            CraftIngredient("Electronic Wire", 2, {"Electronic Wire", "Wire"}),
            CraftIngredient("Battery", 1),
            CraftIngredient("Scrap Metal", 5, {"Scrap Metal", "Scrap"}),
            CraftIngredient("Rifle / Heavy Gun (choose one)", 1, {
                "M4 Carbine", "SIG SG 553", "M249", "Mer & Ker",
            }, true),
        }, "Consumes the chosen rifle/heavy gun. The turret uses heavy ammo, holds 150 rounds and has a 60-stud range."),
        CraftRecipe("bench_motion_sensor", "Motion Sensor", "1 Motion Sensor", {
            CraftIngredient("Circuit Board", 1),
            CraftIngredient("Battery", 1),
            CraftIngredient("Electronic Wire", 1, {"Electronic Wire", "Wire"}),
        }, "Place on a wall or floor. The beam reaches up to 12 studs and marks monster/player crossings for you and your party."),
        CraftRecipe("bench_wood_wall", "Wood Wall", "1 Wood Wall", {
            CraftIngredient("Wood Planks", 4, {"Wood Planks", "Wood Plank", "Planks"}),
            CraftIngredient("Nails", 1),
        }),
        CraftRecipe("bench_short_wall", "Short Wall", "1 Short Wall", {
            CraftIngredient("Wood Planks", 2, {"Wood Planks", "Wood Plank", "Planks"}),
            CraftIngredient("Nails", 1),
        }),
        CraftRecipe("bench_spiked_barricade", "Spiked Barricade", "1 Spiked Barricade", {
            CraftIngredient("Wood Planks", 3, {"Wood Planks", "Wood Plank", "Planks"}),
            CraftIngredient("Nails", 2),
            CraftIngredient("Scrap Metal", 1, {"Scrap Metal", "Scrap"}),
        }),
        CraftRecipe("bench_metal_wall", "Metal Wall", "1 Metal Wall", {
            CraftIngredient("Scrap Metal", 4, {"Scrap Metal", "Scrap"}),
            CraftIngredient("Nails", 2),
        }),
        CraftRecipe("bench_floodlight", "Floodlight", "1 Floodlight", {
            CraftIngredient("Light Bulb", 1, {"Light Bulb", "Bulb"}),
            CraftIngredient("Battery", 1),
            CraftIngredient("Electronic Wire", 1, {"Electronic Wire", "Wire"}),
            CraftIngredient("Scrap Metal", 1, {"Scrap Metal", "Scrap"}),
        }),
    },
}

local function CraftingNormalize(value)
    local text = string.lower(tostring(value or ""))
    text = text:gsub("(%a)(%d)", "%1 %2")
    text = text:gsub("(%d)(%a)", "%1 %2")
    text = text:gsub("[^%w]+", " ")
    text = text:gsub("%s+", " ")
    return text:gsub("^%s+", ""):gsub("%s+$", "")
end

local function CraftingNameMatches(candidate, aliases)
    local candidateName = CraftingNormalize(candidate)
    if candidateName == "" then return false end
    local paddedCandidate = " " .. candidateName .. " "
    for _, alias in ipairs(aliases or {}) do
        local aliasName = CraftingNormalize(alias)
        if aliasName ~= "" and string.find(paddedCandidate, " " .. aliasName .. " ", 1, true) then
            return true
        end
    end
    return false
end

local CraftingRecipeById = {}
for tabName, recipes in pairs(CraftingRecipes) do
    for _, recipe in ipairs(recipes) do
        recipe.Tab = tabName
        CraftingRecipeById[recipe.Id] = recipe
    end
end

local CraftingFocusState = shared.UnfoundCrimsonCraftingFocus
if type(CraftingFocusState) ~= "table" then
    CraftingFocusState = {}
    shared.UnfoundCrimsonCraftingFocus = CraftingFocusState
end
if type(CraftingFocusState.RecipeId) ~= "string" or not CraftingRecipeById[CraftingFocusState.RecipeId] then
    CraftingFocusState.RecipeId = nil
    CraftingFocusState.MaterialName = nil
end

local function CraftingGetSelectedIngredient()
    local recipe = CraftingRecipeById[CraftingFocusState.RecipeId]
    if not recipe then return nil, nil end
    for _, ingredient in ipairs(recipe.Ingredients) do
        if ingredient.Name == CraftingFocusState.MaterialName then
            return ingredient, recipe
        end
    end
    return nil, recipe
end

local function CraftingIsActive()
    return State.Settings.CraftingFocusEnabled == true
        and CraftingGetSelectedIngredient() ~= nil
end

local function CraftingMatchCandidates(candidates, ingredient)
    if not ingredient then return false end
    for _, candidate in ipairs(candidates or {}) do
        if CraftingNameMatches(candidate, ingredient.Aliases) then
            return true
        end
    end
    return false
end

function Interface.SelectCraftingRecipe(recipeId)
    local recipe=CraftingRecipeById[recipeId]
    if not recipe then return false,"Unknown crafting recipe." end
    CraftingFocusState.RecipeId=recipeId
    CraftingFocusState.MaterialName=recipe.Ingredients[1] and recipe.Ingredients[1].Name or nil
    shared.UnfoundCrimsonCraftingFocus=CraftingFocusState
    if Interface.OnCraftingFocusChanged then Interface.OnCraftingFocusChanged() end
    return true,"Selected "..recipe.Name
end

function Interface.SelectCraftingMaterial(materialName)
    local ingredient,recipe=CraftingGetSelectedIngredient()
    if not recipe then return false,"Select a recipe first." end
    local found
    for _,candidate in ipairs(recipe.Ingredients) do
        if candidate.Name==materialName then found=candidate; break end
    end
    if not found then return false,"Material is not part of the selected recipe." end
    CraftingFocusState.MaterialName=found.Name
    shared.UnfoundCrimsonCraftingFocus=CraftingFocusState
    if Interface.OnCraftingFocusChanged then Interface.OnCraftingFocusChanged() end
    return true,"Finding "..found.Name
end

--==============================================================
-- HELPERS
--==============================================================

local function New(class,parent,props)
    local object = Instance.new(class)

    for key,value in pairs(props or {}) do
        object[key] = value
    end

    object.Parent = parent
    return object
end

local function Corner(parent,radius)
    return New("UICorner",parent,{
        CornerRadius = UDim.new(0,radius)
    })
end

local function Stroke(parent,color,thickness,transparency)
    return New("UIStroke",parent,{
        Color = color,
        Thickness = thickness or 1,
        Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    })
end

local function Pad(parent,top,bottom,left,right)
    return New("UIPadding",parent,{
        PaddingTop = UDim.new(0,top),
        PaddingBottom = UDim.new(0,bottom),
        PaddingLeft = UDim.new(0,left),
        PaddingRight = UDim.new(0,right),
    })
end

-- Monotonic layout order: elements appear in the order they are created.
local layoutCounter = 0

local function Next()
    layoutCounter += 1
    return layoutCounter
end

local function IsPointerDown(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

local function IsPointerMove(input)
    return input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch
end

--==============================================================
-- TWEEN REGISTRY
-- A new tween on a property cancels the running tween on that
-- same property, so hover / press / transition tweens never fight.
--==============================================================

local Active = setmetatable({},{__mode = "k"})

local function StopTweens(object)
    local slots = Active[object]

    if not slots then
        return
    end

    for property,tween in pairs(slots) do
        slots[property] = nil
        tween:Cancel()
    end
end

local function MakeTween(object,duration,style,properties,direction)
    local slots = Active[object]

    if not slots then
        slots = {}
        Active[object] = slots
    end

    for property in pairs(properties) do
        local running = slots[property]

        if running then
            slots[property] = nil
            running:Cancel()
        end
    end

    local tween = TS:Create(
        object,
        TweenInfo.new(
            duration,
            style or Enum.EasingStyle.Quart,
            direction or Enum.EasingDirection.Out
        ),
        properties
    )

    for property in pairs(properties) do
        slots[property] = tween
    end

    tween:Play()
    return tween
end

local function Text(parent,value,size,color,bold,wrap)
    return New("TextLabel",parent,{
        BackgroundTransparency = 1,
        Text = value,
        TextSize = size,
        TextColor3 = color,
        Font = bold and Enum.Font.GothamBold
            or Enum.Font.GothamMedium,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        TextWrapped = wrap == true,
        TextTruncate = wrap and Enum.TextTruncate.None
            or Enum.TextTruncate.AtEnd,
    })
end

-- Hover / press feedback for a TextButton. The button must be anchored
-- at its centre so that the press scale shrinks around the middle.
local function Feel(face,normal,hover,onEnter,onLeave)
    local scale = New("UIScale",face,{
        Scale = 1,
    })

    face.MouseEnter:Connect(function()
        MakeTween(face,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = hover,
        })

        if onEnter then
            onEnter()
        end
    end)

    face.MouseLeave:Connect(function()
        MakeTween(face,0.14,Enum.EasingStyle.Quad,{
            BackgroundColor3 = normal,
        })

        MakeTween(scale,0.12,Enum.EasingStyle.Quad,{
            Scale = 1,
        })

        if onLeave then
            onLeave()
        end
    end)

    face.InputBegan:Connect(function(input)
        if IsPointerDown(input) then
            MakeTween(scale,0.07,Enum.EasingStyle.Quad,{
                Scale = 0.94,
            })
        end
    end)

    face.InputEnded:Connect(function(input)
        if IsPointerDown(input) then
            MakeTween(scale,0.2,Enum.EasingStyle.Back,{
                Scale = 1,
            })
        end
    end)

    return scale
end

--==============================================================
-- ICONS (drawn from primitives - no external assets needed)
--==============================================================

local IconShapes = {}

IconShapes.dashboard = function(P)
    P(0.29,0.29,0.38,0.38,{round = 0.22})
    P(0.71,0.29,0.38,0.38,{round = 0.22})
    P(0.29,0.71,0.38,0.38,{round = 0.22})
    P(0.71,0.71,0.38,0.38,{round = 0.22})
end

IconShapes.scanner = function(P)
    P(0.5,0.5,0.76,0.76,{hollow = true,round = 0.5})
    P(0.5,0.5,0.2,0.2,{round = 0.5})
    P(0.64,0.36,0.34,0.08,{rot = -45,round = 0.5})
end

IconShapes.entities = function(P)
    P(0.5,0.3,0.3,0.3,{round = 0.5})
    P(0.5,0.76,0.66,0.36,{round = 0.5})
end

IconShapes.events = function(P)
    P(0.5,0.5,0.78,0.78,{hollow = true,round = 0.5})
    P(0.5,0.35,0.09,0.3,{round = 0.5})
    P(0.62,0.5,0.28,0.09,{round = 0.5})
end

IconShapes.locations = function(P)
    P(0.5,0.4,0.52,0.52,{hollow = true,round = 0.5,thick = 1.8})
    P(0.5,0.4,0.16,0.16,{round = 0.5})
    P(0.5,0.74,0.2,0.2,{rot = 45,round = 0.1})
end

IconShapes.crafting = function(P)
    P(0.5,0.5,0.72,0.72,{hollow=true,round=0.12,thick=1.7})
    P(0.5,0.28,0.38,0.10,{round=0.5})
    P(0.5,0.72,0.38,0.10,{round=0.5})
    P(0.28,0.5,0.10,0.38,{round=0.5})
    P(0.72,0.5,0.10,0.38,{round=0.5})
    P(0.5,0.5,0.19,0.19,{round=0.5})
end

IconShapes.aim = function(P)
    P(0.5,0.5,0.78,0.78,{hollow = true,round = 0.5,thick = 1.7})
    P(0.5,0.5,0.42,0.42,{hollow = true,round = 0.5,thick = 1.4})
    P(0.5,0.5,0.12,0.12,{round = 0.5})
    P(0.5,0.08,0.08,0.2,{round = 0.5})
    P(0.5,0.92,0.08,0.2,{round = 0.5})
    P(0.08,0.5,0.2,0.08,{round = 0.5})
    P(0.92,0.5,0.2,0.08,{round = 0.5})
end

IconShapes.settings = function(P)
    P(0.5,0.22,0.84,0.08,{round = 0.5})
    P(0.5,0.5,0.84,0.08,{round = 0.5})
    P(0.5,0.78,0.84,0.08,{round = 0.5})
    P(0.7,0.22,0.26,0.26,{round = 0.5})
    P(0.3,0.5,0.26,0.26,{round = 0.5})
    P(0.62,0.78,0.26,0.26,{round = 0.5})
end

IconShapes.creatures = function(P)
    P(0.5,0.5,0.9,0.52,{hollow = true,round = 0.5})
    P(0.5,0.5,0.24,0.24,{round = 0.5})
end

IconShapes.weapons = function(P)
    P(0.57,0.43,0.74,0.12,{rot = -45,round = 0.5})
    P(0.38,0.62,0.34,0.1,{rot = 45,round = 0.5})
    P(0.26,0.74,0.13,0.13,{round = 0.5})
end

IconShapes.ammo = function(P)
    P(0.32,0.44,0.24,0.6,{round = 0.5})
    P(0.68,0.44,0.24,0.6,{round = 0.5})
    P(0.5,0.84,0.8,0.1,{round = 0.4})
end

IconShapes.armor = function(P)
    P(0.5,0.36,0.66,0.5,{round = 0.2})
    P(0.5,0.62,0.46,0.46,{rot = 45,round = 0.08})
end

-- Original hazmat-mask / protective-suit glyph, drawn from native UI parts.
IconShapes.hazmat = function(P)
    P(0.5,0.25,0.48,0.34,{hollow = true,round = 0.3,thick = 1.7})
    P(0.5,0.43,0.28,0.12,{round = 0.18})
    P(0.5,0.66,0.5,0.4,{hollow = true,round = 0.16,thick = 1.7})
    P(0.22,0.64,0.16,0.34,{round = 0.35})
    P(0.78,0.64,0.16,0.34,{round = 0.35})
    P(0.39,0.91,0.13,0.16,{round = 0.25})
    P(0.61,0.91,0.13,0.16,{round = 0.25})
end

IconShapes.terminals = function(P)
    P(0.5,0.42,0.76,0.52,{hollow = true,round = 0.12,thick = 1.7})
    P(0.5,0.77,0.12,0.22,{round = 0.3})
    P(0.34,0.9,0.44,0.08,{round = 0.4})
    P(0.5,0.42,0.38,0.06,{round = 0.3})
end

IconShapes["old pcs"] = function(P)
    P(0.5,0.42,0.76,0.54,{hollow = true,round = 0.08,thick = 1.7})
    P(0.5,0.42,0.48,0.06,{round = 0.3})
    P(0.5,0.78,0.11,0.22,{round = 0.3})
    P(0.5,0.91,0.44,0.07,{round = 0.3})
end

IconShapes.drinks = function(P)
    P(0.42,0.5,0.46,0.66,{round = 0.14})
    P(0.76,0.48,0.24,0.32,{hollow = true,round = 0.5})
end

IconShapes.food = function(P)
    P(0.5,0.6,0.62,0.6,{round = 0.5})
    P(0.52,0.22,0.07,0.2,{rot = 15,round = 0.5})
    P(0.68,0.2,0.22,0.12,{rot = -20,round = 0.5})
end

IconShapes.medical = function(P)
    P(0.5,0.5,0.76,0.24,{round = 0.2})
    P(0.5,0.5,0.24,0.76,{round = 0.2})
end

-- MycoStim uses a spore / capsule mark drawn from native UI primitives.
IconShapes.mycostim = function(P)
    P(0.5,0.52,0.42,0.64,{hollow = true,round = 0.45,thick = 1.8})
    P(0.5,0.34,0.13,0.13,{round = 0.5})
    P(0.34,0.55,0.09,0.09,{round = 0.5})
    P(0.66,0.55,0.09,0.09,{round = 0.5})
    P(0.5,0.74,0.09,0.09,{round = 0.5})
end

IconShapes.resources = function(P)
    P(0.5,0.5,0.56,0.56,{hollow = true,rot = 45,round = 0.08})
    P(0.5,0.5,0.26,0.26,{rot = 45,round = 0.08})
end

IconShapes.upgrades = function(P)
    P(0.35,0.36,0.44,0.1,{rot = -45,round = 0.5})
    P(0.65,0.36,0.44,0.1,{rot = 45,round = 0.5})
    P(0.35,0.64,0.44,0.1,{rot = -45,round = 0.5})
    P(0.65,0.64,0.44,0.1,{rot = 45,round = 0.5})
end

IconShapes.flames = function(P)
    P(0.5,0.62,0.56,0.56,{round = 0.5})
    P(0.5,0.4,0.3,0.3,{rot = 45,round = 0.08})
end

IconShapes.furniture = function(P)
    P(0.5,0.5,0.68,0.84,{hollow = true,round = 0.08,thick = 1.7})
    P(0.5,0.36,0.56,0.07,{round = 0.3})
    P(0.5,0.65,0.56,0.07,{round = 0.3})
    P(0.72,0.5,0.06,0.13,{round = 0.5})
end

-- Individual world-object category glyphs remain visually distinct even
-- though a Quick Group can operate on all of them together.
IconShapes.beartraps = function(P)
    P(0.5,0.5,0.76,0.76,{hollow = true,round = 0.5,thick = 1.8})
    P(0.5,0.5,0.76,0.1,{round = 0.5})
    P(0.28,0.5,0.08,0.34,{round = 0.4})
    P(0.72,0.5,0.08,0.34,{round = 0.4})
    P(0.5,0.22,0.16,0.12,{round = 0.4})
end

IconShapes.barricades = function(P)
    P(0.5,0.32,0.88,0.14,{round = 0.2})
    P(0.5,0.55,0.88,0.14,{round = 0.2})
    P(0.28,0.77,0.14,0.28,{round = 0.2})
    P(0.72,0.77,0.14,0.28,{round = 0.2})
    P(0.5,0.55,0.1,0.58,{round = 0.2})
end

IconShapes.pallets = function(P)
    P(0.5,0.25,0.84,0.13,{round = 0.18})
    P(0.5,0.49,0.84,0.13,{round = 0.18})
    P(0.5,0.73,0.84,0.13,{round = 0.18})
    P(0.29,0.88,0.16,0.13,{round = 0.15})
    P(0.71,0.88,0.16,0.13,{round = 0.15})
end

-- Vent grille glyph: frame with parallel air slots, drawn from native UI primitives.
IconShapes.vents = function(P)
    P(0.5,0.5,0.82,0.78,{hollow = true,round = 0.1,thick = 1.8})
    P(0.5,0.29,0.62,0.075,{round = 0.35})
    P(0.5,0.43,0.62,0.075,{round = 0.35})
    P(0.5,0.57,0.62,0.075,{round = 0.35})
    P(0.5,0.71,0.62,0.075,{round = 0.35})
end

IconShapes.backpacks = function(P)
    P(0.5,0.54,0.58,0.66,{hollow = true,round = 0.22,thick = 1.8})
    P(0.5,0.18,0.28,0.18,{hollow = true,round = 0.5,thick = 1.6})
    P(0.5,0.49,0.36,0.15,{round = 0.2})
    P(0.5,0.72,0.28,0.1,{round = 0.3})
end

IconShapes.shields = function(P)
    P(0.5,0.48,0.72,0.78,{hollow = true,round = 0.2,thick = 1.8})
    P(0.5,0.42,0.08,0.48,{round = 0.5})
    P(0.5,0.42,0.42,0.08,{round = 0.5})
end

IconShapes.unknown = function(P)
    P(0.5,0.5,0.72,0.72,{hollow = true,round = 0.5,thick = 1.8})
    P(0.5,0.38,0.08,0.3,{round = 0.5})
    P(0.5,0.68,0.09,0.09,{round = 0.5})
end

IconShapes.players = function(P)
    P(0.5,0.27,0.3,0.3,{round = 0.5})
    P(0.5,0.73,0.62,0.38,{round = 0.5})
    P(0.5,0.73,0.76,0.56,{hollow = true,round = 0.3,thick = 1.4})
end

IconShapes.classes = function(P)
    P(0.5,0.5,0.72,0.72,{hollow = true,rot = 45,round = 0.08,thick = 1.8})
    P(0.5,0.5,0.28,0.28,{round = 0.08})
end

IconShapes.roadmap = function(P)
    P(0.22,0.5,0.1,0.68,{round = 0.4})
    P(0.5,0.5,0.1,0.68,{round = 0.4})
    P(0.78,0.5,0.1,0.68,{round = 0.4})
    P(0.36,0.28,0.3,0.08,{rot = 25,round = 0.5})
    P(0.64,0.72,0.3,0.08,{rot = 25,round = 0.5})
end


IconShapes.utilities = function(P)
    P(0.5,0.5,0.76,0.76,{hollow = true,round = 0.18,thick = 1.7})
    P(0.5,0.5,0.30,0.30,{round = 0.5})
    P(0.5,0.15,0.08,0.18,{round = 0.3})
    P(0.5,0.85,0.08,0.18,{round = 0.3})
    P(0.15,0.5,0.18,0.08,{round = 0.3})
    P(0.85,0.5,0.18,0.08,{round = 0.3})
end

IconShapes.minimize = function(P)
    P(0.5,0.5,0.72,0.12,{round = 0.5})
end

IconShapes.close = function(P)
    P(0.5,0.5,0.84,0.12,{rot = 45,round = 0.5})
    P(0.5,0.5,0.84,0.12,{rot = -45,round = 0.5})
end

IconShapes.chevron = function(P)
    P(0.34,0.5,0.5,0.12,{rot = 45,round = 0.5})
    P(0.66,0.5,0.5,0.12,{rot = -45,round = 0.5})
end

local function Icon(parent,kind,color,size)
    local holder = New("Frame",parent,{
        Name = "Icon",
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(size,size),
    })

    local parts = {}

    local function P(x,y,w,h,opt)
        opt = opt or {}

        local piece = New("Frame",holder,{
            AnchorPoint = Vector2.new(0.5,0.5),
            Position = UDim2.fromScale(x,y),
            Size = UDim2.fromScale(w,h),
            BackgroundColor3 = color,
            BackgroundTransparency = opt.hollow and 1 or 0,
            BorderSizePixel = 0,
            Rotation = opt.rot or 0,
        })

        if opt.round then
            New("UICorner",piece,{
                CornerRadius = UDim.new(opt.round,0),
            })
        end

        local outline

        if opt.hollow then
            outline = New("UIStroke",piece,{
                Color = color,
                Thickness = opt.thick or 1.5,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            })
        end

        parts[#parts+1] = {
            Piece = piece,
            Outline = outline,
        }
    end

    local build = IconShapes[kind]

    if build then
        build(P)
    end

    local api = {
        Frame = holder,
    }

    function api.SetColor(newColor,animate)
        for _,part in ipairs(parts) do
            local target = part.Outline or part.Piece
            local property = part.Outline and "Color" or "BackgroundColor3"

            if animate then
                MakeTween(target,0.16,Enum.EasingStyle.Quad,{
                    [property] = newColor,
                })
            else
                StopTweens(target)
                target[property] = newColor
            end
        end
    end

    return api
end

local function Logo(parent,size)
    local box = New("Frame",parent,{
        Name = "Logo",
        Size = UDim2.fromOffset(size,size),
        BackgroundColor3 = Color3.fromRGB(19,12,17),
        BorderSizePixel = 0,
        ClipsDescendants = true,
    })
    Corner(box,math.floor(size*0.29))
    Stroke(box,T.BrightRed,1.25,0.22)

    local scale = size / 32
    local function mark(x,y,w,h,color,rotation,radius)
        local part = New("Frame",box,{
            AnchorPoint = Vector2.new(0.5,0.5),
            Position = UDim2.fromOffset(x*scale,y*scale),
            Size = UDim2.fromOffset(w*scale,h*scale),
            BackgroundColor3 = color,
            BorderSizePixel = 0,
            Rotation = rotation or 0,
        })
        Corner(part,(radius or 2)*scale)
        return part
    end

    -- Four open corner brackets form an original scan-frame mark.
    local c = T.BrightRed
    mark(9,8,7,2,c,0,1)
    mark(8,9,2,7,c,0,1)
    mark(23,8,7,2,c,0,1)
    mark(24,9,2,7,c,0,1)
    mark(9,24,7,2,c,0,1)
    mark(8,23,2,7,c,0,1)
    mark(23,24,7,2,c,0,1)
    mark(24,23,2,7,c,0,1)

    -- Central diamond and scanning line stay crisp at small sizes.
    mark(16,16,10,10,T.Red,45,1)
    mark(16,16,3,3,T.White,0,1)
    mark(16,16,18,1.2,Color3.fromRGB(255,122,135),0,1)

    local accent = New("Frame",box,{
        Position = UDim2.new(0,0,1,-2),
        Size = UDim2.new(1,0,0,2),
        BackgroundColor3 = T.Red,
        BorderSizePixel = 0,
    })
    return box
end

--==============================================================
-- SCREEN GUI
--==============================================================

local GUI = New("ScreenGui",PlayerGui,{
    Name = "UnfoundCrimsonGUI",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 100,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})


--==============================================================
-- WANTED ITEM WATCHLIST + PROMINENT FOUND NOTIFICATION
-- The watchlist survives script re-runs in this live client session.
-- World discovery and local inventory/equip events use separate dedupe keys.
--==============================================================

local WantedItems = shared.UnfoundCrimsonWantedItems
if type(WantedItems) ~= "table" then
    WantedItems = {}
    shared.UnfoundCrimsonWantedItems = WantedItems
end

local MAX_WANTED_ITEMS = 20
local MAX_WANTED_NAME_LENGTH = 48
do
local WantedToastToken = 0
local WantedNotifiedTargets = setmetatable({}, {__mode = "k"})
local WantedLastToastByName = {}
local WantedRefreshCallback

local function NormalizeWantedName(value)
    if type(value) ~= "string" then
        return ""
    end
    local normalized = string.lower(value)
    normalized = normalized:gsub("(%a)(%d)", "%1 %2")
    normalized = normalized:gsub("(%d)(%a)", "%1 %2")
    normalized = normalized:gsub("[^%w]+", " ")
    normalized = normalized:gsub("%s+", " ")
    normalized = normalized:gsub("^%s+", ""):gsub("%s+$", "")
    return normalized
end

local function CleanWantedName(value)
    if type(value) ~= "string" then
        return nil
    end
    local cleaned = value:gsub("[%c]", " "):gsub("%s+", " ")
    cleaned = cleaned:gsub("^%s+", ""):gsub("%s+$", "")
    if cleaned == "" then
        return nil
    end
    return string.sub(cleaned, 1, MAX_WANTED_NAME_LENGTH)
end

-- Sanitize session state after a script reload; retain order and unique names.
do
    local sanitized = {}
    local seen = {}
    for _, value in ipairs(WantedItems) do
        local cleaned = CleanWantedName(value)
        local key = cleaned and NormalizeWantedName(cleaned) or ""
        if key ~= "" and not seen[key] and #sanitized < MAX_WANTED_ITEMS then
            seen[key] = true
            sanitized[#sanitized + 1] = cleaned
        end
    end
    table.clear(WantedItems)
    for _, value in ipairs(sanitized) do
        WantedItems[#WantedItems + 1] = value
    end
end

local function FindWantedMatch(candidate)
    local candidateKey = NormalizeWantedName(candidate)
    if candidateKey == "" then
        return nil, nil
    end
    local paddedCandidate = " " .. candidateKey .. " "
    for _, wantedName in ipairs(WantedItems) do
        local wantedKey = NormalizeWantedName(wantedName)
        if wantedKey ~= "" then
            if candidateKey == wantedKey
                or string.find(paddedCandidate, " " .. wantedKey .. " ", 1, true) then
                return wantedName, wantedKey
            end
        end
    end
    return nil, nil
end

function Interface.GetWantedItems()
    local copy = {}
    for index, value in ipairs(WantedItems) do
        copy[index] = value
    end
    return copy
end

function Interface.AddWantedItem(value)
    local cleaned = CleanWantedName(value)
    if not cleaned then
        return false, "Enter an item name first."
    end
    local key = NormalizeWantedName(cleaned)
    for _, existing in ipairs(WantedItems) do
        if NormalizeWantedName(existing) == key then
            return false, "That item is already on your watchlist."
        end
    end
    if #WantedItems >= MAX_WANTED_ITEMS then
        return false, "Watchlist is full (20 items). Remove one before adding another."
    end
    WantedItems[#WantedItems + 1] = cleaned
    for _, targetNotifications in pairs(WantedNotifiedTargets) do
        targetNotifications[key .. ":World"] = nil
        targetNotifications[key .. ":Inventory"] = nil
        targetNotifications[key .. ":Equipped"] = nil
    end
    WantedLastToastByName[key .. ":World"] = nil
    WantedLastToastByName[key .. ":Inventory"] = nil
    WantedLastToastByName[key .. ":Equipped"] = nil
    shared.UnfoundCrimsonWantedItems = WantedItems
    if WantedRefreshCallback then
        WantedRefreshCallback()
    end
    if Interface.OnWantedItemAdded then
        pcall(Interface.OnWantedItemAdded, cleaned)
    end
    return true, "Watching for " .. cleaned .. "."
end

function Interface.RemoveWantedItem(value)
    local key = NormalizeWantedName(value)
    if key == "" then
        return false
    end
    for index = #WantedItems, 1, -1 do
        if NormalizeWantedName(WantedItems[index]) == key then
            table.remove(WantedItems, index)
            shared.UnfoundCrimsonWantedItems = WantedItems
            if WantedRefreshCallback then
                WantedRefreshCallback()
            end
            return true
        end
    end
    return false
end

function Interface.ClearWantedItems()
    table.clear(WantedItems)
    table.clear(WantedNotifiedTargets)
    table.clear(WantedLastToastByName)
    shared.UnfoundCrimsonWantedItems = WantedItems
    if WantedRefreshCallback then
        WantedRefreshCallback()
    end
    return true
end

local WantedToast = New("CanvasGroup", GUI, {
    Name = "WantedItemToast",
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 0, -94),
    Size = UDim2.new(1, -24, 0, 82),
    BackgroundTransparency = 1,
    GroupTransparency = 1,
    Visible = false,
    ZIndex = 200,
})
New("UISizeConstraint", WantedToast, {
    MinSize = Vector2.new(280, 82),
    MaxSize = Vector2.new(410, 82),
})

local WantedToastBody = New("Frame", WantedToast, {
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = T.Panel,
    BorderSizePixel = 0,
    ZIndex = 201,
})
Corner(WantedToastBody, 12)
local WantedToastStroke = Stroke(WantedToastBody, T.BrightRed, 1.5, 0.05)

local WantedToastAccent = New("Frame", WantedToastBody, {
    Position = UDim2.fromOffset(0, 10),
    Size = UDim2.fromOffset(4, 62),
    BackgroundColor3 = T.BrightRed,
    BorderSizePixel = 0,
    ZIndex = 202,
})
Corner(WantedToastAccent, 3)

local WantedToastIcon = New("Frame", WantedToastBody, {
    Position = UDim2.fromOffset(15, 17),
    Size = UDim2.fromOffset(46, 46),
    BackgroundColor3 = T.DarkRed,
    BorderSizePixel = 0,
    ZIndex = 202,
})
Corner(WantedToastIcon, 10)
local WantedToastIconLabel = Text(WantedToastIcon, "!", 25, T.White, true)
WantedToastIconLabel.Size = UDim2.fromScale(1, 1)
WantedToastIconLabel.TextXAlignment = Enum.TextXAlignment.Center
WantedToastIconLabel.ZIndex = 203

local WantedToastTitle = Text(WantedToastBody, "WANTED ITEM FOUND", 10, T.BrightRed, true)
WantedToastTitle.Position = UDim2.fromOffset(73, 11)
WantedToastTitle.Size = UDim2.new(1, -88, 0, 17)
WantedToastTitle.ZIndex = 203

local WantedToastName = Text(WantedToastBody, "Item", 17, T.White, true)
WantedToastName.Position = UDim2.fromOffset(73, 29)
WantedToastName.Size = UDim2.new(1, -88, 0, 23)
WantedToastName.ZIndex = 203

local WantedToastDetail = Text(WantedToastBody, "Detected nearby", 11, T.Muted, false)
WantedToastDetail.Position = UDim2.fromOffset(73, 54)
WantedToastDetail.Size = UDim2.new(1, -88, 0, 17)
WantedToastDetail.ZIndex = 203

function Interface.ShowWantedToast(name, detail, color, eventTitle)
    WantedToastToken += 1
    local token = WantedToastToken
    color = typeof(color) == "Color3" and color or T.BrightRed
    WantedToastTitle.Text = eventTitle or "WANTED ITEM FOUND"
    WantedToastTitle.TextColor3 = color
    WantedToastName.Text = tostring(name or "Wanted item detected")
    WantedToastDetail.Text = tostring(detail or "Detected")
    WantedToastAccent.BackgroundColor3 = color
    WantedToastStroke.Color = color
    WantedToastIcon.BackgroundColor3 = color:Lerp(T.Background, 0.72)
    WantedToast.Position = UDim2.new(0.5, 0, 0, -94)
    WantedToast.Visible = true
    StopTweens(WantedToast)
    WantedToast.GroupTransparency = 1
    MakeTween(WantedToast, 0.22, Enum.EasingStyle.Quart, {
        Position = UDim2.new(0.5, 0, 0, 18),
        GroupTransparency = 0,
    })
    task.delay(4.2, function()
        if token ~= WantedToastToken or not WantedToast.Parent then
            return
        end
        MakeTween(WantedToast, 0.24, Enum.EasingStyle.Quad, {
            Position = UDim2.new(0.5, 0, 0, -94),
            GroupTransparency = 1,
        })
        task.delay(0.27, function()
            if token == WantedToastToken and WantedToast.Parent then
                WantedToast.Visible = false
            end
        end)
    end)
end

-- A persistent screen-space guide points from the lower HUD toward the
-- currently-found wanted object. It clamps off-screen targets to the viewport
-- edge, so a target behind the camera still produces a useful direction cue.
local WantedPointerTarget = nil
local WantedPointerName = ""
local WantedPointerColor = T.BrightRed
local WantedPointerExpires = 0
local WantedPointerOverlay = New("Frame", GUI, {
    Name = "WantedItemDirectionGuide",
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Visible = false,
    ZIndex = 180,
})
local WantedPointerLine = New("Frame", WantedPointerOverlay, {
    AnchorPoint = Vector2.new(0, 0.5),
    Position = UDim2.fromOffset(0, 0),
    Size = UDim2.fromOffset(1, 3),
    BackgroundColor3 = T.BrightRed,
    BorderSizePixel = 0,
    ZIndex = 180,
})
Corner(WantedPointerLine, 2)
local WantedPointerHead = New("Frame", WantedPointerOverlay, {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Size = UDim2.fromOffset(14, 14),
    BackgroundColor3 = T.BrightRed,
    BorderSizePixel = 0,
    ZIndex = 181,
})
Corner(WantedPointerHead, 7)
Stroke(WantedPointerHead, T.White, 1.2, 0.05)
local WantedPointerLabel = New("Frame", WantedPointerOverlay, {
    Size = UDim2.fromOffset(190, 42),
    BackgroundColor3 = T.Panel,
    BorderSizePixel = 0,
    ZIndex = 182,
})
Corner(WantedPointerLabel, 8)
local WantedPointerLabelStroke = Stroke(WantedPointerLabel, T.BrightRed, 1.2, 0.12)
local WantedPointerNameLabel = Text(WantedPointerLabel, "WANTED ITEM", 12, T.White, true)
WantedPointerNameLabel.Position = UDim2.fromOffset(9, 3)
WantedPointerNameLabel.Size = UDim2.new(1, -18, 0, 18)
WantedPointerNameLabel.ZIndex = 183
local WantedPointerMetaLabel = Text(WantedPointerLabel, "FOLLOW THE LINE", 10, T.Muted, true)
WantedPointerMetaLabel.Position = UDim2.fromOffset(9, 21)
WantedPointerMetaLabel.Size = UDim2.new(1, -18, 0, 16)
WantedPointerMetaLabel.ZIndex = 183

local function ResolveWantedPointerPart(target)
    if not target or not target.Parent then
        return nil
    end
    if target:IsA("BasePart") then
        return target
    end
    if target:IsA("Tool") then
        local handle = target:FindFirstChild("Handle", true)
        if handle and handle:IsA("BasePart") then
            return handle
        end
    end
    if target:IsA("Model") or target:IsA("Tool") then
        if target:IsA("Model") and target.PrimaryPart and target.PrimaryPart:IsA("BasePart") then
            return target.PrimaryPart
        end
        for _, name in ipairs({"HumanoidRootPart", "Handle", "RootPart", "UpperTorso", "Torso", "Head"}) do
            local part = target:FindFirstChild(name, true)
            if part and part:IsA("BasePart") then
                return part
            end
        end
        return target:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

function Interface.HideWantedPointer()
    WantedPointerTarget = nil
    WantedPointerExpires = 0
    WantedPointerOverlay.Visible = false
end

function Interface.ShowWantedPointer(name, target, color, duration)
    if not target or not target.Parent then
        return false
    end
    WantedPointerTarget = target
    WantedPointerName = tostring(name or target.Name or "Wanted item")
    WantedPointerColor = typeof(color) == "Color3" and color or T.BrightRed
    WantedPointerExpires = os.clock() + math.clamp(tonumber(duration) or 9, 2, 20)
    WantedPointerNameLabel.Text = string.upper(WantedPointerName)
    WantedPointerLabelStroke.Color = WantedPointerColor
    WantedPointerLine.BackgroundColor3 = WantedPointerColor
    WantedPointerHead.BackgroundColor3 = WantedPointerColor
    WantedPointerOverlay.Visible = true
    return true
end

Connect(RunService.RenderStepped, function()
    local target = WantedPointerTarget
    if not target then
        return
    end
    if os.clock() >= WantedPointerExpires or not target.Parent or not target:IsDescendantOf(Workspace) then
        Interface.HideWantedPointer()
        return
    end
    local part = ResolveWantedPointerPart(target)
    local camera = Workspace.CurrentCamera
    if not part or not camera then
        Interface.HideWantedPointer()
        return
    end
    local view = camera.ViewportSize
    local projected, onScreen = camera:WorldToViewportPoint(part.Position)
    local point = Vector2.new(projected.X, projected.Y)
    if projected.Z <= 0 then
        point = Vector2.new(view.X - point.X, view.Y - point.Y)
    end
    point = Vector2.new(
        math.clamp(point.X, 22, math.max(22, view.X - 22)),
        math.clamp(point.Y, 34, math.max(34, view.Y - 34))
    )
    local startPoint = Vector2.new(view.X * 0.5, view.Y - 62)
    local delta = point - startPoint
    local length = math.max(1, delta.Magnitude)
    WantedPointerLine.Position = UDim2.fromOffset(startPoint.X, startPoint.Y)
    WantedPointerLine.Size = UDim2.fromOffset(length, onScreen and 3 or 4)
    WantedPointerLine.Rotation = math.deg(math.atan2(delta.Y, delta.X))
    WantedPointerHead.Position = UDim2.fromOffset(point.X, point.Y)
    local labelX = math.clamp(point.X + 16, 8, math.max(8, view.X - 198))
    local labelY = math.clamp(point.Y - 48, 8, math.max(8, view.Y - 50))
    if point.X > view.X * 0.72 then
        labelX = math.clamp(point.X - 206, 8, math.max(8, view.X - 198))
    end
    WantedPointerLabel.Position = UDim2.fromOffset(labelX, labelY)
    local character = Player.Character
    local root = character and (character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart)
    if root and root:IsA("BasePart") then
        local distance = (root.Position - part.Position).Magnitude
        WantedPointerMetaLabel.Text = string.format("FOLLOW LINE  •  %d STUDS  •  %s", math.floor(distance + 0.5), onScreen and "ON SCREEN" or "OFF SCREEN")
    else
        WantedPointerMetaLabel.Text = onScreen and "FOLLOW LINE  •  ON SCREEN" or "FOLLOW LINE  •  OFF SCREEN"
    end
end)

function Interface.NotifyWantedItem(name, categoryName, distance, target, eventType)
    local wantedName, wantedKey = FindWantedMatch(name)
    if not wantedName then
        return false
    end

    local eventKey = eventType or "World"
    if target then
        local targetNotifications = WantedNotifiedTargets[target]
        if not targetNotifications then
            targetNotifications = {}
            WantedNotifiedTargets[target] = targetNotifications
        end
        local dedupeKey = wantedKey .. ":" .. eventKey
        if targetNotifications[dedupeKey] then
            return false
        end
        targetNotifications[dedupeKey] = true
    end

    local now = os.clock()
    local cooldownKey = wantedKey .. ":" .. eventKey
    if now - (WantedLastToastByName[cooldownKey] or -math.huge) < 2.0 then
        return false
    end
    WantedLastToastByName[cooldownKey] = now

    local detail
    if eventKey == "Equipped" then
        detail = "Equipped by you"
    elseif eventKey == "Inventory" then
        detail = "Added to your inventory"
    else
        detail = tostring(categoryName or "Item")
        if tonumber(distance) then
            detail = detail .. "  •  " .. tostring(math.floor(distance + 0.5)) .. " studs"
        else
            detail = detail .. "  •  detected"
        end
    end

    local wantedColor = CategoryColor[categoryName] or T.BrightRed
    Interface.ShowWantedToast(
        wantedName,
        detail,
        wantedColor,
        eventKey == "Equipped" and "WANTED ITEM EQUIPPED"
            or eventKey == "Inventory" and "WANTED ITEM ACQUIRED"
            or "WANTED ITEM FOUND"
    )
    if eventKey == "World" and target then
        Interface.ShowWantedPointer(wantedName, target, wantedColor, 9)
    end
    return true, wantedName
end
end -- wanted notification UI scope; Interface callbacks retain the live objects

--==============================================================
-- CRAFTING MATERIAL GUIDE LINE
-- Separate from the wanted-item pointer so both guidance systems may coexist.
--==============================================================

local CraftGuideTarget = nil
local CraftGuideName = ""
local CraftGuideAmount = 1
local CraftGuideOverlay = New("Frame",GUI,{Name="CraftingMaterialGuide",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Visible=false,ZIndex=220})
local CraftGuideLine = New("Frame",CraftGuideOverlay,{Name="GuideLine",AnchorPoint=Vector2.new(0,0.5),Size=UDim2.fromOffset(0,3),BackgroundColor3=Color3.fromRGB(255,211,83),BorderSizePixel=0,ZIndex=221})
Corner(CraftGuideLine,3)
local CraftGuideDot = New("Frame",CraftGuideOverlay,{Name="GuideDot",AnchorPoint=Vector2.new(0.5,0.5),Size=UDim2.fromOffset(14,14),BackgroundColor3=Color3.fromRGB(255,211,83),BorderSizePixel=0,ZIndex=222})
Corner(CraftGuideDot,7)
Stroke(CraftGuideDot,Color3.fromRGB(255,248,210),1,0.05)
local CraftGuideLabel = New("Frame",CraftGuideOverlay,{Name="GuideLabel",Size=UDim2.fromOffset(220,42),BackgroundColor3=Color3.fromRGB(27,23,12),BorderSizePixel=0,ZIndex=222})
Corner(CraftGuideLabel,8)
Stroke(CraftGuideLabel,Color3.fromRGB(255,211,83),1.2,0.08)
local CraftGuideTitle = Text(CraftGuideLabel,"CRAFT MATERIAL",10,Color3.fromRGB(255,211,83),true)
CraftGuideTitle.Position=UDim2.fromOffset(10,4); CraftGuideTitle.Size=UDim2.new(1,-18,0,15); CraftGuideTitle.ZIndex=223
local CraftGuideMeta = Text(CraftGuideLabel,"SEARCHING...",10,T.White,true)
CraftGuideMeta.Position=UDim2.fromOffset(10,21); CraftGuideMeta.Size=UDim2.new(1,-18,0,15); CraftGuideMeta.ZIndex=223

function Interface.HideCraftingGuide()
    CraftGuideTarget=nil
    CraftGuideOverlay.Visible=false
end

function Interface.SetCraftingGuideTarget(target,materialName,amount)
    if not target or not target.Parent or not target:IsDescendantOf(Workspace) or not State.Settings.CraftingGuideLine then
        Interface.HideCraftingGuide()
        return false
    end
    CraftGuideTarget=target
    CraftGuideName=tostring(materialName or "Material")
    CraftGuideAmount=math.max(1,math.floor(tonumber(amount) or 1))
    CraftGuideTitle.Text="FIND  •  "..string.upper(CraftGuideName)
    CraftGuideMeta.Text="NEED x"..tostring(CraftGuideAmount).."  •  FOLLOW GOLD LINE"
    CraftGuideOverlay.Visible=true
    return true
end

Connect(RunService.RenderStepped,function()
    if not CraftGuideOverlay.Visible then return end
    local target=CraftGuideTarget
    if not target or not target.Parent or not target:IsDescendantOf(Workspace) then
        Interface.HideCraftingGuide()
        return
    end
    local part
    if target:IsA("BasePart") then part=target
    elseif target:IsA("Model") or target:IsA("Tool") then
        part=target.PrimaryPart or target:FindFirstChild("Handle") or target:FindFirstChildWhichIsA("BasePart",true)
    end
    local camera=Workspace.CurrentCamera
    if not part or not camera then Interface.HideCraftingGuide(); return end
    local view=camera.ViewportSize
    local projected,onScreen=camera:WorldToViewportPoint(part.Position)
    local point=Vector2.new(projected.X,projected.Y)
    if projected.Z<=0 then point=Vector2.new(view.X-point.X,view.Y-point.Y) end
    point=Vector2.new(math.clamp(point.X,18,math.max(18,view.X-18)),math.clamp(point.Y,34,math.max(34,view.Y-34)))
    local origin=Vector2.new(view.X*0.22,view.Y-76)
    local delta=point-origin
    local length=math.max(1,delta.Magnitude)
    CraftGuideLine.Position=UDim2.fromOffset(origin.X,origin.Y)
    CraftGuideLine.Size=UDim2.fromOffset(length,3)
    CraftGuideLine.Rotation=math.deg(math.atan2(delta.Y,delta.X))
    CraftGuideDot.Position=UDim2.fromOffset(point.X,point.Y)
    local labelX=math.clamp(point.X+18,8,math.max(8,view.X-228))
    if point.X>view.X*0.7 then labelX=math.clamp(point.X-228,8,math.max(8,view.X-228)) end
    local labelY=math.clamp(point.Y-48,8,math.max(8,view.Y-50))
    CraftGuideLabel.Position=UDim2.fromOffset(labelX,labelY)
    local character=Player.Character
    local root=character and (character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart)
    if root and root:IsA("BasePart") then
        local distance=(root.Position-part.Position).Magnitude
        CraftGuideMeta.Text=string.format("NEED x%d  •  %d STUDS  •  %s",CraftGuideAmount,math.floor(distance+0.5),onScreen and "VISIBLE" or "OFF SCREEN")
    else
        CraftGuideMeta.Text=onScreen and "FOLLOW GOLD LINE  •  VISIBLE" or "FOLLOW GOLD LINE  •  OFF SCREEN"
    end
end)

-- Compact creature-awareness alert. It remains separate from Main so the
-- warning can stay visible while the admin window is minimized or hidden.
local CreatureAlertHUD = New("Frame",GUI,{
    Name = "CreatureBehindAlert",
    AnchorPoint = Vector2.new(0.5,0),
    Position = UDim2.new(0.5,0,0,12),
    Size = UDim2.fromOffset(310,34),
    BackgroundColor3 = Color3.fromRGB(43,13,20),
    BackgroundTransparency = 0.08,
    BorderSizePixel = 0,
    Visible = false,
    ZIndex = 80,
})
Corner(CreatureAlertHUD,9)
Stroke(CreatureAlertHUD,Color3.fromRGB(255,65,95),1,0.12)
local CreatureAlertText = Text(CreatureAlertHUD,"CREATURE BEHIND YOU",11,Color3.fromRGB(255,225,232),true)
CreatureAlertText.Position = UDim2.fromOffset(10,0)
CreatureAlertText.Size = UDim2.new(1,-20,1,0)
CreatureAlertText.TextXAlignment = Enum.TextXAlignment.Center
CreatureAlertText.ZIndex = 81


-- Entity Detector has its own compact alert card so it does not compete with
-- the creature-behind warning or the wanted-item toast.
local EntityDetectorHUD = New("CanvasGroup", GUI, {
    Name = "EntityDetectorAlert",
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -14, 0, 14),
    Size = UDim2.fromOffset(300, 78),
    BackgroundTransparency = 1,
    GroupTransparency = 1,
    Visible = false,
    ZIndex = 90,
})
local EntityDetectorBody = New("Frame", EntityDetectorHUD, {
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.fromRGB(13, 23, 30),
    BorderSizePixel = 0,
    ZIndex = 90,
})
Corner(EntityDetectorBody, 10)
Stroke(EntityDetectorBody, Color3.fromRGB(76, 205, 190), 1.2, 0.12)
local EntityDetectorAccent = New("Frame", EntityDetectorBody, {
    Position = UDim2.fromOffset(0, 9),
    Size = UDim2.fromOffset(4, 60),
    BackgroundColor3 = Color3.fromRGB(76, 205, 190),
    BorderSizePixel = 0,
    ZIndex = 91,
})
Corner(EntityDetectorAccent, 3)
local EntityDetectorTitle = Text(EntityDetectorBody, "ENTITY DETECTOR  //  PULSE", 10, Color3.fromRGB(100, 230, 211), true)
EntityDetectorTitle.Position = UDim2.fromOffset(14, 8)
EntityDetectorTitle.Size = UDim2.new(1, -24, 0, 16)
EntityDetectorTitle.ZIndex = 92
local EntityDetectorMain = Text(EntityDetectorBody, "No entities detected", 14, T.White, true)
EntityDetectorMain.Position = UDim2.fromOffset(14, 27)
EntityDetectorMain.Size = UDim2.new(1, -24, 0, 22)
EntityDetectorMain.ZIndex = 92
local EntityDetectorMeta = Text(EntityDetectorBody, "WAITING FOR SCAN", 10, T.Muted, true)
EntityDetectorMeta.Position = UDim2.fromOffset(14, 51)
EntityDetectorMeta.Size = UDim2.new(1, -24, 0, 17)
EntityDetectorMeta.ZIndex = 92
local EntityDetectorToastToken = 0
function Interface.ShowEntityDetectorAlert(mainText, metaText, noThreat)
    EntityDetectorToastToken += 1
    local token = EntityDetectorToastToken
    EntityDetectorMain.Text = tostring(mainText or "Scan complete")
    EntityDetectorMeta.Text = string.upper(tostring(metaText or "SCAN COMPLETE"))
    local accent = noThreat and Color3.fromRGB(90, 190, 145) or Color3.fromRGB(76, 205, 190)
    EntityDetectorAccent.BackgroundColor3 = accent
    EntityDetectorTitle.TextColor3 = accent
    EntityDetectorHUD.Visible = true
    StopTweens(EntityDetectorHUD)
    EntityDetectorHUD.GroupTransparency = 0
    task.delay(4.8, function()
        if token == EntityDetectorToastToken and EntityDetectorHUD.Parent then
            MakeTween(EntityDetectorHUD, 0.2, Enum.EasingStyle.Quad, {GroupTransparency = 1})
            task.delay(0.22, function()
                if token == EntityDetectorToastToken and EntityDetectorHUD.Parent then
                    EntityDetectorHUD.Visible = false
                end
            end)
        end
    end)
end

--==============================================================
-- SCREEN BOUNDS
--==============================================================

local function Viewport()
    local camera = Workspace.CurrentCamera
    local view = camera and camera.ViewportSize

    if not view or view.X < 200 or view.Y < 200 then
        return Vector2.new(1280,720)
    end

    return view
end

local function FitScale()
    local view = Viewport()

    return math.clamp(
        math.min(
            1,
            (view.X-24)/BASE_W,
            (view.Y-24)/BASE_H
        ),
        0.35,
        1
    )
end

local function ClampAxis(value,half,limit)
    local low = half+EDGE_MARGIN
    local high = limit-half-EDGE_MARGIN

    if low > high then
        return limit/2
    end

    return math.clamp(value,low,high)
end

local function ClampCenter(x,y,halfW,halfH)
    local view = Viewport()

    return ClampAxis(x,halfW,view.X),
        ClampAxis(y,halfH,view.Y)
end

--==============================================================
-- MAIN WINDOW SHELL
-- Main is centre-anchored so rotation and scaling pivot on the
-- middle of the window, which the black-hole effect relies on.
--==============================================================

local CornerList = {}
local Fades = {}

local function Ring(parent,color,thickness,transparency,radius,fade)
    local frame = New("Frame",parent,{
        Name = "Ring",
        Size = UDim2.fromScale(1,1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    })

    local corner = Corner(frame,radius)
    local stroke = Stroke(frame,color,thickness,transparency)

    if fade then
        CornerList[#CornerList+1] = corner

        Fades[#Fades+1] = {
            Stroke = stroke,
            Base = transparency,
        }
    end

    return frame,stroke
end

local Main = New("Frame",GUI,{
    Name = "MainWindow",
    AnchorPoint = Vector2.new(0.5,0.5),
    Position = UDim2.fromOffset(640,360),
    Size = UDim2.fromOffset(BASE_W,BASE_H),
    BackgroundColor3 = T.Background,
    BorderSizePixel = 0,
    Visible = true,
})

local MainCorner = Corner(Main,CORNER)
CornerList[#CornerList+1] = MainCorner

local UIScale = New("UIScale",Main,{
    Scale = 1,
})

-- Soft shadow: stacked hollow strokes, so nothing covers the window.
Ring(Main,Color3.new(0,0,0),22,0.94,CORNER,true)
Ring(Main,Color3.new(0,0,0),14,0.9,CORNER,true)
Ring(Main,Color3.new(0,0,0),8,0.84,CORNER,true)

-- Crimson glow.
Ring(Main,T.Red,12,0.94,CORNER,true)
Ring(Main,T.Red,6,0.88,CORNER,true)
Ring(Main,T.Red,3,0.76,CORNER,true)

local Surface = New("CanvasGroup",Main,{
    Name = "Surface",
    Size = UDim2.fromScale(1,1),
    BackgroundTransparency = 1,
    GroupTransparency = 0,
})

CornerList[#CornerList+1] = Corner(Surface,CORNER)

-- Fixed-size layout root. It stays centred inside Surface, so when the
-- window narrows during the close animation the content is clipped
-- evenly from both sides instead of sliding out of one edge.
local Content = New("Frame",Surface,{
    Name = "Content",
    AnchorPoint = Vector2.new(0.5,0.5),
    Position = UDim2.fromScale(0.5,0.5),
    Size = UDim2.fromOffset(BASE_W,BASE_H),
    BackgroundTransparency = 1,
})

-- Crisp crimson edge, drawn above everything else.
Ring(Main,T.Red,1.5,0.1,CORNER,true)

local function SetCorners(radius,duration,style,direction)
    for _,corner in ipairs(CornerList) do
        if duration and duration > 0 then
            MakeTween(corner,duration,style,{
                CornerRadius = UDim.new(0,radius),
            },direction)
        else
            StopTweens(corner)
            corner.CornerRadius = UDim.new(0,radius)
        end
    end
end

local function FadeChrome(duration)
    for _,item in ipairs(Fades) do
        MakeTween(item.Stroke,duration,Enum.EasingStyle.Quad,{
            Transparency = 1,
        })
    end
end

local function ShowChrome(duration)
    for _,item in ipairs(Fades) do
        MakeTween(item.Stroke,duration,Enum.EasingStyle.Quad,{
            Transparency = item.Base,
        })
    end
end

local function HideChromeInstantly()
    for _,item in ipairs(Fades) do
        StopTweens(item.Stroke)
        item.Stroke.Transparency = 1
    end
end

local function ResetChrome()
    for _,item in ipairs(Fades) do
        StopTweens(item.Stroke)
        item.Stroke.Transparency = item.Base
    end
end

--==============================================================
-- WINDOW POSITION
--==============================================================

local WinCenter = Vector2.new(640,360)

local function WindowHalf(scale)
    return BASE_W*scale/2,BASE_H*scale/2
end

local function SetWindowCenter(x,y)
    local halfW,halfH = WindowHalf(UIScale.Scale)

    x,y = ClampCenter(x,y,halfW,halfH)

    WinCenter = Vector2.new(x,y)
    Main.Position = UDim2.fromOffset(x,y)
end

local function ResetMainVisuals()
    StopTweens(Main)
    StopTweens(UIScale)
    StopTweens(Surface)

    Main.Rotation = 0
    Main.Size = UDim2.fromOffset(BASE_W,BASE_H)

    UIScale.Scale = FitScale()
    Surface.GroupTransparency = 0

    SetCorners(CORNER)
    ResetChrome()
end

--==============================================================
-- SHARED COMPONENTS USED BY THE CHROME
--==============================================================

local function StatusPill(parent,width,height)
    local pill = New("Frame",parent,{
        Size = UDim2.fromOffset(width,height),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
    })

    Corner(pill,math.floor(height/2))
    Stroke(pill,T.Border,1,0.35)

    local dot = New("Frame",pill,{
        AnchorPoint = Vector2.new(0,0.5),
        Position = UDim2.new(0,11,0.5,0),
        Size = UDim2.fromOffset(7,7),
        BackgroundColor3 = T.Amber,
        BorderSizePixel = 0,
    })

    Corner(dot,7)

    local label = Text(pill,"UI PREVIEW",10,T.Muted,true)
    label.Position = UDim2.fromOffset(25,0)
    label.Size = UDim2.new(1,-30,1,0)

    local api = {
        Frame = pill,
    }

    function api.Set(connected,value)
        label.Text = value

        MakeTween(dot,0.2,Enum.EasingStyle.Quad,{
            BackgroundColor3 = connected and T.Green or T.Amber,
        })

        MakeTween(label,0.2,Enum.EasingStyle.Quad,{
            TextColor3 = connected and T.White or T.Muted,
        })
    end

    return api
end

local function HeaderButton(parent,kind,rightOffset,hoverColor)
    local holder = New("Frame",parent,{
        AnchorPoint = Vector2.new(1,0.5),
        Position = UDim2.new(1,-rightOffset,0.5,0),
        Size = UDim2.fromOffset(30,30),
        BackgroundTransparency = 1,
    })

    local face = New("TextButton",holder,{
        AnchorPoint = Vector2.new(0.5,0.5),
        Position = UDim2.fromScale(0.5,0.5),
        Size = UDim2.fromScale(1,1),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
    })

    Corner(face,8)
    Stroke(face,T.Border,1,0.45)

    local icon = Icon(face,kind,T.Muted,14)
    icon.Frame.AnchorPoint = Vector2.new(0.5,0.5)
    icon.Frame.Position = UDim2.fromScale(0.5,0.5)

    Feel(
        face,
        T.Card,
        hoverColor,
        function()
            icon.SetColor(T.White,true)
        end,
        function()
            icon.SetColor(T.Muted,true)
        end
    )

    return face
end

--==============================================================
-- HEADER
--==============================================================

local Header = New("Frame",Content,{
    Name = "Header",
    Size = UDim2.new(1,0,0,HEADER_H),
    BackgroundColor3 = T.Panel,
    BorderSizePixel = 0,
})

New("Frame",Header,{
    Position = UDim2.new(0,0,1,-1),
    Size = UDim2.new(1,0,0,1),
    BackgroundColor3 = T.Border,
    BorderSizePixel = 0,
})

local Brand = Logo(Header,32)
Brand.Position = UDim2.fromOffset(18,11)

local BrandTitle = Text(Header,"UNFOUND",15,T.White,true)
BrandTitle.Position = UDim2.fromOffset(60,9)
BrandTitle.Size = UDim2.fromOffset(150,20)

local BrandSubtitle = Text(
    Header,
    "DEVELOPER CONTROL SUITE",
    10,
    T.Muted,
    false
)

BrandSubtitle.Position = UDim2.fromOffset(61,29)
BrandSubtitle.Size = UDim2.fromOffset(200,14)

-- Created after the brand labels so it sits on top of them.
local DragHandle = New("TextButton",Header,{
    Name = "DragHandle",
    Size = UDim2.new(1,-266,1,0),
    BackgroundTransparency = 1,
    Text = "",
    AutoButtonColor = false,
})

local HeaderPill = StatusPill(Header,118,24)
HeaderPill.Frame.AnchorPoint = Vector2.new(1,0.5)
HeaderPill.Frame.Position = UDim2.new(1,-136,0.5,0)

local KeyHint = New("Frame",Header,{
    AnchorPoint = Vector2.new(1,0.5),
    Position = UDim2.new(1,-88,0.5,0),
    Size = UDim2.fromOffset(40,24),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
})

Corner(KeyHint,6)
Stroke(KeyHint,T.Border,1,0.35)

local F1Label = Text(KeyHint,"F1",11,T.Muted,true)
F1Label.Size = UDim2.fromScale(1,1)
F1Label.TextXAlignment = Enum.TextXAlignment.Center

local Minimize = HeaderButton(Header,"minimize",50,T.Hover)
local Close = HeaderButton(Header,"close",14,Color3.fromRGB(88,26,36))

--==============================================================
-- SIDEBAR
--==============================================================

local Sidebar = New("Frame",Content,{
    Name = "Sidebar",
    Position = UDim2.fromOffset(0,HEADER_H),
    Size = UDim2.new(0,SIDEBAR_W,1,-HEADER_H),
    BackgroundColor3 = T.Sidebar,
    BorderSizePixel = 0,
})

New("Frame",Sidebar,{
    Position = UDim2.new(1,-1,0,0),
    Size = UDim2.new(0,1,1,0),
    BackgroundColor3 = T.Border,
    BorderSizePixel = 0,
})

local SidebarHeading = Text(Sidebar,"WORKSPACE",10,T.Dim,true)
SidebarHeading.Position = UDim2.fromOffset(20,14)
SidebarHeading.Size = UDim2.fromOffset(120,18)

local Navigation = {
    {"Dashboard","⌂"},
    {"Scanner","◎"},
    {"Crafting","⚒"},
    {"Entities","◉"},
    {"Aim","◎"},
    {"Events","◷"},
    {"Locations","⌖"},
    {"Utilities","⌁"},
    {"Classes","✦"},
    {"Roadmap","☷"},
    {"Settings","⚙"},
}

local Pages = {}
local NavButtons = {}

local NAV_TOP = 2
local NAV_STEP = 42
local NAV_H = 36

-- Larger tap targets live in a scrolling container so all 11 pages remain
-- accessible on shorter screens without shrinking the labels or icons.
local NavScroll = New("ScrollingFrame",Sidebar,{
    Name = "NavScroll",
    Position = UDim2.fromOffset(0,38),
    Size = UDim2.new(1,-1,1,-(38+74)),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 2,
    ScrollBarImageColor3 = T.Red,
    ScrollingDirection = Enum.ScrollingDirection.Y,
    CanvasSize = UDim2.fromOffset(0,NAV_TOP+#Navigation*NAV_STEP+4),
})

-- Sliding selection highlight with a faint crimson light.
local Highlight = New("Frame",NavScroll,{
    Name = "Highlight",
    Position = UDim2.fromOffset(10,NAV_TOP),
    Size = UDim2.new(1,-20,0,NAV_H),
    BackgroundColor3 = T.Hover,
    BorderSizePixel = 0,
    Visible = false,
})

Corner(Highlight,8)

local HighlightLight = New("Frame",Highlight,{
    Size = UDim2.fromScale(1,1),
    BackgroundColor3 = T.Red,
    BorderSizePixel = 0,
})

Corner(HighlightLight,8)

New("UIGradient",HighlightLight,{
    Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0,0.78),
        NumberSequenceKeypoint.new(1,1),
    }),
})

local HighlightBar = New("Frame",Highlight,{
    Position = UDim2.fromOffset(0,9),
    Size = UDim2.fromOffset(3,NAV_H-18),
    BackgroundColor3 = T.BrightRed,
    BorderSizePixel = 0,
})

Corner(HighlightBar,3)

--==============================================================
-- SIDEBAR FOOTER (status card)
--==============================================================

local SidebarFooter = New("Frame",Sidebar,{
    Position = UDim2.new(0,12,1,-62),
    Size = UDim2.new(1,-24,0,50),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
})

Corner(SidebarFooter,8)
Stroke(SidebarFooter,T.Border,1,0.5)

local FooterDot = New("Frame",SidebarFooter,{
    Position = UDim2.fromOffset(12,15),
    Size = UDim2.fromOffset(8,8),
    BackgroundColor3 = T.Amber,
    BorderSizePixel = 0,
})

Corner(FooterDot,8)

local FooterTitle = Text(SidebarFooter,"UNFOUND Crimson v3.2.6",11,T.White,true)
FooterTitle.Position = UDim2.fromOffset(28,8)
FooterTitle.Size = UDim2.new(1,-34,0,16)

local FooterText = Text(SidebarFooter,"Scanner not connected",10,T.Muted,false)
FooterText.Position = UDim2.fromOffset(28,26)
FooterText.Size = UDim2.new(1,-34,0,15)

--==============================================================
-- FOOTER STRIP
--==============================================================

local FooterBar = New("Frame",Content,{
    Name = "FooterBar",
    Position = UDim2.new(0,SIDEBAR_W,1,-FOOTER_H),
    Size = UDim2.new(1,-SIDEBAR_W,0,FOOTER_H),
    BackgroundColor3 = T.Panel,
    BorderSizePixel = 0,
})

New("Frame",FooterBar,{
    Size = UDim2.new(1,0,0,1),
    BackgroundColor3 = T.Border,
    BorderSizePixel = 0,
})

local FooterHint = Text(
    FooterBar,
    "Drag the title bar to move the window. F1 hides or shows it.",
    11,
    T.Dim,
    false
)

FooterHint.Position = UDim2.fromOffset(18,0)
FooterHint.Size = UDim2.new(1,-230,1,0)

local FooterCount = Text(FooterBar,string.format("0 of %d categories on",#Categories),11,T.Muted,true)
FooterCount.AnchorPoint = Vector2.new(1,0)
FooterCount.Position = UDim2.new(1,-16,0,0)
FooterCount.Size = UDim2.fromOffset(200,FOOTER_H)
FooterCount.TextXAlignment = Enum.TextXAlignment.Right

--==============================================================
-- PAGE HOLDER
--==============================================================

local PageHolder = New("Frame",Content,{
    Name = "PageHolder",
    Position = UDim2.fromOffset(SIDEBAR_W+18,HEADER_H+14),
    Size = UDim2.new(1,-(SIDEBAR_W+18+14),1,-(HEADER_H+14+FOOTER_H+8)),
    BackgroundTransparency = 1,
    ClipsDescendants = true,
})

for _,entry in ipairs(Navigation) do
    local name = entry[1]

    local group = New("CanvasGroup",PageHolder,{
        Name = name.."Group",
        Size = UDim2.fromScale(1,1),
        Position = UDim2.fromOffset(0,0),
        BackgroundTransparency = 1,
        GroupTransparency = 0,
        Visible = false,
    })

    local page = New("ScrollingFrame",group,{
        Name = name.."Page",
        Size = UDim2.fromScale(1,1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = T.Red,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(),
    })

    New("UIListLayout",page,{
        Padding = UDim.new(0,12),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    Pad(page,2,16,0,8)

    Pages[name] = {
        Group = group,
        Scroll = page,
    }
end

--==============================================================
-- SHARED WINDOW STATE (declared early so components can use it)
--==============================================================

local busy = false
local minimized = false
local windowOpen = true

local BlackHoleClose
local BlackHoleOpen
local MinimizeWindow
local RestoreWindow
local CenterWindow
local RefreshOverview

-- One drag record shared by the window, the squircle and sliders.
-- A single InputChanged / InputEnded connection serves all of them.
local Drag = {
    Kind = nil,
    Input = nil,
    Start = Vector2.new(0,0),
    Origin = Vector2.new(0,0),
    Moved = false,
    Slider = nil,
    Scroll = nil,
}

local function BeginDrag(kind,input,origin)
    Drag.Kind = kind
    Drag.Input = input
    Drag.Start = Vector2.new(input.Position.X,input.Position.Y)
    Drag.Origin = origin or Vector2.new(0,0)
    Drag.Moved = false
end

local function EndDrag()
    if Drag.Slider then
        Drag.Slider.Release()
    end

    if Drag.Scroll then
        Drag.Scroll.ScrollingEnabled = true
    end

    Drag.Kind = nil
    Drag.Input = nil
    Drag.Slider = nil
    Drag.Scroll = nil
    Drag.Moved = false
end

--==============================================================
-- PAGE TRANSITION
--==============================================================

local currentPage = nil
local pageToken = 0

local function SelectPage(name,instant)
    if currentPage == name then
        return
    end

    pageToken += 1

    local token = pageToken
    local previous = currentPage
    local reduced = State.Settings.ReducedMotion
    local target = Pages[name]

    currentPage = name

    for pageName,page in pairs(Pages) do
        if pageName ~= name and pageName ~= previous then
            StopTweens(page.Group)
            page.Group.Visible = false
        end
    end

    if previous then
        local old = Pages[previous]

        MakeTween(old.Group,0.12,Enum.EasingStyle.Quad,{
            GroupTransparency = 1,
            Position = UDim2.fromOffset(reduced and 0 or -12,0),
        })

        task.delay(0.13,function()
            if pageToken == token then
                old.Group.Visible = false
            end
        end)
    end

    target.Scroll.CanvasPosition = Vector2.new(0,0)
    target.Group.Visible = true

    if instant then
        StopTweens(target.Group)
        target.Group.GroupTransparency = 0
        target.Group.Position = UDim2.fromOffset(0,0)
    else
        target.Group.Position = UDim2.fromOffset(reduced and 0 or 14,0)
        target.Group.GroupTransparency = 1

        MakeTween(target.Group,0.24,Enum.EasingStyle.Quart,{
            GroupTransparency = 0,
            Position = UDim2.fromOffset(0,0),
        })
    end

    for tabName,data in pairs(NavButtons) do
        local selected = tabName == name

        data.Selected = selected
        data.Icon.SetColor(selected and T.BrightRed or T.Muted,true)

        MakeTween(data.Label,0.16,Enum.EasingStyle.Quad,{
            TextColor3 = selected and T.White or T.Muted,
        })

        MakeTween(data.Button,0.12,Enum.EasingStyle.Quad,{
            BackgroundTransparency = 1,
        })
    end

    local goal = UDim2.fromOffset(
        10,
        NAV_TOP+(NavButtons[name].Index-1)*NAV_STEP
    )

    if instant or not Highlight.Visible then
        StopTweens(Highlight)
        Highlight.Position = goal
        Highlight.Visible = true
    else
        MakeTween(Highlight,0.3,Enum.EasingStyle.Quart,{
            Position = goal,
        })
    end

    local selectedTop = goal.Y.Offset
    local viewTop = NavScroll.CanvasPosition.Y
    local viewBottom = viewTop + NavScroll.AbsoluteSize.Y
    if selectedTop < viewTop then
        NavScroll.CanvasPosition = Vector2.new(0,selectedTop)
    elseif selectedTop + NAV_H > viewBottom then
        NavScroll.CanvasPosition = Vector2.new(
            0,
            math.max(0,selectedTop + NAV_H - NavScroll.AbsoluteSize.Y)
        )
    end

    if target.OnShow then
        target.OnShow()
    end
end

--==============================================================
-- NAVIGATION BUTTONS
--==============================================================

for index,entry in ipairs(Navigation) do
    local name = entry[1]

    local button = New("TextButton",NavScroll,{
        Name = name.."Button",
        Position = UDim2.fromOffset(10,NAV_TOP+(index-1)*NAV_STEP),
        Size = UDim2.new(1,-20,0,NAV_H),
        BackgroundColor3 = T.Hover,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
    })

    Corner(button,8)

    local icon = Icon(button,string.lower(name),T.Muted,16)
    icon.Frame.Position = UDim2.fromOffset(16,11)

    local label = Text(button,name,12,T.Muted,true)
    label.Position = UDim2.fromOffset(46,0)
    label.Size = UDim2.new(1,-52,1,0)

    local data = {
        Button = button,
        Icon = icon,
        Label = label,
        Index = index,
        Selected = false,
    }

    NavButtons[name] = data

    button.MouseEnter:Connect(function()
        if not data.Selected then
            MakeTween(button,0.12,Enum.EasingStyle.Quad,{
                BackgroundTransparency = 0.55,
            })

            MakeTween(label,0.12,Enum.EasingStyle.Quad,{
                TextColor3 = T.White,
            })
        end
    end)

    button.MouseLeave:Connect(function()
        if not data.Selected then
            MakeTween(button,0.14,Enum.EasingStyle.Quad,{
                BackgroundTransparency = 1,
            })

            MakeTween(label,0.14,Enum.EasingStyle.Quad,{
                TextColor3 = T.Muted,
            })
        end
    end)

    button.Activated:Connect(function()
        SelectPage(name)
    end)
end

--==============================================================
-- LAYOUT COMPONENTS
--==============================================================

local function PageHeader(parent,title,subtitle)
    local frame = New("Frame",parent,{
        Size = UDim2.new(1,0,0,0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = Next(),
    })

    local heading = Text(frame,title,20,T.White,true)
    heading.Size = UDim2.new(1,0,0,26)

    local sub = Text(frame,subtitle,12,T.Muted,false,true)
    sub.Position = UDim2.fromOffset(0,28)
    sub.Size = UDim2.new(1,0,0,0)
    sub.AutomaticSize = Enum.AutomaticSize.Y
    sub.TextYAlignment = Enum.TextYAlignment.Top

    return frame
end

local function Section(parent,title,subtitle)
    local frame = New("Frame",parent,{
        Name = (title:gsub("%W","")).."Section",
        Size = UDim2.new(1,0,0,0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = T.Panel,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(frame,10)
    Stroke(frame,T.Border,1,0.35)
    Pad(frame,16,16,16,16)

    New("UIListLayout",frame,{
        Padding = UDim.new(0,12),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    local head = New("Frame",frame,{
        Size = UDim2.new(1,0,0,22),
        BackgroundTransparency = 1,
        LayoutOrder = Next(),
    })

    local accent = New("Frame",head,{
        Position = UDim2.fromOffset(0,4),
        Size = UDim2.fromOffset(3,13),
        BackgroundColor3 = T.Red,
        BorderSizePixel = 0,
    })

    Corner(accent,2)

    local heading = Text(head,string.upper(title),12,T.White,true)
    heading.Position = UDim2.fromOffset(11,0)
    heading.Size = UDim2.new(1,-221,0,20)

    local actions = New("Frame",head,{
        AnchorPoint = Vector2.new(1,0),
        Position = UDim2.new(1,0,0,-5),
        Size = UDim2.fromOffset(0,30),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
    })

    New("UIListLayout",actions,{
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Padding = UDim.new(0,8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    if subtitle then
        head.Size = UDim2.new(1,0,0,0)
        head.AutomaticSize = Enum.AutomaticSize.Y

        local description = Text(head,subtitle,12,T.Muted,false,true)
        description.Position = UDim2.fromOffset(0,27)
        description.Size = UDim2.new(1,0,0,0)
        description.AutomaticSize = Enum.AutomaticSize.Y
        description.TextYAlignment = Enum.TextYAlignment.Top
    end

    return frame,actions,accent
end

-- Wrapped paragraph. The optional height argument is accepted for
-- compatibility; the label always grows to fit its text.
local function Info(parent,value,height)
    local label = Text(parent,value,12,T.Muted,false,true)

    label.Size = UDim2.new(1,0,0,0)
    label.AutomaticSize = Enum.AutomaticSize.Y
    label.TextYAlignment = Enum.TextYAlignment.Top
    label.LayoutOrder = Next()

    return label
end

local function TileGrid(parent,columns,height,count)
    local rows = math.ceil(count/columns)
    local offsets = {[2] = -5,[3] = -6,[4] = -7}

    local grid = New("Frame",parent,{
        Size = UDim2.new(1,0,0,rows*height+(rows-1)*9),
        BackgroundTransparency = 1,
        LayoutOrder = Next(),
    })

    New("UIGridLayout",grid,{
        CellSize = UDim2.new(1/columns,offsets[columns],0,height),
        CellPadding = UDim2.fromOffset(9,9),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    return grid
end

local function Chip(parent,value,color,width)
    local frame = New("Frame",parent,{
        Size = UDim2.fromOffset(width or 78,24),
        BackgroundColor3 = color,
        BackgroundTransparency = 0.86,
        BorderSizePixel = 0,
    })

    Corner(frame,6)

    local outline = Stroke(frame,color,1,0.6)

    local label = Text(frame,value,11,color,true)
    label.Size = UDim2.fromScale(1,1)
    label.TextXAlignment = Enum.TextXAlignment.Center

    local api = {
        Frame = frame,
    }

    function api.Set(newValue,newColor)
        label.Text = newValue

        if newColor then
            MakeTween(frame,0.2,Enum.EasingStyle.Quad,{
                BackgroundColor3 = newColor,
            })

            MakeTween(outline,0.2,Enum.EasingStyle.Quad,{
                Color = newColor,
            })

            MakeTween(label,0.2,Enum.EasingStyle.Quad,{
                TextColor3 = newColor,
            })
        end
    end

    return api
end

-- Status tag that grows with its text (used where wording varies).
local function StatusTag(parent,value,color)
    local frame = New("Frame",parent,{
        Size = UDim2.fromOffset(0,24),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = color,
        BackgroundTransparency = 0.86,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(frame,6)
    Pad(frame,0,0,10,10)

    local outline = Stroke(frame,color,1,0.6)

    local label = Text(frame,value,11,color,true)
    label.Size = UDim2.fromOffset(0,24)
    label.AutomaticSize = Enum.AutomaticSize.X
    label.TextTruncate = Enum.TextTruncate.None

    local api = {
        Frame = frame,
    }

    function api.Set(newValue,newColor)
        label.Text = newValue

        if newColor then
            MakeTween(frame,0.2,Enum.EasingStyle.Quad,{
                BackgroundColor3 = newColor,
            })

            MakeTween(outline,0.2,Enum.EasingStyle.Quad,{
                Color = newColor,
            })

            MakeTween(label,0.2,Enum.EasingStyle.Quad,{
                TextColor3 = newColor,
            })
        end
    end

    return api
end

-- Group heading used to break long pages into clear chapters.
local function Band(parent,title,subtitle)
    local frame = New("Frame",parent,{
        Size = UDim2.new(1,0,0,0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = Next(),
    })

    local label = Text(frame,string.upper(title),11,T.BrightRed,true)
    label.Size = UDim2.new(0,0,0,18)
    label.AutomaticSize = Enum.AutomaticSize.X
    label.TextTruncate = Enum.TextTruncate.None

    New("Frame",frame,{
        Position = UDim2.fromOffset(0,22),
        Size = UDim2.new(1,0,0,1),
        BackgroundColor3 = T.Border,
        BorderSizePixel = 0,
    })

    if subtitle then
        local description = Text(frame,subtitle,12,T.Muted,false,true)
        description.Position = UDim2.fromOffset(0,28)
        description.Size = UDim2.new(1,0,0,0)
        description.AutomaticSize = Enum.AutomaticSize.Y
        description.TextYAlignment = Enum.TextYAlignment.Top
    else
        frame.Size = UDim2.new(1,0,0,24)
        frame.AutomaticSize = Enum.AutomaticSize.None
    end

    return frame
end

--==============================================================
-- BUTTON
--==============================================================

local ButtonStyles = setmetatable({},{__mode = "k"})

-- Marks a button as selected / unselected. Hover and press feedback keep
-- using the correct colors afterwards.
local function SetButtonActive(face,active)
    local style = ButtonStyles[face]

    if not style then
        return
    end

    style.Active = active == true
    style.Normal = style.Active and T.DarkRed or style.BaseNormal
    style.Hover = style.Active and Color3.fromRGB(138,26,42) or style.BaseHover

    MakeTween(face,0.14,Enum.EasingStyle.Quad,{
        BackgroundColor3 = style.Normal,
    })

    MakeTween(style.Outline,0.14,Enum.EasingStyle.Quad,{
        Color = style.Active and T.BrightRed or style.BaseOutline,
        Transparency = style.Active and 0.1 or style.BaseOutlineTransparency,
    })
end

local function ActionButton(parent,value,width,height,primary,callback)
    height = math.max(height,30)

    local holder = New("Frame",parent,{
        Size = UDim2.fromOffset(width,height),
        BackgroundTransparency = 1,
        LayoutOrder = Next(),
    })

    local normal = primary and T.DarkRed or T.Card
    local hover = primary and Color3.fromRGB(138,26,42) or T.Hover
    local baseOutline = primary and T.Red or T.Border
    local baseTransparency = primary and 0.3 or 0.25

    local face = New("TextButton",holder,{
        AnchorPoint = Vector2.new(0.5,0.5),
        Position = UDim2.fromScale(0.5,0.5),
        Size = UDim2.fromScale(1,1),
        BackgroundColor3 = normal,
        BorderSizePixel = 0,
        Text = value,
        TextColor3 = T.White,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        AutoButtonColor = false,
    })

    Corner(face,8)

    local outline = Stroke(face,baseOutline,1,baseTransparency)

    local style = {
        Normal = normal,
        Hover = hover,
        BaseNormal = normal,
        BaseHover = hover,
        BaseOutline = baseOutline,
        BaseOutlineTransparency = baseTransparency,
        Outline = outline,
        Active = false,
    }

    ButtonStyles[face] = style

    local scale = New("UIScale",face,{
        Scale = 1,
    })

    face.MouseEnter:Connect(function()
        MakeTween(face,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = style.Hover,
        })

        MakeTween(outline,0.12,Enum.EasingStyle.Quad,{
            Color = primary and T.BrightRed or Color3.fromRGB(98,108,126),
        })
    end)

    face.MouseLeave:Connect(function()
        MakeTween(face,0.14,Enum.EasingStyle.Quad,{
            BackgroundColor3 = style.Normal,
        })

        MakeTween(outline,0.14,Enum.EasingStyle.Quad,{
            Color = style.Active and T.BrightRed or style.BaseOutline,
        })

        MakeTween(scale,0.12,Enum.EasingStyle.Quad,{
            Scale = 1,
        })
    end)

    face.InputBegan:Connect(function(input)
        if IsPointerDown(input) then
            MakeTween(scale,0.07,Enum.EasingStyle.Quad,{
                Scale = 0.96,
            })
        end
    end)

    face.InputEnded:Connect(function(input)
        if IsPointerDown(input) then
            MakeTween(scale,0.2,Enum.EasingStyle.Back,{
                Scale = 1,
            })
        end
    end)

    face.Activated:Connect(callback)

    return holder,face
end

-- Segmented option control with a sliding selection thumb.
-- options = {{label,value},...}; getValue() returns the current value.
local function Segmented(parent,options,getValue,onSelect)
    local count = #options

    local frame = New("Frame",parent,{
        Size = UDim2.new(1,0,0,42),
        BackgroundColor3 = T.Background,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(frame,10)
    Stroke(frame,T.Border,1,0.35)

    local track = New("Frame",frame,{
        Position = UDim2.fromOffset(4,4),
        Size = UDim2.new(1,-8,1,-8),
        BackgroundTransparency = 1,
    })

    local thumb = New("Frame",track,{
        Size = UDim2.new(1/count,0,1,0),
        BackgroundColor3 = T.DarkRed,
        BorderSizePixel = 0,
    })

    Corner(thumb,7)
    Stroke(thumb,T.BrightRed,1,0.2)

    local labels = {}

    for index,option in ipairs(options) do
        local face = New("TextButton",track,{
            Position = UDim2.new((index-1)/count,0,0,0),
            Size = UDim2.new(1/count,0,1,0),
            BackgroundTransparency = 1,
            Text = option[1],
            TextColor3 = T.Muted,
            TextSize = 12,
            Font = Enum.Font.GothamBold,
            AutoButtonColor = false,
        })

        labels[index] = face

        face.Activated:Connect(function()
            onSelect(option[2])
        end)
    end

    local api = {}

    function api.Refresh(animate)
        local current = getValue()

        for index,option in ipairs(options) do
            local selected = option[2] == current

            MakeTween(labels[index],0.14,Enum.EasingStyle.Quad,{
                TextColor3 = selected and T.White or T.Muted,
            })

            if selected then
                local goal = UDim2.new((index-1)/count,0,0,0)

                if animate == false then
                    StopTweens(thumb)
                    thumb.Position = goal
                else
                    MakeTween(thumb,0.22,Enum.EasingStyle.Quart,{
                        Position = goal,
                    })
                end
            end
        end
    end

    api.Refresh(false)

    return api
end

--==============================================================
-- SWITCH COMPONENT
--==============================================================

local function MakeSwitch(parent,position,anchor,initial,onColor,width,height)
    width = width or 40
    height = height or 22
    onColor = onColor or T.Red

    local knobSize = height-6
    local state = initial
    local pressed = false

    local track = New("Frame",parent,{
        AnchorPoint = anchor,
        Position = position,
        Size = UDim2.fromOffset(width,height),
        BackgroundColor3 = initial and onColor or T.Track,
        BorderSizePixel = 0,
    })

    Corner(track,height)

    local outline = Stroke(
        track,
        initial and T.BrightRed or T.Border,
        1,
        initial and 0.55 or 0.4
    )

    local knob = New("Frame",track,{
        Position = UDim2.fromOffset(
            initial and (width-knobSize-3) or 3,
            3
        ),
        Size = UDim2.fromOffset(knobSize,knobSize),
        BackgroundColor3 = initial and T.Knob or T.KnobOff,
        BorderSizePixel = 0,
    })

    Corner(knob,height)

    local function refresh()
        local knobWidth = pressed and (knobSize+4) or knobSize
        local x = state and (width-knobWidth-3) or 3

        MakeTween(track,0.2,Enum.EasingStyle.Quart,{
            BackgroundColor3 = state and onColor or T.Track,
        })

        MakeTween(outline,0.2,Enum.EasingStyle.Quart,{
            Color = state and T.BrightRed or T.Border,
            Transparency = state and 0.55 or 0.4,
        })

        MakeTween(knob,0.22,Enum.EasingStyle.Back,{
            Position = UDim2.fromOffset(x,3),
            Size = UDim2.fromOffset(knobWidth,knobSize),
            BackgroundColor3 = state and T.Knob or T.KnobOff,
        })
    end

    return {
        Track = track,

        Set = function(value)
            state = value
            refresh()
        end,

        Press = function(down)
            pressed = down
            refresh()
        end,
    }
end

local SwitchSetters = {}
local SliderSetters = {}
local PerformanceProfileChanged

local function Switch(parent,name,description,initial,callback,accent)
    local row = New("Frame",parent,{
        Size = UDim2.new(1,0,0,0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    New("UISizeConstraint",row,{
        MinSize = Vector2.new(0,58),
    })

    Corner(row,8)
    Stroke(row,T.Border,1,0.55)

    local textBlock = New("Frame",row,{
        Size = UDim2.new(1,0,0,0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
    })

    Pad(textBlock,10,10,14,84)

    New("UIListLayout",textBlock,{
        Padding = UDim.new(0,2),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    local title = Text(textBlock,name,13,T.White,true)
    title.Size = UDim2.new(1,0,0,20)
    title.LayoutOrder = 1

    local sub = Text(textBlock,description or "",12,T.Muted,false,true)
    sub.Size = UDim2.new(1,0,0,0)
    sub.AutomaticSize = Enum.AutomaticSize.Y
    sub.TextYAlignment = Enum.TextYAlignment.Top
    sub.LayoutOrder = 2
    sub.Visible = (description or "") ~= ""

    local switch = MakeSwitch(
        row,
        UDim2.new(1,-16,0.5,0),
        Vector2.new(1,0.5),
        initial,
        accent
    )

    local hit = New("TextButton",row,{
        Size = UDim2.fromScale(1,1),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
    })

    local state = initial

    local function setState(value,fire)
        state = value
        switch.Set(state)

        if fire then
            callback(state)
        end
    end

    hit.Activated:Connect(function()
        setState(not state,true)
    end)

    hit.MouseEnter:Connect(function()
        MakeTween(row,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Hover,
        })
    end)

    hit.MouseLeave:Connect(function()
        MakeTween(row,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Card,
        })
    end)

    hit.InputBegan:Connect(function(input)
        if IsPointerDown(input) then
            switch.Press(true)
        end
    end)

    hit.InputEnded:Connect(function(input)
        if IsPointerDown(input) then
            switch.Press(false)
        end
    end)

    SwitchSetters[name] = setState
    return setState
end

--==============================================================
-- SLIDER COMPONENT
--==============================================================

local function Slider(parent,name,description,key,minValue,maxValue,step,formatter)
    local value = State.Settings[key]

    local row = New("Frame",parent,{
        Size = UDim2.new(1,0,0,0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    New("UISizeConstraint",row,{
        MinSize = Vector2.new(0,78),
    })

    Corner(row,8)
    Stroke(row,T.Border,1,0.55)

    local body = New("Frame",row,{
        Size = UDim2.new(1,0,0,0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
    })

    Pad(body,10,10,14,14)

    New("UIListLayout",body,{
        Padding = UDim.new(0,6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    local textBlock = New("Frame",body,{
        Size = UDim2.new(1,0,0,0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = 1,
    })

    New("UIPadding",textBlock,{
        PaddingRight = UDim.new(0,118),
    })

    New("UIListLayout",textBlock,{
        Padding = UDim.new(0,2),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    local title = Text(textBlock,name,13,T.White,true)
    title.Size = UDim2.new(1,0,0,20)
    title.LayoutOrder = 1

    local sub = Text(textBlock,description,12,T.Muted,false,true)
    sub.Size = UDim2.new(1,0,0,0)
    sub.AutomaticSize = Enum.AutomaticSize.Y
    sub.TextYAlignment = Enum.TextYAlignment.Top
    sub.LayoutOrder = 2

    local readout = Text(row,formatter(value),13,T.BrightRed,true)
    readout.AnchorPoint = Vector2.new(1,0)
    readout.Position = UDim2.new(1,-14,0,10)
    readout.Size = UDim2.fromOffset(112,20)
    readout.TextXAlignment = Enum.TextXAlignment.Right

    local barHolder = New("Frame",body,{
        Size = UDim2.new(1,0,0,24),
        BackgroundTransparency = 1,
        LayoutOrder = 2,
    })

    local bar = New("Frame",barHolder,{
        AnchorPoint = Vector2.new(0,0.5),
        Position = UDim2.new(0,0,0.5,0),
        Size = UDim2.new(1,0,0,6),
        BackgroundColor3 = T.Track,
        BorderSizePixel = 0,
    })

    Corner(bar,6)

    local fill = New("Frame",bar,{
        Size = UDim2.fromScale(0,1),
        BackgroundColor3 = T.Red,
        BorderSizePixel = 0,
    })

    Corner(fill,6)

    local knob = New("Frame",bar,{
        AnchorPoint = Vector2.new(0.5,0.5),
        Position = UDim2.fromScale(0,0.5),
        Size = UDim2.fromOffset(14,14),
        BackgroundColor3 = T.Knob,
        BorderSizePixel = 0,
    })

    Corner(knob,14)
    Stroke(knob,T.Red,2,0)

    local hit = New("TextButton",barHolder,{
        Position = UDim2.new(0,-8,0,-4),
        Size = UDim2.new(1,16,1,8),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
    })

    local function apply(v,animate)
        local fraction = (v-minValue)/(maxValue-minValue)

        if animate then
            MakeTween(fill,0.08,Enum.EasingStyle.Quad,{
                Size = UDim2.fromScale(fraction,1),
            })

            MakeTween(knob,0.08,Enum.EasingStyle.Quad,{
                Position = UDim2.fromScale(fraction,0.5),
            })
        else
            StopTweens(fill)
            StopTweens(knob)
            fill.Size = UDim2.fromScale(fraction,1)
            knob.Position = UDim2.fromScale(fraction,0.5)
        end

        readout.Text = formatter(v)
    end

    apply(value,false)

    local api = {}

    function api.Set(newValue,fire,animate)
        newValue = tonumber(newValue)
        if not newValue then
            return
        end
        newValue = math.floor(newValue/step+0.5)*step
        newValue = math.clamp(newValue,minValue,maxValue)

        if newValue ~= value then
            value = newValue
            State.Settings[key] = value
            apply(value,animate == true)
            if fire then
                State.Settings.PerformanceProfile = "Custom"
                if PerformanceProfileChanged then
                    PerformanceProfileChanged("Custom")
                end
                if RefreshOverview then
                    RefreshOverview(false)
                end
                Hooks.Setting(key,value)
            end
        end
    end

    function api.FromPointer(x)
        local width = math.max(bar.AbsoluteSize.X,1)
        local fraction = math.clamp(
            (x-bar.AbsolutePosition.X)/width,
            0,
            1
        )

        local v = minValue+fraction*(maxValue-minValue)
        v = math.floor(v/step+0.5)*step
        v = math.clamp(v,minValue,maxValue)

        api.Set(v,true,true)
    end

    SliderSetters[key] = api.Set

    function api.Release()
        MakeTween(knob,0.16,Enum.EasingStyle.Quad,{
            Size = UDim2.fromOffset(14,14),
        })
    end

    hit.InputBegan:Connect(function(input)
        if not IsPointerDown(input) then
            return
        end

        BeginDrag("slider",input)
        Drag.Slider = api

        -- Stop the page from scrolling while the knob is held.
        local scroll = row:FindFirstAncestorOfClass("ScrollingFrame")

        if scroll then
            scroll.ScrollingEnabled = false
            Drag.Scroll = scroll
        end

        MakeTween(knob,0.14,Enum.EasingStyle.Back,{
            Size = UDim2.fromOffset(18,18),
        })

        api.FromPointer(input.Position.X)
    end)

    return api
end

--==============================================================
-- COUNTERS
--==============================================================

local function Counter(label,formatter)
    formatter = formatter or tostring

    local holder = New("NumberValue",GUI,{
        Name = "Counter",
        Value = 0,
    })

    label.Text = formatter(0)

    holder.Changed:Connect(function(v)
        label.Text = formatter(math.floor(v+0.5))
    end)

    return function(target,animate,from)
        if from then
            StopTweens(holder)
            holder.Value = from
        end

        if animate and not State.Settings.ReducedMotion then
            MakeTween(holder,0.8,Enum.EasingStyle.Quart,{
                Value = target,
            })
        else
            StopTweens(holder)
            holder.Value = target
        end
    end
end

local function StatTile(parent,caption,valueText,color)
    local tile = New("Frame",parent,{
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(tile,8)
    Stroke(tile,T.Border,1,0.6)

    local value = Text(tile,valueText,22,color or T.BrightRed,true)
    value.Position = UDim2.fromOffset(14,8)
    value.Size = UDim2.new(1,-28,0,30)

    local label = Text(tile,caption,11,T.Muted,false)
    label.Position = UDim2.fromOffset(14,40)
    label.Size = UDim2.new(1,-28,0,16)

    return value
end

--==============================================================
-- CATEGORY CARD
--==============================================================

local CategorySetters = {}
local RefreshQuickCategoryGroups
local CategoryCardRecords = {}
local UpdateDashboardStats

local CATEGORY_CARD_HEIGHT = 70

local function CategoryCard(parent,entry)
    local name,glyph,color,description =
        entry[1],entry[2],entry[3],entry[4]

    local on = State.Categories[name]

    local row = New("Frame",parent,{
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(row,8)

    local rowStroke = Stroke(row,on and color or T.Border,1,on and 0.35 or 0.55)

    -- Thin category-color rail: identity only, never a large fill.
    local colorMark = New("Frame",row,{
        Position = UDim2.fromOffset(0,12),
        Size = UDim2.fromOffset(3,CATEGORY_CARD_HEIGHT-24),
        BackgroundColor3 = color,
        BackgroundTransparency = on and 0 or 0.6,
        BorderSizePixel = 0,
    })

    Corner(colorMark,2)

    local badge = New("Frame",row,{
        Position = UDim2.fromOffset(14,(CATEGORY_CARD_HEIGHT-38)/2),
        Size = UDim2.fromOffset(38,38),
        BackgroundColor3 = color,
        BackgroundTransparency = on and 0.8 or 0.92,
        BorderSizePixel = 0,
    })

    Corner(badge,9)

    local badgeStroke = Stroke(badge,color,1,on and 0.45 or 0.75)

    local icon = Icon(badge,string.lower(name),color,20)
    icon.Frame.AnchorPoint = Vector2.new(0.5,0.5)
    icon.Frame.Position = UDim2.fromScale(0.5,0.5)

    local label = Text(row,name,13,T.White,true)
    label.Position = UDim2.fromOffset(62,9)
    label.Size = UDim2.new(1,-128,0,20)

    -- Short description, up to two lines.
    local sub = Text(row,description,11,T.Muted,false,true)
    sub.Position = UDim2.fromOffset(62,29)
    sub.Size = UDim2.new(1,-126,0,32)
    sub.TextYAlignment = Enum.TextYAlignment.Top
    sub.TextTruncate = Enum.TextTruncate.AtEnd

    local switch = MakeSwitch(
        row,
        UDim2.new(1,-14,0.5,0),
        Vector2.new(1,0.5),
        on,
        T.Red,
        38,
        21
    )

    local hit = New("TextButton",row,{
        Size = UDim2.fromScale(1,1),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
    })

    local function apply(value)
        switch.Set(value)

        MakeTween(rowStroke,0.18,Enum.EasingStyle.Quad,{
            Color = value and color or T.Border,
            Transparency = value and 0.35 or 0.55,
        })

        MakeTween(colorMark,0.18,Enum.EasingStyle.Quad,{
            BackgroundTransparency = value and 0 or 0.6,
        })

        MakeTween(badge,0.18,Enum.EasingStyle.Quad,{
            BackgroundTransparency = value and 0.8 or 0.92,
        })

        MakeTween(badgeStroke,0.18,Enum.EasingStyle.Quad,{
            Transparency = value and 0.45 or 0.75,
        })
    end

    local function setValue(value)
        if State.Categories[name] == value then
            return
        end

        State.Categories[name] = value
        apply(value)
        Hooks.Category(name,value)
        RefreshOverview(true)
        if RefreshQuickCategoryGroups then
            RefreshQuickCategoryGroups()
        end
    end

    CategorySetters[name] = setValue
    CategoryCardRecords[name] = row

    hit.Activated:Connect(function()
        setValue(not State.Categories[name])
    end)

    hit.MouseEnter:Connect(function()
        MakeTween(row,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Hover,
        })
    end)

    hit.MouseLeave:Connect(function()
        MakeTween(row,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Card,
        })
    end)

    hit.InputBegan:Connect(function(input)
        if IsPointerDown(input) then
            switch.Press(true)
        end
    end)

    hit.InputEnded:Connect(function(input)
        if IsPointerDown(input) then
            switch.Press(false)
        end
    end)

    return row
end

--==============================================================
-- DASHBOARD
--==============================================================

do
local Dashboard = Pages.Dashboard.Scroll

PageHeader(
    Dashboard,
    "Dashboard",
    "Scanner status, shortcuts and the latest detections."
)

-- Hero ---------------------------------------------------------

local hero = New("Frame",Dashboard,{
    Size = UDim2.new(1,0,0,122),
    BackgroundColor3 = T.Panel,
    BorderSizePixel = 0,
    LayoutOrder = Next(),
})

Corner(hero,10)
Stroke(hero,T.Border,1,0.35)

local heroLogo = Logo(hero,64)
heroLogo.Position = UDim2.fromOffset(18,18)

local heroTitle = Text(hero,"UNFOUND CRIMSON",20,T.White,true)
heroTitle.Position = UDim2.fromOffset(100,16)
heroTitle.Size = UDim2.new(1,-290,0,26)

local heroVersion = Text(hero,"Operations console  |  build v3.2.6",12,T.Muted,false)
heroVersion.Position = UDim2.fromOffset(100,44)
heroVersion.Size = UDim2.new(1,-290,0,18)

local heroDescription = Text(
    hero,
    "Waiting for scanner integration. The interface is in preview mode, so nothing is being scanned.",
    12,
    T.Muted,
    false,
    true
)

heroDescription.Position = UDim2.fromOffset(100,68)
heroDescription.Size = UDim2.new(1,-120,0,40)
heroDescription.TextYAlignment = Enum.TextYAlignment.Top

local heroPill = StatusPill(hero,156,28)
heroPill.Frame.AnchorPoint = Vector2.new(1,0)
heroPill.Frame.Position = UDim2.new(1,-18,0,18)
heroPill.Set(false,"NOT CONNECTED")

-- Status tiles -------------------------------------------------

local statusGrid = TileGrid(Dashboard,4,70,4)

local ScannerValue = StatTile(statusGrid,"Scanner","OFFLINE",T.Amber)
local TrackedValue = StatTile(statusGrid,"Tracked targets","—",T.Dim)
local ActiveValue = StatTile(
    statusGrid,
    "Categories on",
    string.format("0 / %d",#Categories),
    T.BrightRed
)
local ProfileValue = StatTile(
    statusGrid,
    "Performance profile",
    tostring(State.Settings.PerformanceProfile or "Custom"),
    T.White
)

local SetActiveCount = Counter(ActiveValue,function(n)
    return string.format("%d / %d",n,#Categories)
end)

-- Quick navigation ----------------------------------------------

local navSection = Section(Dashboard,"QUICK NAVIGATION")

local navGrid = New("Frame",navSection,{
    Size = UDim2.new(1,0,0,80),
    BackgroundTransparency = 1,
    LayoutOrder = Next(),
})

New("UIGridLayout",navGrid,{
    CellSize = UDim2.new(0.2,-7,0,80),
    CellPadding = UDim2.fromOffset(8,8),
    SortOrder = Enum.SortOrder.LayoutOrder,
})

for _,shortcut in ipairs({
    {"Scanner","ESP controls"},
    {"Crafting","Recipe finder"},
    {"Entities","Creature tools"},
    {"Aim","Camera assist"},
    {"Events","World events"},
    {"Locations","Beacon directory"},
    {"Utilities","Diagnostics"},
    {"Classes","Class tracker"},
    {"Roadmap","Development plan"},
    {"Settings","Profiles & tuning"},
}) do
    local card = New("TextButton",navGrid,{
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = Next(),
    })

    Corner(card,9)

    local cardStroke = Stroke(card,T.Border,1,0.55)

    local icon = Icon(card,string.lower(shortcut[1]),T.Muted,20)
    icon.Frame.Position = UDim2.fromOffset(12,12)

    local label = Text(card,shortcut[1],13,T.White,true)
    label.Position = UDim2.fromOffset(12,38)
    label.Size = UDim2.new(1,-20,0,18)

    local caption = Text(card,shortcut[2],11,T.Muted,false)
    caption.Position = UDim2.fromOffset(12,56)
    caption.Size = UDim2.new(1,-20,0,16)

    card.MouseEnter:Connect(function()
        MakeTween(card,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Hover,
        })

        MakeTween(cardStroke,0.12,Enum.EasingStyle.Quad,{
            Color = T.Red,
            Transparency = 0.25,
        })

        icon.SetColor(T.BrightRed,true)
    end)

    card.MouseLeave:Connect(function()
        MakeTween(card,0.14,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Card,
        })

        MakeTween(cardStroke,0.14,Enum.EasingStyle.Quad,{
            Color = T.Border,
            Transparency = 0.55,
        })

        icon.SetColor(T.Muted,true)
    end)

    card.Activated:Connect(function()
        SelectPage(shortcut[1])
    end)
end

-- Recent detections ------------------------------------------

local recent,recentActions = Section(
    Dashboard,
    "RECENT DETECTIONS",
    "Newest first. Filled in by the scanner once connected."
)

local detectionTag = StatusTag(recentActions,"0 THIS SESSION",T.Muted)

local EmptyDetections = Info(
    recent,
    "No detections yet. Items and creatures appear here as soon as the ESP engine reports them."
)

local DetectionRows = {}
local detectionOrder = 1000000
local detectionTotal = 0

local function UpdateDetectionEmpty()
    EmptyDetections.Visible = #DetectionRows == 0
end

function Interface.AddDetection(name,categoryName,distance)
    local color = CategoryColor[categoryName] or T.Muted
    local reduced = State.Settings.ReducedMotion

    detectionOrder -= 1

    local group = New("CanvasGroup",recent,{
        Size = UDim2.new(1,0,0,44),
        BackgroundTransparency = 1,
        GroupTransparency = reduced and 0 or 1,
        LayoutOrder = detectionOrder,
    })

    local body = New("Frame",group,{
        Position = UDim2.fromOffset(reduced and 0 or 26,0),
        Size = UDim2.fromScale(1,1),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
    })

    Corner(body,8)

    local bar = New("Frame",body,{
        Position = UDim2.fromOffset(0,11),
        Size = UDim2.fromOffset(3,22),
        BackgroundColor3 = color,
        BorderSizePixel = 0,
    })

    Corner(bar,2)

    local nameLabel = Text(body,tostring(name),13,T.White,true)
    nameLabel.Position = UDim2.fromOffset(16,0)
    nameLabel.Size = UDim2.new(0.45,-16,1,0)

    local categoryLabel = Text(body,tostring(categoryName or ""),12,color,false)
    categoryLabel.Position = UDim2.new(0.45,0,0,0)
    categoryLabel.Size = UDim2.new(0.25,0,1,0)

    local distanceLabel = Text(
        body,
        distance and string.format("%d studs",math.floor(distance+0.5)) or "-",
        12,
        T.White,
        true
    )

    distanceLabel.AnchorPoint = Vector2.new(1,0)
    distanceLabel.Position = UDim2.new(1,-14,0,0)
    distanceLabel.Size = UDim2.new(0.28,0,1,0)
    distanceLabel.TextXAlignment = Enum.TextXAlignment.Right

    table.insert(DetectionRows,1,group)

    while #DetectionRows > 6 do
        local oldest = table.remove(DetectionRows)
        oldest:Destroy()
    end

    UpdateDetectionEmpty()

    detectionTotal += 1
    detectionTag.Set(string.format("%d THIS SESSION",detectionTotal),T.BrightRed)

    if not reduced then
        MakeTween(group,0.2,Enum.EasingStyle.Quad,{
            GroupTransparency = 0,
        })

        MakeTween(body,0.22,Enum.EasingStyle.Quart,{
            Position = UDim2.fromOffset(0,0),
        })
    end
end

function Interface.ClearDetections()
    for _,row in ipairs(DetectionRows) do
        row:Destroy()
    end

    table.clear(DetectionRows)
    UpdateDetectionEmpty()
end

ActionButton(recentActions,"Clear",70,30,false,function()
    Interface.ClearDetections()
end)

-- System strip -------------------------------------------------

local systemStrip = New("Frame",Dashboard,{
    Size = UDim2.new(1,0,0,52),
    BackgroundColor3 = T.Panel,
    BorderSizePixel = 0,
    LayoutOrder = Next(),
})

Corner(systemStrip,10)
Stroke(systemStrip,T.Border,1,0.35)

local function StripField(xScale,caption)
    local key = Text(systemStrip,caption,11,T.Dim,true)
    key.Position = UDim2.new(xScale,16,0,8)
    key.Size = UDim2.new(0.33,-20,0,14)

    local value = Text(systemStrip,"-",13,T.White,true)
    value.Position = UDim2.new(xScale,16,0,24)
    value.Size = UDim2.new(0.33,-20,0,20)

    return value
end

local systemProfileValue = StripField(0,"ACTIVE PROFILE")
local systemScannerValue = StripField(0.34,"SCANNER CONNECTION")
local systemMasterValue = StripField(0.68,"MASTER ESP")

-- Reference database -----------------------------------------

local reference = Section(
    Dashboard,
    "REFERENCE DATABASE",
    "Built-in lists the scanner will match against."
)

local referenceGrid = TileGrid(reference,4,70,4)
local ReferenceCounters = {}

for _,entry in ipairs({
    {#Categories,"ESP categories"},
    {#Entities,"Known entities"},
    {#Events,"Known events"},
    {#Locations,"Known locations"},
}) do
    local value = StatTile(referenceGrid,entry[2],"0",T.BrightRed)

    ReferenceCounters[#ReferenceCounters+1] = {
        Set = Counter(value),
        Target = entry[1],
    }
end

-- Overview refresh -------------------------------------------

local function CountActive()
    local count = 0

    for _,value in pairs(State.Categories) do
        if value then
            count += 1
        end
    end

    return count
end

RefreshOverview = function(animate)
    local count = CountActive()

    SetActiveCount(count,animate)

    ProfileValue.Text = tostring(State.Settings.PerformanceProfile or "Custom")

    local activeProfile = ProfileLibrary and ProfileLibrary.ActiveProfile
    systemProfileValue.Text = (type(activeProfile) == "string" and activeProfile ~= "")
        and activeProfile or "None selected"

    systemMasterValue.Text = State.Master and "ON" or "OFF"
    systemMasterValue.TextColor3 = State.Master and T.BrightRed or T.Dim

    FooterCount.Text = string.format(
        "%d of %d categories on",
        count,
        #Categories
    )
end

UpdateDashboardStats = function(stats)
    if type(stats) ~= "table" then
        return
    end
    if tonumber(stats.Tracked) then
        TrackedValue.Text = tostring(math.floor(stats.Tracked))
        TrackedValue.TextColor3 = T.White
    end
    if tonumber(stats.ScanRate) then
        systemScannerValue.Text = string.format("%.1f scans/s", stats.ScanRate)
        systemScannerValue.TextColor3 = T.Green
    end
    ProfileValue.Text = tostring(stats.PerformanceProfile or State.Settings.PerformanceProfile or "Custom")
end

Pages.Dashboard.OnShow = function()
    for _,item in ipairs(ReferenceCounters) do
        item.Set(item.Target,true,0)
    end

    RefreshOverview(false)

    if type(Interface.GetScannerStats) == "function" then
        local ok,stats = pcall(Interface.GetScannerStats)

        if ok then
            UpdateDashboardStats(stats)
        end
    end
end

RefreshOverview(false)

-- Connection status shared by the header, hero card, tiles and sidebar.
local function SetCoreStatus(connected,value)
    HeaderPill.Set(connected,connected and "SCANNER LIVE" or "UI PREVIEW")
    heroPill.Set(connected,value or (connected and "CONNECTED" or "NOT CONNECTED"))

    ScannerValue.Text = connected and "LIVE" or "OFFLINE"
    ScannerValue.TextColor3 = connected and T.Green or T.Amber

    systemScannerValue.Text = connected and "Connected" or "Not connected"
    systemScannerValue.TextColor3 = connected and T.Green or T.Amber

    MakeTween(FooterDot,0.2,Enum.EasingStyle.Quad,{
        BackgroundColor3 = connected and T.Green or T.Amber,
    })

    FooterText.Text = connected and "Scanner connected" or "Scanner not connected"

    heroDescription.Text = connected
        and "The ESP engine is attached and reporting through the interface hooks."
        or "Waiting for scanner integration. The interface is in preview mode, so nothing is being scanned."

    if connected and type(Interface.GetScannerStats) == "function" then
        local ok, stats = pcall(Interface.GetScannerStats)
        if ok then
            UpdateDashboardStats(stats)
        end
    end
end

systemScannerValue.Text = "Not connected"
systemScannerValue.TextColor3 = T.Amber
systemProfileValue.Text = tostring(State.Settings.PerformanceProfile or "Custom")

Interface.SetConnectionStatus = SetCoreStatus

--==============================================================
-- SCANNER
--==============================================================

end -- page section scope
do

local Scanner = Pages.Scanner.Scroll

PageHeader(
    Scanner,
    "Scanner",
    "ESP control center. Choose what the overlay highlights."
)

local CategoryGroup

-- 1. Master control + bulk actions ------------------------------

local masterSection,masterActions = Section(Scanner,"MASTER CONTROL")

local masterTag = StatusTag(
    masterActions,
    State.Master and "ESP ON" or "ESP OFF",
    State.Master and T.Red or T.Muted
)

local function SetAllCategories(value)
    for _,entry in ipairs(Categories) do
        CategorySetters[entry[1]](value)
    end
end

ActionButton(masterActions,"Enable all",92,30,false,function()
    SetAllCategories(true)
end)

ActionButton(masterActions,"Clear all",84,30,false,function()
    SetAllCategories(false)
end)

Switch(
    masterSection,
    "Master ESP",
    "Turns the whole overlay on or off. Your category choices are kept.",
    State.Master,
    function(value)
        State.Master = value
        Hooks.Master(value)

        masterTag.Set(value and "ESP ON" or "ESP OFF",value and T.Red or T.Muted)

        if CategoryGroup then
            MakeTween(CategoryGroup,0.2,Enum.EasingStyle.Quad,{
                GroupTransparency = value and 0 or 0.55,
            })
        end

        RefreshOverview(false)
    end,
    T.Red
)

-- 2. Quick group shortcuts ----------------------------------------
-- Group controls never merge categories: each one only calls the
-- existing per-category setters.

local QuickCategoryGroups = {
    {Name = "Threats", Members = {"Creatures", "Players"}},
    {Name = "Combat Gear", Members = {"Weapons", "Ammo", "Armor", "Hazmat", "Shields", "Backpacks"}},
    {Name = "Supplies", Members = {"Drinks", "Food", "Medical", "MycoStim", "Resources", "Upgrades"}},
    {Name = "Interactive", Members = {"Terminals", "Old PCs"}},
    {Name = "World Props", Members = {"Flames", "Furniture", "Beartraps", "Barricades", "Pallets", "Vents"}},
}

local quickSection = Section(
    Scanner,
    "QUICK GROUPS",
    "Group shortcuts only. Tap a group to enable all of its categories, or to disable them when the whole group is already on. Individual switches stay separate."
)

local QUICK_CARD_H = 76
local quickRows = math.ceil(#QuickCategoryGroups/3)

local quickGrid = New("Frame",quickSection,{
    Size = UDim2.new(1,0,0,quickRows*QUICK_CARD_H+(quickRows-1)*8),
    BackgroundTransparency = 1,
    LayoutOrder = Next(),
})

New("UIGridLayout",quickGrid,{
    CellSize = UDim2.new(1/3,-6,0,QUICK_CARD_H),
    CellPadding = UDim2.fromOffset(8,8),
    SortOrder = Enum.SortOrder.LayoutOrder,
})

local QuickGroupButtons = {}
local quickActiveBackground = Color3.fromRGB(33,22,30)

RefreshQuickCategoryGroups = function()
    for index, group in ipairs(QuickCategoryGroups) do
        local active = 0
        for _, categoryName in ipairs(group.Members) do
            if State.Categories[categoryName] then
                active += 1
            end
        end

        local item = QuickGroupButtons[index]

        if item then
            local total = #group.Members
            local all = active == total

            item.Normal = all and quickActiveBackground or T.Card
            item.Count.Text = string.format("%d / %d on",active,total)
            item.Count.TextColor3 = all and T.BrightRed
                or active > 0 and T.White or T.Muted

            MakeTween(item.Card,0.16,Enum.EasingStyle.Quad,{
                BackgroundColor3 = item.Normal,
            })

            MakeTween(item.Fill,0.18,Enum.EasingStyle.Quad,{
                Size = UDim2.fromScale(active/total,1),
            })

            MakeTween(item.Stroke,0.16,Enum.EasingStyle.Quad,{
                Color = all and T.Red or T.Border,
                Transparency = all and 0.2 or (active > 0 and 0.35 or 0.55),
            })
        end
    end
end

for index, group in ipairs(QuickCategoryGroups) do
    local card = New("TextButton",quickGrid,{
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = Next(),
    })

    Corner(card,9)

    local cardStroke = Stroke(card,T.Border,1,0.55)

    local nameLabel = Text(card,group.Name,13,T.White,true)
    nameLabel.Position = UDim2.fromOffset(14,10)
    nameLabel.Size = UDim2.new(1,-84,0,20)

    local shortcutLabel = Text(card,"GROUP",11,T.Dim,true)
    shortcutLabel.AnchorPoint = Vector2.new(1,0)
    shortcutLabel.Position = UDim2.new(1,-14,0,10)
    shortcutLabel.Size = UDim2.fromOffset(60,20)
    shortcutLabel.TextXAlignment = Enum.TextXAlignment.Right

    local countLabel = Text(card,"0 / 0 on",12,T.Muted,true)
    countLabel.Position = UDim2.fromOffset(14,31)
    countLabel.Size = UDim2.new(1,-28,0,18)

    local track = New("Frame",card,{
        Position = UDim2.new(0,14,1,-18),
        Size = UDim2.new(1,-28,0,4),
        BackgroundColor3 = T.Track,
        BorderSizePixel = 0,
    })

    Corner(track,2)

    local fill = New("Frame",track,{
        Size = UDim2.fromScale(0,1),
        BackgroundColor3 = T.Red,
        BorderSizePixel = 0,
    })

    Corner(fill,2)

    local item = {
        Card = card,
        Stroke = cardStroke,
        Count = countLabel,
        Fill = fill,
        Normal = T.Card,
    }

    QuickGroupButtons[index] = item

    card.MouseEnter:Connect(function()
        MakeTween(card,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Hover,
        })
    end)

    card.MouseLeave:Connect(function()
        MakeTween(card,0.14,Enum.EasingStyle.Quad,{
            BackgroundColor3 = item.Normal,
        })
    end)

    card.Activated:Connect(function()
        local allEnabled = true
        for _, categoryName in ipairs(group.Members) do
            if not State.Categories[categoryName] then
                allEnabled = false
                break
            end
        end
        for _, categoryName in ipairs(group.Members) do
            local setter = CategorySetters[categoryName]
            if setter then
                setter(not allEnabled)
            end
        end
        RefreshQuickCategoryGroups()
    end)
end

-- 3. Category search + grid ---------------------------------------

local categorySection,categoryActions = Section(
    Scanner,
    "ESP CATEGORIES",
    string.format(
        "%d independent categories. Terminals, Old PCs, Furniture, Beartraps, Barricades, Pallets and Vents each keep their own switch.",
        #Categories
    )
)

local filterCount = StatusTag(
    categoryActions,
    string.format("%d OF %d",#Categories,#Categories),
    T.Muted
)

local searchBox = New("TextBox",categorySection,{
    Size = UDim2.new(1,0,0,38),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
    Text = "",
    PlaceholderText = "Filter categories by name or description...",
    PlaceholderColor3 = T.Dim,
    TextColor3 = T.White,
    Font = Enum.Font.GothamMedium,
    TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
    ClearTextOnFocus = false,
    MultiLine = false,
    TextTruncate = Enum.TextTruncate.AtEnd,
    LayoutOrder = Next(),
})

Corner(searchBox,8)
Stroke(searchBox,T.Border,1,0.45)
Pad(searchBox,0,0,12,10)

local noMatchLabel = Info(
    categorySection,
    "No category matches that filter. This only hides cards; nothing is turned on or off."
)
noMatchLabel.Visible = false

local categoryRows = math.ceil(#Categories/2)

CategoryGroup = New("CanvasGroup",categorySection,{
    Size = UDim2.new(1,0,0,categoryRows*CATEGORY_CARD_HEIGHT+(categoryRows-1)*8),
    BackgroundTransparency = 1,
    GroupTransparency = State.Master and 0 or 0.55,
    LayoutOrder = Next(),
})
Interface.CategoryGroup = CategoryGroup

local categoryGrid = New("Frame",CategoryGroup,{
    Size = UDim2.fromScale(1,1),
    BackgroundTransparency = 1,
})

New("UIGridLayout",categoryGrid,{
    CellSize = UDim2.new(0.5,-4,0,CATEGORY_CARD_HEIGHT),
    CellPadding = UDim2.fromOffset(8,8),
    SortOrder = Enum.SortOrder.LayoutOrder,
})

for _,entry in ipairs(Categories) do
    CategoryCard(categoryGrid,entry)
end

-- Visual filter only: it hides or shows cards and never touches State.
local function ApplyCategoryFilter()
    local query = string.lower(searchBox.Text or "")
    query = string.gsub(query,"^%s+","")
    query = string.gsub(query,"%s+$","")

    local shown = 0

    for _,entry in ipairs(Categories) do
        local card = CategoryCardRecords[entry[1]]
        local match = query == ""
            or string.find(string.lower(entry[1]),query,1,true) ~= nil
            or string.find(string.lower(entry[4]),query,1,true) ~= nil

        card.Visible = match

        if match then
            shown += 1
        end
    end

    local rows = math.ceil(shown/2)

    CategoryGroup.Size = UDim2.new(
        1,
        0,
        0,
        shown == 0 and 0 or rows*CATEGORY_CARD_HEIGHT+(rows-1)*8
    )

    noMatchLabel.Visible = shown == 0
    filterCount.Set(string.format("%d OF %d",shown,#Categories))
end

searchBox:GetPropertyChangedSignal("Text"):Connect(ApplyCategoryFilter)

RefreshQuickCategoryGroups()

-- Wanted-item finder. Add an exact object name once; the scanner alerts when
-- it discovers a matching world object and again when a watched Tool is
-- picked up or equipped by the local player.
local wantedSection, wantedActions = Section(
    Scanner,
    "WANTED ITEM NOTIFIER",
    "Track up to 20 item names. Get a prominent on-screen alert when one is found, acquired, or equipped."
)

local wantedInfo = Info(
    wantedSection,
    "Examples: MycoStim, Riot Shield, Large Backpack, Medkit. Turn on the item's ESP category for world scans; inventory/equipped checks work independently.",
    32
)

local wantedInputRow = New("Frame", wantedSection, {
    Size = UDim2.new(1, 0, 0, 38),
    BackgroundTransparency = 1,
    LayoutOrder = Next(),
})
local wantedInput = New("TextBox", wantedInputRow, {
    Position = UDim2.fromOffset(0, 0),
    Size = UDim2.new(1, -92, 1, 0),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
    Text = "",
    PlaceholderText = "Enter an item name to watch...",
    PlaceholderColor3 = T.Dim,
    TextColor3 = T.White,
    Font = Enum.Font.GothamMedium,
    TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
    ClearTextOnFocus = false,
    MultiLine = false,
    TextTruncate = Enum.TextTruncate.AtEnd,
})
Corner(wantedInput, 8)
Stroke(wantedInput, T.Border, 1, 0.45)
Pad(wantedInput, 0, 0, 12, 10)
local wantedAddHolder = ActionButton(wantedInputRow, "Add item", 84, 38, true, function() end)
wantedAddHolder.AnchorPoint = Vector2.new(1, 0)
wantedAddHolder.Position = UDim2.new(1, 0, 0, 0)
local wantedAddButton = wantedAddHolder:FindFirstChildWhichIsA("TextButton", true)

local wantedStatus = Info(wantedSection, "Your watchlist is empty.", 22)
local wantedList = New("Frame", wantedSection, {
    Size = UDim2.new(1, 0, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    LayoutOrder = Next(),
})
New("UIListLayout", wantedList, {
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
})

local wantedRows = {}
local function RefreshWantedList()
    for _, row in ipairs(wantedRows) do
        if row and row.Parent then
            row:Destroy()
        end
    end
    table.clear(wantedRows)

    local items = Interface.GetWantedItems()
    wantedStatus.Text = string.format("WATCHING %d / %d ITEMS", #items, MAX_WANTED_ITEMS)
    if #items == 0 then
        wantedStatus.Text = "Your watchlist is empty. Add an item name above."
    end

    for index, itemName in ipairs(items) do
        local row = New("Frame", wantedList, {
            Size = UDim2.new(1, 0, 0, 32),
            BackgroundColor3 = T.Card,
            BorderSizePixel = 0,
            LayoutOrder = index,
        })
        Corner(row, 7)
        Stroke(row, T.Border, 1, 0.6)
        local label = Text(row, itemName, 12, T.White, true)
        label.Position = UDim2.fromOffset(11, 0)
        label.Size = UDim2.new(1, -98, 1, 0)
        local removeHolder = ActionButton(row, "Remove", 72, 24, false, function()
            Interface.RemoveWantedItem(itemName)
        end)
        removeHolder.AnchorPoint = Vector2.new(1, 0.5)
        removeHolder.Position = UDim2.new(1, -5, 0.5, 0)
        wantedRows[#wantedRows + 1] = row
    end
end
WantedRefreshCallback = RefreshWantedList
RefreshWantedList()

local function AddWantedFromInput()
    local ok, message = Interface.AddWantedItem(wantedInput.Text)
    wantedStatus.Text = message
    if ok then
        wantedInput.Text = ""
    end
end
if wantedAddButton then
    wantedAddButton.Activated:Connect(AddWantedFromInput)
end
wantedInput.FocusLost:Connect(function(enterPressed)
    if enterPressed then
        AddWantedFromInput()
    end
end)
ActionButton(wantedActions, "Clear list", 78, 24, false, function()
    Interface.ClearWantedItems()
    wantedStatus.Text = "Watchlist cleared."
end)

-- 5. Category color reference -----------------------------------

local colorSection = Section(
    Scanner,
    "CATEGORY COLORS",
    "Every category keeps its own assigned ESP color."
)

local legendGrid = TileGrid(colorSection,4,30,#Categories)

for _,entry in ipairs(Categories) do
    local cell = New("Frame",legendGrid,{
        BackgroundTransparency = 1,
        LayoutOrder = Next(),
    })

    local swatch = New("Frame",cell,{
        AnchorPoint = Vector2.new(0,0.5),
        Position = UDim2.new(0,0,0.5,0),
        Size = UDim2.fromOffset(16,16),
        BackgroundColor3 = entry[3],
        BorderSizePixel = 0,
    })

    Corner(swatch,5)
    Stroke(swatch,T.Border,1,0.4)

    local name = Text(cell,entry[1],12,T.Muted,false)
    name.Position = UDim2.fromOffset(24,0)
    name.Size = UDim2.new(1,-26,1,0)
end

end -- page section scope

--==============================================================
-- CRAFTING — RECIPE BROWSER + PRIORITY MATERIAL FINDER
--==============================================================

(function()
local CraftingPage = Pages.Crafting.Scroll
PageHeader(
    CraftingPage,
    "Crafting",
    "Choose a recipe, check what you carry, then follow the priority guide to missing materials."
)

local craftIntro = Section(CraftingPage,"CRAFTING GUIDE","This is a recipe and material-finding companion. Use the game's normal CRAFT interaction to make, recycle or dismantle items.")
Info(craftIntro,"Making, recycling and dismantling take 5 seconds in the game. Closing the panel, going down or walking away cancels the action without consuming anything. If your bag is full, crafted output drops at your feet.",44)
Info(craftIntro,"MATERIAL SPAWNS  •  Scrap Metal, Nails and Gunpowder can appear in drawers, boxes and cabinets. The supplied guide says Gunpowder is now twice as common as it was at first.",38)
Info(craftIntro,"OTHER MATERIALS  •  Wood Planks, Electronic Wire, Batteries, Circuit Boards, Light Bulbs, Glass Bottles, Fuel Cans, Bandages and Syringes are also used. Backpack item cards may show CRAFT WITH IT when an item is a material.",42)
Info(craftIntro,"BAG recipes can be made anywhere. BENCH recipes require standing next to a placed Crafting Bench. Recipe rows show what is needed and what the recipe gives; the counts are best-effort reads of your local Backpack and Character.",40)

local craftTabState = "BAG"
local craftTabBar = New("Frame",CraftingPage,{Size=UDim2.new(1,0,0,36),BackgroundTransparency=1,LayoutOrder=Next()})
New("UIListLayout",craftTabBar,{FillDirection=Enum.FillDirection.Horizontal,VerticalAlignment=Enum.VerticalAlignment.Center,Padding=UDim.new(0,7),SortOrder=Enum.SortOrder.LayoutOrder})
local craftTabButtons = {}
local craftTabNames = {"BAG","BENCH","RECYCLE","DISMANTLE"}

local craftRecipeSection = Section(CraftingPage,"RECIPE LIBRARY","Select a recipe to inspect its needs and output.")
local craftRecipeList = New("Frame",craftRecipeSection,{Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,LayoutOrder=Next()})
New("UIListLayout",craftRecipeList,{Padding=UDim.new(0,7),SortOrder=Enum.SortOrder.LayoutOrder})

local craftSelectedSection = Section(CraftingPage,"SELECTED RECIPE","Required materials are highlighted above normal item ESP while the guide is enabled.")
local craftSelectedTitle = Info(craftSelectedSection,"Choose a recipe from BAG or BENCH.",24)
local craftSelectedOutput = Info(craftSelectedSection,"GIVES  •  —",20)
local craftRecipeDescription = Info(craftSelectedSection,"")
craftRecipeDescription.Visible = false
local craftFocusStatus = Info(craftSelectedSection,"PRIORITY MATERIAL GUIDE  •  STANDBY",22)
local craftIngredientList = New("Frame",craftSelectedSection,{Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,LayoutOrder=Next()})
New("UIListLayout",craftIngredientList,{Padding=UDim.new(0,6),SortOrder=Enum.SortOrder.LayoutOrder})
local craftFocusSection, craftFocusActions = Section(CraftingPage,"MATERIAL GUIDANCE","Select FIND beside a material to highlight it above ordinary ESP and draw a line toward the nearest matching object.")
Switch(craftFocusSection,"Priority crafting highlights","Use a brighter gold fill/outline and a screen-space guidance line for the selected ingredient.",State.Settings.CraftingFocusEnabled,function(value)
    State.Settings.CraftingFocusEnabled=value
    Hooks.Setting("CraftingFocusEnabled",value)
end,Color3.fromRGB(255,211,83))
Slider(craftFocusSection,"Material search range","Maximum distance for the dedicated crafting finder.","CraftingFocusRange",100,3000,100,function(v) return string.format("%d studs",v) end)
Switch(craftFocusSection,"Show guide line","Draw a clear line from the lower screen edge to the nearest selected material.",State.Settings.CraftingGuideLine,function(value)
    State.Settings.CraftingGuideLine=value
    Hooks.Setting("CraftingGuideLine",value)
    if not value then Interface.HideCraftingGuide() end
end,Color3.fromRGB(255,211,83))
ActionButton(craftFocusActions,"CLEAR MATERIAL",112,24,false,function()
    CraftingFocusState.RecipeId=nil
    CraftingFocusState.MaterialName=nil
    shared.UnfoundCrimsonCraftingFocus=CraftingFocusState
    craftFocusStatus.Text="PRIORITY MATERIAL GUIDE  •  CLEARED"
    craftSelectedTitle.Text="Choose a recipe from BAG or BENCH."
    craftSelectedOutput.Text="GIVES  •  —"
    if Interface.HideCraftingGuide then Interface.HideCraftingGuide() end
    if Interface.OnCraftingFocusChanged then Interface.OnCraftingFocusChanged() end
end)
ActionButton(craftFocusActions,"NEXT MISSING",112,24,true,function()
    local recipe=CraftingRecipeById[CraftingFocusState.RecipeId]
    if not recipe then
        craftFocusStatus.Text="SELECT A BAG OR BENCH RECIPE FIRST"
        return
    end
    local currentIndex=0
    for index,ingredient in ipairs(recipe.Ingredients) do
        if ingredient.Name==CraftingFocusState.MaterialName then currentIndex=index; break end
    end
    for step=1,#recipe.Ingredients do
        local index=((currentIndex+step-1)%#recipe.Ingredients)+1
        local ingredient=recipe.Ingredients[index]
        if CraftCountHeld(ingredient)<ingredient.Amount then
            SetCraftingFocus(recipe,ingredient)
            return
        end
    end
    SetCraftingFocus(recipe,recipe.Ingredients[1])
    craftFocusStatus.Text="ALL LISTED MATERIALS APPEAR TO BE IN YOUR STANDARD BACKPACK / CHARACTER"
end)

local craftReferenceSection = Section(CraftingPage,"CRAFTING RULES","Reference from the supplied game guide.")
local craftReferenceText = Info(craftReferenceSection,"")

local function ClearCraftFrame(frame)
    for _,child in ipairs(frame:GetChildren()) do
        if not child:IsA("UIListLayout") then child:Destroy() end
    end
end

local function CraftCountHeld(ingredient)
    local count=0
    local containers={Player:FindFirstChildOfClass("Backpack"),Player.Character}
    for _,container in ipairs(containers) do
        if container then
            for _,object in ipairs(container:GetDescendants()) do
                if object:IsA("Tool") and CraftingNameMatches(object.Name,ingredient.Aliases) then
                    count+=1
                elseif object:IsA("IntValue") or object:IsA("NumberValue") then
                    if CraftingNameMatches(object.Name,ingredient.Aliases) then
                        count+=math.max(0,math.floor(tonumber(object.Value) or 0))
                    end
                end
            end
        end
    end
    return count
end

local function SetCraftingFocus(recipe,ingredient)
    local nextRecipeId=recipe and recipe.Id or nil
    local nextMaterialName=ingredient and ingredient.Name or nil
    local changed=CraftingFocusState.RecipeId~=nextRecipeId
        or CraftingFocusState.MaterialName~=nextMaterialName
    CraftingFocusState.RecipeId=nextRecipeId
    CraftingFocusState.MaterialName=nextMaterialName
    shared.UnfoundCrimsonCraftingFocus=CraftingFocusState
    craftFocusStatus.Text=ingredient
        and ("PRIORITY MATERIAL  •  "..string.upper(ingredient.Name).."  •  NEED x"..tostring(ingredient.Amount))
        or "PRIORITY MATERIAL GUIDE  •  STANDBY"
    if changed and Interface.OnCraftingFocusChanged then Interface.OnCraftingFocusChanged() end
end

local function RefreshCraftSelection()
    ClearCraftFrame(craftIngredientList)
    local recipe=CraftingRecipeById[CraftingFocusState.RecipeId]
    if not recipe then
        craftSelectedTitle.Text="Choose a recipe from BAG or BENCH."
        craftSelectedOutput.Text="GIVES  •  —"
        craftRecipeDescription.Text=""
        craftRecipeDescription.Visible=false
        craftFocusStatus.Text="PRIORITY MATERIAL GUIDE  •  STANDBY"
        return
    end
    craftSelectedTitle.Text=string.upper(recipe.Name).."  •  "..recipe.Tab
    craftSelectedOutput.Text="GIVES  •  "..recipe.Gives
    craftRecipeDescription.Text=recipe.Description
    craftRecipeDescription.Visible=recipe.Description~=""
    for index,ingredient in ipairs(recipe.Ingredients) do
        local held=CraftCountHeld(ingredient)
        local row=New("Frame",craftIngredientList,{Size=UDim2.new(1,0,0,42),BackgroundColor3=T.Card,BorderSizePixel=0,LayoutOrder=index})
        Corner(row,8)
        local rowColor=held>=ingredient.Amount and T.Green or Color3.fromRGB(255,190,75)
        Stroke(row,rowColor,1,0.55)
        local name=Text(row,(ingredient.AnyOf and "ANY 1  •  " or "")..ingredient.Name,12,T.White,true)
        name.Position=UDim2.fromOffset(12,3); name.Size=UDim2.new(1,-240,0,18)
        local countLabel=Text(row,string.format("NEED %d  •  HELD %d",ingredient.Amount,held),10,rowColor,true)
        countLabel.Position=UDim2.fromOffset(12,22); countLabel.Size=UDim2.new(1,-240,0,15)
        local findHolder=ActionButton(row,"FIND",68,27,true,function()
            SetCraftingFocus(recipe,ingredient)
        end)
        findHolder.AnchorPoint=Vector2.new(1,0.5); findHolder.Position=UDim2.new(1,-8,0.5,0)
        local findFace=findHolder:FindFirstChildWhichIsA("TextButton",true)
        if findFace then findFace.TextColor3=Color3.fromRGB(255,225,130) end
        local status=Text(row,held>=ingredient.Amount and "READY" or "MISSING",9,rowColor,true)
        status.AnchorPoint=Vector2.new(1,0.5); status.Position=UDim2.new(1,-84,0.5,0); status.Size=UDim2.fromOffset(64,15); status.TextXAlignment=Enum.TextXAlignment.Right
    end
    if not CraftingFocusState.MaterialName or not CraftingGetSelectedIngredient() then
        local firstMissing
        for _,ingredient in ipairs(recipe.Ingredients) do
            if CraftCountHeld(ingredient)<ingredient.Amount then firstMissing=ingredient; break end
        end
        SetCraftingFocus(recipe,firstMissing or recipe.Ingredients[1])
    else
        local ingredient=CraftingGetSelectedIngredient()
        SetCraftingFocus(recipe,ingredient)
    end
end

local function ShowCraftReference(tabName)
    local copy={}
    if tabName=="RECYCLE" then
        copy={
            "RECYCLE  •  Choose an item manually; nothing is selected for you.",
            "• Returns about half of the materials originally used to make the item.",
            "• Recycling a gun also returns its attachments and loaded rounds.",
            "• Review the return before confirming in the game's CRAFT panel.",
        }
    else
        copy={
            "DISMANTLE  •  Take apart nearby furniture for materials.",
            "• Not allowed inside another player's base or while the furniture is burning.",
            "• Wood furniture (cabinets, closets, wardrobes, shelves, sideboards, tables, pallets) gives Wood Planks.",
            "• Metal pieces (lockers, tubs, safes, long crates, beams, sheets) and sofas, armchairs and recliners give Scrap Metal.",
            "• Beds give planks, scrap and sometimes nails; larger pieces give more.",
            "• Lamps, single lockers and cart bodies can be dismantled. A new cart appears elsewhere after about a minute.",
            "• Smashed furniture drops half of dismantle yield. Furniture burned by fire drops nothing.",
        }
    end
    craftReferenceText.Text=table.concat(copy,"\n")
end

local function RefreshCraftRecipeList(tabName)
    ClearCraftFrame(craftRecipeList)
    local recipes=CraftingRecipes[tabName] or {}
    for index,recipe in ipairs(recipes) do
        local buttonHolder,face=ActionButton(craftRecipeList,recipe.Name.."   ›   "..recipe.Gives,300,38,
            recipe.Id==CraftingFocusState.RecipeId,function()
                CraftingFocusState.RecipeId=recipe.Id
                CraftingFocusState.MaterialName=nil
                shared.UnfoundCrimsonCraftingFocus=CraftingFocusState
                RefreshCraftSelection()
            end)
        buttonHolder.Size=UDim2.new(1,0,0,38)
        buttonHolder.LayoutOrder=index
        face.TextXAlignment=Enum.TextXAlignment.Left
        face.TextSize=11
        face.TextColor3=recipe.Id==CraftingFocusState.RecipeId and Color3.fromRGB(255,225,130) or T.White
    end
end

local function RefreshCraftTabs()
    for _,record in ipairs(craftTabButtons) do
        local selected=record.Name==craftTabState
        SetButtonActive(record.Face,selected)
        record.Face.TextColor3=selected and T.White or T.Muted
        record.Outline.Color=selected and T.BrightRed or T.Border
    end
    local isRecipeTab=craftTabState=="BAG" or craftTabState=="BENCH"
    craftRecipeSection.Visible=isRecipeTab
    craftSelectedSection.Visible=isRecipeTab
    craftFocusSection.Visible=isRecipeTab
    craftReferenceSection.Visible=not isRecipeTab
    if isRecipeTab then
        RefreshCraftRecipeList(craftTabState)
        RefreshCraftSelection()
    else
        ClearCraftFrame(craftRecipeList)
        ClearCraftFrame(craftIngredientList)
        ShowCraftReference(craftTabState)
    end
end

for _,tabName in ipairs(craftTabNames) do
    local holder,face=ActionButton(craftTabBar,tabName,92,30,tabName==craftTabState,function()
        craftTabState=tabName
        RefreshCraftTabs()
    end)
    face.TextSize=10
    craftTabButtons[#craftTabButtons+1]={Name=tabName,Face=face,Outline=face:FindFirstChildOfClass("UIStroke")}
end
RefreshCraftTabs()

local craftExtraSection=Section(CraftingPage,"BENCH & SPECIAL GEAR NOTES")
Info(craftExtraSection,"Crafting Bench: place up to 5. Anyone can use any bench. Look at one and press E to CRAFT; hold B to roll it up and move it. Outdoor benches decay after about 10 minutes; inside your base they last.",48)
Info(craftExtraSection,"Mini Turret: light ammo, 100 rounds, 45-stud range. Auto Turret: heavy ammo, 150 rounds, 60-stud range. Turrets inherit the inserted gun's damage, fire rate and sound; up to 2 of each. Look at a turret for health/ammo, hold E to reload, hold B to pick it up.",54)
Info(craftExtraSection,"The Mourner: a statue that moves only when nobody is looking. It appears at night and must be lit to be seen. The supplied reference says shotguns, M249, MER & KER and grenades can break it; ordinary guns barely scratch it. It has its own Codex page and STONE BREAKER / STILL LIFE contracts.",54)
Info(craftExtraSection,"Gear notes: Nail Bat hits cause monster bleeding. Pipe Bomb has a fuse and can explode in your hand if held too long. Gas Grenade creates a grey-green damaging cloud for about 10 seconds; walls block it. Hazmat suit has a separate SUIT slot, protects against gas/spores and prevents worm infestation while it lasts.",54)
Info(craftExtraSection,"TURRET TARGETING: Turrets shoot monsters, Workers hostile to you, merchants you have angered, and players who hurt you or your party within the last 20 seconds. Monsters standing beside a turret wear it down. A laser sight shows aim direction; the mounted gun tilts vertically. Lock-on makes a click, and reload uses the inserted gun's sound.",58)
Info(craftExtraSection,"MOTION SENSOR: A wall/floor placement device with a beam up to 12 studs. Monsters or other players crossing it cause a beep and a marked location for you and your party. Limit: 4 per player.",42)
Info(craftExtraSection,"NAIL BAT / PIPE BOMB / GAS GRENADE: Nail Bat hits make monsters bleed for several seconds and leave blood drips/marks. Pipe Bomb is lit by holding, then thrown; its fuse hisses with sparks/smoke and it bursts into bleeding nails. Holding too long makes it explode in your hand. Gas Grenade creates a grey-green cloud for about 10 seconds; walls block it and it damages monsters (and players where PvP is enabled).",68)
Info(craftExtraSection,"HAZMAT SUIT: Wearable with its own SUIT slot, worn over helmet and vest. The mask blocks gas and Bacteria spores. Worms cannot infest the wearer while the suit lasts, but each second a swarm remains latched on wears the suit down. Workers drop it at a 5% rate.",54)
Info(craftExtraSection,"THE MOURNER: Stone statue that only moves when nobody is looking. Keep it in view to freeze it; blinking creates an attack opening. Stone grinding signals movement and heartbeat increases when an unwatched Mourner is near. It must be lit to be seen, so shine a flashlight in dark areas. Four face/frozen-pose variations; appears at night. Contracts: STONE BREAKER and STILL LIFE (photograph one). Has a dedicated Codex page.",68)
Info(craftExtraSection,"ARMORY: FIELD ISSUE and BLACKSITE contain 40 weapon finishes each; BREAKROOM and AFTER HOURS contain 40 emotes each. Weapon crates cost 500 CR, emote crates 300 CR, or Robux. Duplicate emotes refund half their crate price in CR. Emotes can be previewed from crate contents. Finishes are equipped per gun in COLLECTION; universal finishes offer CHOOSE GUN. Greyed-out buttons explain missing crates, insufficient CR or full ownership. Controller: D-pad move, LB/RB tabs, A confirm, B back.",72)
Info(craftExtraSection,"EMOTE WHEEL: Hold comma on PC, R3 on controller or EMOTE on phones. Mobile pages have 8 emotes and arrow paging. New emotes use the next empty slot. Some allow walking; looping emotes show how to stop. Drawing a weapon, taking damage, sitting, being downed or opening menus stops/prevents emotes. Shoulder flashlight hides during emotes.",64)
Info(craftExtraSection,"FIELD KIT / HUD: Gear slots use two pages: HELMET + VEST, then SUIT + PACK. Switch with 1/2; equipping gear opens its page. Backpack window grows only for a large backpack's third row. Key hints can be NEW ONLY or ALL, and calm down/hide after repeated use. PC top bar is smaller; phone quest chip hides when no quest is active.",62)
Info(craftExtraSection,"FREE ROAM BASE & OTHER: Base placement previews a ghost beacon. Base removal is a 1-second hold; party-menu REMOVE asks twice. DEATH MARKER (game pass) marks the last death location and can be disabled in Settings. BODY display setting selects grunt voice/body presentation. Staff avatar cosmetics do not change hitboxes; hats/accessories do not block shots or snag. VR menus are larger/smoother and HUD recenters after turning. Controller mod console uses RUN to send commands.",68)

-- Refresh carried-material counts while this page is visible. This inspects only
-- the local Backpack and Character, not the whole Workspace.
task.spawn(function()
    while GUI and GUI.Parent do
        if Pages.Crafting.Group.Visible and (craftTabState=="BAG" or craftTabState=="BENCH") then
            local recipe=CraftingRecipeById[CraftingFocusState.RecipeId]
            if recipe then RefreshCraftSelection() end
        end
        task.wait(2.0)
    end
end)

--==============================================================
-- ENTITIES
--==============================================================

end)()

-- ENTITIES

(function()
local EntitiesPage = Pages.Entities.Scroll
local EntityRows = {}

PageHeader(
    EntitiesPage,
    "Entities",
    "Known entity reference. Select a row for its recognition status."
)

local entitySection = Section(EntitiesPage,"KNOWN ENTITIES")

local function EntityRow(parent,name)
    local collapsedHeight = 44
    local expandedHeight = 100
    local expanded = false

    local row = New("Frame",parent,{
        Size = UDim2.new(1,0,0,collapsedHeight),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        LayoutOrder = Next(),
    })

    Corner(row,8)
    Stroke(row,T.Border,1,0.6)

    local badge = New("Frame",row,{
        Position = UDim2.fromOffset(12,7),
        Size = UDim2.fromOffset(30,30),
        BackgroundColor3 = T.Hover,
        BorderSizePixel = 0,
    })

    Corner(badge,8)

    local letter = Text(badge,string.sub(name,1,1),14,T.BrightRed,true)
    letter.Size = UDim2.fromScale(1,1)
    letter.TextXAlignment = Enum.TextXAlignment.Center

    local label = Text(row,name,13,T.White,true)
    label.Position = UDim2.fromOffset(54,0)
    label.Size = UDim2.new(1,-190,0,collapsedHeight)

    local chip = Chip(row,"STANDBY",T.Muted,82)
    chip.Frame.AnchorPoint = Vector2.new(1,0)
    chip.Frame.Position = UDim2.new(1,-44,0,11)

    local chevron = Icon(row,"chevron",T.Muted,14)
    chevron.Frame.AnchorPoint = Vector2.new(0.5,0.5)
    chevron.Frame.Position = UDim2.new(1,-24,0,22)

    New("Frame",row,{
        Position = UDim2.fromOffset(14,collapsedHeight),
        Size = UDim2.new(1,-28,0,1),
        BackgroundColor3 = T.Border,
        BackgroundTransparency = 0.4,
        BorderSizePixel = 0,
    })

    local function detail(y,caption,value)
        local key = Text(row,caption,11,T.Muted,false)
        key.Position = UDim2.fromOffset(54,y)
        key.Size = UDim2.fromOffset(160,16)

        local val = Text(row,value,11,T.White,false)
        val.Position = UDim2.fromOffset(220,y)
        val.Size = UDim2.new(1,-234,0,16)

        return val
    end

    local statusValue = detail(54,"Recognition status","Waiting for scanner")
    detail(76,"Recognition methods","Names, metadata, tags and rig validation")

    local hit = New("TextButton",row,{
        Size = UDim2.new(1,0,0,collapsedHeight),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
    })

    hit.Activated:Connect(function()
        expanded = not expanded

        MakeTween(row,0.3,Enum.EasingStyle.Quart,{
            Size = UDim2.new(1,0,0,expanded and expandedHeight or collapsedHeight),
        })

        MakeTween(chevron.Frame,0.3,Enum.EasingStyle.Quart,{
            Rotation = expanded and 180 or 0,
        })

        chevron.SetColor(expanded and T.BrightRed or T.Muted,true)
    end)

    hit.MouseEnter:Connect(function()
        MakeTween(row,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Hover,
        })
    end)

    hit.MouseLeave:Connect(function()
        MakeTween(row,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Card,
        })
    end)

    EntityRows[name] = {
        Chip = chip,
        Status = statusValue,
    }
end

for _,name in ipairs(Entities) do
    EntityRow(entitySection,name)
end

local entityResearchNote = Section(EntitiesPage,"ENTITY REFERENCE NOTES","Only behavior documented in the supplied game notes is described here.")
Info(entityResearchNote,"Recognition uses the newer Lore Archive roster: E-01 Infected, E-02 Husk, E-03 Watcher, E-04 Bacteria, E-05 Skinwalker, E-06 Worker, E-07 Mourner, E-08 Small Spider, E-09 Spider and E-10 Big Spider. The older Miraheze snapshot's Arachia, Broodmother and Swarmling names remain supported as legacy names only; its old E-number assignments do not override this roster.",68)
Info(entityResearchNote,"SOURCE CAUTION  •  The newer archive confirms Bacteria's alias as The Ceiling, but lists the Ceiling Crawler witness as unverified and separate. It is detected by its own name when NPC evidence exists; it is not automatically relabeled Bacteria.",52)
Info(entityResearchNote,"THE MOURNER: Night-only stone statue; freezes while watched, moves while unwatched, and must be lit to be seen. The supplied reference says ordinary guns barely scratch it; shotguns, M249, MER & KER and grenades can break it. This is reference information, not a local damage override.",52)

function Interface.SetEntityStatus(name,value,color)
    local row = EntityRows[name]

    if row then
        row.Chip.Set(string.upper(value),color)
        row.Status.Text = value
    end
end

local entitySettings = Section(
    EntitiesPage,
    "RECOGNITION SETTINGS",
    "How the scanner decides what counts as a creature."
)

Switch(
    entitySettings,
    "Humanoid validation",
    "Detect non-player Humanoid rigs, including unnamed NPCs.",
    State.Settings.HumanoidValidation,
    function(value)
        State.Settings.HumanoidValidation = value
        Hooks.Setting("HumanoidValidation",value)
    end,
    T.Red
)

Info(
    entitySettings,
    "Your own character is always excluded. Other players can be displayed only through the separate Players category; their HP is text-only with no health bar.",
    42
)

local entityDetectorSection, entityDetectorActions = Section(
    EntitiesPage,
    "ENTITY DETECTOR",
    "Detect nearby tracked creatures by default. Optional aggro-only mode filters alerts to creatures whose AI explicitly targets you."
)
local entityDetectorStatus = Info(
    entityDetectorSection,
    "Nearby mode is active. Turn on confirmed-aggro filtering if you only want creatures whose AI target data identifies you.",
    42
)
Interface.SetEntityDetectorStatus = function(message)
    entityDetectorStatus.Text = tostring(message or "Detector ready.")
end
Switch(
    entityDetectorSection,
    "Enable automatic detector",
    "Continuously scan recognized creature candidates inside the configured radius, even when Creatures ESP visuals are hidden.",
    State.Settings.EntityDetectorEnabled,
    function(value)
        State.Settings.EntityDetectorEnabled = value
        Hooks.Setting("EntityDetectorEnabled", value)
    end,
    Color3.fromRGB(76, 205, 190)
)
Switch(
    entityDetectorSection,
    "Require confirmed aggro",
    "Off = report every detected creature inside range. On = report only when explicit AI target evidence confirms it is after you.",
    State.Settings.EntityDetectorRequireAggro,
    function(value)
        State.Settings.EntityDetectorRequireAggro = value
        Hooks.Setting("EntityDetectorRequireAggro", value)
    end,
    Color3.fromRGB(76, 205, 190)
)
Switch(
    entityDetectorSection,
    "Only alert when obscured",
    "Optional extra filter that reports only creatures behind map geometry. Works with either nearby or confirmed-aggro mode.",
    State.Settings.EntityDetectorOccludedOnly,
    function(value)
        State.Settings.EntityDetectorOccludedOnly = value
        Hooks.Setting("EntityDetectorOccludedOnly", value)
    end,
    Color3.fromRGB(76, 205, 190)
)
Slider(
    entityDetectorSection,
    "Threat alert radius",
    "Maximum distance for nearby-creature and threat reports. Farther creatures stay silent.",
    "EntityDetectorRange",
    25,
    250,
    25,
    function(value)
        return string.format("%d studs", value)
    end
)
ActionButton(entityDetectorActions, "PULSE SCAN", 94, 26, true, function()
    if type(Interface.PulseEntityDetector) == "function" then
        local result = Interface.PulseEntityDetector(true)
        if type(result) == "table" then
            entityDetectorStatus.Text = string.format(
                "Pulse complete: %d in range • %d obscured • %d checked",
                result.InRange or 0, result.Occluded or 0, result.Checked or 0
            )
        else
            entityDetectorStatus.Text = "Pulse unavailable. Check scanner connection."
        end
    else
        entityDetectorStatus.Text = "Waiting for scanner engine..."
    end
end)

Info(
    entityDetectorSection,
    "The detector reads AI target evidence such as Target / CurrentTarget ObjectValues, target UserIds or names, and explicit local-player aggro flags. Generic IsAggro alone is not enough; it must identify you.",
    48
)

local directionSection = Section(
    EntitiesPage,
    "CREATURE DIRECTION AWARENESS",
    "Direction is measured from your character's facing direction, not the camera angle."
)
Info(directionSection,"Choose how creature labels identify their position relative to you. Behind Only is the default.",32)

local directionChoices = {
    {"Off","Off"},
    {"Behind","Behind Only"},
    {"4-Way","4-Way"},
    {"8-Way","8-Way"},
}
local directionControl
directionControl = Segmented(
    directionSection,
    directionChoices,
    function()
        return State.Settings.CreatureDirectionMode
    end,
    function(value)
        State.Settings.CreatureDirectionMode = value
        Hooks.Setting("CreatureDirectionMode",value)
        if directionControl then
            directionControl.Refresh(true)
        end
    end
)
local function RefreshDirectionChoices()
    directionControl.Refresh(false)
end
Interface.RefreshCreatureDirectionChoices = RefreshDirectionChoices

Switch(
    directionSection,
    "Behind-you alert",
    "Show a compact top-screen warning while one or more tracked creatures are behind you.",
    State.Settings.CreatureBehindAlert,
    function(value)
        State.Settings.CreatureBehindAlert = value
        Hooks.Setting("CreatureBehindAlert",value)
    end,
    T.BrightRed
)

local playerESPSection = Section(
    EntitiesPage,
    "PLAYER ESP OPTIONS",
    "Players is a separate category on the Scanner page. Your character is never included."
)
Switch(
    playerESPSection,
    "Show player HP text",
    "Display current / maximum HP beside the player's name. Never creates a health bar.",
    State.Settings.PlayerHealthText,
    function(value)
        State.Settings.PlayerHealthText = value
        Hooks.Setting("PlayerHealthText",value)
    end,
    Color3.fromRGB(255,105,180)
)
Switch(
    playerESPSection,
    "Players ESP",
    "Show other player characters with name and HP text only. Your own character is always excluded.",
    State.Categories.Players,
    function(value)
        if CategorySetters.Players then
            CategorySetters.Players(value)
        end
    end,
    Color3.fromRGB(255,105,180)
)
local playerESPStatus = Info(
    playerESPSection,
    "Player ESP is independent from Creatures. HP is text-only; no player health bar is created.",
    34
)
ActionButton(playerESPSection, "RESCAN PLAYERS", 118, 26, false, function()
    if type(Interface.RescanPlayers) == "function" then
        local count = Interface.RescanPlayers()
        playerESPStatus.Text = string.format("Queued %d existing player character(s).", tonumber(count) or 0)
    else
        playerESPStatus.Text = "Waiting for scanner connection..."
    end
end)

--==============================================================
-- AIM LAB — ADMIN CAMERA ASSIST
--==============================================================

end)()

-- AIM LAB

(function()
local AimPage = Pages.Aim.Scroll
PageHeader(AimPage,"Aim Lab","Developer camera-assist controls for testing your own creature encounters.")

local aimCoreSection, aimCoreActions = Section(AimPage,"TARGET ACQUISITION","Select which creature to track and which body region to align the camera toward.")
local aimStatusInfo = Info(aimCoreSection,"AIM ASSIST STANDBY  •  Enable the toggle to acquire a tracked creature.",40)
Interface.SetAimAssistStatus = function(message) aimStatusInfo.Text = tostring(message or "Aim Assist standby.") end

-- Screen-space radius and target reticle are presentation only; acquisition is handled by the scanner engine.
local AimOverlay = New("Frame",GUI,{Name="AimLabOverlay",Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Visible=false,ZIndex=150})
local AimFOVRing = New("Frame",AimOverlay,{Name="AimFOVRing",AnchorPoint=Vector2.new(0.5,0.5),Position=UDim2.fromScale(0.5,0.5),Size=UDim2.fromOffset(300,300),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=150})
New("UICorner",AimFOVRing,{CornerRadius=UDim.new(1,0)})
local AimFOVStroke = Stroke(AimFOVRing,Color3.fromRGB(255,70,95),1.3,0.3)
AimFOVRing.Visible = State.Settings.AimAssistShowFOV ~= false
local AimTargetReticle = New("Frame",AimOverlay,{Name="AimTargetReticle",AnchorPoint=Vector2.new(0.5,0.5),Size=UDim2.fromOffset(22,22),BackgroundTransparency=1,Visible=false,ZIndex=153})
New("UICorner",AimTargetReticle,{CornerRadius=UDim.new(1,0)})
Stroke(AimTargetReticle,Color3.fromRGB(255,70,95),1.7,0.05)
local AimTargetDot = New("Frame",AimTargetReticle,{AnchorPoint=Vector2.new(0.5,0.5),Position=UDim2.fromScale(0.5,0.5),Size=UDim2.fromOffset(4,4),BackgroundColor3=Color3.fromRGB(255,70,95),BorderSizePixel=0,ZIndex=154})
New("UICorner",AimTargetDot,{CornerRadius=UDim.new(1,0)})
Interface.UpdateAimAssistOverlay = function(part)
    local enabled = State.Master and State.Settings.AimAssistEnabled == true
    AimOverlay.Visible = enabled
    if not enabled then AimTargetReticle.Visible=false; return end
    local camera = Workspace.CurrentCamera
    if not camera then AimTargetReticle.Visible=false; return end
    local view = camera.ViewportSize
    local radius = math.clamp(tonumber(State.Settings.AimAssistFOV) or 150,30,500)
    local diameter = radius * 2
    AimFOVRing.Size = UDim2.fromOffset(diameter,diameter)
    AimFOVRing.Position = UDim2.fromOffset(view.X*0.5,view.Y*0.5)
    AimFOVRing.Visible = State.Settings.AimAssistShowFOV ~= false
    AimTargetReticle.Visible = part ~= nil and part.Parent ~= nil
    if part and part.Parent then
        local projected,onScreen = camera:WorldToViewportPoint(part.Position)
        AimTargetReticle.Visible = onScreen and projected.Z > 0
        if AimTargetReticle.Visible then
            AimTargetReticle.Position = UDim2.fromOffset(projected.X,projected.Y)
        end
    end
end

Info(aimCoreSection,"Aim tracking is independent of the Creatures ESP visibility toggle. It selects recognized creature NPCs only; player characters and merchants are excluded.",36)
Switch(aimCoreSection,"Show FOV circle","Show or hide the screen-space acquisition radius. Hiding it does not disable FOV filtering.",State.Settings.AimAssistShowFOV,function(value)
    State.Settings.AimAssistShowFOV = value
    Hooks.Setting("AimAssistShowFOV",value)
    if Interface.UpdateAimAssistOverlay then Interface.UpdateAimAssistOverlay(nil) end
end,T.Red)
Switch(aimCoreSection,"Enable camera aim assist","Smoothly aligns your camera toward a selected creature head by default. Does not fire weapons or change damage.",State.Settings.AimAssistEnabled,function(value)
    State.Settings.AimAssistEnabled = value
    Hooks.Setting("AimAssistEnabled",value)
    if not value and Interface.SetAimAssistStatus then Interface.SetAimAssistStatus("AIM ASSIST OFF  •  Camera control returned to normal.") end
    if Interface.UpdateAimAssistOverlay then Interface.UpdateAimAssistOverlay(nil) end
end,T.Red)

local function BuildAimChoiceRow(parent,title,options,settingKey)
    local section = Section(parent,title)
    local choices = {}
    for _,option in ipairs(options) do
        choices[#choices+1] = {option[1],option[1]}
    end
    local control
    control = Segmented(
        section,
        choices,
        function()
            return State.Settings[settingKey]
        end,
        function(value)
            State.Settings[settingKey] = value
            Hooks.Setting(settingKey,value)
            if control then
                control.Refresh(true)
            end
        end
    )
    return function()
        control.Refresh(false)
    end
end

local aimTargetSection = Section(AimPage,"TARGET FILTER","Choose a specific entity or leave it on All Creatures. Merchants and player characters are never aim targets.")
local aimEntityOptions = {"All Creatures","Infected","Husk","Watcher","Bacteria","Skinwalker","Worker","Mourner","Small Spider","Spider","Big Spider","Arachia","Broodmother","Swarmling"}
local aimEntityGrid = New("Frame",aimTargetSection,{Size=UDim2.new(1,0,0,133),BackgroundTransparency=1,LayoutOrder=Next()})
New("UIGridLayout",aimEntityGrid,{CellSize=UDim2.new(0.25,-6,0,28),CellPadding=UDim2.fromOffset(7,7),SortOrder=Enum.SortOrder.LayoutOrder})
local aimEntityButtons = {}
local function RefreshAimEntityButtons()
    for _,item in ipairs(aimEntityButtons) do
        local selected = State.Settings.AimAssistTargetEntity == item.Value
        item.Face.BackgroundColor3 = selected and T.DarkRed or T.Card
        item.Face.TextColor3 = selected and T.White or T.Muted
        item.Outline.Color = selected and T.BrightRed or T.Border
        item.Outline.Transparency = selected and 0.14 or 0.5
    end
end
for _,value in ipairs(aimEntityOptions) do
    local face = New("TextButton",aimEntityGrid,{BackgroundColor3=T.Card,BorderSizePixel=0,Text=value,TextColor3=T.Muted,TextSize=10,Font=Enum.Font.GothamBold,AutoButtonColor=false,LayoutOrder=Next()})
    Corner(face,7)
    local outline = Stroke(face,T.Border,1,0.5)
    face.Activated:Connect(function() State.Settings.AimAssistTargetEntity=value; Hooks.Setting("AimAssistTargetEntity",value); RefreshAimEntityButtons() end)
    aimEntityButtons[#aimEntityButtons+1] = {Face=face,Outline=outline,Value=value}
end
RefreshAimEntityButtons()
BuildAimChoiceRow(aimTargetSection,"AIM POINT",{{"Head",62},{"UpperTorso",94},{"Root",62},{"Auto",62}},"AimAssistTargetPart")
BuildAimChoiceRow(aimTargetSection,"TARGET PRIORITY",{{"Screen Center",112},{"Nearest",78},{"Threat",72}},"AimAssistPriority")

local aimTuningSection = Section(AimPage,"AIM TUNING","Adjust acquisition radius, screen FOV and camera smoothing.")
Switch(aimTuningSection,"Require line of sight","Ignore targets blocked by level geometry.",State.Settings.AimAssistRequireLOS,function(value)
    State.Settings.AimAssistRequireLOS=value; Hooks.Setting("AimAssistRequireLOS",value)
end,T.Blue)
Slider(aimTuningSection,"Target range","Maximum world distance for aim acquisition.","AimAssistRange",50,800,25,function(v) return string.format("%d studs",v) end)
Slider(aimTuningSection,"Aim FOV radius","Maximum screen-space radius around the crosshair.","AimAssistFOV",30,500,10,function(v) return string.format("%d px",v) end)
Slider(aimTuningSection,"Camera smoothness","Higher values track more quickly; lower values move more gently.","AimAssistSmoothness",1,24,1,function(v) return string.format("%.0f / 24",v) end)

local aimWeaknessSection = Section(AimPage,"ENTITY WEAKNESS NOTES","Reference notes from your Unfound research; these do not modify weapon damage.")
Info(aimWeaknessSection,"THE MOURNER  •  The statue is reported to resist ordinary guns. Use a shotgun, M249, MER & KER, or grenades to break it. Aim Assist can select its Head / main body part, but this interface does not override its damage rules.",62)
Info(aimWeaknessSection,"PROJECTILE CURVE  •  Camera aim assist adjusts aim only. Actual curved projectiles must be implemented and validated in your game's server weapon handler. This LocalScript exposes a target suggestion only; it does not fake bullet hits or bypass server damage.",58)
ActionButton(aimCoreActions,"CLEAR TARGET",96,24,false,function() if Interface.ClearAimAssistTarget then Interface.ClearAimAssistTarget() end end)

--==============================================================
-- EVENTS
--==============================================================

end)()

-- EVENTS

do

local EventsPage = Pages.Events.Scroll

PageHeader(EventsPage,"Events","Unfound event reference.")

local eventSection = Section(EventsPage,"EVENT DATABASE")
local eventGrid = TileGrid(eventSection,2,52,#Events)

for _,name in ipairs(Events) do
    local card = New("Frame",eventGrid,{
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(card,8)
    Stroke(card,T.Border,1,0.6)

    local badge = New("Frame",card,{
        Position = UDim2.fromOffset(12,10),
        Size = UDim2.fromOffset(32,32),
        BackgroundColor3 = T.Red,
        BackgroundTransparency = 0.86,
        BorderSizePixel = 0,
    })

    Corner(badge,8)
    Stroke(badge,T.Red,1,0.6)

    local icon = Icon(badge,"events",T.BrightRed,16)
    icon.Frame.AnchorPoint = Vector2.new(0.5,0.5)
    icon.Frame.Position = UDim2.fromScale(0.5,0.5)

    local label = Text(card,name,13,T.White,true)
    label.Position = UDim2.fromOffset(56,0)
    label.Size = UDim2.new(1,-66,1,0)
end

--==============================================================
-- CLASSES — separate reference page based on the uploaded v8 tracker.
--==============================================================

end -- page section scope
do

local ClassesPage = Pages.Classes.Scroll
PageHeader(ClassesPage,"Classes","Class tiers, perks, and progression reference.")

local classesIntro = Section(ClassesPage,"REFERENCE STATUS","Based on the uploaded UNFOUND class tracker v8.")
Info(classesIntro,"The reference lists 28 of 29 classes as documented. The Dreamer is listed, but its perk remains undiscovered. Prices marked estimated in the source remain estimates.",42)

local commonSection = Section(ClassesPage,"COMMON  /  49.9% TOTAL POOL")
Info(commonSection,[=[Quiet Walker — Silent Steps: footsteps are 10% quieter.
Athlete — Second Wind: stamina regenerates 10% faster.
Roll buyout: 90 CR each. Direct Shop: 300 CR (R$25).]=])

local uncommonSection = Section(ClassesPage,"UNCOMMON  /  28.0% TOTAL POOL")
Info(uncommonSection,[=[Technician — Quick Fix: terminal scans are 20% faster; repairs sometimes keep the circuit board.
Medic — Emergency Care: healing items work 15% better; one fewer slap to revive a teammate.
Twitch — Shake It Off: each jump fills the worm shake meter 50% more.
Barterer — Haggle: Merchant charges 10% less.
Nomad — Pack Up: Free Roam base beacon can be moved again after half the wait.]=])

local rareSection = Section(ClassesPage,"RARE  /  16.0% TOTAL POOL")
Info(rareSection,[=[Gunsmith — Steady Hands: reloads 15% faster; recoil climbs 15% less.
Lightbearer — High Beam: flashlight batteries last 30% longer; holding the beam on an Infected for 1 s staggers it.
Antibody — Thick Blood: worm infestation fills 30% slower.
Exterminator — Scorched: fire/explosives deal 20% more damage to worm swarms; burning worms burn 2 s longer.
Fortifier — Reinforced: Free Roam base beacon has 40% more HP.
Researcher — Entity Analyst: seeing an entity fills its Survival Index entry for the squad.
Hacker — Backdoor: old PCs are more often still logged in; one password hint per run.
Phantom — Ghost Steps: footsteps 18% quieter; quieter crouch-walking; stamina regenerates 5% faster.
Pack Mule — Heavy Duty: one extra backpack slot.]=])

local epicSection = Section(ClassesPage,"EPIC  /  5.0% TOTAL POOL")
Info(epicSection,[=[Decoy — Misdirection: thrown items are 50% louder; own noise builds 15% slower.
Nightwatch — Predator Sense: heartbeat plays while an entity is within 40 studs.
Engineer — Improviser: batteries, circuit boards, and glowsticks get one extra use.
Spotter — Marked: monsters aimed at with sights are outlined for the squad for 8 s.
Pathfinder — Long Haul: sprinting drains 20% less stamina; stamina regenerates 15% faster.]=])

local legendarySection = Section(ClassesPage,"LEGENDARY  /  1.0% TOTAL POOL")
Info(legendarySection,[=[Veteran — Been Here Before / Composure: sprinting drains 20% less stamina; fear effects wear off 25% faster.
Lifeline — Nobody Left Behind: revive teammates from twice as far; they return at 50% health.
Shadow — Dead Silence / Fade Away: footsteps 40% quieter; stamina regenerates 20% faster and drains 10% slower.
Berserker — Blood Rage: below 30% health, melee damage +30%; low health or a hurt leg never slow you.
The Unseen — Now You Don't See Me: after a slide, +50% speed for 3 s and invisible to monsters for 5 s (75 s cooldown).
Host — Symbiosis: death never bursts into worms; hidden swarms never ambush; MycoStim keeps worms off twice as long.]=])

local mythicalSection = Section(ClassesPage,"MYTHICAL  /  0.1% TOTAL POOL")
Info(mythicalSection,[=[The Last Survivor — Not Today / Super Strength: once per 30 min, a hit that would drop you to 5 HP leaves you at 5 with temporary invisibility, speed, stamina, and injured-sprint benefits; melee +25%, ranged +15% damage.
The Dreamer — perk/effect TBD in the uploaded tracker.]=])

--==============================================================
-- PROJECT ROADMAP — Smarter Scanner is the preliminary foundation.
--==============================================================

end -- page section scope
do

local RoadmapPage = Pages.Roadmap.Scroll
PageHeader(RoadmapPage,"Project Roadmap","Smarter Scanner foundation first, then the five original phases.")

local roadmapIntro = Section(RoadmapPage,"PROJECT ORDER","Preserve working systems and complete phases in sequence.")
Info(roadmapIntro,"PRELIMINARY FOUNDATION → PHASE 1 → PHASE 2 → PHASE 3 → PHASE 4 → PHASE 5. Completion is not assumed: each item must be verified in the intended Roblox experience before being marked done.",44)

local foundationSection = Section(RoadmapPage,"PRELIMINARY  /  SMARTER SCANNER FOUNDATION")
Info(foundationSection,[=[IN PROGRESS
• Cabinets is retired and no longer a standalone target category; storage furniture is detected under Furniture. Terminals and Old PCs stay separate.
• Beartraps, Barricades, Pallets and Vents are independent ESP categories with their own aliases, tags, metadata, colors and toggles.
• Furniture recognizes Wardrobe, Closet, Locker, Dresser, Drawers, Bookshelf, Shelves, Storage Rack, Armoire, Coat Rack, Trunk, and related types. Cabinet is not a target alias.
• Add Shields recognition, including Riot, Police, SWAT, Ballistic, Tactical, Combat, Tower, Portable, and generic Shield variants.
• Add an independent Hazmat category for Hazmat, Chemical, Biohazard, Radiation, NBC / CBRN, Gas Protection and Decontamination suits.
• Accept explicit tags, typed metadata and boolean markers such as ESP_HazmatSuit, HazmatType, SuitType and IsHazmatSuit.
• Add opt-in unclassified-object review based on tags, attributes, or unrecognized Tools.
• Furniture, Beartraps, Barricades, Pallets and Vents have separate category state and visuals. Quick Groups can enable them together without merging their individual controls.
• Keep uncertain matches reviewable rather than silently misclassifying them.]=])

local phase1Section = Section(RoadmapPage,"PHASE 1  /  STABILITY")
Info(phase1Section,[=[CODE PATCHED / RUNTIME TEST REQUIRED
• Fixed expansion-cap ordering: a model is not marked expanded until its child-expansion job is safely queued.
• Drain and compact the expansion queue when empty so head/tail indices do not grow indefinitely.
• Limit consecutive priority-lane work to eight items while regular/expansion work is waiting, preventing background-scan starvation during continuous streaming.
• Expose main, priority and expansion queue depths separately; record expansion high-watermark and scan-burst time.
• Reproduce and measure streaming-burst lag; verify queue caps and paced overflow recovery.
• Verify watcher cleanup, target removal/re-addition, duplicate tracking, labels and Highlights.
• Test preset save, read, auto-load, invalid-file handling and session fallback.
• Do not claim recovery of instances Roblox has not replicated to the client.]=])

local phase2Section = Section(RoadmapPage,"PHASE 2  /  SCANNER INTELLIGENCE")
Info(phase2Section,[=[CODE PATCHED / RUNTIME TEST REQUIRED
• Item aliases now use specificity-aware matching, preferring exact and longer phrases over generic aliases.
• Each tracked target stores classification confidence, method, matched name and readable evidence.
• Optional confidence percentages can be shown in world labels.
• Scanner page now has a live classification-intelligence panel and a bounded unclassified-object review list.
• Added session-scoped exact-name classification memory with approval / forget APIs; broad substring learning is deliberately avoided.
• DebugClassify / DebugEntity expose confidence, method and evidence for targeted inspection.
• Duplicate target re-registration is counted as a merge instead of creating another tracked entry.
• Wanted-item candidate prefilter now scans watchlisted names even when the item's normal ESP category is OFF; world matches get a screen-space direction line, edge clamp and distance.
• Entity Detector defaults to reporting all tracked creatures; an optional obscured-only filter narrows alerts. Occlusion raycasts exclude the creature's full rig and player characters.
• Player ESP has a direct character registration path on startup, category enable and respawn; player labels show DisplayName plus @Username and HP text only.
• Runtime verification and real map-specific alias review remain required.]=])

local phase3Section = Section(RoadmapPage,"PHASE 3  /  VISUAL UPGRADES + CROWDED ESP")
Info(phase3Section,[=[PARTIAL / RUNTIME TEST REQUIRED
• Added creature direction label modes: Off, Behind Only, 4-Way and 8-Way.
• Added a compact behind-you creature alert HUD, independent from the main window visibility.
• Added a separate Players ESP category with DisplayName / @Username and current/max HP text; player health bars are never created.
• Added direct registration for current and newly respawned player character Models so they do not depend solely on generic candidate classification.
• The local character remains hard-excluded; other players only enter through the Players category.
• Location page is redesigned as larger beacon cards with a nearest-beacon readout; in-world location billboards retain their full 64 px three-line layout after refresh.
• Location anchors on tagged/marked Folders are now admitted by the candidate prefilter as well as Models and BaseParts.
• Remaining: 3D boxes, radar, off-screen arrows, label overlap avoidance, nearby-object grouping and distance-based detail.
• Keep every selected category ON; distinguish tracked objects from visuals temporarily hidden by display limits.]=])

local phase4Section = Section(RoadmapPage,"PHASE 4  /  PERFORMANCE LABORATORY")
Info(phase4Section,[=[PENDING / PARTIAL
• Live scan rate, queue depth/overflow, active labels/highlights, and visual work.
• Adaptive workload controls, warnings, per-category budgets, and safe pause/resume.
• Tune Light / Medium / High / Extreme using actual device/game tests.]=])

local phase5Section = Section(RoadmapPage,"PHASE 5  /  CUSTOMIZATION")
Info(phase5Section,[=[PENDING / PARTIAL
• Multiple named presets (up to 16), persistent JSON profile library where file APIs are available, session fallback, JSON import/export and active-profile auto-load.
• Crafting recipe reference for BAG / BENCH / RECYCLE / DISMANTLE with priority ingredient finder and screen-space guide line.
• Appearance/theme and per-category colors.
• Reset controls and backward-compatible preset versions.]=])

Info(Section(RoadmapPage,"WORKING RULES","How the project is maintained."),"Keep the Crimson GUI. Preserve existing working scanner features. Make incremental changes to the latest integrated source. Do not declare a fix complete until it has been tested in Roblox runtime.",48)

--==============================================================
-- LOCATIONS
--==============================================================

end -- page section scope
do

local LocationsPage = Pages.Locations.Scroll

PageHeader(
    LocationsPage,
    "Location Beacons",
    "A live map-anchor directory with independent range, marker and X-ray controls."
)

local locationControlSection, locationControlActions = Section(
    LocationsPage,
    "LOCATION ESP CONTROLS",
    "These controls affect locations only, not item or creature ESP."
)

ActionButton(locationControlActions,"Rescan locations",112,24,true,function()
    if type(Interface.Rescan) == "function" then
        Interface.Rescan()
    end
end)

Switch(
    locationControlSection,
    "Location names",
    "Display the recognized area name above its location anchor.",
    State.Settings.LocationText,
    function(value)
        State.Settings.LocationText = value
        Hooks.Setting("LocationText", value)
    end,
    T.Blue
)

Switch(
    locationControlSection,
    "Location outlines",
    "Draw a blue outline around tagged or recognized Model, Folder and BasePart anchors.",
    State.Settings.LocationMarkers,
    function(value)
        State.Settings.LocationMarkers = value
        Hooks.Setting("LocationMarkers", value)
    end,
    T.Blue
)

Switch(
    locationControlSection,
    "Through-wall X-ray",
    "Keep location outlines and labels visible through walls.",
    State.Settings.LocationXray,
    function(value)
        State.Settings.LocationXray = value
        Hooks.Setting("LocationXray", value)
    end,
    T.Blue
)

Switch(
    locationControlSection,
    "Location distance",
    "Show how many studs away each recognized location is.",
    State.Settings.LocationDistance,
    function(value)
        State.Settings.LocationDistance = value
        Hooks.Setting("LocationDistance", value)
    end,
    T.Blue
)

Slider(
    locationControlSection,
    "Location draw distance",
    "Separate range from item and creature ESP; up to 10,000 studs.",
    "LocationMaxDistance",
    250,
    10000,
    250,
    function(v)
        return string.format("%d studs", v)
    end
)

Slider(
    locationControlSection,
    "Location label size",
    "Make area names larger than ordinary item labels.",
    "LocationLabelSize",
    12,
    22,
    1,
    function(v)
        return string.format("%d px", v)
    end
)

Info(
    locationControlSection,
    "Location anchors are recognized by known area names, ESP_Location / DevESP_Location tags, IsLocation=true, or any non-empty LocationName / AreaName / ZoneName / RegionName attribute. Roblox streaming can still remove objects that are not currently replicated to your client.",
    54
)

local locationSection, locationActions = Section(
    LocationsPage,
    "LIVE BEACON DIRECTORY",
    "Only anchors currently tracked by the scanner appear here. Select GUIDE to draw a screen-space line toward a location."
)
local locationStatusInfo = Info(locationSection,"BEACON NETWORK  •  WAITING FOR SCANNER",42)
local locationNearestInfo = Info(locationSection,"NEAREST BEACON  •  No active location anchors",24)
local locationLiveList = New("ScrollingFrame",locationSection,{
    Name="LiveLocationDirectory",Size=UDim2.new(1,0,0,220),BackgroundTransparency=1,
    BorderSizePixel=0,ScrollBarThickness=3,ScrollBarImageColor3=T.Blue,
    AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new(),
    ScrollingDirection=Enum.ScrollingDirection.Y,LayoutOrder=Next(),
})
New("UIListLayout",locationLiveList,{Padding=UDim.new(0,7),SortOrder=Enum.SortOrder.LayoutOrder})
local locationEmpty = Info(locationSection,"No active location anchors yet. Use Rescan Locations or tag a Model / Folder / BasePart with DevESP_Location.",42)
local locationRowsByTarget = setmetatable({}, {__mode="k"})
local locationRowOrder = 0

local function CreateLocationRow(record)
    locationRowOrder += 1
    local row = New("Frame",locationLiveList,{Name="Location_"..tostring(locationRowOrder),Size=UDim2.new(1,-6,0,58),BackgroundColor3=T.Card,BorderSizePixel=0,LayoutOrder=locationRowOrder})
    Corner(row,9)
    local outline = Stroke(row,Color3.fromRGB(65,155,190),1,0.56)
    local accent = New("Frame",row,{Position=UDim2.fromOffset(0,8),Size=UDim2.fromOffset(3,42),BackgroundColor3=Color3.fromRGB(80,195,230),BorderSizePixel=0})
    Corner(accent,3)
    local title = Text(row,tostring(record.Name or "Detected location"),13,T.White,true)
    title.Position=UDim2.fromOffset(13,6); title.Size=UDim2.new(1,-126,0,20)
    local path = Text(row,tostring(record.Path or "Workspace"),9,T.Muted,false)
    path.Position=UDim2.fromOffset(13,29); path.Size=UDim2.new(1,-126,0,17)
    local distance = Text(row,"-- ST",11,Color3.fromRGB(95,215,245),true)
    distance.AnchorPoint=Vector2.new(1,0); distance.Position=UDim2.new(1,-86,0,17); distance.Size=UDim2.fromOffset(68,22); distance.TextXAlignment=Enum.TextXAlignment.Right
    local guide = New("TextButton",row,{AnchorPoint=Vector2.new(1,0.5),Position=UDim2.new(1,-9,0.5,0),Size=UDim2.fromOffset(58,26),BackgroundColor3=Color3.fromRGB(19,70,88),BorderSizePixel=0,Text="GUIDE",TextColor3=Color3.fromRGB(130,225,245),TextSize=9,Font=Enum.Font.GothamBold,AutoButtonColor=false})
    Corner(guide,6); Stroke(guide,Color3.fromRGB(78,190,220),1,0.4)
    guide.Activated:Connect(function()
        local target=record.Target
        if target and target.Parent and Interface.ShowWantedPointer then
            Interface.ShowWantedPointer(record.Name or target.Name,target,Color3.fromRGB(88,205,235),12)
        end
    end)
    return {Row=row,Title=title,Path=path,Distance=distance,Stroke=outline,Target=record.Target}
end

local focusHolder = New("Frame",locationSection,{Size=UDim2.new(1,0,0,28),BackgroundTransparency=1,LayoutOrder=Next()})
local _, focusNearestButton = ActionButton(focusHolder,"GUIDE TO NEAREST",148,26,true,function()
    local getter=Interface.GetDetectedLocations
    if type(getter)=="function" then
        local ok,records=pcall(getter)
        if ok and type(records)=="table" and records[1] and records[1].Target then
            Interface.ShowWantedPointer(records[1].Name,records[1].Target,Color3.fromRGB(88,205,235),12)
        end
    end
end)
focusNearestButton.AnchorPoint=Vector2.new(0,0.5); focusNearestButton.Position=UDim2.new(0,0,0.5,0)
ActionButton(locationActions,"Rescan locations",118,24,true,function() if type(Interface.Rescan)=="function" then Interface.Rescan() end end)
local locationHints = Section(LocationsPage,"BEACON RECOGNITION","Supported anchors and filters.")
Info(locationHints,"Location anchors are recognized by known area names, ESP_Location / DevESP_Location / ESP_Area / ESP_Zone tags, IsLocation / IsArea / IsZone attributes, or LocationName / AreaName / ZoneName / RegionName values. The live directory shows actual active detections, not a static name catalogue.",54)

task.spawn(function()
    while GUI and GUI.Parent do
        local records={}; local stats=nil
        if type(Interface.GetDetectedLocations)=="function" then
            local ok,result=pcall(Interface.GetDetectedLocations); if ok and type(result)=="table" then records=result end
        end
        if type(Interface.GetScannerStats)=="function" then
            local ok,result=pcall(Interface.GetScannerStats); if ok and type(result)=="table" then stats=result end
        end
        local liveTargets={}
        for index,record in ipairs(records) do
            if index>12 then break end
            local target=record.Target
            if target and target.Parent then
                liveTargets[target]=true
                local rowData=locationRowsByTarget[target]
                if not rowData or not rowData.Row.Parent then rowData=CreateLocationRow(record); locationRowsByTarget[target]=rowData end
                rowData.Title.Text=tostring(record.Name or target.Name)
                rowData.Path.Text=tostring(record.Path or target:GetFullName())
                rowData.Distance.Text=record.Distance and string.format("%d ST",math.floor(record.Distance+0.5)) or "-- ST"
                rowData.Row.LayoutOrder=index
            end
        end
        local activeCount=0
        for target, rowData in pairs(locationRowsByTarget) do
            if liveTargets[target] then
                activeCount += 1
            else
                if rowData.Row then
                    rowData.Row:Destroy()
                end
                locationRowsByTarget[target] = nil
            end
        end
        locationEmpty.Visible=activeCount==0
        local scanRate=stats and tonumber(stats.ScanRate) or 0
        local queue=stats and tonumber(stats.Queue) or 0
        local expansion=stats and tonumber(stats.ExpansionQueue) or 0
        locationStatusInfo.Text = string.format(
            "BEACON NETWORK  •  %d ACTIVE  •  %.0f SCANS/S\nMAIN QUEUE %d  /  EXPANSION %d  /  DRAW RANGE %d ST",
            activeCount,
            scanRate,
            queue,
            expansion,
            math.floor(tonumber(State.Settings.LocationMaxDistance) or 6000)
        )
        if records[1] then
            locationNearestInfo.Text=string.format("NEAREST  •  %s  •  %s",string.upper(tostring(records[1].Name or "UNKNOWN")),records[1].Distance and string.format("%d STUDS",math.floor(records[1].Distance+0.5)) or "DISTANCE UNKNOWN")
        else
            locationNearestInfo.Text="NEAREST BEACON  •  No active location anchors"
        end
        task.wait(0.8)
    end
end)

--==============================================================
-- SETTINGS
--==============================================================

end -- page section scope
(function()
local SettingsPage = Pages.Settings.Scroll

PageHeader(
    SettingsPage,
    "Settings",
    "Visual preferences, performance and interface behavior."
)

Band(SettingsPage,"Visual clarity","What the overlay looks like and how far it reaches.")

local visualSection = Section(
    SettingsPage,
    "ESP VISIBILITY",
    "What is drawn on screen."
)

Switch(
    visualSection,
    "Object name labels",
    "Display detected object names.",
    State.Settings.Names,
    function(value)
        State.Settings.Names = value
        Hooks.Setting("Names",value)
    end,
    T.Red
)

Switch(
    visualSection,
    "Distance labels",
    "Show distance beside object names.",
    State.Settings.Distance,
    function(value)
        State.Settings.Distance = value
        Hooks.Setting("Distance",value)
    end,
    T.Red
)

Switch(
    visualSection,
    "Highlight depth",
    "Always on top: highlights stay visible through walls.",
    State.Settings.AlwaysOnTop,
    function(value)
        State.Settings.AlwaysOnTop = value
        Hooks.Setting("AlwaysOnTop",value)
    end,
    T.Red
)

Switch(
    visualSection,
    "Outline-only highlights",
    "Remove the translucent fill and keep category-colored outlines.",
    State.Settings.OutlineOnly,
    function(value)
        State.Settings.OutlineOnly = value
        Hooks.Setting("OutlineOnly",value)
    end,
    T.Red
)

Switch(
    visualSection,
    "Show category in labels",
    "Prefix each label with its category for easier identification.",
    State.Settings.ShowCategory,
    function(value)
        State.Settings.ShowCategory = value
        Hooks.Setting("ShowCategory",value)
    end,
    T.Red
)

Switch(
    visualSection,
    "Show classification confidence",
    "Append the scanner's confidence estimate to recognized object labels.",
    State.Settings.ShowConfidence,
    function(value)
        State.Settings.ShowConfidence = value
        Hooks.Setting("ShowConfidence", value)
    end,
    T.Blue
)

Info(
    visualSection,
    "Highlight-to-label matching is enforced: when object names are enabled, an object cannot keep an orphan outline after its label is released by the label budget.",
    36
)

Info(
    visualSection,
    "Creature HP is always displayed. The scanner reads Humanoid health first, then supported Health / MaxHealth attributes when available. No manual health toggle is required.",
    42
)

Slider(
    visualSection,
    "Label text size",
    "Adjust world-label readability without using low-resolution images.",
    "LabelSize",
    10,
    18,
    1,
    function(v)
        return string.format("%d px",v)
    end
)

Slider(
    visualSection,
    "Label height offset",
    "Raise or lower labels above detected objects.",
    "LabelOffset",
    10,
    50,
    5,
    function(v)
        return string.format("%.1f studs",v / 10)
    end
)

Slider(
    visualSection,
    "Highlight fill opacity",
    "Controls the fill strength; outline-only mode overrides this setting.",
    "FillOpacity",
    5,
    35,
    5,
    function(v)
        return string.format("%d%%",v)
    end
)

Slider(
    visualSection,
    "Maximum distance",
    "Objects farther than this are not drawn.",
    "MaxDistance",
    50,
    5000,
    50,
    function(v)
        return string.format("%d studs",v)
    end
)

Band(SettingsPage,"Performance","Manual workload controls first, then one-tap profiles.")

local performanceSection = Section(
    SettingsPage,
    "PERFORMANCE",
    "Keep the scanner light on lower-end devices."
)

Switch(
    performanceSection,
    "Ignore furniture",
    "Avoid recognizing decorative props.",
    State.Settings.IgnoreFurniture,
    function(value)
        State.Settings.IgnoreFurniture = value
        Hooks.Setting("IgnoreFurniture",value)
    end,
    T.Red
)

Switch(
    performanceSection,
    "Adaptive performance throttle",
    "Automatically eases scanner work when its own visual-update cost rises.",
    State.Settings.AdaptiveThrottle,
    function(value)
        State.Settings.AdaptiveThrottle = value
        if not ApplyingPreset then
            State.Settings.PerformanceProfile = "Custom"
            if PerformanceProfileChanged then PerformanceProfileChanged("Custom") end
            if RefreshOverview then RefreshOverview(false) end
        end
        Hooks.Setting("AdaptiveThrottle",value)
    end,
    T.Red
)

Switch(
    performanceSection,
    "Stream burst guard",
    "Coalesces bursts of new streamed objects before starting the scan worker.",
    State.Settings.StreamBurstGuard,
    function(value)
        State.Settings.StreamBurstGuard = value
        if not ApplyingPreset then
            State.Settings.PerformanceProfile = "Custom"
            if PerformanceProfileChanged then PerformanceProfileChanged("Custom") end
            if RefreshOverview then RefreshOverview(false) end
        end
        Hooks.Setting("StreamBurstGuard",value)
    end,
    T.Red
)

Slider(
    performanceSection,
    "ESP refresh rate",
    "How often tracked ESP visuals update.",
    "RefreshRate",
    1,
    30,
    1,
    function(v)
        return string.format("%d per second",v)
    end
)

Slider(
    performanceSection,
    "Maximum world labels",
    "Raise this for more labels, or lower it to reduce UI workload.",
    "MaxLabels",
    30,
    160,
    10,
    function(v)
        return string.format("%d labels",v)
    end
)

Slider(
    performanceSection,
    "Maximum highlights",
    "Lower this to reduce the number of active 3D highlight effects.",
    "MaxHighlights",
    20,
    160,
    10,
    function(v)
        return string.format("%d",v)
    end
)

Slider(
    performanceSection,
    "Scan batch size",
    "How many new instances are classified per scan burst. Lower is smoother.",
    "ScanBatchSize",
    10,
    100,
    10,
    function(v)
        return string.format("%d objects",v)
    end
)

Slider(
    performanceSection,
    "Scan time budget",
    "Maximum classification work per burst before yielding back to Roblox.",
    "ScanBudgetMs",
    1,
    8,
    0.5,
    function(v)
        return string.format("%.1f ms", v)
    end
)

Slider(
    performanceSection,
    "Scan yield delay",
    "Pause between scan bursts. Higher values reduce short CPU spikes.",
    "ScanDelayMs",
    10,
    150,
    5,
    function(v)
        return string.format("%d ms",v)
    end
)

Slider(
    performanceSection,
    "Visual update batch",
    "Maximum targets updated per refresh tick; the scanner rotates through the full list.",
    "UpdateBatchSize",
    10,
    80,
    10,
    function(v)
        return string.format("%d objects",v)
    end
)

local profileSection = Section(
    SettingsPage,
    "PERFORMANCE PROFILES",
    "Choose a workload preset. Values are aligned to the slider steps; fine-tuning changes the profile to Custom."
)

local PerformanceProfiles = {
    Light = {
        MaxDistance = 1000, RefreshRate = 5, MaxLabels = 40, MaxHighlights = 40,
        ScanBatchSize = 10, ScanBudgetMs = 1.5, ScanDelayMs = 60, UpdateBatchSize = 10,
        AdaptiveThrottle = true, StreamBurstGuard = true,
    },
    Medium = {
        MaxDistance = 2000, RefreshRate = 8, MaxLabels = 70, MaxHighlights = 70,
        ScanBatchSize = 20, ScanBudgetMs = 3.0, ScanDelayMs = 30, UpdateBatchSize = 30,
        AdaptiveThrottle = true, StreamBurstGuard = true,
    },
    High = {
        MaxDistance = 3500, RefreshRate = 11, MaxLabels = 110, MaxHighlights = 110,
        ScanBatchSize = 40, ScanBudgetMs = 4.0, ScanDelayMs = 20, UpdateBatchSize = 50,
        AdaptiveThrottle = true, StreamBurstGuard = true,
    },
    Extreme = {
        MaxDistance = 5000, RefreshRate = 14, MaxLabels = 150, MaxHighlights = 150,
        ScanBatchSize = 60, ScanBudgetMs = 5.5, ScanDelayMs = 15, UpdateBatchSize = 70,
        AdaptiveThrottle = true, StreamBurstGuard = true,
    },
}

local profileGrid = TileGrid(profileSection,4,38,4)
local profileFaces = {}
local profileStatus = Info(profileSection,"Active profile: " .. tostring(State.Settings.PerformanceProfile),28)

local function RefreshPerformanceProfileUI(name)
    local selected = name or State.Settings.PerformanceProfile or "Custom"
    for profileName,face in pairs(profileFaces) do
        local active = profileName == selected
        SetButtonActive(face,active)
        face.TextColor3 = active and T.White or T.Muted
    end
    if profileStatus then
        profileStatus.Text = string.format(
            "Active: %s  |  %d studs  |  %d labels  |  %d highlights  |  batch %d  |  %.1f ms budget",
            tostring(selected),
            tonumber(State.Settings.MaxDistance) or 2000,
            tonumber(State.Settings.MaxLabels) or 70,
            tonumber(State.Settings.MaxHighlights) or 70,
            tonumber(State.Settings.ScanBatchSize) or 24,
            tonumber(State.Settings.ScanBudgetMs) or 3.0
        )
    end
end

PerformanceProfileChanged = RefreshPerformanceProfileUI

local function ApplyPerformanceProfile(name)
    local values = PerformanceProfiles[name]
    if not values then return end

    State.Settings.PerformanceProfile = name
    for key,value in pairs(values) do
        if key == "AdaptiveThrottle" then
            State.Settings.AdaptiveThrottle = value
            local setter = SwitchSetters["Adaptive performance throttle"]
            if setter then setter(value,false) end
        elseif key == "StreamBurstGuard" then
            State.Settings.StreamBurstGuard = value
            local setter = SwitchSetters["Stream burst guard"]
            if setter then setter(value,false) end
        elseif SliderSetters[key] then
            SliderSetters[key](value,false,false)
        else
            State.Settings[key] = value
        end
    end

    -- Apply effects after the full profile is written, so no hook sees a
    -- half-updated set of workload limits.
    for key,value in pairs(values) do
        Hooks.Setting(key,State.Settings[key])
    end
    State.Settings.PerformanceProfile = name

    RefreshPerformanceProfileUI(name)
    if RefreshOverview then
        RefreshOverview(false)
    end
end

for _,profileName in ipairs({"Light","Medium","High","Extreme"}) do
    local holder,face = ActionButton(profileGrid,profileName,86,30,false,function()
        ApplyPerformanceProfile(profileName)
    end)
    profileFaces[profileName] = face
end
RefreshPerformanceProfileUI(State.Settings.PerformanceProfile)

Info(
    profileSection,
    "Light favors smoothness. Medium balances discovery and visuals. High and Extreme increase range, refresh rate and simultaneous effects. Adaptive throttle can reduce scan work when visual updates become expensive."
)

Info(
    performanceSection,
    "Scanner performance controls are connected when the ESP engine attaches."
)

Band(SettingsPage,"Interface behavior","Window behavior, motion and startup.")

local behaviorSection = Section(
    SettingsPage,
    "INTERFACE",
    "How this window behaves."
)

Switch(
    behaviorSection,
    "Reduced motion",
    "Replace the black-hole and sliding effects with quick fades.",
    State.Settings.ReducedMotion,
    function(value)
        State.Settings.ReducedMotion = value
        Hooks.Setting("ReducedMotion",value)
    end,
    T.Red
)

local keyRow = New("Frame",behaviorSection,{
    Size = UDim2.new(1,0,0,56),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
    LayoutOrder = Next(),
})

Corner(keyRow,8)
Stroke(keyRow,T.Border,1,0.6)

local keyTitle = Text(keyRow,"Toggle key",13,T.White,true)
keyTitle.Position = UDim2.fromOffset(14,9)
keyTitle.Size = UDim2.new(1,-110,0,18)

local keySub = Text(keyRow,"Hides the window with the black-hole effect.",11,T.Muted,false)
keySub.Position = UDim2.fromOffset(14,29)
keySub.Size = UDim2.new(1,-110,0,16)

local keyChip = Chip(keyRow,"F1",T.White,46)
keyChip.Frame.AnchorPoint = Vector2.new(1,0.5)
keyChip.Frame.Position = UDim2.new(1,-16,0.5,0)

local resetRow = New("Frame",behaviorSection,{
    Size = UDim2.new(1,0,0,56),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
    LayoutOrder = Next(),
})

Corner(resetRow,8)
Stroke(resetRow,T.Border,1,0.6)

local resetTitle = Text(resetRow,"Window position",13,T.White,true)
resetTitle.Position = UDim2.fromOffset(14,9)
resetTitle.Size = UDim2.new(1,-130,0,18)

local resetSub = Text(resetRow,"Return the window to the middle of the screen.",11,T.Muted,false)
resetSub.Position = UDim2.fromOffset(14,29)
resetSub.Size = UDim2.new(1,-130,0,16)

local resetHolder = ActionButton(resetRow,"Center",84,28,true,function()
    if CenterWindow then
        CenterWindow(true)
    end
end)

resetHolder.AnchorPoint = Vector2.new(1,0.5)
resetHolder.Position = UDim2.new(1,-14,0.5,0)

Band(SettingsPage,"Presets","Auto-load, named profiles and JSON import / export.")

local presetSection = Section(
    SettingsPage,
    "PRESET AUTO-LOAD",
    "Restore the last active named profile when persistent storage is available."
)

local autoLoadSaveToken = 0
Switch(
    presetSection,
    "Auto-load saved preset",
    "Restore the last active named profile at startup, or use the legacy/session fallback.",
    State.Settings.AutoLoadPreset,
    function(value)
        State.Settings.AutoLoadPreset = value
        local saved = shared.UnfoundCrimsonPreset
        if type(saved) == "table" then
            saved.AutoLoad = value
            WritePersistentPreset(saved)
        end
        ProfileLibrary.AutoLoad = value
        autoLoadSaveToken += 1
        local token = autoLoadSaveToken
        task.delay(1.4, function()
            if token == autoLoadSaveToken then
                -- Debounce rapid toggle changes and avoid duplicate DataStore writes.
                WritePersistentProfileLibrary(ProfileLibrary)
            end
        end)
    end,
    T.Red
)

local presetStatus = Info(
    presetSection,
    BootNamedPreset and ("Active named profile loaded: " .. tostring(BootNamedProfileName))
        or (BootPreset and BootPresetStatus)
        or (type(shared.UnfoundCrimsonPreset) == "table" and "A session preset is available." or BootPresetStatus),
    34
)

local function CapturePreset()
    local preset = {
        Version = 7,
        AutoLoad = State.Settings.AutoLoadPreset,
        Master = State.Master,
        Categories = {},
        Settings = {},
    }

    for name,value in pairs(State.Categories) do
        preset.Categories[name] = value
    end
    for name,value in pairs(State.Settings) do
        if name ~= "AutoLoadPreset" then
            preset.Settings[name] = value
        end
    end

    return preset
end

local function ApplyPreset(preset)
    if type(preset) ~= "table" then
        presetStatus.Text = "No valid session preset was found."
        return false
    end

    ApplyingPreset = true

    if type(preset.Master) == "boolean" then
        local setter = SwitchSetters["Master ESP"]
        if setter then
            setter(preset.Master,true)
        end
    end

    if type(preset.Categories) == "table" then
        for name,value in pairs(preset.Categories) do
            if State.Categories[name] ~= nil and type(value) == "boolean" then
                local setter = CategorySetters[name]
                if setter then
                    setter(value)
                end
            end
        end

        -- Backward compatibility only: old Cabinets means current Furniture.
        -- Restored Beartraps/Barricades/Pallets keys are handled independently by
        -- the normal loop above; never merge their switches into Furniture.
        if preset.Categories.Furniture == nil
            and type(preset.Categories.Cabinets) == "boolean" then
            local furnitureSetter = CategorySetters.Furniture
            if furnitureSetter then
                furnitureSetter(preset.Categories.Cabinets)
            end
        end
        if tonumber(preset.Version) == 4 and type(preset.Categories.Furniture) == "boolean" then
            -- Preserve the exact v3.1.0 combined-toggle behavior for v4 presets.
            -- New v5+ presets, or any preset carrying explicit individual values,
            -- keep every category independent.
            for _, categoryName in ipairs({"Beartraps", "Barricades", "Pallets"}) do
                if type(preset.Categories[categoryName]) ~= "boolean" then
                    local setter = CategorySetters[categoryName]
                    if setter then
                        setter(preset.Categories.Furniture)
                    end
                end
            end
        end
    end

    local switchNames = {
        Names = "Object name labels",
        Distance = "Distance labels",
        AlwaysOnTop = "Highlight depth",
        IgnoreFurniture = "Ignore furniture",
        HumanoidValidation = "Humanoid validation",
        ReducedMotion = "Reduced motion",
        OutlineOnly = "Outline-only highlights",
        ShowCategory = "Show category in labels",
        ShowConfidence = "Show classification confidence",
        LocationText = "Location names",
        LocationMarkers = "Location outlines",
        LocationXray = "Through-wall X-ray",
        LocationDistance = "Location distance",
        AdaptiveThrottle = "Adaptive performance throttle",
        StreamBurstGuard = "Stream burst guard",
        PlayerHealthText = "Show player HP text",
        CreatureBehindAlert = "Behind-you alert",
        EntityDetectorEnabled = "Enable automatic detector",
        EntityDetectorRequireAggro = "Require confirmed aggro",
        EntityDetectorOccludedOnly = "Only alert when obscured",
        AimAssistEnabled = "Enable camera aim assist",
        AimAssistShowFOV = "Show FOV circle",
    }

    if type(preset.Settings) == "table" then
        for key,value in pairs(preset.Settings) do
            local current = State.Settings[key]
            if current ~= nil and key ~= "AutoLoadPreset"
                and key ~= "ExcludePlayers" and key ~= "HealthBars" and key ~= "HealthPercentage"
                and key ~= "PairHighlightsWithLabels"
                and type(value) == type(current) then
                if switchNames[key] then
                    local setter = SwitchSetters[switchNames[key]]
                    if setter then
                        setter(value,true)
                    end
                elseif SliderSetters[key] then
                    SliderSetters[key](value,false,false)
                else
                    State.Settings[key] = value
                end
            end
        end
    end

    State.Settings.ExcludePlayers = true
    State.Settings.HealthBars = true
    State.Settings.HealthPercentage = true
    State.Settings.PairHighlightsWithLabels = true

    if type(preset.AutoLoad) == "boolean" then
        State.Settings.AutoLoadPreset = preset.AutoLoad
        local autoSetter = SwitchSetters["Auto-load saved preset"]
        if autoSetter then
            autoSetter(preset.AutoLoad,false)
        end
    end

    ApplyingPreset = false
    if not PerformanceProfiles[State.Settings.PerformanceProfile]
        and State.Settings.PerformanceProfile ~= "Custom" then
        State.Settings.PerformanceProfile = "Custom"
    end
    RefreshPerformanceProfileUI(State.Settings.PerformanceProfile)

    -- Apply the engine effects once after all UI state is synchronized.
    Hooks.Master(State.Master)
    for key,value in pairs(State.Settings) do
        if key ~= "AutoLoadPreset" then
            Hooks.Setting(key,value)
        end
    end

    presetStatus.Text = "Saved preset restored. Scanner settings are now synchronized."
    RefreshOverview(false)
    return true
end

--==============================================================
-- NAMED PRESET LIBRARY
-- Multiple user-named setups, selection, load/delete, JSON import/export.
-- Persistent across launches only when this environment exposes readfile/writefile.
-- A normal Roblox LocalScript otherwise retains profiles in `shared` for this session.
--==============================================================

local selectedProfileName = ProfileLibrary.ActiveProfile or ""
local namedPresetSection = Section(
    SettingsPage,
    "NAMED PRESET LIBRARY",
    "Keep up to 16 named configurations. In a normal Roblox client, install the companion Script in ServerScriptService for cross-session DataStore saving."
)

local profileNameRow = New("Frame", namedPresetSection, {
    Size = UDim2.new(1, 0, 0, 38),
    BackgroundTransparency = 1,
    LayoutOrder = Next(),
})
local profileNameInput = New("TextBox", profileNameRow, {
    Position = UDim2.fromOffset(0, 0),
    Size = UDim2.new(1, -112, 1, 0),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
    Text = selectedProfileName,
    PlaceholderText = "Preset name (e.g. Exploration)",
    PlaceholderColor3 = T.Dim,
    TextColor3 = T.White,
    Font = Enum.Font.GothamMedium,
    TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
    ClearTextOnFocus = false,
    MultiLine = false,
    TextTruncate = Enum.TextTruncate.AtEnd,
})
Corner(profileNameInput, 8)
Stroke(profileNameInput, T.Border, 1, 0.45)
Pad(profileNameInput, 0, 0, 12, 10)
local saveNamedHolder = ActionButton(profileNameRow, "Save current", 104, 38, true, function() end)
saveNamedHolder.AnchorPoint = Vector2.new(1, 0)
saveNamedHolder.Position = UDim2.new(1, 0, 0, 0)
local saveNamedButton = saveNamedHolder:FindFirstChildWhichIsA("TextButton", true)

local namedPresetStatus = Info(
    namedPresetSection,
    BootProfileLibraryStatus .. " Profiles: " .. tostring((function()
        local n = 0
        for _ in pairs(ProfileLibrary.Profiles) do n += 1 end
        return n
    end)()) .. "/" .. tostring(MAX_NAMED_PROFILES),
    32
)

local savedProfileList = New("ScrollingFrame", namedPresetSection, {
    Size = UDim2.new(1, 0, 0, 142),
    BackgroundColor3 = T.Card,
    BackgroundTransparency = 0.15,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = T.Red,
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    CanvasSize = UDim2.new(),
    LayoutOrder = Next(),
})
Corner(savedProfileList, 8)
Stroke(savedProfileList, T.Border, 1, 0.55)
Pad(savedProfileList, 7, 7, 7, 7)
New("UIListLayout", savedProfileList, {
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
})

local savedProfileRows = {}
local function CountNamedProfiles()
    local count = 0
    for _ in pairs(ProfileLibrary.Profiles) do
        count += 1
    end
    return count
end

local function PersistProfileLibrary()
    autoLoadSaveToken += 1 -- cancel a pending debounced toggle write; this save includes the latest state
    ProfileLibrary.Version = 1
    shared.UnfoundCrimsonProfileLibrary = ProfileLibrary
    local ok, message = WritePersistentProfileLibrary(ProfileLibrary)
    namedPresetStatus.Text = message .. "  |  " .. tostring(CountNamedProfiles())
        .. "/" .. tostring(MAX_NAMED_PROFILES) .. " profiles"
    return ok, message
end

local function RefreshSavedProfileList()
    for _, row in ipairs(savedProfileRows) do
        if row and row.Parent then
            row:Destroy()
        end
    end
    table.clear(savedProfileRows)

    local names = {}
    for name, preset in pairs(ProfileLibrary.Profiles) do
        if type(name) == "string" and type(preset) == "table" then
            names[#names + 1] = name
        end
    end
    table.sort(names, function(a, b)
        return string.lower(a) < string.lower(b)
    end)

    if #names == 0 then
        local empty = Text(savedProfileList, "No named presets yet. Save your current setup above.", 11, T.Muted, false)
        empty.Size = UDim2.new(1, -8, 0, 30)
        empty.LayoutOrder = 1
        savedProfileRows[#savedProfileRows + 1] = empty
    end

    for index, name in ipairs(names) do
        local row = New("Frame", savedProfileList, {
            Size = UDim2.new(1, -4, 0, 32),
            BackgroundColor3 = name == selectedProfileName and T.Hover or T.Panel,
            BorderSizePixel = 0,
            LayoutOrder = index,
        })
        Corner(row, 6)
        local selectButton = New("TextButton", row, {
            Position = UDim2.fromOffset(0, 0),
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = (name == ProfileLibrary.ActiveProfile and "●  " or "   ") .. name,
            TextColor3 = name == selectedProfileName and T.BrightRed or T.White,
            Font = Enum.Font.GothamSemibold,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            AutoButtonColor = false,
        })
        Pad(selectButton, 0, 0, 10, 4)
        selectButton.Activated:Connect(function()
            selectedProfileName = name
            profileNameInput.Text = name
            RefreshSavedProfileList()
            namedPresetStatus.Text = "Selected preset: " .. name
        end)

        savedProfileRows[#savedProfileRows + 1] = row
    end
end

local function SaveNamedProfile()
    local name = string.gsub(profileNameInput.Text or "", "^%s*(.-)%s*$", "%1")
    if name == "" then
        namedPresetStatus.Text = "Enter a name before saving."
        return false
    end
    if #name > 28 then
        namedPresetStatus.Text = "Preset names must be 28 characters or fewer."
        return false
    end
    if not ProfileLibrary.Profiles[name] and CountNamedProfiles() >= MAX_NAMED_PROFILES then
        namedPresetStatus.Text = "Preset library is full. Delete a profile before adding another."
        return false
    end

    local snapshot = CapturePreset()
    snapshot.ProfileName = name
    snapshot.SavedAt = os.time()
    ProfileLibrary.Profiles[name] = snapshot
    ProfileLibrary.ActiveProfile = name
    ProfileLibrary.AutoLoad = State.Settings.AutoLoadPreset
    selectedProfileName = name
    shared.UnfoundCrimsonPreset = snapshot
    local legacyOK, legacyMessage = WritePersistentPreset(snapshot) -- backward compatibility only
    local libraryOK, libraryMessage = PersistProfileLibrary()
    RefreshSavedProfileList()
    if libraryOK then
        namedPresetStatus.Text = "Saved " .. name .. ". " .. tostring(libraryMessage)
    else
        namedPresetStatus.Text = "Session copy saved, but permanent save failed: " .. tostring(libraryMessage)
    end
    return libraryOK, libraryMessage
end

if saveNamedButton then
    saveNamedButton.Activated:Connect(SaveNamedProfile)
end
profileNameInput.FocusLost:Connect(function(enterPressed)
    if enterPressed then
        SaveNamedProfile()
    end
end)

local profileActionRow = New("Frame", namedPresetSection, {
    Size = UDim2.new(1, 0, 0, 30),
    BackgroundTransparency = 1,
    LayoutOrder = Next(),
})
New("UIListLayout", profileActionRow, {
    FillDirection = Enum.FillDirection.Horizontal,
    HorizontalAlignment = Enum.HorizontalAlignment.Left,
    VerticalAlignment = Enum.VerticalAlignment.Center,
    Padding = UDim.new(0, 8),
    SortOrder = Enum.SortOrder.LayoutOrder,
})

ActionButton(profileActionRow, "Load", 64, 26, false, function()
    local preset = ProfileLibrary.Profiles[selectedProfileName]
    if not preset then
        namedPresetStatus.Text = "Select a saved profile first."
        return
    end
    ProfileLibrary.ActiveProfile = selectedProfileName
    if ApplyPreset(preset) then
        ProfileLibrary.AutoLoad = State.Settings.AutoLoadPreset
        shared.UnfoundCrimsonPreset = preset
        PersistProfileLibrary()
        RefreshSavedProfileList()
    end
end)

ActionButton(profileActionRow, "Delete", 64, 26, false, function()
    if selectedProfileName == "" or not ProfileLibrary.Profiles[selectedProfileName] then
        namedPresetStatus.Text = "Select a saved profile to delete."
        return
    end
    ProfileLibrary.Profiles[selectedProfileName] = nil
    if ProfileLibrary.ActiveProfile == selectedProfileName then
        ProfileLibrary.ActiveProfile = nil
    end
    selectedProfileName = ""
    profileNameInput.Text = ""
    PersistProfileLibrary()
    RefreshSavedProfileList()
end)

local profileJsonInput = New("TextBox", namedPresetSection, {
    Size = UDim2.new(1, 0, 0, 86),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
    Text = "",
    PlaceholderText = "JSON export appears here. Paste a preset JSON here to import...",
    PlaceholderColor3 = T.Dim,
    TextColor3 = T.White,
    Font = Enum.Font.Code,
    TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Top,
    TextWrapped = false,
    ClearTextOnFocus = false,
    MultiLine = true,
    TextTruncate = Enum.TextTruncate.None,
    LayoutOrder = Next(),
})
Corner(profileJsonInput, 8)
Stroke(profileJsonInput, T.Border, 1, 0.55)
Pad(profileJsonInput, 8, 8, 9, 9)

local function GetClipboardWriter()
    return GetExecutorFunction("setclipboard") or GetExecutorFunction("toclipboard")
end

ActionButton(profileActionRow, "Export JSON", 88, 26, false, function()
    local preset = ProfileLibrary.Profiles[selectedProfileName]
    if not preset then
        preset = CapturePreset()
    end
    local ok, json = pcall(function()
        return HttpService:JSONEncode(preset)
    end)
    if not ok then
        namedPresetStatus.Text = "Could not encode preset JSON."
        return
    end
    profileJsonInput.Text = json
    local clipboard = GetClipboardWriter()
    if clipboard then
        local copied, result = pcall(clipboard, json)
        namedPresetStatus.Text = copied and "Preset JSON exported and copied." or "Preset JSON placed in the box; clipboard failed: " .. tostring(result)
    else
        namedPresetStatus.Text = "Preset JSON placed in the box. Copy it manually."
    end
end)

ActionButton(profileActionRow, "Import JSON", 88, 26, true, function()
    local ok, decoded = pcall(function()
        return HttpService:JSONDecode(profileJsonInput.Text)
    end)
    if not ok or type(decoded) ~= "table" then
        namedPresetStatus.Text = "Invalid JSON. Paste a valid exported preset."
        return
    end

    local importedName = string.gsub(profileNameInput.Text or "", "^%s*(.-)%s*$", "%1")
    if importedName == "" then
        importedName = type(decoded.ProfileName) == "string" and decoded.ProfileName or "Imported Preset"
    end
    if #importedName > 28 then
        namedPresetStatus.Text = "Imported profile name must be 28 characters or fewer."
        return
    end
    if type(decoded.Categories) ~= "table" or type(decoded.Settings) ~= "table" then
        namedPresetStatus.Text = "JSON does not contain a supported Crimson preset."
        return
    end
    if not ProfileLibrary.Profiles[importedName] and CountNamedProfiles() >= MAX_NAMED_PROFILES then
        namedPresetStatus.Text = "Preset library is full. Delete a profile before importing."
        return
    end

    decoded.ProfileName = importedName
    ProfileLibrary.Profiles[importedName] = decoded
    ProfileLibrary.ActiveProfile = importedName
    selectedProfileName = importedName
    profileNameInput.Text = importedName
    shared.UnfoundCrimsonPreset = decoded
    ApplyPreset(decoded)
    ProfileLibrary.AutoLoad = State.Settings.AutoLoadPreset
    PersistProfileLibrary()
    RefreshSavedProfileList()
    namedPresetStatus.Text = "Imported and loaded: " .. importedName
end)

RefreshSavedProfileList()

-- The auto-load toggle writes ProfileLibrary.AutoLoad in its callback above.
end)()

-- Utilities page: safe scanner controls and live diagnostics only.
(function()
local UtilitiesPage = Pages.Utilities.Scroll
PageHeader(
    UtilitiesPage,
    "Utilities",
    "Scanner maintenance and diagnostics."
)

local utilitySection, utilityActions = Section(
    UtilitiesPage,
    "SCANNER ACTIONS",
    "Manual controls for the detection engine."
)

local utilityStatus = Info(
    utilitySection,
    "Waiting for the scanner engine to attach...",
    36
)

ActionButton(utilityActions,"Rescan",76,24,true,function()
    if Interface.Rescan then
        Interface.Rescan()
        utilityStatus.Text = "Workspace rescan queued."
    else
        utilityStatus.Text = "Scanner is not attached yet."
    end
end)

ActionButton(utilityActions,"Clear feed",82,24,false,function()
    Interface.ClearDetections()
    utilityStatus.Text = "Recent detection feed cleared."
end)

local diagnosticsSection = Section(
    UtilitiesPage,
    "LIVE DIAGNOSTICS",
    "Current scanner resource usage."
)

local diagnosticsText = Info(
    diagnosticsSection,
    "Waiting for scanner statistics...",
    112
)

task.spawn(function()
    while GUI and GUI.Parent do
        if Interface.GetScannerStats then
            local ok,stats = pcall(Interface.GetScannerStats)
            if ok and type(stats) == "table" then
                UpdateDashboardStats(stats)
                diagnosticsText.Text = string.format(
                    "Tracked: %d   Main queue: %d   Priority queue: %d\nHighlights: %d / %d own + %d game   Labels: %d / %d\nScan: %.0f objects/s   Burst: %.2f ms   Visual: %.2f ms\nCache: %d hits / %d misses   Repairs: %d highlights / %d labels\nFiltered: %d   Queue peak: %d   Overflow events: %d",
                    tonumber(stats.Tracked) or 0,
                    tonumber(stats.Queue) or 0,
                    tonumber(stats.PriorityQueue) or 0,
                    tonumber(stats.Highlights) or 0,
                    tonumber(stats.MaxHighlights) or 120,
                    tonumber(stats.ExternalHighlights) or 0,
                    tonumber(stats.Labels) or 0,
                    tonumber(stats.MaxLabels) or 120,
                    tonumber(stats.ScanRate) or 0,
                    tonumber(stats.LastScanBurstMs) or 0,
                    tonumber(stats.LastUpdateWorkMs) or 0,
                    tonumber(stats.NameCacheHits) or 0,
                    tonumber(stats.NameCacheMisses) or 0,
                    tonumber(stats.HighlightRepairCount) or 0,
                    tonumber(stats.LabelRepairCount) or 0,
                    tonumber(stats.CandidateFilteredCount) or 0,
                    tonumber(stats.QueueHighWatermark) or 0,
                    tonumber(stats.QueueOverflowCount) or 0
                )
            end
        end
        task.wait(2)
    end
end)

SelectPage("Dashboard",true)

--==============================================================
-- MINI SQUIRCLE
--==============================================================

end)()

(function()
Interface.MiniButton = New("TextButton",GUI,{
    Name = "MiniSquircle",
    AnchorPoint = Vector2.new(0.5,0.5),
    Position = UDim2.fromOffset(70,70),
    Size = UDim2.fromOffset(MINI_SIZE,MINI_SIZE),
    BackgroundColor3 = T.Background,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    Visible = false,
    ZIndex = 950,
})

Corner(Interface.MiniButton,21)
Ring(Interface.MiniButton,T.Red,6,0.86,21,false)

local MiniStroke = Stroke(Interface.MiniButton,T.BrightRed,1.5,0)

local MiniLogo = Logo(Interface.MiniButton,30)
MiniLogo.AnchorPoint = Vector2.new(0.5,0.5)
MiniLogo.Position = UDim2.fromScale(0.5,0.5)

local MiniScale = New("UIScale",Interface.MiniButton,{
    Scale = 1,
})

Interface.MiniButton.MouseEnter:Connect(function()
    MakeTween(MiniScale,0.14,Enum.EasingStyle.Quad,{
        Scale = 1.07,
    })

    MakeTween(MiniStroke,0.14,Enum.EasingStyle.Quad,{
        Thickness = 2.2,
    })
end)

Interface.MiniButton.MouseLeave:Connect(function()
    MakeTween(MiniScale,0.16,Enum.EasingStyle.Quad,{
        Scale = 1,
    })

    MakeTween(MiniStroke,0.16,Enum.EasingStyle.Quad,{
        Thickness = 1.5,
    })
end)

local function ClampMini(x,y)
    local half = MINI_SIZE/2
    local view = Viewport()

    return ClampAxis(x,half,view.X),
        ClampAxis(y,half,view.Y)
end

Interface.SetMiniPosition = function(x,y)
    x,y = ClampMini(x,y)
    Interface.MiniButton.Position = UDim2.fromOffset(x,y)
end
end)()

--==============================================================
-- INITIAL POSITION
--==============================================================

UIScale.Scale = FitScale()

do
    local view = Viewport()
    SetWindowCenter(view.X/2,view.Y/2)
end

CenterWindow = function(animate)
    if busy or minimized or not windowOpen then
        return
    end

    local view = Viewport()
    local halfW,halfH = WindowHalf(UIScale.Scale)
    local x,y = ClampCenter(view.X/2,view.Y/2,halfW,halfH)

    WinCenter = Vector2.new(x,y)

    if animate and not State.Settings.ReducedMotion then
        MakeTween(Main,0.45,Enum.EasingStyle.Quart,{
            Position = UDim2.fromOffset(x,y),
        })
    else
        StopTweens(Main)
        Main.Position = UDim2.fromOffset(x,y)
    end
end

--==============================================================
-- VORTEX EFFECT
-- Nine curved blades (white, crimson and near-black) built from
-- nine ring strokes. Each ring passes through the vortex centre and
-- a gradient reveals one arc of it, giving a pinwheel. The blades
-- live in one CanvasGroup so a single tween fades or spins them all.
--==============================================================

Interface.Vortex = {}

(function()
    local Vortex = Interface.Vortex
    local middle = 700/2

    local root = New("Frame",GUI,{
        Name = "VortexEffect",
        AnchorPoint = Vector2.new(0.5,0.5),
        Position = UDim2.fromOffset(0,0),
        Size = UDim2.fromOffset(VORTEX_SIZE,VORTEX_SIZE),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 900,
    })

    local spin = New("CanvasGroup",root,{
        AnchorPoint = Vector2.new(0.5,0.5),
        Position = UDim2.fromScale(0.5,0.5),
        Size = UDim2.fromScale(1,1),
        BackgroundTransparency = 1,
        GroupTransparency = 1,
    })

    local spinScale = New("UIScale",spin,{
        Scale = 1,
    })

    local white = Color3.fromRGB(240,240,248)
    local pink = Color3.fromRGB(255,105,118)
    local dark = Color3.fromRGB(14,9,13)

    local blades = {
        {310,white,3},{260,pink,4},{330,dark,4},
        {280,white,3},{320,pink,4},{250,dark,4},
        {300,white,3},{270,pink,4},{340,dark,4},
    }

    for index,blade in ipairs(blades) do
        local diameter = blade[1]
        local degrees = (index-1)*40
        local phi = math.rad(degrees)

        local ring = New("Frame",spin,{
            AnchorPoint = Vector2.new(0.5,0.5),
            Position = UDim2.fromOffset(
                middle+math.cos(phi)*diameter/2,
                middle+math.sin(phi)*diameter/2
            ),
            Size = UDim2.fromOffset(diameter,diameter),
            BackgroundTransparency = 1,
            Rotation = degrees+250,
        })

        Corner(ring,diameter)

        local stroke = Stroke(ring,blade[2],blade[3],0.05)

        New("UIGradient",stroke,{
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0,1),
                NumberSequenceKeypoint.new(0.58,1),
                NumberSequenceKeypoint.new(0.74,0.45),
                NumberSequenceKeypoint.new(0.9,0.05),
                NumberSequenceKeypoint.new(1,0),
            }),
        })
    end

    local core = New("Frame",root,{
        AnchorPoint = Vector2.new(0.5,0.5),
        Position = UDim2.fromScale(0.5,0.5),
        Size = UDim2.fromOffset(0,0),
        BackgroundColor3 = Color3.fromRGB(2,2,5),
        BorderSizePixel = 0,
    })

    Corner(core,40)

    local coreStroke = Stroke(core,T.BrightRed,2,0)

    local token = 0

    function Interface.Vortex.Stop()
        token += 1

        StopTweens(spin)
        StopTweens(spinScale)
        StopTweens(core)

        root.Visible = false
        spin.GroupTransparency = 1
        core.Size = UDim2.fromOffset(0,0)
    end

    function Interface.Vortex.Play(position,mode)
        Interface.Vortex.Stop()

        local mine = token

        root.Position = UDim2.fromOffset(position.X,position.Y)
        root.Visible = true
        spin.Rotation = 0
        coreStroke.Transparency = 0

        if mode == "close" then
            spinScale.Scale = 0.2

            MakeTween(spin,0.14,Enum.EasingStyle.Quad,{
                GroupTransparency = 0,
            })

            MakeTween(spinScale,0.34,Enum.EasingStyle.Quint,{
                Scale = 1,
            })

            MakeTween(spin,0.95,Enum.EasingStyle.Linear,{
                Rotation = -420,
            })

            MakeTween(core,0.3,Enum.EasingStyle.Back,{
                Size = UDim2.fromOffset(26,26),
            })

            task.delay(0.42,function()
                if token ~= mine then
                    return
                end

                MakeTween(spinScale,0.5,Enum.EasingStyle.Quint,{
                    Scale = 0.03,
                },Enum.EasingDirection.In)

                MakeTween(spin,0.4,Enum.EasingStyle.Quad,{
                    GroupTransparency = 1,
                },Enum.EasingDirection.In)

                MakeTween(core,0.4,Enum.EasingStyle.Quint,{
                    Size = UDim2.fromOffset(0,0),
                },Enum.EasingDirection.In)
            end)
        else
            spinScale.Scale = 0.1
            spin.Rotation = 300

            MakeTween(spin,0.12,Enum.EasingStyle.Quad,{
                GroupTransparency = 0,
            })

            MakeTween(spinScale,0.4,Enum.EasingStyle.Quint,{
                Scale = 1,
            })

            MakeTween(spin,0.9,Enum.EasingStyle.Linear,{
                Rotation = 0,
            })

            MakeTween(core,0.22,Enum.EasingStyle.Back,{
                Size = UDim2.fromOffset(18,18),
            })

            task.delay(0.42,function()
                if token ~= mine then
                    return
                end

                MakeTween(spinScale,0.5,Enum.EasingStyle.Quad,{
                    Scale = 1.55,
                })

                MakeTween(spin,0.42,Enum.EasingStyle.Quad,{
                    GroupTransparency = 1,
                })

                MakeTween(core,0.3,Enum.EasingStyle.Quad,{
                    Size = UDim2.fromOffset(0,0),
                })
            end)
        end

        task.delay(1.05,function()
            if token == mine then
                root.Visible = false
            end
        end)
    end
end)()

--==============================================================
-- VIEWPORT REFRESH
--==============================================================

local function RefreshViewport()
    if busy then
        return
    end

    if minimized then
        Interface.SetMiniPosition(
            Interface.MiniButton.Position.X.Offset,
            Interface.MiniButton.Position.Y.Offset
        )
    else
        UIScale.Scale = FitScale()
        SetWindowCenter(WinCenter.X,WinCenter.Y)
    end
end

--==============================================================
-- BLACK HOLE CLOSE
--==============================================================

BlackHoleClose = function()
    if busy or not windowOpen or minimized then
        return
    end

    busy = true
    EndDrag()
    StopTweens(Main)

    local s = FitScale()
    local center = WinCenter

    UIScale.Scale = s

    if State.Settings.ReducedMotion then
        MakeTween(Surface,0.16,Enum.EasingStyle.Quad,{
            GroupTransparency = 1,
        })

        MakeTween(UIScale,0.16,Enum.EasingStyle.Quad,{
            Scale = s*0.94,
        })

        FadeChrome(0.16)
        task.wait(0.18)
    else
        -- Stage 1: compression. The edges close in toward the centre.
        MakeTween(Surface,0.26,Enum.EasingStyle.Quad,{
            GroupTransparency = 0.55,
        })

        MakeTween(Main,0.28,Enum.EasingStyle.Quart,{
            Size = UDim2.fromOffset(BASE_W*0.58,BASE_H*0.94),
            Rotation = -5,
        })

        task.delay(0.1,function()
            Interface.Vortex.Play(center,"close")
        end)

        task.wait(0.28)

        -- Stage 2: spaghettification. Tall, thin and twisting.
        MakeTween(Surface,0.18,Enum.EasingStyle.Quad,{
            GroupTransparency = 1,
        })

        MakeTween(Main,0.3,Enum.EasingStyle.Quint,{
            Size = UDim2.fromOffset(BASE_W*0.07,BASE_H*1.14),
            Rotation = -30,
        },Enum.EasingDirection.In)

        MakeTween(UIScale,0.3,Enum.EasingStyle.Quad,{
            Scale = s*0.82,
        },Enum.EasingDirection.In)

        SetCorners(30,0.3,Enum.EasingStyle.Quad)

        task.wait(0.3)

        -- Stage 3: singularity. Everything converges on one point.
        MakeTween(Main,0.3,Enum.EasingStyle.Exponential,{
            Size = UDim2.fromOffset(4,4),
            Rotation = 400,
        },Enum.EasingDirection.In)

        MakeTween(UIScale,0.3,Enum.EasingStyle.Quad,{
            Scale = s*0.5,
        },Enum.EasingDirection.In)

        FadeChrome(0.28)

        task.wait(0.3)
    end

    Main.Visible = false
    ResetMainVisuals()

    windowOpen = false
    busy = false

    RefreshViewport()
end

--==============================================================
-- BLACK HOLE OPEN
--==============================================================

BlackHoleOpen = function()
    if busy or windowOpen then
        return
    end

    busy = true
    EndDrag()

    local s = FitScale()
    local halfW,halfH = WindowHalf(s)
    local x,y = ClampCenter(WinCenter.X,WinCenter.Y,halfW,halfH)

    WinCenter = Vector2.new(x,y)

    ResetMainVisuals()
    HideChromeInstantly()

    Main.Position = UDim2.fromOffset(x,y)
    Surface.GroupTransparency = 1
    windowOpen = true

    if State.Settings.ReducedMotion then
        UIScale.Scale = s*0.94
        Main.Visible = true

        MakeTween(Surface,0.18,Enum.EasingStyle.Quad,{
            GroupTransparency = 0,
        })

        MakeTween(UIScale,0.2,Enum.EasingStyle.Quart,{
            Scale = s,
        })

        ShowChrome(0.2)
        task.wait(0.22)
    else
        Main.Size = UDim2.fromOffset(4,4)
        Main.Rotation = -400
        UIScale.Scale = s*0.5
        SetCorners(30)
        Main.Visible = true

        -- A small singularity appears and the blades unwind outward.
        Interface.Vortex.Play(WinCenter,"open")
        task.wait(0.2)

        -- Stretch out into a thin vertical line.
        MakeTween(Main,0.22,Enum.EasingStyle.Quint,{
            Size = UDim2.fromOffset(BASE_W*0.07,BASE_H*1.14),
            Rotation = -150,
        })

        MakeTween(UIScale,0.22,Enum.EasingStyle.Quart,{
            Scale = s*0.82,
        })

        ShowChrome(0.3)
        task.wait(0.22)

        -- Rebuild into the full window and settle.
        MakeTween(Main,0.52,Enum.EasingStyle.Quart,{
            Size = UDim2.fromOffset(BASE_W,BASE_H),
        })

        MakeTween(Main,0.58,Enum.EasingStyle.Back,{
            Rotation = 0,
        })

        MakeTween(UIScale,0.5,Enum.EasingStyle.Quart,{
            Scale = s,
        })

        SetCorners(CORNER,0.45,Enum.EasingStyle.Quart)

        task.delay(0.12,function()
            MakeTween(Surface,0.36,Enum.EasingStyle.Quad,{
                GroupTransparency = 0,
            })
        end)

        task.wait(0.6)
    end

    ResetMainVisuals()

    busy = false
    RefreshViewport()
end

--==============================================================
-- MINIMIZE TO SQUIRCLE
--==============================================================

MinimizeWindow = function()
    if busy or not windowOpen or minimized then
        return
    end

    busy = true
    minimized = true

    EndDrag()
    StopTweens(Main)

    local s = FitScale()
    local miniX,miniY = ClampMini(WinCenter.X,WinCenter.Y)
    local reduced = State.Settings.ReducedMotion

    UIScale.Scale = s

    MakeTween(Surface,0.16,Enum.EasingStyle.Quad,{
        GroupTransparency = 1,
    })

    SetCorners(21/s,0.32,Enum.EasingStyle.Quart)

    MakeTween(Main,0.34,Enum.EasingStyle.Quart,{
        Size = UDim2.fromOffset(MINI_SIZE/s,MINI_SIZE/s),
        Position = UDim2.fromOffset(miniX,miniY),
        Rotation = reduced and 0 or 90,
    })

    task.wait(0.36)

    Main.Visible = false
    ResetMainVisuals()

    Interface.MiniButton.Position = UDim2.fromOffset(miniX,miniY)
    Interface.MiniButton.Visible = true

    StopTweens(MiniScale)
    MiniScale.Scale = 0.88

    MakeTween(MiniScale,0.3,Enum.EasingStyle.Back,{
        Scale = 1,
    })

    busy = false
end

--==============================================================
-- RESTORE FROM SQUIRCLE
--==============================================================

RestoreWindow = function()
    if busy or not minimized then
        return
    end

    busy = true
    minimized = false

    EndDrag()

    local s = FitScale()
    local reduced = State.Settings.ReducedMotion
    local fromX = Interface.MiniButton.Position.X.Offset
    local fromY = Interface.MiniButton.Position.Y.Offset

    local halfW,halfH = WindowHalf(s)
    local x,y = ClampCenter(fromX,fromY,halfW,halfH)

    WinCenter = Vector2.new(x,y)

    ResetMainVisuals()

    Main.Size = UDim2.fromOffset(MINI_SIZE/s,MINI_SIZE/s)
    Main.Position = UDim2.fromOffset(fromX,fromY)
    Main.Rotation = reduced and 0 or -90
    Surface.GroupTransparency = 1

    SetCorners(21/s)

    Main.Visible = true
    Interface.MiniButton.Visible = false

    MakeTween(Main,0.5,Enum.EasingStyle.Quart,{
        Size = UDim2.fromOffset(BASE_W,BASE_H),
        Position = UDim2.fromOffset(x,y),
    })

    MakeTween(Main,0.52,Enum.EasingStyle.Back,{
        Rotation = 0,
    })

    SetCorners(CORNER,0.45,Enum.EasingStyle.Quart)

    task.delay(0.14,function()
        MakeTween(Surface,0.34,Enum.EasingStyle.Quad,{
            GroupTransparency = 0,
        })
    end)

    task.wait(0.54)

    ResetMainVisuals()

    busy = false
    RefreshViewport()
end

--==============================================================
-- DRAGGING (window, squircle and sliders)
--==============================================================

DragHandle.InputBegan:Connect(function(input)
    if not IsPointerDown(input) then
        return
    end

    if busy or not windowOpen or minimized then
        return
    end

    StopTweens(Main)
    BeginDrag("main",input,WinCenter)
end)

Interface.MiniButton.InputBegan:Connect(function(input)
    if not IsPointerDown(input) then
        return
    end

    if busy or not minimized then
        return
    end

    BeginDrag(
        "mini",
        input,
        Vector2.new(
            Interface.MiniButton.Position.X.Offset,
            Interface.MiniButton.Position.Y.Offset
        )
    )

    MakeTween(MiniScale,0.08,Enum.EasingStyle.Quad,{
        Scale = 0.94,
    })
end)

Connect(UIS.InputChanged,function(input)
    if not Drag.Kind or not IsPointerMove(input) then
        return
    end

    if input.UserInputType == Enum.UserInputType.Touch
        and input ~= Drag.Input then
        return
    end

    local pointer = Vector2.new(input.Position.X,input.Position.Y)

    if Drag.Kind == "slider" then
        if Drag.Slider then
            Drag.Slider.FromPointer(pointer.X)
        end

        return
    end

    local delta = pointer-Drag.Start

    if delta.Magnitude > 4 then
        Drag.Moved = true
    end

    if not Drag.Moved then
        return
    end

    if Drag.Kind == "main" then
        if windowOpen and not minimized and not busy then
            SetWindowCenter(
                Drag.Origin.X+delta.X,
                Drag.Origin.Y+delta.Y
            )
        end
    elseif Drag.Kind == "mini" then
        Interface.SetMiniPosition(
            Drag.Origin.X+delta.X,
            Drag.Origin.Y+delta.Y
        )
    end
end)

Connect(UIS.InputEnded,function(input)
    if not Drag.Kind then
        return
    end

    local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1

    local isTouch = input.UserInputType == Enum.UserInputType.Touch
        and input == Drag.Input

    if not (isMouse or isTouch) then
        return
    end

    local kind = Drag.Kind
    local moved = Drag.Moved

    EndDrag()

    if kind == "mini" then
        MakeTween(MiniScale,0.18,Enum.EasingStyle.Back,{
            Scale = 1,
        })

        -- A press without movement is a click, not a drag.
        if not moved then
            RestoreWindow()
        end
    end
end)

--==============================================================
-- BUTTON CONNECTIONS
--==============================================================

Minimize.Activated:Connect(function()
    MinimizeWindow()
end)

Close.Activated:Connect(function()
    BlackHoleClose()
end)

--==============================================================
-- F1 VISIBILITY
--==============================================================

local function ToggleVisibility()
    if minimized then
        RestoreWindow()
    elseif windowOpen then
        BlackHoleClose()
    else
        BlackHoleOpen()
    end
end

Connect(UIS.InputBegan,function(input,processed)
    if processed then
        return
    end

    if input.KeyCode == Enum.KeyCode.F1 then
        ToggleVisibility()
    end
end)

--==============================================================
-- RESOLUTION CHANGE
--==============================================================

local cameraConnection

local function BindCamera(camera)
    if cameraConnection then
        cameraConnection:Disconnect()
        cameraConnection = nil
    end

    if camera then
        cameraConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(
            RefreshViewport
        )

        Connections[#Connections+1] = cameraConnection
    end
end

Connect(Workspace:GetPropertyChangedSignal("CurrentCamera"),function()
    BindCamera(Workspace.CurrentCamera)
    RefreshViewport()
end)

BindCamera(Workspace.CurrentCamera)

--==============================================================
-- PUBLIC INTERFACE
-- shared.UnfoundGUI exposes everything the ESP engine needs:
--   .State / .Hooks                  existing state and callbacks
--   .SetConnectionStatus(bool,text)  header, dashboard, sidebar
--   .AddDetection(name,category,distance)
--   .ClearDetections()
--   .SetEntityStatus(name,text,color)
--   .SetCategory(name,bool)          drive a category from code
--   .Open() / .Close() / .Toggle()
--   .Destroy()
--==============================================================

Interface.Toggle = ToggleVisibility

Interface.Open = function()
    if minimized then
        RestoreWindow()
    elseif not windowOpen then
        BlackHoleOpen()
    end
end

Interface.Close = function()
    if not minimized then
        BlackHoleClose()
    end
end

Interface.SetCategory = function(name,value)
    local setter = CategorySetters[name]

    if setter then
        setter(value)
    end
end

Interface.Destroy = function()
    for _,connection in ipairs(Connections) do
        connection:Disconnect()
    end

    table.clear(Connections)

    if GUI then
        GUI:Destroy()
    end

    if shared.UnfoundGUI == Interface then
        shared.UnfoundGUI = nil
    end
end

shared.UnfoundGUI = Interface

--==============================================================
-- STARTUP
--==============================================================

print("[UNFOUND GUI] Crimson v3.2.5 final wiki recognition, independent creature tracking, aim and preset stability loaded.")
print("[UNFOUND GUI] F1 = Black-hole close / reopen")
print("[UNFOUND GUI] Minimize = Squircle")
print("[UNFOUND GUI] Window and squircle dragging are screen-bounded.")
print("[UNFOUND GUI] Crimson v3.2.5 initialized; creature tracking, visuals, and server preset storage are decoupled.")

--==============================================================
-- UNFOUND ESP ENGINE — CRIMSON GUI REFINED REVISION
-- Kept in its own function to stay below Luau's 200-local-per-function limit.
--==============================================================

local function AttachScannerEngine()
    local CollectionService = game:GetService("CollectionService")
    local Engine = {
        Stopped = false,
        Entries = {},
        EntryList = {},
        -- Weak-key registry lets the detector and Aim Lab track recognized
        -- creatures while their ESP category is visually switched OFF.
        CreatureTargets = setmetatable({}, {__mode = "k"}),
        EntryIndex = setmetatable({}, {__mode = "k"}),
        VisualCursor = 1,
        EntityCounts = {},
        Queue = {},
        Head = 1,
        Tail = 0,
        PriorityQueue = {},
        PriorityHead = 1,
        PriorityTail = 0,
        PriorityBurstCount = 0,
        ExpansionQueue = {},
        ExpansionHead = 1,
        ExpansionTail = 0,
        Queued = setmetatable({}, {__mode = "k"}),
        Scanned = setmetatable({}, {__mode = "k"}),
        CandidatePrefilter = setmetatable({}, {__mode = "k"}),
        Expanded = setmetatable({}, {__mode = "k"}),
        Watched = setmetatable({}, {__mode = "k"}),
        WatchConnections = setmetatable({}, {__mode = "k"}),
        ObjectValueTargets = setmetatable({}, {__mode = "k"}),
        DescendantEntries = setmetatable({}, {__mode = "k"}),
        RigCache = setmetatable({}, {__mode = "k"}),
        NameCandidateCache = setmetatable({}, {__mode = "k"}),
        NameCacheDependents = setmetatable({}, {__mode = "k"}),
        PlayerCharacters = setmetatable({}, {__mode = "k"}),
        PlayerCharacterOwners = setmetatable({}, {__mode = "k"}),
        EntityDetectorLastAlerts = setmetatable({}, {__mode = "k"}),
        EntityDetectorPulseCount = 0,
        EntityDetectorAlertCount = 0,
        EntityDetectorLastPulse = 0,
        Connections = {},
        QueueOverflowed = false,
        ScanRunning = false,
        OverflowRecoveryCount = 0,
        StartScheduled = false,
        ScannedCount = 0,
        Highlights = 0,
        ExternalHighlights = 0,
        ExternalHighlightSeen = setmetatable({}, {__mode = "k"}),
        ExternalHighlightScanReady = false,
        Labels = 0,
        ScanRate = 0,
        LastUpdateWorkMs = 0,
        EffectiveScanBatch = 0,
        EffectiveScanBudgetMs = 0,
        EffectiveScanDelayMs = 0,
        EffectiveUpdateBatch = 0,
        QueueHighWatermark = 0,
        PriorityQueueHighWatermark = 0,
        ExpansionQueueHighWatermark = 0,
        QueueOverflowCount = 0,
        CandidateFilteredCount = 0,
        CandidateAcceptedCount = 0,
        NameCacheHits = 0,
        NameCacheMisses = 0,
        NameCacheInvalidations = 0,
        HighlightCreateCount = 0,
        HighlightDestroyCount = 0,
        HighlightRepairCount = 0,
        LabelCreateCount = 0,
        LabelDestroyCount = 0,
        LabelRepairCount = 0,
        LastScanBurstMs = 0,
        LastRebalanceWorkMs = 0,
        LastRebalanceCandidates = 0,
        -- Phase 2 intelligence state. Weak-key lookup prevents review metadata
        -- from retaining streamed Instances after their bounded review row expires.
        UnknownReview = {},
        UnknownReviewSeen = setmetatable({}, {__mode = "k"}),
        UnknownReviewTotal = 0,
        UnknownReviewTrimmed = 0,
        ClassificationMethodCounts = {},
        DuplicateMergeCount = 0,
        MemoryMatchCount = 0,
    }

    local MAX_QUEUE = 50000
    local MAX_PRIORITY_QUEUE = 10000
    local MAX_EXPANSION_JOBS = 12000
    local MAX_TOTAL_HIGHLIGHTS = 240 -- leaves headroom below Roblox's 255-client limit
    local HARD_MAX_LABELS = 160
    local HARD_MAX_HIGHLIGHTS = 160
    local LABEL_INTERVAL = 0.55
    local DISTANCE_HYSTERESIS_MIN = 15
    local DISTANCE_HYSTERESIS_MAX = 150

    local function GetCategoryMaxDistance(category)
        if category == "Locations" then
            return math.clamp(tonumber(State.Settings.LocationMaxDistance) or 6000, 250, 10000)
        elseif category == "CraftingFocus" then
            return math.clamp(tonumber(State.Settings.CraftingFocusRange) or 800, 100, 3000)
        end
        return math.clamp(tonumber(State.Settings.MaxDistance) or 2000, 50, 5000)
    end

    local function GetMaxLabels()
        return math.clamp(math.floor(tonumber(State.Settings.MaxLabels) or 120), 30, HARD_MAX_LABELS)
    end

    local function GetMaxHighlights()
        return math.clamp(math.floor(tonumber(State.Settings.MaxHighlights) or 120), 20, HARD_MAX_HIGHLIGHTS)
    end

    local function GetFillTransparency()
        if State.Settings.OutlineOnly then
            return 1
        end
        local opacity = math.clamp(tonumber(State.Settings.FillOpacity) or 16, 5, 35) / 100
        return 1 - opacity
    end

    --==========================================================
    -- UNFOUND ENTITY DATABASE
    --==========================================================

    local EntityAliases = {
        "Infected", "Husk", "Watcher", "Bacteria", "Skinwalker", "Worker",
        "Mourner", "Small Spider", "Spider", "Big Spider",
        -- Supported names from the older Miraheze entity pages.
        "Arachia", "Broodmother", "Swarmling",
    }

    local KnownEntityNames = {}
    for _, name in ipairs(EntityAliases) do
        KnownEntityNames[name] = true
        Engine.EntityCounts[name] = 0
    end

    -- The Dec-07 Lore Archive is the authoritative source for the current
    -- numbered roster and confirmed aliases. These E-numbers deliberately
    -- override conflicting numbering in the older Miraheze snapshot.
    local EntityLoreAliases = {
        ["E-01"] = "Infected",
        ["E-02"] = "Husk",
        ["E-03"] = "Watcher",
        ["E-04"] = "Bacteria",
        ["E-05"] = "Skinwalker",
        ["E-06"] = "Worker",
        ["E-07"] = "Mourner",
        ["E-08"] = "Small Spider",
        ["E-09"] = "Spider",
        ["E-10"] = "Big Spider",
        ["The Eye"] = "Watcher",
        ["The Ceiling"] = "Bacteria",
        ["The Guest"] = "Skinwalker",
        ["The Statue"] = "Mourner",
        ["The Swarm"] = "Small Spider",
    }

    -- Legacy aliases retained from the older, user-supplied Miraheze snapshot.
    -- Do not interpret its two-digit entity codes as the newer E-number roster.
    -- Ceiling Crawler is intentionally NOT mapped here: the newer archive keeps
    -- that witness entity unverified and separate from the Bacteria profile.
    local LegacyEntityAliases = {
        ["Big Eye Monster"] = "Watcher",
        ["Roof Crawler"] = "Bacteria",
        ["Dumb Zombies"] = "Infected",
        ["4-Armed Creature"] = "Husk",
        ["Four-Armed Creature"] = "Husk",
        ["Imposter"] = "Skinwalker",
        ["Mimic"] = "Skinwalker",
        ["Hazmat Worker"] = "Worker",
        ["Hazmat Crew"] = "Worker",
        ["The Webber"] = "Arachia",
        ["The Broodmother"] = "Broodmother",
    }

    local NPCHints = {
        "NPC", "Enemy", "Monster", "Creature", "Hostile", "Mutant",
        "Zombie", "Infected", "Worker", "Guard", "Soldier", "Entity",
        "E-01", "E-02", "E-03", "E-04", "E-05", "E-06", "E-07", "E-08", "E-09", "E-10",
        "The Eye", "The Ceiling", "The Guest", "The Statue", "The Swarm",
        "Big Eye Monster", "Roof Crawler", "Ceiling Crawler", "Dumb Zombies", "4-Armed Creature",
        "Imposter", "Mimic", "The Webber", "The Broodmother",
        -- Unverified witness labels are scan hints only; they are not assigned
        -- to a confirmed E-number until the archive establishes that link.
        "Impersonator", "Jumper", "Sick Ones", "Smiling Figure", "Webbing Creatures",
    }

    --==========================================================
    -- ITEM DATABASE — names are matched as whole phrases
    --==========================================================

    local ItemAliases = {
        Weapons = {
            "Baseball Bat", "Crowbar", "Glock 19", "GP X-Calibur", "1911", "Hatchet",
            "Hunting Knife", "Karambit", "Katana", "Knife", "M249",
            "M4 Carbine", "Mac-10", "Machete", "MP5", "Para Ordnance 1911",
            "Remington 870", "Velshot Y4K", "SIG SG 553", "Mer & Ker",
            "Flamethrower", "Weapon", "Gun", "Pistol", "Rifle", "Shotgun",
            "Revolver", "SMG", "Sniper", "Firearm", "Crossbow",
        },
        Ammo = {
            "Heavy Ammo", "Light Ammo", "Medium Ammo", "Shotgun Ammo", "Ammo",
            "Ammunition", "Bullet", "Bullets", "Cartridge", "Shell", "Magazine", "Mag",
        },
        Armor = {
            "Assault Helmet", "Combat Helmet", "Heavy Vest", "Helmet",
            "Plate Carrier", "Tactical Vest", "Armor", "Armour", "Vest",
            "Kevlar", "Chestplate",
        },
        Hazmat = {
            "Level A Hazmat Suit", "Level B Hazmat Suit", "Level C Hazmat Suit",
            "Full Chemical Protective Suit", "Chemical Protection Suit",
            "Chemical Protective Suit", "Biohazard Protective Suit",
            "Radiation Protection Suit", "Decontamination Suit",
            "Hazmat Protective Suit", "Hazmat Suit", "Hazmat Coverall",
            "Biohazard Suit", "Radiation Suit", "NBC Suit", "CBRN Suit",
            "Gas Protection Suit", "Gas Suit", "Protective Coverall",
            "Chemical Suit", "Containment Suit", "Hazmat Gear", "Hazmat",
        },
        Shields = {
            -- Specific variants are listed before the generic Shield alias.
            "Police Riot Shield", "SWAT Riot Shield", "Heavy Riot Shield",
            "Riot Shield", "Riot Shields", "RiotShield", "Riot_Shield",
            "Ballistic Riot Shield", "Ballistic Shield", "Ballistic Shields",
            "Portable Ballistic Shield", "Tactical Ballistic Shield",
            "Tactical Shield", "Tactical Shields", "Combat Shield",
            "Heavy Shield", "Police Shield", "SWAT Shield", "Security Shield",
            "Portable Shield", "Tower Shield", "Bulletproof Shield",
            "Protective Shield", "Defensive Shield", "Guard Shield",
            "Shield Tool", "Shield Item", "Shields", "Shield",
        },
        -- One Backpacks toggle; size stays visible in the detected label.
        -- Put specific sizes before the generic Backpack alias.
        Backpacks = {
            "Large Military Backpack", "Large Tactical Backpack", "Large Backpack",
            "Backpack Large", "Backpack - Large", "Large Pack", "Large Rucksack",
            "Large Hiking Backpack", "Large Expedition Backpack", "Large Capacity Backpack",
            "Medium Military Backpack", "Medium Tactical Backpack", "Medium Backpack",
            "Backpack Medium", "Backpack - Medium", "Medium Pack", "Medium Rucksack",
            "Medium Hiking Backpack", "Standard Backpack", "Regular Backpack",
            "Small Military Backpack", "Small Tactical Backpack", "Small Backpack",
            "Backpack Small", "Backpack - Small", "Small Pack", "Small Rucksack",
            "Mini Backpack", "Compact Backpack", "Daypack",
            "Backpack", "Backpacks", "Rucksack", "Knapsack", "Pack",
        },
        Terminals = {
            "Private Server Admin Terminal", "Admin Terminal", "Administrative Terminal",
            "Control Terminal", "Security Terminal", "Computer Terminal",
            "Command Terminal", "Operations Terminal", "Maintenance Terminal",
            "Network Terminal", "Data Terminal", "Access Terminal",
            "Terminal Console", "Terminal Station",
        },
        ["Old PCs"] = {
            "Old Desktop Computer", "Old Desktop PC", "Old Computer",
            "Old PC Workstation", "Old PC", "OldPC", "Legacy Computer",
            "Legacy PC", "Vintage Computer", "CRT Computer", "CRT PC",
            "Old Workstation", "Desktop Computer (Old)",
        },
        Drinks = {
            "Bottomless Canteen", "Coffee", "Milk", "Soda", "Water", "Drink",
            "Juice", "Cola", "Energy Drink",
        },
        Food = {
            "Apple", "Bread", "Cake", "Energy Bar", "Mysterious Nugget",
            "Orange", "Potato", "Food", "Ration", "Meal", "Meat",
            "Canned Food", "Beans", "Snack", "Sandwich", "Hot Dog",
        },
        Medical = {
            "Adrenaline Injector", "Adrenaline", "Bandage", "Bandages", "Medkit", "Syringe", "Medical", "Medicine",
            "First Aid", "Gauze", "Painkiller", "Antibiotic",
        },
        -- MycoStim is a dedicated target requested for this game's scanner.
        -- The class reference mentions it in Host/Symbiosis' effect; the item
        -- variants below are matching aliases, not a claim that the PDF lists them.
        MycoStim = {
            "MycoStim", "Myco Stim", "Myco-Stim", "MycoStim Vial",
            "MycoStim Capsule", "MycoStim Canister", "MycoStim Injector",
            "MycoStim Dose", "MycoStim Sample", "Myco Stimulator",
        },
        Resources = {
            -- Crafting materials from the supplied CRAFT reference.
            "Scrap Metal", "Scrap", "Nails", "Gunpowder", "Electronic Wire",
            "Light Bulb", "Glass Bottle", "Fuel Can", "Fuel Canister",
            "Wood Planks", "Wood Plank", "Planks", "Circuit Board", "Battery",
            "Barbed Wire", "Cart Axle", "Cart Handle", "Cart Wheel",
            "Fungal Sample", "Glowstick", "Spray Can", "Stick", "Supplies Caller",
            "Supply Box", "Component", "Fuel", "Wire", "Wood", "Metal", "Cloth",
        },
        Upgrades = {
            "Entity Detector", "Field Camera", "Handheld Radio", "Holo Sight",
            "Laser Sight", "Silencer", "Whistle", "Attachment", "Suppressor",
            "Scope", "Grip", "Modification",
        },
        Flames = {"Flame", "Fire", "Flames", "Burning", "Blaze", "Inferno"},
        -- Furniture is reserved for actual storage and furnishing props.
        -- Traps, barricades and pallets remain independent ESP categories.
        Furniture = {
            "Wooden Wardrobe", "Metal Wardrobe", "Clothing Wardrobe",
            "Wardrobe", "Wardrobes", "Double Wardrobe", "Open Wardrobe",
            "Closet", "Closets", "Storage Closet", "Utility Closet", "Clothes Closet",
            "Linen Closet", "Locker", "Lockers", "Storage Locker", "Supply Locker",
            "School Locker", "Metal Locker", "Dresser", "Chest of Drawers",
            "Drawer Unit", "Drawer", "Drawers", "Filing Drawer", "Desk Drawer",
            "Bookshelf", "Bookshelves", "Bookcase", "Bookcases", "Shelf", "Shelves",
            "Shelving Unit", "Storage Rack", "Wooden Rack", "Metal Rack",
            "Shoe Rack", "Garment Rack", "Coat Rack", "Hutch", "Armoire",
            "Cupboard", "Storage Unit", "Storage Chest", "Storage Trunk", "Trunk",
            "Footlocker", "Nightstand", "Bedside Table", "Vanity", "Side Table",
            "End Table", "Display Shelf", "Wall Shelf", "Pantry Shelf",
        },
        Beartraps = {
            "Beartrap", "Bear Trap", "Beartraps", "Bear Traps", "Trap",
            "Ground Trap", "Snap Trap", "Steel Trap", "Animal Trap", "Jaw Trap",
            "Snare", "Trip Trap", "Tripwire Trap",
        },
        Barricades = {
            "Barricade", "Barricades", "Blockade", "Barrier", "Wooden Barricade",
            "Metal Barricade", "Portable Barricade", "Deployable Barrier",
            "Road Barrier", "Defense Barrier", "Defensive Barricade",
        },
        Pallets = {
            "Pallet", "Pallets", "Wooden Pallet", "Pallet Stack",
            "Stacked Pallets", "Cargo Pallet", "Supply Pallet", "Wooden Cargo Pallet",
        },
        -- Ventilation structures have their own switch and are never routed to Unknown.
        Vents = {
            "Ventilation Shaft", "Ventilation Duct", "Ventilation Grille",
            "Air Conditioning Vent", "HVAC Vent", "Exhaust Vent", "Return Vent",
            "Ceiling Vent", "Floor Vent", "Wall Vent", "Air Intake Vent",
            "Air Outlet Vent", "Air Vent", "Air Vents", "Vent Grille",
            "Vent Cover", "Vent Hatch", "Vent Shaft", "Vent Duct",
            "Vent", "Vents", "Ductwork", "Air Duct", "Duct", "Ducts",
            "Ventilation",
        },
        Unknown = {},
    }

    local ItemOrder = {
        "Weapons", "Ammo", "Armor", "Hazmat", "Shields", "Backpacks", "Terminals", "Old PCs", "Drinks", "Food", "Medical", "MycoStim",
        "Resources", "Upgrades", "Flames", "Furniture", "Beartraps", "Barricades", "Pallets", "Vents", "Unknown",
    }
    local ItemCategoryLookup = {}
    local ItemCategoryEnabledCount = 0
    for _, categoryName in ipairs(ItemOrder) do
        ItemCategoryLookup[categoryName] = true
        if State.Categories[categoryName] then
            ItemCategoryEnabledCount += 1
        end
    end

    -- Index aliases by first token so each candidate name only checks a small
    -- subset of the item database instead of comparing against every alias.
    local ItemAliasIndex = {}
    for categoryRank, categoryName in ipairs(ItemOrder) do
        for aliasRank, alias in ipairs(ItemAliases[categoryName]) do
            local normalized = string.lower(alias)
        normalized = normalized:gsub("(%a)(%d)", "%1 %2")
        normalized = normalized:gsub("(%d)(%a)", "%1 %2")
        normalized = normalized:gsub("[^%w]+", " ")
            local firstToken = normalized:match("^%s*([%w]+)")
            if firstToken then
                ItemAliasIndex[firstToken] = ItemAliasIndex[firstToken] or {}
                table.insert(ItemAliasIndex[firstToken], {
                    Category = categoryName,
                    Alias = alias,
                    CategoryRank = categoryRank,
                    AliasRank = aliasRank,
                })
            end
        end
    end

    --==========================================================
    -- TAGS AND ATTRIBUTES
    --==========================================================

    local TagMap = {
        ESP_Creature = "Creatures",
        DevESP_Creature = "Creatures",
        Creature = "Creatures",
        Monster = "Creatures",
        Enemy = "Creatures",
        ESP_Entity = "Creatures",
        ESP_Monster = "Creatures",
        ESP_NPC = "Creatures",
        DevESP_Enemy = "Creatures",
        ESP_Weapon = "Weapons",
        ESP_Ammo = "Ammo",
        ESP_Ammunition = "Ammo",
        ESP_Armor = "Armor",
        ESP_Hazmat = "Hazmat",
        ESP_HazmatSuit = "Hazmat",
        ESP_ChemicalSuit = "Hazmat",
        ESP_BiohazardSuit = "Hazmat",
        ESP_RadiationSuit = "Hazmat",
        ESP_NBCSuit = "Hazmat",
        ESP_CBRNSuit = "Hazmat",
        DevESP_Hazmat = "Hazmat",
        DevESP_HazmatSuit = "Hazmat",
        DevESP_ChemicalSuit = "Hazmat",
        HazmatSuit = "Hazmat",
        ChemicalSuit = "Hazmat",
        ESP_Shield = "Shields",
        ESP_Shields = "Shields",
        ESP_Backpack = "Backpacks",
        ESP_Backpacks = "Backpacks",
        ESP_SmallBackpack = "Backpacks",
        ESP_MediumBackpack = "Backpacks",
        ESP_LargeBackpack = "Backpacks",
        ESP_Backpack_Small = "Backpacks",
        ESP_Backpack_Medium = "Backpacks",
        ESP_Backpack_Large = "Backpacks",
        DevESP_Backpack = "Backpacks",
        DevESP_SmallBackpack = "Backpacks",
        DevESP_MediumBackpack = "Backpacks",
        DevESP_LargeBackpack = "Backpacks",
        Backpack = "Backpacks",
        Backpacks = "Backpacks",
        ESP_Terminal = "Terminals",
        ESP_Terminals = "Terminals",
        ESP_AdminTerminal = "Terminals",
        ESP_ControlTerminal = "Terminals",
        ESP_SecurityTerminal = "Terminals",
        DevESP_Terminal = "Terminals",
        Terminal = "Terminals",
        Terminals = "Terminals",
        ESP_OldPC = "Old PCs",
        ESP_OldPCs = "Old PCs",
        ESP_OldComputer = "Old PCs",
        ESP_LegacyPC = "Old PCs",
        DevESP_OldPC = "Old PCs",
        OldPC = "Old PCs",
        OldPCs = "Old PCs",
        OldComputer = "Old PCs",
        LegacyComputer = "Old PCs",
        SmallBackpack = "Backpacks",
        MediumBackpack = "Backpacks",
        LargeBackpack = "Backpacks",
        ESP_RiotShield = "Shields",
        ESP_PoliceRiotShield = "Shields",
        ESP_SWATRiotShield = "Shields",
        ESP_BallisticShield = "Shields",
        ESP_TacticalShield = "Shields",
        ESP_PoliceShield = "Shields",
        ESP_SWATShield = "Shields",
        ESP_ProtectiveShield = "Shields",
        ESP_DefensiveShield = "Shields",
        ESP_PortableShield = "Shields",
        ESP_TowerShield = "Shields",
        DevESP_Shield = "Shields",
        DevESP_RiotShield = "Shields",
        DevESP_BallisticShield = "Shields",
        DevESP_TacticalShield = "Shields",
        DevESP_PoliceShield = "Shields",
        DevESP_SWATShield = "Shields",
        Shield = "Shields",
        RiotShield = "Shields",
        Riot_Shield = "Shields",
        BallisticShield = "Shields",
        TacticalShield = "Shields",
        ESP_Wardrobe = "Furniture",
        ESP_Closet = "Furniture",
        ESP_Locker = "Furniture",
        ESP_Dresser = "Furniture",
        ESP_Drawer = "Furniture",
        ESP_Bookshelf = "Furniture",
        ESP_Bookcase = "Furniture",
        ESP_StorageRack = "Furniture",
        ESP_StorageCloset = "Furniture",
        ESP_StorageLocker = "Furniture",
        ESP_GarmentRack = "Furniture",
        ESP_ShoeRack = "Furniture",
        ESP_Armoire = "Furniture",
        ESP_Cupboard = "Furniture",
        DevESP_Wardrobe = "Furniture",
        DevESP_Closet = "Furniture",
        DevESP_Locker = "Furniture",
        DevESP_Dresser = "Furniture",
        DevESP_Bookshelf = "Furniture",
        ESP_Drink = "Drinks",
        ESP_Food = "Food",
        ESP_Medical = "Medical",
        ESP_MycoStim = "MycoStim",
        ESP_MycoStimItem = "MycoStim",
        DevESP_MycoStim = "MycoStim",
        MycoStim = "MycoStim",
        MycoStimItem = "MycoStim",
        ESP_Resource = "Resources",
        ESP_Upgrade = "Upgrades",
        ESP_Flame = "Flames",
        ESP_Beartrap = "Beartraps",
        ESP_BearTrap = "Beartraps",
        ESP_Beartraps = "Beartraps",
        ESP_Bear_Trap = "Beartraps",
        ESP_Trap = "Beartraps",
        ESP_GroundTrap = "Beartraps",
        ESP_SnapTrap = "Beartraps",
        ESP_TripwireTrap = "Beartraps",
        ESP_Snare = "Beartraps",
        DevESP_Beartrap = "Beartraps",
        DevESP_BearTrap = "Beartraps",
        DevESP_Beartraps = "Beartraps",
        DevESP_Trap = "Beartraps",
        Beartrap = "Beartraps",
        BearTrap = "Beartraps",
        Trap = "Beartraps",
        ESP_Barricade = "Barricades",
        ESP_Barricades = "Barricades",
        ESP_WoodenBarricade = "Barricades",
        ESP_MetalBarricade = "Barricades",
        ESP_Barrier = "Barricades",
        ESP_Blockade = "Barricades",
        ESP_DeployableBarrier = "Barricades",
        DevESP_Barricade = "Barricades",
        DevESP_Barricades = "Barricades",
        DevESP_Barrier = "Barricades",
        Barricade = "Barricades",
        Barrier = "Barricades",
        Blockade = "Barricades",
        ESP_Pallet = "Pallets",
        ESP_Pallets = "Pallets",
        ESP_WoodenPallet = "Pallets",
        ESP_CargoPallet = "Pallets",
        ESP_PalletStack = "Pallets",
        DevESP_Pallet = "Pallets",
        DevESP_Pallets = "Pallets",
        Pallet = "Pallets",
        Pallets = "Pallets",
        ESP_Vent = "Vents",
        ESP_Vents = "Vents",
        ESP_AirVent = "Vents",
        ESP_Ventilation = "Vents",
        ESP_VentShaft = "Vents",
        ESP_VentDuct = "Vents",
        DevESP_Vent = "Vents",
        DevESP_Vents = "Vents",
        Vent = "Vents",
        Vents = "Vents",
        AirVent = "Vents",
        Ventilation = "Vents",
        ESP_Furniture = "Furniture",
        DevESP_Furniture = "Furniture",
        Furniture = "Furniture",
        Wardrobe = "Furniture",
        Closet = "Furniture",
        Locker = "Furniture",
        ESP_Unknown = "Unknown",
        ESP_UnknownObject = "Unknown",
        DevESP_Unknown = "Unknown",
        -- World-object tags map to their own category; Quick Groups only affect toggles.
        ESP_Location = "Locations",
        DevESP_Location = "Locations",
        ESP_Area = "Locations",
        DevESP_Area = "Locations",
        ESP_Zone = "Locations",
        DevESP_Zone = "Locations",
        LocationAnchor = "Locations",
        AreaMarker = "Locations",
        ZoneMarker = "Locations",
    }

    local CategoryAttributes = {
        ScannerType = true, ESPType = true, Category = true, ItemType = true,
        ObjectType = true, EntityType = true, CreatureType = true, NPCType = true,
        ShieldType = true, DefenseType = true, HazmatType = true, SuitType = true,
        ProtectionType = true, ProtectiveEquipmentType = true,
        FurnitureType = true, StorageType = true, TrapType = true,
        BarricadeType = true, PalletType = true, PropType = true,
        VentType = true, VentilationType = true, AirVentType = true, DuctType = true,
        MycoStimType = true, StimType = true,
        BackpackType = true, TerminalType = true, ComputerType = true, DeviceType = true,
        OldPCType = true,
    }
    local CategoryAttributeOrder = {
        "ScannerType", "ESPType", "Category", "ItemType",
        "ObjectType", "EntityType", "CreatureType", "NPCType",
        "ShieldType", "DefenseType", "HazmatType", "SuitType", "ProtectionType",
        "ProtectiveEquipmentType", "FurnitureType", "StorageType", "TrapType", "BarricadeType", "PalletType", "PropType",
        "VentType", "VentilationType", "AirVentType", "DuctType", "MycoStimType", "StimType", "BackpackType",
        "TerminalType", "ComputerType", "DeviceType", "OldPCType",
    }

    local AttributeCategoryMap = {
        creature = "Creatures", creatures = "Creatures", monster = "Creatures",
        enemy = "Creatures", npc = "Creatures",
        weapon = "Weapons", weapons = "Weapons", gun = "Weapons", firearm = "Weapons",
        ammo = "Ammo", ammunition = "Ammo",
        armor = "Armor", armour = "Armor",
        hazmat = "Hazmat", hazmatsuit = "Hazmat", hazmatgear = "Hazmat",
        hazmatprotectivesuit = "Hazmat", chemicalprotectionsuit = "Hazmat",
        chemicalsuit = "Hazmat", chemicalprotectivesuit = "Hazmat",
        biohazardsuit = "Hazmat", biohazardprotectivesuit = "Hazmat",
        radiationsuit = "Hazmat", radiationprotectionsuit = "Hazmat",
        nbcsuit = "Hazmat", cbrnsuit = "Hazmat", gassuit = "Hazmat",
        gasprotectionsuit = "Hazmat", decontaminationsuit = "Hazmat",
        protectivesuit = "Hazmat", protectivecoverall = "Hazmat",
        levelahazmatsuit = "Hazmat", levelbhazmatsuit = "Hazmat",
        levelchazmatsuit = "Hazmat", containmentsuit = "Hazmat",
        shield = "Shields", shields = "Shields", riotshield = "Shields",
        backpack = "Backpacks", backpacks = "Backpacks",
        terminal = "Terminals", terminals = "Terminals",
        adminterminal = "Terminals", admterminal = "Terminals",
        computerterminal = "Terminals", controlterminal = "Terminals",
        securityterminal = "Terminals", dataterminal = "Terminals",
        oldpc = "Old PCs", oldpcs = "Old PCs", oldpctype = "Old PCs", oldcomputer = "Old PCs",
        legacycomputer = "Old PCs", legacypc = "Old PCs", oldworkstation = "Old PCs",
        smallbackpack = "Backpacks", mediumbackpack = "Backpacks",
        largebackpack = "Backpacks", smallpack = "Backpacks",
        mediumpack = "Backpacks", largepack = "Backpacks",
        rucksack = "Backpacks", knapsack = "Backpacks",
        ballisticshield = "Shields", tacticalshield = "Shields",
        policeshield = "Shields", combatshield = "Shields",
        swatshield = "Shields", swatriotshield = "Shields",
        policeriotshield = "Shields", heavyriotshield = "Shields",
        securityshield = "Shields", protectiveshield = "Shields",
        defensiveshield = "Shields", guardshield = "Shields",
        towershield = "Shields", portableshield = "Shields",
        bulletproofshield = "Shields", heavyshield = "Shields",
        drink = "Drinks", drinks = "Drinks", food = "Food",
        medical = "Medical", medicine = "Medical",
        mycostim = "MycoStim", mycostimitem = "MycoStim", mycostimtype = "MycoStim",
        mystim = "MycoStim", mycostimvial = "MycoStim", mycostimcapsule = "MycoStim",
        symbiosisstim = "MycoStim", fungalstimulant = "MycoStim",
        resource = "Resources", resources = "Resources",
        upgrade = "Upgrades", upgrades = "Upgrades",
        flame = "Flames", flames = "Flames", fire = "Flames",
        beartrap = "Beartraps", beartraps = "Beartraps", beartrapsitem = "Beartraps",
        trap = "Beartraps", groundtrap = "Beartraps", snare = "Beartraps",
        snaptrap = "Beartraps", steeltrap = "Beartraps", animaltrap = "Beartraps",
        triptrap = "Beartraps", tripwiretrap = "Beartraps",
        barricade = "Barricades", barricades = "Barricades", blockade = "Barricades",
        barrier = "Barricades", woodenbarricade = "Barricades", metalbarricade = "Barricades",
        portablebarricade = "Barricades", deployablebarrier = "Barricades", roadbarrier = "Barricades",
        furniture = "Furniture", wardrobe = "Furniture", closet = "Furniture",
        locker = "Furniture", storagefurniture = "Furniture", dresser = "Furniture",
        drawer = "Furniture", bookshelf = "Furniture", bookcase = "Furniture",
        cupboard = "Furniture", storagerack = "Furniture", storageunit = "Furniture",
        armoire = "Furniture", hutch = "Furniture", coatrack = "Furniture",
        shoerack = "Furniture", garmentrack = "Furniture", nightstand = "Furniture",
        bedsidetable = "Furniture", vanity = "Furniture", storagetrunk = "Furniture",
        footlocker = "Furniture", wardrobes = "Furniture", closets = "Furniture",
        lockers = "Furniture", drawers = "Furniture", bookshelves = "Furniture",
        bookcases = "Furniture", shelves = "Furniture", shelvingunit = "Furniture",
        metalrack = "Furniture", woodenrack = "Furniture", endtable = "Furniture",
        sidetable = "Furniture",
        unknown = "Unknown", unknownobject = "Unknown", unidentified = "Unknown",
        pallet = "Pallets", pallets = "Pallets",
        woodenpallet = "Pallets", cargopallet = "Pallets", palletstack = "Pallets",
        stackedpallets = "Pallets", supplypallet = "Pallets", woodencargopallet = "Pallets",
        vent = "Vents", vents = "Vents", airvent = "Vents", airvents = "Vents",
        ventgrille = "Vents", ventcover = "Vents", venthatch = "Vents",
        ventshaft = "Vents", ventduct = "Vents", ventilation = "Vents",
        ventilationshaft = "Vents", ventilationduct = "Vents", ventilationgrille = "Vents",
        hvacvent = "Vents", airconditioningvent = "Vents", exhaustvent = "Vents",
        returnvent = "Vents", airintakevent = "Vents", airoutletvent = "Vents",
        duct = "Vents", ducts = "Vents", airduct = "Vents", ductwork = "Vents",
        location = "Locations", locations = "Locations",
    }

    -- These values may live on the Model, a nested Folder, a Humanoid,
    -- an AnimationController, or a pickup's metadata object.
    local DisplayAttributes = {
        "DisplayName", "EntityName", "CreatureName", "EntityType", "ItemName",
        "LocationName", "AreaName", "ZoneName", "RegionName", "NPCType", "CreatureType", "EnemyType",
        "ScannerType", "ESPType", "Category", "ItemType", "ObjectType",
        "ShieldType", "DefenseType", "HazmatType", "SuitType", "ProtectionType",
        "ProtectiveEquipmentType", "FurnitureType", "StorageType", "TrapType", "BarricadeType", "PalletType", "PropType",
        "TerminalType", "ComputerType", "DeviceType", "OldPCType", "ComputerName", "TerminalName",
        "ShieldName", "HazmatName", "SuitName", "FurnitureName", "StorageName",
        "TrapName", "BarricadeName", "PalletName", "PropName",
        "VentType", "VentilationType", "AirVentType", "DuctType",
        "VentName", "VentilationName", "DuctName",
        "MycoStimName", "StimName",
        "BackpackType", "BackpackName", "BackpackSize", "PackSize",
        "CapacityTier", "SizeClass",
        "MonsterType", "MobType", "NPCName", "EnemyName", "MonsterName",
        "MobName", "CharacterName", "UnitName", "Archetype", "Variant",
        "ObjectName", "TypeName", "Entity", "Type",
    }

    local BooleanCreatureAttributes = {
        "IsNPC", "NPC", "IsEnemy", "IsHostile", "Hostile",
        "IsCreature", "IsMonster", "IsEntity", "IsMob",
        "IsEnemyNPC", "IsHostileNPC",
    }
    local BooleanCreatureAttributeLookup = {}
    for _, name in ipairs(BooleanCreatureAttributes) do
        BooleanCreatureAttributeLookup[name] = true
    end
    local BooleanHazmatAttributes = {
        "IsHazmatSuit", "IsHazmat", "HasHazmatSuit",
        "IsChemicalSuit", "IsBiohazardSuit", "IsRadiationSuit",
    }
    local BooleanHazmatAttributeLookup = {}
    for _, name in ipairs(BooleanHazmatAttributes) do
        BooleanHazmatAttributeLookup[name] = true
    end
    local BooleanMycoStimAttributes = {
        "IsMycoStim", "IsMycoStimItem", "HasMycoStim",
        "IsSymbiosisStim", "IsFungalStimulant",
    }
    local BooleanMycoStimAttributeLookup = {}
    for _, name in ipairs(BooleanMycoStimAttributes) do
        BooleanMycoStimAttributeLookup[name] = true
    end
    local BooleanWorldPropAttributeMap = {
        IsBeartrap = "Beartraps",
        IsBearTrap = "Beartraps",
        IsTrap = "Beartraps",
        IsSnare = "Beartraps",
        IsBarricade = "Barricades",
        IsBarrier = "Barricades",
        IsBlockade = "Barricades",
        IsPallet = "Pallets",
        IsPalletStack = "Pallets",
        IsVent = "Vents",
        IsVentObject = "Vents",
        IsAirVent = "Vents",
        IsVentilation = "Vents",
        IsVentShaft = "Vents",
        IsDuct = "Vents",
    }
    local DisplayAttributeLookup = {}
    for _, name in ipairs(DisplayAttributes) do
        DisplayAttributeLookup[name] = true
    end

    local RelevantAttributeLookup = {}
    for _, name in ipairs(DisplayAttributes) do
        RelevantAttributeLookup[name] = true
    end
    for _, name in ipairs(CategoryAttributeOrder) do
        RelevantAttributeLookup[name] = true
    end
    for _, name in ipairs(BooleanCreatureAttributes) do
        RelevantAttributeLookup[name] = true
    end
    for _, name in ipairs(BooleanHazmatAttributes) do
        RelevantAttributeLookup[name] = true
    end
    for _, name in ipairs(BooleanMycoStimAttributes) do
        RelevantAttributeLookup[name] = true
    end
    for name in pairs(BooleanWorldPropAttributeMap) do
        RelevantAttributeLookup[name] = true
    end
    RelevantAttributeLookup.IsLocation = true
    RelevantAttributeLookup.IsArea = true
    RelevantAttributeLookup.IsZone = true
    RelevantAttributeLookup.LocationAnchor = true
    RelevantAttributeLookup.IsPickup = true
    RelevantAttributeLookup.IsCollectible = true
    RelevantAttributeLookup.IsInteractable = true
    RelevantAttributeLookup.UnknownObject = true
    RelevantAttributeLookup.ScannerUnknown = true
    RelevantAttributeLookup.ESPExclude = true
    RelevantAttributeLookup.DevESP_Exclude = true
    RelevantAttributeLookup.IgnoreESP = true

    --==========================================================
    -- EXCLUSIONS
    --==========================================================

    local FilteredWorldPropLookup = {}
    local RecognizedWorldPropCategoryLookup = {}

    local function NormalizeWorldPropKey(value)
        local key = string.lower(tostring(value or "")):gsub("[^%w]+", " "):gsub("%s+", " ")
        return key:gsub("^%s+", ""):gsub("%s+$", "")
    end

    for _, name in ipairs({
        "Metal Door", "White Wooden Door", "Dark Blue Couch", "Blue Couch",
        "Table", "Wooden Pallet", "Hutch", "Black Lounge Chair", "Crate",
        "Wooden Wardrobe", "Wooden Side Table", "Metal Wardrobe", "Blue Lounge Chair",
        "Wooden Rack", "Lockers", "Vault", "Lamp", "Corrugated Roof", "H-Beam",
        "Floodlight", "Wardrobe", "Closet", "Storage Closet", "Utility Closet",
        "Locker", "Storage Locker", "Supply Locker", "Dresser", "Drawer",
        "Bookshelf", "Bookcase", "Shelf", "Shelving Unit", "Storage Rack",
        "Armoire", "Cupboard", "Coat Rack", "Storage Unit", "Storage Chest",
        "Shoe Rack", "Garment Rack", "Nightstand", "Bedside Table", "Vanity",
        "Storage Trunk", "Footlocker", "Trunk", "Side Table", "End Table",
        "Beartrap", "Bear Trap", "Barricade", "Wooden Barricade", "Metal Barricade",
        "Pallet", "Pallet Stack", "Wooden Pallet",
    }) do
        FilteredWorldPropLookup[NormalizeWorldPropKey(name)] = true
    end

    -- All recognized world props are filtered as map geometry unless their own
    -- independent category is enabled. This avoids IgnoreFurniture accidentally
    -- suppressing traps, barricades, pallets or ventilation targets.
    for _, categoryName in ipairs({"Furniture", "Beartraps", "Barricades", "Pallets", "Vents"}) do
        for _, alias in ipairs(ItemAliases[categoryName] or {}) do
            local key = NormalizeWorldPropKey(alias)
            if key ~= "" then
                FilteredWorldPropLookup[key] = true
                RecognizedWorldPropCategoryLookup[key] = categoryName
            end
        end
    end

    local GeometryLookup = {
        wall = true, walls = true, floor = true, floors = true,
        ceiling = true, ceilings = true, door = true, doors = true,
        window = true, windows = true,
        stair = true, stairs = true, staircase = true,
    }

    local DummyLookup = {
        ["dummy"] = true, ["mannequin"] = true, ["test rig"] = true,
        ["testrig"] = true, ["r6 rig"] = true, ["r15 rig"] = true,
        ["display rig"] = true, ["animation rig"] = true,
        ["player dummy"] = true, ["starter character"] = true,
        ["startercharacter"] = true,
    }

    --==========================================================
    -- CONNECTIONS
    --==========================================================

    local function Connect(signal, callback)
        if Engine.Stopped then
            return nil
        end
        local connection = signal:Connect(callback)
        table.insert(Engine.Connections, connection)
        return connection
    end

    local function ConnectWatched(instance, signal, callback)
        if Engine.Stopped or not instance then
            return nil
        end
        local connection = signal:Connect(callback)
        local list = Engine.WatchConnections[instance]
        if not list then
            list = {}
            Engine.WatchConnections[instance] = list
        end
        table.insert(list, connection)
        return connection
    end

    local function DisconnectWatched(instance)
        local list = Engine.WatchConnections[instance]
        if list then
            for _, connection in ipairs(list) do
                pcall(function()
                    connection:Disconnect()
                end)
            end
            Engine.WatchConnections[instance] = nil
        end
        Engine.Watched[instance] = nil
    end

    --==========================================================
    -- NAME HELPERS
    --==========================================================

    local function Normalize(value)
        local text = tostring(value or "")
        text = text:gsub("(%l)(%u)", "%1 %2")
        text = text:gsub("(%a)(%d)", "%1 %2")
        text = text:gsub("(%d)(%a)", "%1 %2")
        text = string.lower(text)
        text = text:gsub("[^%w]+", " ")
        text = text:gsub("%s+", " ")
        text = text:gsub("^%s+", "")
        text = text:gsub("%s+$", "")
        return text
    end

    local GenericScannerNames = {
        part = true, meshpart = true, union = true, unionoperation = true,
        animationcontroller = true, humanoid = true, attachment = true,
        handle = true, weld = true, weldconstraint = true, motor6d = true,
        model = true, folder = true, workspace = true, script = true,
        localscript = true, modulescript = true,
    }

    local function IsGenericScannerName(value)
        local normalized = Normalize(value)
        local compact = normalized:gsub("%s+", "")
        if normalized == "" or GenericScannerNames[compact] then
            return true
        end
        if normalized:match("^part%s+[%w]+$")
            or normalized:match("^meshpart%s*%d*$")
            or normalized:match("^union%s*%d*$") then
            return true
        end
        return false
    end

    local LocationLookup = {}
    local LocationCanonicalByKey = {}
    for _, locationName in ipairs(Locations) do
        local key = Normalize(locationName)
        LocationLookup[key] = true
        LocationCanonicalByKey[key] = locationName
    end

    -- Map naming differs between map builds; aliases keep the display stable.
    local LocationAliases = {
        ["industrial area"] = "Industrial Zone",
        ["industrial zone entrance"] = "Industrial Zone",
        ["concrete area"] = "Concrete Zone",
        ["concrete zone entrance"] = "Concrete Zone",
        ["crooked pillars room"] = "Crooked Pillar Room",
        ["inside house"] = "House Inside",
        ["house interior"] = "House Inside",
        ["small pillar room"] = "Small Pillars",
        ["sparta hole room"] = "Sparta Hole",
        ["stairwell"] = "Staircase",
        ["stop hole room"] = "Stop Hole",
        ["black pillars"] = "The Black Pillars",
        ["window room"] = "Windowed Room",
        ["parking"] = "Parking Lot",
        ["central area"] = "The Middle",
        ["middle room"] = "The Middle",
        ["ramp"] = "Ramps",
    }
    for alias, canonical in pairs(LocationAliases) do
        local key = Normalize(alias)
        LocationLookup[key] = true
        LocationCanonicalByKey[key] = canonical
    end

    local LocationTags = {
        DevESP_Location = true, ESP_Location = true,
        DevESP_Area = true, ESP_Area = true,
        DevESP_Zone = true, ESP_Zone = true,
        LocationAnchor = true, AreaMarker = true, ZoneMarker = true,
    }

    local LocationNameAttributes = {
        "LocationName", "AreaName", "ZoneName", "RegionName",
    }

    local function NameMatches(actual, alias)
        local name = Normalize(actual)
        local wanted = Normalize(alias)
        if name == "" or wanted == "" then
            return false
        end

        -- Whole-phrase matching avoids hits such as "mag" inside unrelated words.
        local paddedName = " " .. name .. " "
        local paddedWanted = " " .. wanted .. " "
        if string.find(paddedName, paddedWanted, 1, true) then
            return true
        end

        -- Handle compact variants such as E06 versus E-06.
        local compactName = name:gsub("%s+", "")
        local compactWanted = wanted:gsub("%s+", "")
        if compactName == compactWanted then
            return true
        end

        -- Roblox may append numeric clone/instance suffixes (for example Worker2).
        if compactName:sub(1, #compactWanted) == compactWanted then
            local suffix = compactName:sub(#compactWanted + 1)
            if suffix ~= "" and suffix:match("^%d+$") then
                return true
            end
        end

        return false
    end

    -- Approved classification memory is session-scoped. It stores only
    -- exact normalized names, never broad substring rules, to avoid creating
    -- accidental category matches across unrelated objects.
    local ClassificationMemory = shared.UnfoundCrimsonClassificationMemory
    if type(ClassificationMemory) ~= "table" then
        ClassificationMemory = {}
        shared.UnfoundCrimsonClassificationMemory = ClassificationMemory
    end
    local ClassificationMemoryLookup = {}
    local MAX_CLASSIFICATION_MEMORY = 200

    local function RefreshClassificationMemory()
        table.clear(ClassificationMemoryLookup)
        local count = 0
        for normalizedName, record in pairs(ClassificationMemory) do
            if type(normalizedName) == "string" and type(record) == "table"
                and type(record.Category) == "string"
                and (record.Category == "Creatures" or (ItemCategoryLookup[record.Category] and record.Category ~= "Unknown")) then
                local key = Normalize(normalizedName)
                if key ~= "" then
                    ClassificationMemoryLookup[key] = record
                    count += 1
                end
            end
        end
        return count
    end

    RefreshClassificationMemory()

    local function GetMemoryMatch(candidates, candidateOwners)
        for index, candidate in ipairs(candidates) do
            local key = Normalize(candidate)
            local record = ClassificationMemoryLookup[key]
            if record then
                return record, candidateOwners and candidateOwners[index] or nil, candidate
            end
        end
        return nil, nil, nil
    end

    local function GetAncestors(instance)
        local list = {}
        local cursor = instance
        local depth = 0
        while cursor and cursor ~= Workspace and depth < 15 do
            table.insert(list, cursor)
            cursor = cursor.Parent
            depth += 1
        end
        return list
    end

    local function FindNearestModel(instance)
        local cursor = instance
        while cursor and cursor ~= Workspace do
            if cursor:IsA("Model") then
                return cursor
            end
            cursor = cursor.Parent
        end
        return nil
    end

    local function FindNearestTool(instance)
        local cursor = instance
        while cursor and cursor ~= Workspace do
            if cursor:IsA("Tool") then
                return cursor
            end
            cursor = cursor.Parent
        end
        return nil
    end

    local function IsSupportedNameNode(node, source)
        return node == source
            or node:IsA("Model")
            or node:IsA("Tool")
    end

    -- Name candidates are read repeatedly during re-evaluation and visual
    -- repair. Cache the ancestor/attribute snapshot and invalidate it when a
    -- watched node changes. Weak-key dependency sets avoid retaining streamed
    -- instances after they leave Workspace.
    local function ClearNameCandidateRecord(candidateInstance)
        local record = Engine.NameCandidateCache[candidateInstance]
        if not record then
            return
        end
        for _, dependency in ipairs(record.Dependencies) do
            local dependents = Engine.NameCacheDependents[dependency]
            if dependents then
                dependents[candidateInstance] = nil
                if next(dependents) == nil then
                    Engine.NameCacheDependents[dependency] = nil
                end
            end
        end
        Engine.NameCandidateCache[candidateInstance] = nil
        Engine.NameCacheInvalidations += 1
    end

    local function InvalidateNameCandidateCache(changedNode)
        if not changedNode then
            return
        end
        ClearNameCandidateRecord(changedNode)
        local dependents = Engine.NameCacheDependents[changedNode]
        if not dependents then
            return
        end
        local affected = {}
        for candidateInstance in pairs(dependents) do
            affected[#affected + 1] = candidateInstance
        end
        Engine.NameCacheDependents[changedNode] = nil
        for _, candidateInstance in ipairs(affected) do
            ClearNameCandidateRecord(candidateInstance)
        end
    end

    local function GetNameCandidates(instance)
        local cached = Engine.NameCandidateCache[instance]
        if cached then
            Engine.NameCacheHits += 1
            return cached.Results, cached.Owners
        end
        Engine.NameCacheMisses += 1

        local results = {}
        local owners = {}
        local dependencies = GetAncestors(instance)

        local function add(value, owner)
            if typeof(value) == "string" and value ~= "" then
                table.insert(results, value)
                table.insert(owners, owner)
            end
        end

        for _, node in ipairs(dependencies) do
            if IsSupportedNameNode(node, instance) then
                if not IsGenericScannerName(node.Name) then
                    add(node.Name, node)
                end
            elseif node:IsA("Folder") then
                -- Folder names can carry a class label (for example a
                -- nested folder named Worker), but ordinary container names
                -- are intentionally ignored.
                local isEntityFolder = false
                for _, alias in ipairs(EntityAliases) do
                    if NameMatches(node.Name, alias) then
                        isEntityFolder = true
                        break
                    end
                end
                if not isEntityFolder then
                    for _, hint in ipairs(NPCHints) do
                        if NameMatches(node.Name, hint) then
                            isEntityFolder = true
                            break
                        end
                    end
                end
                if isEntityFolder then
                    add(node.Name, node)
                end
            end

            -- Only inspect metadata-bearing nodes. This avoids reading every
            -- possible attribute from accessories/parts/other ancestors.
            local metadataNode = node == instance
                or node:IsA("Model")
                or node:IsA("Tool")
                or node:IsA("Folder")
                or node:IsA("Humanoid")
                or node:IsA("AnimationController")

            if metadataNode then
                for _, attributeName in ipairs(DisplayAttributes) do
                    local value = node:GetAttribute(attributeName)
                    if not IsGenericScannerName(value) then
                        add(value, node)
                    end
                end
            end

            -- Humanoid.DisplayName is a property, not an attribute.
            if node:IsA("Humanoid") then
                if not IsGenericScannerName(node.DisplayName) then
                    add(node.DisplayName, node)
                end
            end
        end

        if instance:IsA("StringValue") then
            add(instance.Value, instance)
        elseif instance:IsA("ObjectValue") and instance.Value then
            local referenced = instance.Value
            if not IsGenericScannerName(referenced.Name) then
                add(referenced.Name, referenced)
            end
            if referenced:IsA("Model") or referenced:IsA("Tool") or referenced:IsA("Folder") then
                for _, attributeName in ipairs(DisplayAttributes) do
                    local value = referenced:GetAttribute(attributeName)
                    if not IsGenericScannerName(value) then
                        add(value, referenced)
                    end
                end
            end
        end

        for _, dependency in ipairs(dependencies) do
            local dependents = Engine.NameCacheDependents[dependency]
            if not dependents then
                dependents = setmetatable({}, {__mode = "k"})
                Engine.NameCacheDependents[dependency] = dependents
            end
            dependents[instance] = true
        end
        Engine.NameCandidateCache[instance] = {
            Results = results,
            Owners = owners,
            Dependencies = dependencies,
        }
        return results, owners
    end

    -- Give marked / humanoid creatures a useful label instead of the literal
    -- "Unknown" placeholder. Exact lore/wiki aliases are resolved first; this
    -- fallback uses a meaningful model/metadata name when one exists.
    local GenericCreatureLabels = {
        npc = true, enemy = true, monster = true, creature = true,
        hostile = true, entity = true, humanoid = true, unknown = true,
        unidentified = true, mob = true, rig = true,
        head = true, torso = true, uppertorso = true, lowertorso = true,
        humanoidrootpart = true, rootpart = true, handle = true,
        leftarm = true, rightarm = true, leftleg = true, rightleg = true,
        leftfoot = true, rightfoot = true, lefthand = true, righthand = true,
    }

    local function GetCreatureDisplayAlias(instance)
        local candidates = GetNameCandidates(instance)
        for _, candidate in ipairs(candidates) do
            local normalized = Normalize(candidate):gsub("%s+", "")
            if candidate ~= "" and not GenericCreatureLabels[normalized]
                and not IsGenericScannerName(candidate) then
                return candidate
            end
        end
        local model = FindRigModel(instance) or FindNearestModel(instance)
        if model and not IsGenericScannerName(model.Name) then
            local normalized = Normalize(model.Name):gsub("%s+", "")
            if not GenericCreatureLabels[normalized] then
                return model.Name
            end
        end
        return "Creature"
    end

    local function FindAliasInCandidates(candidates, aliases, owners)
        for candidateIndex, candidate in ipairs(candidates) do
            for _, alias in ipairs(aliases) do
                if NameMatches(candidate, alias) then
                    return alias, owners and owners[candidateIndex] or nil
                end
            end
        end
        return nil, nil
    end

    local function FindEntityAliasInCandidates(candidates, owners)
        local canonical, owner = FindAliasInCandidates(candidates, EntityAliases, owners)
        if canonical then return canonical, owner end
        for candidateIndex, candidate in ipairs(candidates) do
            for loreAlias, entityName in pairs(EntityLoreAliases) do
                if NameMatches(candidate, loreAlias) then
                    return entityName, owners and owners[candidateIndex] or nil
                end
            end
        end
        for candidateIndex, candidate in ipairs(candidates) do
            for legacyAlias, entityName in pairs(LegacyEntityAliases) do
                if NameMatches(candidate, legacyAlias) then
                    return entityName, owners and owners[candidateIndex] or nil
                end
            end
        end
        return nil, nil
    end

    local function FindEntityAlias(instance)
        local candidates, owners = GetNameCandidates(instance)
        return FindEntityAliasInCandidates(candidates, owners)
    end

    local function FindAlias(instance, aliases)
        local candidates, owners = GetNameCandidates(instance)
        return FindAliasInCandidates(candidates, aliases, owners)
    end

    local function FindItemCategoryInCandidates(candidates, candidateOwners)
        local bestCategory, bestAlias, bestOwner, bestScore = nil, nil, nil, -math.huge
        for candidateIndex, candidate in ipairs(candidates) do
            local normalized = Normalize(candidate)
            -- Exact Terminal names (and numbered clones) are accepted, but
            -- names such as "Terminal Door" do not become Terminal ESP.
            if normalized == "terminal" or normalized:match("^terminal %d+$") then
                local score = normalized == "terminal" and 12000 or 11000
                if score > bestScore then
                    bestCategory, bestAlias = "Terminals", "Terminal"
                    bestOwner, bestScore = candidateOwners and candidateOwners[candidateIndex] or nil, score
                end
            end

            local checked = {}
            for token in string.gmatch(normalized, "%S+") do
                local records = ItemAliasIndex[token]
                if records then
                    for _, record in ipairs(records) do
                        local key = record.Category .. ":" .. record.Alias
                        if not checked[key] then
                            checked[key] = true
                            if NameMatches(candidate, record.Alias) then
                                local aliasNormalized = Normalize(record.Alias)
                                local exact = normalized == aliasNormalized
                                local aliasWords = 0
                                for _ in string.gmatch(aliasNormalized, "%S+") do
                                    aliasWords += 1
                                end
                                -- Prefer exact and longer phrases. This prevents a
                                -- generic alias (for example "Shield") from beating
                                -- a more descriptive match (for example "Riot Shield").
                                local score = (exact and 10000 or 5000)
                                    + aliasWords * 100
                                    + #aliasNormalized
                                    - record.CategoryRank * 0.001
                                    - record.AliasRank * 0.00001
                                if score > bestScore then
                                    bestCategory = record.Category
                                    bestAlias = record.Alias
                                    bestOwner = candidateOwners and candidateOwners[candidateIndex] or nil
                                    bestScore = score
                                end
                            end
                        end
                    end
                end
            end
        end
        return bestCategory, bestAlias, bestOwner, bestScore
    end

    -- Backpack variants use one category toggle but preserve size in labels.
    -- Size can be encoded in the model/tool name or explicit size metadata.
    local BackpackSizeFields = {"BackpackSize", "PackSize", "CapacityTier", "SizeClass"}
    local BackpackSubtypeAliases = {
        "Large Military Backpack", "Large Tactical Backpack", "Large Backpack",
        "Backpack Large", "Backpack - Large", "Large Pack", "Large Rucksack",
        "Large Hiking Backpack", "Large Expedition Backpack", "Large Capacity Backpack",
        "Medium Military Backpack", "Medium Tactical Backpack", "Medium Backpack",
        "Backpack Medium", "Backpack - Medium", "Medium Pack", "Medium Rucksack",
        "Medium Hiking Backpack", "Standard Backpack", "Regular Backpack",
        "Small Military Backpack", "Small Tactical Backpack", "Small Backpack",
        "Backpack Small", "Backpack - Small", "Small Pack", "Small Rucksack",
        "Mini Backpack", "Compact Backpack", "Daypack",
    }

    local function GetBackpackDisplayAlias(instance, candidates, matchedAlias)
        local nameAlias = FindAliasInCandidates(candidates, BackpackSubtypeAliases)
        if nameAlias then
            return nameAlias
        end

        -- Variant-specific CollectionService tags can carry the size even
        -- when the Model itself has a generic name such as "LootBackpack".
        for _, node in ipairs(GetAncestors(instance)) do
            for _, tagName in ipairs(CollectionService:GetTags(node)) do
                local tag = Normalize(tagName)
                local hasPackWord = string.find(tag, "backpack", 1, true)
                    or string.find(tag, "rucksack", 1, true)
                    or string.find(tag, "knapsack", 1, true)
                    or string.find(tag, " pack", 1, true)
                if hasPackWord then
                    if string.find(tag, "small", 1, true) then
                        return "Small Backpack"
                    elseif string.find(tag, "medium", 1, true) then
                        return "Medium Backpack"
                    elseif string.find(tag, "large", 1, true) then
                        return "Large Backpack"
                    end
                end
            end
        end

        for _, node in ipairs(GetAncestors(instance)) do
            for _, field in ipairs(BackpackSizeFields) do
                local value = node:GetAttribute(field)
                if value ~= nil then
                    local size = Normalize(value):gsub("%s+", "")
                    if size == "s" or size == "small" then
                        return "Small Backpack"
                    elseif size == "m" or size == "med" or size == "medium" then
                        return "Medium Backpack"
                    elseif size == "l" or size == "large" then
                        return "Large Backpack"
                    end
                end
            end
        end

        -- BackpackType may be the size itself (Small/Medium/Large).
        for _, node in ipairs(GetAncestors(instance)) do
            local value = node:GetAttribute("BackpackType")
            if value ~= nil then
                local size = Normalize(value):gsub("%s+", "")
                if size == "s" or size == "small" then
                    return "Small Backpack"
                elseif size == "m" or size == "med" or size == "medium" then
                    return "Medium Backpack"
                elseif size == "l" or size == "large" then
                    return "Large Backpack"
                end
            end
        end

        return matchedAlias or "Backpack"
    end

    --==========================================================
    -- PLAYER EXCLUSION
    --==========================================================

    local function IsPlayerRelated(instance)
        if not instance then
            return false
        end

        -- This helper deliberately answers whether an instance belongs to ANY
        -- player. The Players category receives a narrowly-scoped exception in
        -- IsVisualBlocked; every other ESP category still excludes all players.
        for _, node in ipairs(GetAncestors(instance)) do
            if node == Player.Character or Engine.PlayerCharacters[node] then
                return true
            end
            if node:IsA("Model") and Players:GetPlayerFromCharacter(node) then
                return true
            end
        end

        return false
    end

    local function IsLocalCharacterRelated(instance)
        local localCharacter = Player.Character
        if not instance or not localCharacter then
            return false
        end
        for _, node in ipairs(GetAncestors(instance)) do
            if node == localCharacter then
                return true
            end
        end
        return false
    end

    local function GetPlayerCharacterOwner(instance)
        if not instance then
            return nil, nil
        end
        for _, node in ipairs(GetAncestors(instance)) do
            if node:IsA("Model") then
                local owner = Engine.PlayerCharacterOwners[node] or Players:GetPlayerFromCharacter(node)
                if not owner then
                    for _, candidate in ipairs(Players:GetPlayers()) do
                        if candidate.Character == node then
                            owner = candidate
                            break
                        end
                    end
                end
                if owner then
                    return node, owner
                end
            end
        end
        return nil, nil
    end

    local function IsVisualBlocked(instance, category)
        if not instance then
            return false
        end
        if IsLocalCharacterRelated(instance) then
            return true
        end
        if category == "Players" then
            local _, owner = GetPlayerCharacterOwner(instance)
            return owner == nil or owner == Player
        end
        return IsPlayerRelated(instance)
    end

    -- Forward declarations: player respawns enqueue their character after the
    -- scanner queue functions have been defined below.
    local RemoveTarget
    local EnqueueWithAncestors
    local QueueCurrentPlayerCharacters

    local function RemoveCharacterTargets(character, owner)
        if not character then
            return
        end

        Engine.PlayerCharacters[character] = true
        if owner then
            Engine.PlayerCharacterOwners[character] = owner
        end

        local removal = {}
        for target in pairs(Engine.Entries) do
            if target == character or target:IsDescendantOf(character) then
                table.insert(removal, target)
            end
        end

        for _, target in ipairs(removal) do
            RemoveTarget(target)
        end
    end

    local function WatchPlayer(player)
        if player.Character then
            Engine.PlayerCharacters[player.Character] = true
            Engine.PlayerCharacterOwners[player.Character] = player
        end

        Connect(player.CharacterAdded, function(character)
            Engine.PlayerCharacters[character] = true
            Engine.PlayerCharacterOwners[character] = player
            RemoveCharacterTargets(character, player)
            InvalidateNameCandidateCache(character)
            if player ~= Player then
                task.defer(function()
                    if Engine.Stopped or not State.Master or not State.Categories.Players
                        or not character.Parent then
                        return
                    end
                    if QueueCurrentPlayerCharacters then
                        QueueCurrentPlayerCharacters()
                    elseif EnqueueWithAncestors then
                        EnqueueWithAncestors(character, true, true)
                    end
                end)
            end
        end)

        Connect(player.CharacterRemoving, function(character)
            RemoveCharacterTargets(character, player)
            Engine.PlayerCharacterOwners[character] = nil
            InvalidateNameCandidateCache(character)
        end)
    end

    for _, player in ipairs(Players:GetPlayers()) do
        WatchPlayer(player)
    end
    Connect(Players.PlayerAdded, WatchPlayer)
    Connect(Players.PlayerRemoving, function(player)
        if player.Character then
            RemoveCharacterTargets(player.Character, player)
            Engine.PlayerCharacterOwners[player.Character] = nil
        end
    end)

    --==========================================================
    -- EXCLUSION CHECKS
    -- World-prop filtering is intentionally limited to the candidate
    -- and its nearest Model, not every ancestor room/container.
    --==========================================================

    local function IsDummyModel(model)
        if not model then
            return false
        end
        local normalized = Normalize(model.Name)
        if DummyLookup[normalized] then
            return true
        end
        for dummyName in pairs(DummyLookup) do
            if NameMatches(normalized, dummyName) then
                return true
            end
        end
        return false
    end

    local function IsExcluded(instance)
        for _, node in ipairs(GetAncestors(instance)) do
            if CollectionService:HasTag(node, "DevESP_Excluded") then
                return true
            end

            for attributeName, value in pairs(node:GetAttributes()) do
                if (attributeName == "ESPExclude"
                    or attributeName == "DevESP_Exclude"
                    or attributeName == "IgnoreESP")
                    and (value == true or (typeof(value) == "string" and string.lower(value) == "true")) then
                    return true
                end
            end
        end

        if State.Settings.IgnoreFurniture then
            local ownName = Normalize(instance.Name)
            local model = FindNearestModel(instance)
            local modelName = model and Normalize(model.Name) or ""
            local isFilteredWorldProp = FilteredWorldPropLookup[ownName] or GeometryLookup[ownName]
                or FilteredWorldPropLookup[modelName] or GeometryLookup[modelName]

            if isFilteredWorldProp then
                -- Allow a recognized prop only when its matching standalone
                -- category is enabled. General map furniture/geometry stays excluded.
                local ownCategory = RecognizedWorldPropCategoryLookup[ownName]
                local modelCategory = RecognizedWorldPropCategoryLookup[modelName]
                local recognizedCategory = ownCategory or modelCategory
                local categoryEnabled = recognizedCategory ~= nil
                    and State.Categories[recognizedCategory] == true
                if not categoryEnabled then
                    return true
                end
            end
        end

        return false
    end

    -- Merchants, vendors and shopkeepers are NPCs but never hostile creatures.
    -- Keep this separate from broad Humanoid validation to avoid false creature ESP.
    local MerchantNameAliases = {
        "Merchant", "Merchant NPC", "Shopkeeper", "Shop Keeper", "Trader", "Vendor",
        "Weapon Merchant", "Supply Merchant", "Arms Dealer", "Gun Dealer", "Trade NPC",
    }
    local MerchantTagLookup = {
        Merchant = true, ESP_Merchant = true, DevESP_Merchant = true,
        NPC_Merchant = true, Shopkeeper = true, Vendor = true,
    }
    local MerchantNameAttributes = {
        "MerchantName", "VendorName", "ShopName", "MerchantType", "VendorType", "NPCType", "Role",
    }
    local MerchantBooleanAttributes = {
        IsMerchant = true, Merchant = true, IsVendor = true,
        IsShopkeeper = true, IsTrader = true, IsShopNPC = true,
    }

    local function IsMerchantRelated(instance)
        if not instance then return false end
        for _, node in ipairs(GetAncestors(instance)) do
            local normalizedNodeName = Normalize(node.Name)
            for _, alias in ipairs(MerchantNameAliases) do
                if NameMatches(normalizedNodeName, alias) then return true end
            end
            for _, tagName in ipairs(CollectionService:GetTags(node)) do
                if MerchantTagLookup[tagName] then return true end
            end
            for attributeName, value in pairs(node:GetAttributes()) do
                if MerchantBooleanAttributes[attributeName]
                    and (value == true or (typeof(value) == "string" and string.lower(value) == "true")) then
                    return true
                end
            end
            for _, attributeName in ipairs(MerchantNameAttributes) do
                local value = node:GetAttribute(attributeName)
                if type(value) == "string" and value ~= "" then
                    local normalized = Normalize(value)
                    for _, alias in ipairs(MerchantNameAliases) do
                        if NameMatches(normalized, alias) then return true end
                    end
                end
            end
        end
        return false
    end

    --==========================================================
    -- RIG CACHE
    -- Rig inspection is cached and invalidated on descendant changes.
    --==========================================================

    local function InvalidateRigCache(instance)
        for _, node in ipairs(GetAncestors(instance)) do
            if node:IsA("Model") then
                Engine.RigCache[node] = nil
            end
        end
    end

    local function GetRigInfo(model)
        if not model or not model:IsA("Model") then
            return nil
        end

        local cached = Engine.RigCache[model]
        if cached then
            return cached
        end

        -- Standard Roblox rigs keep Humanoid / AnimationController directly
        -- under their Model. Check that fast path first: GetDescendants() here
        -- used to allocate and walk the entire streamed model just to find one
        -- controller, creating a noticeable first-detection hitch.
        local humanoid = model:FindFirstChildOfClass("Humanoid")
        local animationController = model:FindFirstChildOfClass("AnimationController")

        -- Compatibility fallback for games that nest the controller in a
        -- Folder / Configuration / Accessory. Do not cross into nested Models,
        -- because their Humanoid belongs to that child rig instead.
        if not humanoid or not animationController then
            local stack = {}
            for _, child in ipairs(model:GetChildren()) do
                stack[#stack + 1] = child
            end
            local inspected = 0
            while #stack > 0 and (not humanoid or not animationController) and inspected < 256 do
                local node = stack[#stack]
                stack[#stack] = nil
                inspected += 1
                if node:IsA("Humanoid") then
                    humanoid = humanoid or node
                elseif node:IsA("AnimationController") then
                    animationController = animationController or node
                elseif not node:IsA("Model") and (node:IsA("Folder")
                    or node:IsA("Configuration") or node:IsA("Accessory") or node:IsA("Tool")) then
                    local ok, children = pcall(function()
                        return node:GetChildren()
                    end)
                    if ok then
                        for _, child in ipairs(children) do
                            stack[#stack + 1] = child
                        end
                    end
                end
            end
        end

        cached = {
            Humanoid = humanoid,
            AnimationController = animationController,
        }
        Engine.RigCache[model] = cached
        return cached
    end

    local function FindRigModel(instance)
        local fallback = FindNearestModel(instance)
        for _, node in ipairs(GetAncestors(instance)) do
            if node:IsA("Model") then
                local info = GetRigInfo(node)
                if info and (info.Humanoid or info.AnimationController) then
                    return node
                end
            end
        end
        return fallback
    end

    --==========================================================
    -- TAG / ATTRIBUTE DETECTION
    --==========================================================

    local function GetExplicitCategory(instance)
        for _, node in ipairs(GetAncestors(instance)) do
            -- GetTags is cheaper than testing every known tag on every ancestor.
            for _, tagName in ipairs(CollectionService:GetTags(node)) do
                local category = TagMap[tagName]
                if category and (category ~= "Locations" or node == instance) then
                    return category, node
                elseif tagName == "DevESP_Target" then
                    return "Creatures", node
                end
            end

            for attributeName, value in pairs(node:GetAttributes()) do
                if BooleanHazmatAttributeLookup[attributeName]
                    and (value == true or (typeof(value) == "string" and string.lower(value) == "true")) then
                    return "Hazmat", node
                end
                if BooleanMycoStimAttributeLookup[attributeName]
                    and (value == true or (typeof(value) == "string" and string.lower(value) == "true")) then
                    return "MycoStim", node
                end
                local propCategory = BooleanWorldPropAttributeMap[attributeName]
                if propCategory
                    and (value == true or (typeof(value) == "string" and string.lower(value) == "true")) then
                    return propCategory, node
                end
                if CategoryAttributes[attributeName] and value ~= nil then
                    local key = Normalize(value):gsub("%s+", "")
                    local category = AttributeCategoryMap[key]
                    if attributeName == "BackpackType"
                        and (key == "small" or key == "s" or key == "medium"
                            or key == "med" or key == "m" or key == "large" or key == "l") then
                        return "Backpacks", node
                    end
                    if category and (category ~= "Locations" or node == instance) then
                        return category, node
                    end
                end
            end
        end
        return nil, nil
    end

    local function HasCreatureMarker(instance)
        -- Creature tags are already handled by GetExplicitCategory. This
        -- pass only checks boolean marker attributes to avoid a second tag scan.
        for _, node in ipairs(GetAncestors(instance)) do
            for attributeName, value in pairs(node:GetAttributes()) do
                if BooleanCreatureAttributeLookup[attributeName]
                    and (value == true or (typeof(value) == "string" and string.lower(value) == "true")) then
                    return true
                end
            end
        end
        return false
    end

    local function HasNPCHintCandidates(candidates)
        for _, candidate in ipairs(candidates) do
            for _, hint in ipairs(NPCHints) do
                if NameMatches(candidate, hint) then
                    return true
                end
            end
        end
        return false
    end

    local function HasUnknownObjectMarker(instance)
        -- Unknown is deliberately opt-in and marker-driven: random map geometry
        -- is not promoted into ESP just because its name is unfamiliar.
        for _, node in ipairs(GetAncestors(instance)) do
            for _, tagName in ipairs(CollectionService:GetTags(node)) do
                if tagName == "Pickup" or tagName == "Collectible"
                    or tagName == "Interactable" or tagName == "DevESP_Unknown"
                    or tagName == "ESP_Unknown" or tagName == "ESP_UnknownObject" then
                    return true
                end
            end

            for attributeName, value in pairs(node:GetAttributes()) do
                if (attributeName == "IsPickup" or attributeName == "IsCollectible"
                    or attributeName == "IsInteractable" or attributeName == "UnknownObject"
                    or attributeName == "ScannerUnknown")
                    and (value == true or (typeof(value) == "string"
                        and string.lower(value) == "true")) then
                    return true
                end
            end
        end

        -- A Tool with no known alias is reviewable as Unknown when enabled.
        return FindNearestTool(instance) ~= nil
    end

    --==========================================================
    -- GUI CATEGORY STATE
    -- Locations are controlled by the dedicated LocationText setting.
    --==========================================================

    local function CreatureTrackingRequested()
        return State.Categories.Creatures == true
            or State.Settings.EntityDetectorEnabled == true
            or State.Settings.AimAssistEnabled == true
    end

    local function ClearCreatureTrackingIfIdle()
        if CreatureTrackingRequested() then
            return
        end
        for target in pairs(Engine.CreatureTargets) do
            Engine.CreatureTargets[target] = nil
        end
    end

    local function CategoryEnabled(category)
        if category == "Locations" then
            return State.Settings.LocationText == true or State.Settings.LocationMarkers == true
        elseif category == "CraftingFocus" then
            return CraftingIsActive()
        end
        return State.Categories[category] == true
    end

    --==========================================================
    -- LOCATION DETECTION
    --==========================================================

    local function IsLocationAnchorClass(node)
        return node:IsA("Model") or node:IsA("Folder") or node:IsA("BasePart")
    end

    local function FindLocationNode(instance)
        for _, node in ipairs(GetAncestors(instance)) do
            if not IsLocationAnchorClass(node) then
                continue
            end

            -- Explicit tags are the most reliable route and allow custom area
            -- names without hard-coding every map room into the scanner.
            local tagged = false
            for tagName in pairs(LocationTags) do
                if CollectionService:HasTag(node, tagName) then
                    tagged = true
                    break
                end
            end

            local marked = node:GetAttribute("IsLocation") == true
                or node:GetAttribute("IsArea") == true
                or node:GetAttribute("IsZone") == true
                or node:GetAttribute("LocationAnchor") == true

            local namedByAttribute = false
            for _, attributeName in ipairs(LocationNameAttributes) do
                local value = node:GetAttribute(attributeName)
                -- Explicit location-name metadata is valid even for custom
                -- rooms/zones that are not part of the built-in location list.
                if typeof(value) == "string" and value ~= "" then
                    namedByAttribute = true
                    break
                end
            end

            -- A name-only match must be the candidate itself, never a room
            -- ancestor, so objects inside a named room keep their own category.
            local namedSelf = node == instance
                and LocationLookup[Normalize(node.Name)] == true

            if tagged or marked or namedByAttribute or namedSelf then
                return node
            end
        end
        return nil
    end

    --==========================================================
    -- PART / TARGET RESOLUTION
    --==========================================================

    local function ResolvePart(target)
        if not target or not target.Parent then
            return nil
        end

        if target:IsA("BasePart") then
            return target
        end

        if target:IsA("Tool") then
            local handle = target:FindFirstChild("Handle", true)
            if handle and handle:IsA("BasePart") then
                return handle
            end
            return target:FindFirstChildWhichIsA("BasePart", true)
        end

        if target:IsA("Model") then
            if target.PrimaryPart and target.PrimaryPart:IsA("BasePart") then
                return target.PrimaryPart
            end

            for _, partName in ipairs({
                "HumanoidRootPart", "RootPart", "Torso", "UpperTorso", "LowerTorso", "Head",
            }) do
                local part = target:FindFirstChild(partName, true)
                if part and part:IsA("BasePart") then
                    return part
                end
            end

            return target:FindFirstChildWhichIsA("BasePart", true)
        end

        return nil
    end

    local function ResolveTarget(instance, category, ownerNode, aliasEvidence, alias)
        if category == "Players" then
            local character, owner = GetPlayerCharacterOwner(instance)
            if character and owner and owner ~= Player then
                return character
            end
            return nil
        end

        if instance:IsA("ObjectValue") and instance.Value
            and instance.Value:IsDescendantOf(Workspace)
            and (instance.Value:IsA("Model") or instance.Value:IsA("BasePart") or instance.Value:IsA("Tool")) then
            return instance.Value
        end

        if category == "Locations" then
            if ownerNode and (ownerNode:IsA("Model") or ownerNode:IsA("BasePart")) then
                return ownerNode
            end

            local model = FindNearestModel(instance)
            if model then
                return model
            end

            if instance:IsA("BasePart") then
                return instance
            end

            if ownerNode then
                local ownerPart = ownerNode:FindFirstChildWhichIsA("BasePart", true)
                if ownerPart then
                    return ownerPart
                end
            end

            return instance:FindFirstChildWhichIsA("BasePart", true)
        end

        if category == "Creatures" then
            -- Prefer the Model whose own name/type supplied the recognized
            -- entity alias. This avoids creating duplicate ESPs for nested
            -- body-rig Models inside a Worker/Infected container Model.
            if aliasEvidence and alias then
                local exactModel = nil
                local partialModel = nil
                local normalizedAlias = Normalize(alias)
                local compactAlias = normalizedAlias:gsub("%s+", "")

                for _, node in ipairs(GetAncestors(aliasEvidence)) do
                    if node:IsA("Model") then
                        local exact = Normalize(node.Name) == normalizedAlias
                            or Normalize(node.Name):gsub("%s+", "") == compactAlias
                        local matches = exact or NameMatches(node.Name, alias)

                        if not matches then
                            for _, attributeName in ipairs(DisplayAttributes) do
                                local value = node:GetAttribute(attributeName)
                                if typeof(value) == "string" and NameMatches(value, alias) then
                                    matches = true
                                    exact = Normalize(value) == normalizedAlias
                                        or Normalize(value):gsub("%s+", "") == compactAlias
                                    break
                                end
                            end
                        end

                        if matches then
                            partialModel = partialModel or node
                            if exact then
                                exactModel = node
                            end
                        end
                    end
                end

                local namedModel = exactModel or partialModel
                if namedModel then
                    return namedModel
                end
            end

            local rig = FindRigModel(instance)
            if rig then
                return rig
            end

            local model = FindNearestModel(instance)
            if model then
                return model
            end

            if instance:IsA("BasePart") then
                return instance
            end

            return instance:FindFirstChildWhichIsA("BasePart", true)
        end

        local tool = FindNearestTool(instance)
        if tool then
            return tool
        end
        if instance:IsA("Tool") then
            return instance
        end

        local model = FindNearestModel(instance)
        if model then
            return model
        end
        if instance:IsA("BasePart") then
            return instance
        end

        return instance:FindFirstChildWhichIsA("BasePart", true)
    end

    --==========================================================
    -- NAME / DISPLAY HELPERS
    --==========================================================

    local function GetAttributeDisplayName(node)
        if not node then
            return nil
        end
        for _, attributeName in ipairs(DisplayAttributes) do
            local value = node:GetAttribute(attributeName)
            if typeof(value) == "string" and value ~= "" and not IsGenericScannerName(value) then
                return value
            end
        end
        return nil
    end

    local function GetDisplayName(target, source, alias, category)
        if category == "Players" then
            local owner = target and Players:GetPlayerFromCharacter(target)
            if owner then
                local displayName = owner.DisplayName
                if displayName and displayName ~= "" and displayName ~= owner.Name then
                    return displayName .. "  (@" .. owner.Name .. ")"
                end
                return owner.Name
            end
            return (alias and alias ~= "") and alias or (target and target.Name or "Player")
        end
        if category == "Creatures" and alias and alias ~= "Unknown" then
            return alias
        end

        if category == "Locations" then
            for _, node in ipairs(GetAncestors(target)) do
                for _, attributeName in ipairs(LocationNameAttributes) do
                    local value = node:GetAttribute(attributeName)
                    if typeof(value) == "string" and value ~= "" then
                        return value
                    end
                end
            end
            local key = Normalize(target.Name)
            if LocationCanonicalByKey[key] then
                return LocationCanonicalByKey[key]
            end
        end

        -- Preserve size-aware backpack aliases before generic display
        -- metadata can replace them with a generic value such as "Backpack".
        if category == "Backpacks" and alias then
            local normalizedAlias = Normalize(alias)
            if string.find(normalizedAlias, "small", 1, true)
                or string.find(normalizedAlias, "medium", 1, true)
                or string.find(normalizedAlias, "large", 1, true)
                or string.find(normalizedAlias, "mini", 1, true)
                or string.find(normalizedAlias, "compact", 1, true) then
                return alias
            end
        end

        for _, node in ipairs(GetAncestors(target)) do
            local value = GetAttributeDisplayName(node)
            if value then
                return value
            end
        end

        if source then
            for _, node in ipairs(GetAncestors(source)) do
                if node:IsA("Humanoid") and node.DisplayName ~= "" then
                    return node.DisplayName
                end
                local value = GetAttributeDisplayName(node)
                if value then
                    return value
                end
            end
        end

        local rig = source and FindRigModel(source) or FindRigModel(target)
        local rigInfo = rig and GetRigInfo(rig) or nil
        if rigInfo and rigInfo.Humanoid and rigInfo.Humanoid.DisplayName ~= "" then
            return rigInfo.Humanoid.DisplayName
        end

        if alias and alias ~= "Unknown" then
            return alias
        end

        if category == "Creatures" then
            return GetCreatureDisplayAlias(source or target)
        end

        if target and target.Name and not IsGenericScannerName(target.Name) then
            return target.Name
        end

        if source and source.Name and not IsGenericScannerName(source.Name) then
            return source.Name
        end

        if category == "Creatures" then
            return GetCreatureDisplayAlias(source or target)
        elseif category == "Unknown" then
            return "Unclassified Object"
        end
        return tostring(category or "Detected") .. " Object"
    end

    --==========================================================
    -- MAIN CLASSIFIER
    --==========================================================

    local function Classify(instance)
        if not instance or not instance.Parent then
            return nil
        end
        if IsLocalCharacterRelated(instance) then
            return nil
        end

        -- Other player characters are admitted only as their own root Model and
        -- only through the dedicated Players toggle. Their body parts, tools,
        -- accessories and attachments never become separate targets.
        local playerCharacter, playerOwner = GetPlayerCharacterOwner(instance)
        if playerCharacter then
            if instance ~= playerCharacter then
                return nil
            end
            if playerOwner and playerOwner ~= Player and State.Categories.Players then
                return "Players", playerCharacter, playerOwner.DisplayName .. " (@" .. playerOwner.Name .. ")", instance
            end
            return nil
        end

        if IsPlayerRelated(instance) or IsExcluded(instance) then
            return nil
        end
        local merchantRelated = IsMerchantRelated(instance)

        if instance:IsA("ObjectValue") and instance.Value
            and (IsPlayerRelated(instance.Value) or IsExcluded(instance.Value)) then
            return nil
        end

        -- Components are evidence sources, never independent ESP targets.
        -- Reject them before explicit metadata so a broad tag on a rig cannot
        -- accidentally outline a Humanoid, Animator or attachment helper.
        if instance:IsA("Humanoid") or instance:IsA("AnimationController")
            or instance:IsA("Attachment") or instance:IsA("Weld")
            or instance:IsA("WeldConstraint") or instance:IsA("Motor6D") then
            return nil
        end

        -- 1. Location tags/attributes.
        local locationNode = FindLocationNode(instance)
        -- A location tag on an area Model must not mask creatures/items inside
        -- that area. Only the tagged anchor itself is a location target.
        if locationNode == instance and CategoryEnabled("Locations") then
            return "Locations", ResolveTarget(instance, "Locations", locationNode), nil, instance
        end

        -- 2. Explicit category tags and category attributes.
        -- Explicit developer metadata still respects the user's category toggles.
        local explicit, ownerNode = GetExplicitCategory(instance)
        if explicit then
            if explicit == "Creatures" and merchantRelated then
                return nil
            end
            -- Crafting material focus temporarily overrides the normal category
            -- toggle for the selected exact ingredient only.
            if CraftingIsActive() then
                local explicitCandidates, explicitOwners = GetNameCandidates(instance)
                local focusedIngredient = CraftingGetSelectedIngredient()
                if CraftingMatchCandidates(explicitCandidates, focusedIngredient) then
                    return "CraftingFocus",
                        ResolveTarget(instance, explicit, ownerNode, nil, focusedIngredient.Name),
                        focusedIngredient.Name, instance, ownerNode
                end
            end
            -- A generic Unknown marker must not override a stronger, known Vent
            -- name. This keeps ventilation props in their dedicated category.
            if explicit == "Unknown" then
                local ventAlias, ventOwner = FindAlias(instance, ItemAliases.Vents)
                if ventAlias then
                    -- A recognized Vent is never demoted into Unknown. If Vents
                    -- is switched off, keep it hidden rather than misclassifying it.
                    if State.Categories.Vents then
                        return "Vents", ResolveTarget(instance, "Vents", ventOwner, nil, ventAlias),
                            ventAlias, instance, ventOwner
                    end
                    return nil
                end
            end
            local trackingOnlyCreature = explicit == "Creatures" and CreatureTrackingRequested()
            if not CategoryEnabled(explicit) and not trackingOnlyCreature then
                if #WantedItems > 0 then
                    local candidates = GetNameCandidates(instance)
                    for _, candidate in ipairs(candidates) do
                        local wantedName = FindWantedMatch(candidate)
                        if wantedName then
                            local watchedTarget = ResolveTarget(instance, explicit, ownerNode)
                            if watchedTarget then
                                pcall(function()
                                    Interface.NotifyWantedItem(wantedName, explicit, nil, watchedTarget, "World")
                                end)
                            end
                            break
                        end
                    end
                end
                return nil
            end
            local alias, aliasEvidence
            if explicit == "Creatures" then
                alias, aliasEvidence = FindEntityAlias(instance)
                alias = alias or GetCreatureDisplayAlias(instance)
            elseif explicit == "Backpacks" then
                -- Tagged/metadata-classified backpacks must still show their
                -- Small / Medium / Large subtype in the ESP label.
                local backpackCandidates = GetNameCandidates(instance)
                alias = GetBackpackDisplayAlias(instance, backpackCandidates, nil)
            end
            return explicit, ResolveTarget(instance, explicit, ownerNode, aliasEvidence, alias), alias, instance, aliasEvidence
        end

        local wantCreatures = CreatureTrackingRequested()
        local wantItems = ItemCategoryEnabledCount > 0 or CraftingIsActive()
        local hasWantedItems = #WantedItems > 0
        if not wantCreatures and not wantItems and not hasWantedItems then
            return nil
        end

        -- Build names once for the active name-based categories. Nested part
        -- names and owning Model names are both represented here.
        local candidates, candidateOwners = GetNameCandidates(instance)

        -- Wanted-item monitoring is independent of visual ESP toggles. A match
        -- notifies once per target, while the ordinary category still controls
        -- whether a Highlight/Billboard is allocated below.
        if hasWantedItems then
            for _, candidate in ipairs(candidates) do
                local wantedName = FindWantedMatch(candidate)
                if wantedName then
                    local watchedCategory, watchedAlias, watchedEvidence =
                        FindItemCategoryInCandidates(candidates, candidateOwners)
                    local watchedTarget
                    if watchedCategory then
                        watchedTarget = ResolveTarget(instance, watchedCategory, watchedEvidence, nil, watchedAlias)
                    else
                        watchedTarget = ResolveTarget(instance, "Unknown")
                    end
                    if watchedTarget then
                        pcall(function()
                            Interface.NotifyWantedItem(
                                wantedName,
                                watchedCategory or "Wanted Item",
                                nil,
                                watchedTarget,
                                "World"
                            )
                        end)
                    end
                    break
                end
            end
        end

        -- Exact-name approvals from the Unknown review panel are considered
        -- before heuristic databases. The approved category must still be ON.
        local memoryRecord, memoryOwner, memoryName = GetMemoryMatch(candidates, candidateOwners)
        if memoryRecord then
            local rememberedCategory = memoryRecord.Category
            if CategoryEnabled(rememberedCategory) then
                local rememberedAlias = memoryRecord.DisplayName or memoryName
                return rememberedCategory,
                    ResolveTarget(instance, rememberedCategory, memoryOwner, nil, rememberedAlias),
                    rememberedAlias, instance, memoryOwner
            else
                return nil
            end
        end

        if IsGenericScannerName(instance.Name) then
            local hasUsefulCandidate = false
            for _, candidate in ipairs(candidates) do
                if not IsGenericScannerName(candidate) then
                    hasUsefulCandidate = true
                    break
                end
            end
            if not hasUsefulCandidate then
                return nil
            end
        end

        if wantCreatures and not merchantRelated then
            -- 3. Known UNFOUND entity aliases on the object or owning Model.
            local entityAlias, aliasEvidence = FindEntityAliasInCandidates(
                candidates,
                candidateOwners
            )
            if entityAlias then
                return "Creatures", ResolveTarget(instance, "Creatures", nil, aliasEvidence, entityAlias), entityAlias, instance, aliasEvidence
            end

            -- 4. Boolean attributes or creature CollectionService tags.
            if HasCreatureMarker(instance) then
                return "Creatures", ResolveTarget(instance, "Creatures"), GetCreatureDisplayAlias(instance), instance
            end

            -- 5. Humanoid NPC detection. This deliberately includes unnamed rigs;
            -- common Studio dummies and player characters are excluded separately.
            if State.Settings.HumanoidValidation then
                local rig = FindRigModel(instance)
                if rig and not IsDummyModel(rig) then
                    local info = GetRigInfo(rig)
                    if info and info.Humanoid then
                        return "Creatures", rig, GetCreatureDisplayAlias(instance), instance
                    end
                end
            end

            -- 6. Animated custom NPCs without Humanoids need an NPC hint or marker.
            local animatedRig = FindRigModel(instance)
            if animatedRig and not IsDummyModel(animatedRig) then
                local info = GetRigInfo(animatedRig)
                if info and info.AnimationController and HasNPCHintCandidates(candidates) then
                    return "Creatures", animatedRig, GetCreatureDisplayAlias(instance), instance
                end
            end
        end

        -- 7. Item-name database is only evaluated when an item category is on.
        if wantItems then
            local itemCategory, itemAlias, itemEvidence = FindItemCategoryInCandidates(candidates, candidateOwners)
            if itemCategory then
                local focusedIngredient = CraftingGetSelectedIngredient()
                if CraftingIsActive() and focusedIngredient
                    and CraftingMatchCandidates(candidates, focusedIngredient) then
                    return "CraftingFocus",
                        ResolveTarget(instance, itemCategory, itemEvidence, nil, focusedIngredient.Name),
                        focusedIngredient.Name, instance, itemEvidence
                end
                if State.Categories[itemCategory] then
                    if itemCategory == "Backpacks" then
                        itemAlias = GetBackpackDisplayAlias(instance, candidates, itemAlias)
                    end
                    return itemCategory, ResolveTarget(instance, itemCategory, itemEvidence), itemAlias, instance, itemEvidence
                end
                -- A known match with its own category switched OFF is not Unknown.
                -- Preserve strict category independence.
                return nil
            end
        end

        -- 8. Unknown object review is metadata-only. Unclassified objects are
        -- never promoted into a visible ESP category; the wrapper records only
        -- explicitly marked objects and unrecognized Tools for developer review.

        -- 9. Legacy fallback: unclassified Tools remain Resources when Unknown is off.
        if State.Categories.Resources then
            local tool = FindNearestTool(instance)
            if tool then
                return "Resources", tool, tool.Name, instance
            end
        end

        return nil
    end

    --==========================================================
    -- PHASE 2 — CLASSIFICATION EVIDENCE / UNKNOWN REVIEW
    --==========================================================

    local function RecordUnknownCandidate(instance, reason)
        if not instance or not instance.Parent then
            return
        end
        local reviewTarget = FindNearestTool(instance) or FindNearestModel(instance) or instance
        local existing = Engine.UnknownReviewSeen[reviewTarget]
        if existing then
            existing.LastSeen = os.clock()
            if reason and existing.Reason == "Marked object; awaiting review" then
                existing.Reason = reason
            end
            return
        end

        local okPath, fullName = pcall(function()
            return reviewTarget:GetFullName()
        end)
        local record = {
            Instance = reviewTarget,
            Source = instance,
            Name = reviewTarget.Name,
            Class = reviewTarget.ClassName,
            Path = okPath and fullName or reviewTarget.Name,
            Reason = reason or "Marked object; awaiting review",
            FirstSeen = os.clock(),
            LastSeen = os.clock(),
        }
        Engine.UnknownReviewSeen[reviewTarget] = record
        Engine.UnknownReview[#Engine.UnknownReview + 1] = record
        Engine.UnknownReviewTotal += 1

        -- Keep the review UI bounded. Removing the oldest row also releases
        -- its weak-key lookup entry so streamed instances can be collected.
        while #Engine.UnknownReview > 80 do
            local removed = table.remove(Engine.UnknownReview, 1)
            if removed and removed.Instance then
                Engine.UnknownReviewSeen[removed.Instance] = nil
            end
            Engine.UnknownReviewTrimmed += 1
        end
    end

    local function BuildClassificationInfo(instance, category, alias, source, aliasEvidence)
        local info = {
            Category = category,
            Confidence = 0.70,
            Method = "Fallback",
            Evidence = "Candidate accepted by a general scanner rule",
            MatchedName = alias,
        }

        if category == "Players" then
            info.Confidence = 1.0
            info.Method = "PlayerService"
            info.Evidence = "Character belongs to a non-local Player"
            return info
        end

        -- Explicit CollectionService tags are the strongest developer signal.
        for _, node in ipairs(GetAncestors(instance)) do
            for _, tagName in ipairs(CollectionService:GetTags(node)) do
                if TagMap[tagName] == category or (tagName == "DevESP_Target" and category == "Creatures") then
                    info.Confidence = 1.0
                    info.Method = "DeveloperTag"
                    info.Evidence = "Tag: " .. tagName
                    info.MatchedName = node.Name
                    return info
                end
            end
        end

        -- Typed and boolean attributes are also explicit developer evidence.
        for _, node in ipairs(GetAncestors(instance)) do
            for attributeName, value in pairs(node:GetAttributes()) do
                local normalizedValue = Normalize(value):gsub("%s+", "")
                local mappedCategory = AttributeCategoryMap[normalizedValue]
                local typedBackpack = attributeName == "BackpackType"
                    and (normalizedValue == "small" or normalizedValue == "s"
                        or normalizedValue == "medium" or normalizedValue == "med"
                        or normalizedValue == "m" or normalizedValue == "large" or normalizedValue == "l")
                if (CategoryAttributes[attributeName] and (mappedCategory == category or (typedBackpack and category == "Backpacks")))
                    or (category == "Hazmat" and BooleanHazmatAttributeLookup[attributeName]
                        and (value == true or (typeof(value) == "string" and string.lower(value) == "true")) )
                    or (category == "MycoStim" and BooleanMycoStimAttributeLookup[attributeName]
                        and (value == true or (typeof(value) == "string" and string.lower(value) == "true")) ) then
                    info.Confidence = 0.99
                    info.Method = "DeveloperAttribute"
                    info.Evidence = attributeName .. " = " .. tostring(value)
                    info.MatchedName = typeof(value) == "string" and value or alias
                    return info
                end
            end
        end

        if category == "Locations" then
            info.Confidence = 0.94
            info.Method = "LocationAnchor"
            info.Evidence = "Recognized location name, marker, or location metadata"
            return info
        end

        local candidates, owners = GetNameCandidates(instance)
        local memory, memoryOwner, memoryName = GetMemoryMatch(candidates, owners)
        if memory and memory.Category == category then
            info.Confidence = 0.96
            info.Method = "ApprovedMemory"
            info.Evidence = "Previously approved exact-name classification"
            info.MatchedName = memory.DisplayName or memoryName
            info.EvidenceNode = memoryOwner
            return info
        end

        if category == "Creatures" and aliasEvidence then
            info.Confidence = 0.97
            info.Method = "KnownCreatureAlias"
            info.Evidence = "Known creature alias matched on " .. aliasEvidence.Name
            info.MatchedName = alias
            return info
        end

        local candidates, owners = GetNameCandidates(instance)
        if alias and alias ~= "Unknown" then
            for index, candidate in ipairs(candidates) do
                if NameMatches(candidate, alias) then
                    local exact = Normalize(candidate) == Normalize(alias)
                    info.Confidence = exact and 0.97 or 0.92
                    info.Method = category == "Creatures" and "CreatureNameAlias" or "ItemNameAlias"
                    info.Evidence = string.format("Matched alias '%s' in name '%s'", alias, candidate)
                    info.MatchedName = candidate
                    info.EvidenceNode = owners and owners[index] or nil
                    return info
                end
            end
        end

        if category == "Creatures" then
            if HasCreatureMarker(instance) then
                info.Confidence = 0.91
                info.Method = "CreatureMarker"
                info.Evidence = "Creature marker attribute present"
                return info
            end
            local rig = FindRigModel(instance)
            local rigInfo = rig and GetRigInfo(rig) or nil
            if rigInfo and rigInfo.Humanoid then
                info.Confidence = 0.78
                info.Method = "HumanoidRig"
                info.Evidence = "Non-player rig contains a Humanoid"
                return info
            elseif rigInfo and rigInfo.AnimationController and HasNPCHintCandidates(candidates) then
                info.Confidence = 0.84
                info.Method = "AnimatedNPCRig"
                info.Evidence = "AnimationController plus NPC naming hint"
                return info
            end
        end

        if category == "Unknown" then
            info.Confidence = 0.35
            info.Method = "UnknownMarker"
            info.Evidence = "Pickup / collectible / interactable marker; manual review recommended"
            return info
        end

        return info
    end

    local ClassifyCore = Classify
    Classify = function(instance)
        local category, target, alias, source, aliasEvidence = ClassifyCore(instance)
        local shouldReviewUnknown = category == "Unknown" or category == nil
        local knownCategoryDisabled = false
        if category == nil and instance and instance.Parent then
            local explicitCategory = GetExplicitCategory(instance)
            if explicitCategory and explicitCategory ~= "Unknown"
                and not CategoryEnabled(explicitCategory) then
                knownCategoryDisabled = true
            else
                local candidates, owners = GetNameCandidates(instance)
                local knownEntity = FindEntityAliasInCandidates(candidates, owners)
                local knownItemCategory = FindItemCategoryInCandidates(candidates)
                local memoryRecord = GetMemoryMatch(candidates, owners)
                if (knownEntity and not State.Categories.Creatures)
                    or (knownItemCategory and not State.Categories[knownItemCategory])
                    or (memoryRecord and not CategoryEnabled(memoryRecord.Category)) then
                    knownCategoryDisabled = true
                end
            end
        end
        if category == "Resources" and source then
            local tool = FindNearestTool(source)
            if tool then
                local candidates = GetNameCandidates(source)
                local knownCategory = FindItemCategoryInCandidates(candidates)
                if not knownCategory then
                    shouldReviewUnknown = true
                end
            end
        end
        if shouldReviewUnknown and not knownCategoryDisabled and instance and instance.Parent
            and not IsLocalCharacterRelated(instance) and not IsExcluded(instance)
            and (category == "Unknown" or HasUnknownObjectMarker(instance)) then
            RecordUnknownCandidate(instance, category == "Unknown"
                and "Explicitly marked unknown object" or "Marked object has no recognized category")
        end

        if not category then
            return nil
        end
        local classificationInfo = BuildClassificationInfo(instance, category, alias, source, aliasEvidence)
        local method = classificationInfo.Method
        Engine.ClassificationMethodCounts[method] = (Engine.ClassificationMethodCounts[method] or 0) + 1
        if method == "ApprovedMemory" then
            Engine.MemoryMatchCount += 1
        end
        return category, target, alias, source, aliasEvidence, classificationInfo
    end

    --==========================================================
    -- DISTANCE
    --==========================================================

    local function GetDistance(part)
        local camera = Workspace.CurrentCamera
        if not camera or not part or not part.Parent then
            return nil
        end
        return (camera.CFrame.Position - part.Position).Magnitude
    end

    --==========================================================
    -- GUI ENTITY STATUS
    --==========================================================

    local function UpdateEntityStatus(name, delta)
        if not KnownEntityNames[name] then
            return
        end

        Engine.EntityCounts[name] = math.max(0, (Engine.EntityCounts[name] or 0) + delta)
        local count = Engine.EntityCounts[name]

        local status = count > 0
            and (count == 1 and "DETECTED" or ("DETECTED x" .. tostring(count)))
            or "SEARCHING"

        pcall(function()
            Interface.SetEntityStatus(name, status, count > 0 and T.Green or T.Muted)
        end)
    end

    --==========================================================
    -- VISUAL CLEANUP
    --==========================================================

    local function RemoveVisuals(entry)
        if not entry then
            return
        end

        if entry.Highlight then
            entry.Highlight:Destroy()
            entry.Highlight = nil
            Engine.Highlights = math.max(0, Engine.Highlights - 1)
            Engine.HighlightDestroyCount += 1
        end

        if entry.Billboard then
            entry.Billboard:Destroy()
            entry.Billboard = nil
            Engine.Labels = math.max(0, Engine.Labels - 1)
            Engine.LabelDestroyCount += 1
        end
    end

    local function RebuildEntryIndex(target, entry)
        for _, node in ipairs(entry.IndexedNodes or {}) do
            local targets = Engine.DescendantEntries[node]
            if targets then
                targets[target] = nil
                if next(targets) == nil then
                    Engine.DescendantEntries[node] = nil
                end
            end
        end

        local indexedNodes = {}
        local seenNodes = {}
        local function indexBranch(node)
            local depth = 0
            while node and node ~= Workspace and depth < 32 do
                if seenNodes[node] then
                    break
                end
                seenNodes[node] = true
                local targets = Engine.DescendantEntries[node]
                if not targets then
                    targets = setmetatable({}, {__mode = "k"})
                    Engine.DescendantEntries[node] = targets
                end
                targets[target] = true
                indexedNodes[#indexedNodes + 1] = node
                node = node.Parent
                depth += 1
            end
        end

        indexBranch(target)
        indexBranch(entry.Source)
        indexBranch(entry.AliasEvidence)
        indexBranch(entry.Part)
        entry.IndexedNodes = indexedNodes
    end

    local function RemoveEntryIndex(target, entry)
        for _, node in ipairs(entry.IndexedNodes or {}) do
            local targets = Engine.DescendantEntries[node]
            if targets then
                targets[target] = nil
                if next(targets) == nil then
                    Engine.DescendantEntries[node] = nil
                end
            end
        end
        entry.IndexedNodes = nil
    end

    RemoveTarget = function(target)
        local entry = Engine.Entries[target]
        if not entry then
            return
        end

        RemoveVisuals(entry)
        RemoveEntryIndex(target, entry)

        if entry.Category == "Creatures" and entry.EntityAlias then
            UpdateEntityStatus(entry.EntityAlias, -1)
        end

        Engine.Entries[target] = nil
        local index = Engine.EntryIndex[target]
        if index then
            local lastIndex = #Engine.EntryList
            local lastTarget = Engine.EntryList[lastIndex]
            Engine.EntryList[index] = lastTarget
            Engine.EntryList[lastIndex] = nil
            Engine.EntryIndex[target] = nil
            if lastTarget and lastTarget ~= target then
                Engine.EntryIndex[lastTarget] = index
            end
            if Engine.VisualCursor > #Engine.EntryList then
                Engine.VisualCursor = 1
            end
        end
    end

    local CategoryRemovalGeneration = {}
    local function RemoveCategoryTargets(categoryName)
        CategoryRemovalGeneration[categoryName] = (CategoryRemovalGeneration[categoryName] or 0) + 1
        local generation = CategoryRemovalGeneration[categoryName]
        local removal = {}
        for target, entry in pairs(Engine.Entries) do
            if entry.Category == categoryName then
                removal[#removal + 1] = target
            end
        end

        task.spawn(function()
            local processed = 0
            for _, target in ipairs(removal) do
                if Engine.Stopped or generation ~= CategoryRemovalGeneration[categoryName] then
                    return
                end
                local enabled = categoryName == "Locations"
                    and (State.Settings.LocationText == true or State.Settings.LocationMarkers == true)
                    or State.Categories[categoryName] == true
                local entry = Engine.Entries[target]
                if not enabled and entry and entry.Category == categoryName then
                    RemoveTarget(target)
                end
                processed += 1
                if processed % 100 == 0 then
                    task.wait()
                end
            end
        end)
    end

    --==========================================================
    -- HIGHLIGHT / LABEL CREATION
    --==========================================================

    local function GetCategoryColor(category)
        if category == "Locations" then
            return Color3.fromRGB(48, 190, 255)
        elseif category == "CraftingFocus" then
            return Color3.fromRGB(255, 211, 83)
        end
        return CategoryColor[category] or T.White
    end

    local LOCATION_HIGHLIGHT_RESERVE = 6
    local LOCATION_LABEL_RESERVE = 6

    local function CreateHighlight(target, entry)
        if IsVisualBlocked(target, entry.Category)
            or IsVisualBlocked(entry.Source, entry.Category)
            or IsVisualBlocked(entry.Part, entry.Category) then
            return nil
        end
        if not Engine.ExternalHighlightScanReady then
            return nil
        end
        local highlightLimit = GetMaxHighlights()
        if entry.Category ~= "Locations" and entry.Category ~= "CraftingFocus" then
            highlightLimit = math.max(8, highlightLimit - LOCATION_HIGHLIGHT_RESERVE)
        end
        if Engine.Highlights >= highlightLimit
            or Engine.Highlights + Engine.ExternalHighlights >= MAX_TOTAL_HIGHLIGHTS then
            return nil
        end
        if entry.Category == "Locations" and not State.Settings.LocationMarkers then
            return nil
        end

        local adornee = (target:IsA("Model") or target:IsA("BasePart")) and target or entry.Part
        if not adornee then
            return nil
        end

        local color = GetCategoryColor(entry.Category)
        local highlight = Instance.new("Highlight")
        highlight.Name = "UnfoundESPHighlight"
        highlight.Adornee = adornee
        local throughWalls = entry.Category == "CraftingFocus"
            or entry.Category == "Locations" and State.Settings.LocationXray
            or entry.Category ~= "Locations" and entry.Category ~= "CraftingFocus" and State.Settings.AlwaysOnTop
        highlight.DepthMode = throughWalls
            and Enum.HighlightDepthMode.AlwaysOnTop
            or Enum.HighlightDepthMode.Occluded
        highlight.FillColor = color
        highlight.OutlineColor = color
        highlight.FillTransparency = entry.Category == "CraftingFocus" and 0.14
            or (entry.Category == "Creatures" or entry.Category == "Players") and 1
            or entry.Category == "Locations" and 0.94
            or GetFillTransparency()
        highlight.OutlineTransparency = 0
        highlight.Parent = Workspace

        Engine.Highlights += 1
        Engine.HighlightCreateCount += 1
        return highlight
    end

    local function CreateBillboard(entry)
        if IsVisualBlocked(entry.Target, entry.Category)
            or IsVisualBlocked(entry.Source, entry.Category)
            or IsVisualBlocked(entry.Part, entry.Category) then
            return nil
        end
        local labelLimit = GetMaxLabels()
        if entry.Category ~= "Locations" and entry.Category ~= "CraftingFocus" then
            labelLimit = math.max(8, labelLimit - LOCATION_LABEL_RESERVE)
        end
        if Engine.Labels >= labelLimit or not entry.Part then
            return nil
        end

        local color = GetCategoryColor(entry.Category)
        local isLocation = entry.Category == "Locations"
        local isCraftingFocus = entry.Category == "CraftingFocus"
        local labelSize = isLocation
            and math.clamp(math.floor(tonumber(State.Settings.LocationLabelSize) or 17), 12, 22)
            or isCraftingFocus and 15
            or math.clamp(math.floor(tonumber(State.Settings.LabelSize) or 13), 10, 18)
        local labelWidth = isLocation
            and math.clamp(labelSize * 18, 250, 360)
            or isCraftingFocus and 285
            or math.clamp(labelSize * 17, 190, 300)
        local billboard = Instance.new("BillboardGui")
        billboard.Name = "UnfoundESPLabel"
        billboard.Adornee = entry.Part
        billboard.Size = UDim2.fromOffset(isLocation and math.max(320, labelWidth) or labelWidth, (isLocation or isCraftingFocus) and 42 or 30)
        billboard.StudsOffset = isLocation
            and Vector3.new(0, 4.4, 0)
            or Vector3.new(0, math.clamp(tonumber(State.Settings.LabelOffset) or 27, 10, 50) / 10, 0)
        billboard.AlwaysOnTop = entry.Category ~= "Locations" or State.Settings.LocationXray == true
        billboard.LightInfluence = 0
        billboard.MaxDistance = GetCategoryMaxDistance(entry.Category)

        local label = Instance.new("TextLabel")
        label.Name = "Text"
        label.Position = UDim2.fromOffset(isLocation and 43 or 4, 0)
        label.Size = UDim2.new(1, isLocation and -49 or -8, 1, 0)
        label.BackgroundTransparency = (isLocation or isCraftingFocus) and 0.04 or 1
        label.BackgroundColor3 = isCraftingFocus and Color3.fromRGB(36, 29, 12) or Color3.fromRGB(7, 18, 30)
        label.TextColor3 = color
        label.TextStrokeColor3 = Color3.new(0, 0, 0)
        label.TextStrokeTransparency = 0.12
        label.Font = Enum.Font.GothamBold
        if isLocation or isCraftingFocus then
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, 7)
            corner.Parent = label
            local outline = Instance.new("UIStroke")
            outline.Color = isCraftingFocus and Color3.fromRGB(255, 211, 83) or Color3.fromRGB(55, 190, 235)
            outline.Thickness = isCraftingFocus and 1.6 or 1.2
            outline.Transparency = 0.08
            outline.Parent = label
            if isLocation then
            local marker = Instance.new("TextLabel")
            marker.Name = "LocationMarker"
            marker.Position = UDim2.fromOffset(6, 0)
            marker.Size = UDim2.fromOffset(32, 64)
            marker.BackgroundTransparency = 1
            marker.Text = "⌖"
            marker.Font = Enum.Font.GothamBold
            marker.TextSize = 24
            marker.TextColor3 = Color3.fromRGB(90, 220, 245)
            marker.TextStrokeTransparency = 0.35
            marker.ZIndex = 2
            marker.Parent = billboard
            local accent = Instance.new("Frame")
            accent.Name = "LocationAccent"
            accent.Position = UDim2.fromOffset(0, 8)
            accent.Size = UDim2.fromOffset(3, 48)
            accent.BackgroundColor3 = Color3.fromRGB(65, 205, 235)
            accent.BorderSizePixel = 0
            accent.Parent = billboard
            local accentCorner = Instance.new("UICorner")
            accentCorner.CornerRadius = UDim.new(1, 0)
            accentCorner.Parent = accent
            end
        end
        label.TextSize = isLocation and math.clamp(labelSize - 3, 10, 17) or labelSize
        label.TextWrapped = isLocation or isCraftingFocus
        label.TextTruncate = Enum.TextTruncate.AtEnd
        label.TextXAlignment = (isLocation or isCraftingFocus) and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
        label.RichText = false
        label.TextYAlignment = Enum.TextYAlignment.Center
        label.Text = entry.DisplayName
        label.Parent = billboard

        billboard.Parent = PlayerGui
        Engine.Labels += 1
        Engine.LabelCreateCount += 1
        return billboard
    end

    local function EnsureHealthTrack(billboard)
        local existing = billboard:FindFirstChild("HealthTrack")
        if existing then
            return existing
        end

        local track = Instance.new("Frame")
        track.Name = "HealthTrack"
        track.Position = UDim2.new(0, 8, 1, -7)
        track.Size = UDim2.new(1, -16, 0, 4)
        track.BackgroundColor3 = Color3.fromRGB(20, 22, 27)
        track.BackgroundTransparency = 0.08
        track.BorderSizePixel = 0
        track.Parent = billboard

        local trackCorner = Instance.new("UICorner")
        trackCorner.CornerRadius = UDim.new(1, 0)
        trackCorner.Parent = track

        local fill = Instance.new("Frame")
        fill.Name = "Fill"
        fill.Size = UDim2.fromScale(1, 1)
        fill.BackgroundColor3 = T.Green
        fill.BorderSizePixel = 0
        fill.Parent = track

        local fillCorner = Instance.new("UICorner")
        fillCorner.CornerRadius = UDim.new(1, 0)
        fillCorner.Parent = fill
        return track
    end

    local function GetLocalRootPart()
        local character = Player.Character
        if not character then
            return nil
        end
        local root = character:FindFirstChild("HumanoidRootPart")
            or character.PrimaryPart
            or character:FindFirstChild("UpperTorso")
            or character:FindFirstChild("Torso")
        return root and root:IsA("BasePart") and root or nil
    end

    local function GetRelativeDirectionInfo(targetPart)
        local root = GetLocalRootPart()
        if not root or not targetPart or not targetPart.Parent then
            return nil, nil
        end
        local offset = targetPart.Position - root.Position
        if offset.Magnitude < 0.05 then
            return nil, nil
        end
        local unit = offset.Unit
        local forwardDot = root.CFrame.LookVector:Dot(unit)
        local rightDot = root.CFrame.RightVector:Dot(unit)
        local angle = (math.deg(math.atan2(rightDot, forwardDot)) + 360) % 360
        local sectors = {
            "FRONT", "FRONT-RIGHT", "RIGHT", "REAR-RIGHT",
            "BEHIND", "REAR-LEFT", "LEFT", "FRONT-LEFT",
        }
        local sectorIndex = (math.floor((angle + 22.5) / 45) % 8) + 1
        return sectors[sectorIndex], forwardDot, rightDot
    end

    --==========================================================
    -- THREAT STATE + AIM LAB TARGETING
    --==========================================================

    local function CollectTrackedCreatureTargets()
        local output = {}
        local seen = {}

        for index = 1, #Engine.EntryList do
            local target = Engine.EntryList[index]
            local entry = target and Engine.Entries[target]
            if entry and entry.Category == "Creatures" and target.Parent
                and target:IsDescendantOf(Workspace) then
                seen[target] = true
                output[#output + 1] = {
                    Target = target,
                    Entry = entry,
                    Tracking = Engine.CreatureTargets[target],
                    Alias = entry.EntityAlias or entry.DisplayName,
                }
            end
        end

        for target, tracking in pairs(Engine.CreatureTargets) do
            if not target or not target.Parent or not target:IsDescendantOf(Workspace) then
                Engine.CreatureTargets[target] = nil
            elseif not seen[target] then
                output[#output + 1] = {
                    Target = target,
                    Entry = Engine.Entries[target],
                    Tracking = tracking,
                    Alias = tracking and tracking.Alias,
                }
            end
        end

        return output
    end

    local AimSystem = {}
    AimSystem.CurrentTarget = nil
    AimSystem.CurrentPart = nil
    AimSystem.CurrentAlias = nil
    AimSystem.CurrentDistance = nil
    AimSystem.LastSelection = 0

    function AimSystem.IsTargetingLocalPlayer(target)
        if not target or not target.Parent then return false, nil end
        local localCharacter = Player.Character
        local localName = string.lower(Player.Name)
        local displayName = string.lower(Player.DisplayName or Player.Name)
        local userId = Player.UserId
        local localFlags = {
            HasNoticedLocalPlayer = true, IsTargetingLocalPlayer = true,
            AggroOnLocalPlayer = true, DetectedLocalPlayer = true,
            SeesLocalPlayer = true, IsChasingLocalPlayer = true,
            IsAttackingLocalPlayer = true,
        }
        local userIdAttributes = {
            TargetUserId = true, TargetUserID = true, TargetPlayerId = true,
            CurrentTargetUserId = true, AggroTargetUserId = true,
            AttackTargetUserId = true, ChaseTargetUserId = true, TargetPlayerUserId = true,
        }
        local targetNameAttributes = {
            Target = true, TargetName = true, CurrentTarget = true, CurrentTargetName = true,
            AggroTarget = true, AggroTargetName = true, AttackTarget = true,
            AttackTargetName = true, TargetPlayer = true, TargetPlayerName = true,
            ChaseTarget = true, ChaseTargetName = true,
        }
        local targetValueNames = {
            target = true, currenttarget = true, aggrotarget = true,
            attacktarget = true, targetplayer = true, targetcharacter = true,
            chasetarget = true,
        }
        local function valueIsLocalPlayer(value)
            if value == Player or (localCharacter and value == localCharacter) then return true end
            if typeof(value) == "Instance" then
                local _, owner = GetPlayerCharacterOwner(value)
                if owner == Player then return true end
                if value:IsA("Player") and value == Player then return true end
                if value:IsA("ValueBase") then
                    local text = string.lower(tostring(value.Value))
                    return text == localName or text == displayName or tonumber(value.Value) == userId
                end
            elseif type(value) == "string" then
                local text = string.lower(value)
                return text == localName or text == displayName
            elseif type(value) == "number" then
                return value == userId
            end
            return false
        end

        local rig = FindRigModel(target) or FindNearestModel(target) or target
        for _, node in ipairs(GetAncestors(rig)) do
            for attributeName, value in pairs(node:GetAttributes()) do
                if localFlags[attributeName] and value == true then
                    return true, attributeName
                elseif userIdAttributes[attributeName] then
                    local numberValue = tonumber(value)
                    if numberValue and numberValue == userId then return true, attributeName end
                elseif targetNameAttributes[attributeName] and valueIsLocalPlayer(value) then
                    return true, attributeName
                end
            end
            for _, child in ipairs(node:GetChildren()) do
                local normalizedName = Normalize(child.Name):gsub("%s+", "")
                if targetValueNames[normalizedName] then
                    if child:IsA("ObjectValue") and valueIsLocalPlayer(child.Value) then
                        return true, child.Name
                    elseif child:IsA("StringValue") and valueIsLocalPlayer(child.Value) then
                        return true, child.Name
                    elseif (child:IsA("IntValue") or child:IsA("NumberValue"))
                        and tonumber(child.Value) == userId then
                        return true, child.Name
                    end
                elseif userIdAttributes[child.Name] and child:IsA("ValueBase")
                    and tonumber(child.Value) == userId then
                    return true, child.Name
                end
            end
        end
        return false, nil
    end

    function AimSystem.ResolveAimPart(target)
        if not target or not target.Parent then return nil end
        local model = FindRigModel(target) or FindNearestModel(target) or target
        local mode = State.Settings.AimAssistTargetPart or "Head"
        local candidates
        if mode == "Head" then candidates = {"Head"}
        elseif mode == "UpperTorso" then candidates = {"UpperTorso", "Torso"}
        elseif mode == "Root" then candidates = {"HumanoidRootPart", "RootPart", "PrimaryPart"}
        else candidates = {"Head", "UpperTorso", "Torso", "HumanoidRootPart", "RootPart"} end
        for _, name in ipairs(candidates) do
            local part
            if name == "PrimaryPart" and model:IsA("Model") then part = model.PrimaryPart
            else part = model:FindFirstChild(name, true) end
            if part and part:IsA("BasePart") then return part end
        end
        if mode == "Head" or mode == "Auto" then
            -- Some custom UNFOUND rigs use lower-case head parts, Skull, Face,
            -- or a dedicated hitbox instead of a part literally named "Head".
            local bestHead, bestScore
            for _, descendant in ipairs(model:GetDescendants()) do
                if descendant:IsA("BasePart") then
                    local partName = string.lower(descendant.Name):gsub("[^%w]+", " "):gsub("%s+", " ")
                    local score
                    if partName == "head" then score = 100
                    elseif partName == "head hitbox" or partName == "head part" then score = 95
                    elseif partName == "skull" or partName == "face" or partName == "cranium" then score = 85
                    elseif string.find(partName, "head", 1, true) then score = 70 end
                    if score and (not bestScore or score > bestScore) then
                        bestHead, bestScore = descendant, score
                    end
                end
            end
            if bestHead then return bestHead end
        end
        if mode == "Auto" then return ResolvePart(target) end
        return nil
    end

    function AimSystem.HasLineOfSight(part, target)
        local camera = Workspace.CurrentCamera
        if not camera or not part then return false end
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        local targetRig = FindRigModel(target) or FindNearestModel(target) or target
        local filter = {Player.Character, targetRig}
        for _, otherPlayer in ipairs(Players:GetPlayers()) do
            if otherPlayer.Character then filter[#filter + 1] = otherPlayer.Character end
        end
        params.FilterDescendantsInstances = filter
        params.IgnoreWater = true
        local origin = camera.CFrame.Position
        return Workspace:Raycast(origin, part.Position - origin, params) == nil
    end

    function AimSystem.IsHeavyWeaponEquipped()
        local character = Player.Character
        local tool = character and character:FindFirstChildOfClass("Tool")
        if not tool then return false, "No weapon equipped" end
        local weaponName = Normalize(tool.Name)
        local allowed = {
            ["remington 870"] = true, shotgun = true, m249 = true, ["m 249"] = true,
            ["mer ker"] = true, ["pipe bomb"] = true, molotov = true,
            flashbang = true, ["emp grenade"] = true, ["gas grenade"] = true,
            ["spike grenade"] = true,
        }
        if allowed[weaponName] then return true, tool.Name end
        for key in pairs(allowed) do
            if string.find(weaponName,key,1,true) then return true,tool.Name end
        end
        return false,tool.Name
    end

    function AimSystem.SelectTarget()
        local camera = Workspace.CurrentCamera
        if not camera then return nil end
        local viewport = camera.ViewportSize
        local center = Vector2.new(viewport.X * 0.5, viewport.Y * 0.5)
        local maxFov = math.clamp(tonumber(State.Settings.AimAssistFOV) or 150,30,500)
        local maxRange = math.clamp(tonumber(State.Settings.AimAssistRange) or 250,50,800)
        local selectedEntity = State.Settings.AimAssistTargetEntity or "All Creatures"
        local priority = State.Settings.AimAssistPriority or "Screen Center"
        local best, bestPart, bestAlias, bestDistance, bestScore
        local creatureTargets = CollectTrackedCreatureTargets()
        for _, tracked in ipairs(creatureTargets) do
            local target = tracked.Target
            local entry = tracked.Entry
            if target and target.Parent and not IsPlayerRelated(target)
                and not (entry and entry.IsMerchant) and not IsMerchantRelated(target) then
                local alias = tracked.Alias or GetCreatureDisplayAlias(target)
                if selectedEntity == "All Creatures" or alias == selectedEntity then
                    local part = AimSystem.ResolveAimPart(target)
                    if part and part.Parent then
                        local worldDistance = (camera.CFrame.Position - part.Position).Magnitude
                        if worldDistance <= maxRange then
                            local projected, onScreen = camera:WorldToViewportPoint(part.Position)
                            if onScreen and projected.Z > 0 then
                                local screenDistance = (Vector2.new(projected.X,projected.Y) - center).Magnitude
                                if screenDistance <= maxFov then
                                    local hasLOS = not State.Settings.AimAssistRequireLOS or AimSystem.HasLineOfSight(part,target)
                                    if hasLOS then
                                        local score
                                        if priority == "Nearest" then score = worldDistance
                                        elseif priority == "Threat" then
                                            local targeting = AimSystem.IsTargetingLocalPlayer(target)
                                            score = targeting and (screenDistance * 0.4) or (screenDistance + 10000)
                                        else score = screenDistance end
                                        if not bestScore or score < bestScore then
                                            best,bestPart,bestAlias,bestDistance,bestScore=target,part,alias,worldDistance,score
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        return best,bestPart,bestAlias,bestDistance
    end

    function AimSystem.Clear()
        local hadTarget = AimSystem.CurrentTarget ~= nil or AimSystem.CurrentPart ~= nil
        AimSystem.CurrentTarget=nil; AimSystem.CurrentPart=nil; AimSystem.CurrentAlias=nil; AimSystem.CurrentDistance=nil
        if Interface.UpdateAimAssistOverlay then Interface.UpdateAimAssistOverlay(nil) end
        if hadTarget and Interface.SetAimAssistStatus then
            Interface.SetAimAssistStatus("AIM ASSIST STANDBY  •  No active target.")
        end
    end

    function AimSystem.UpdateFrame(deltaTime)
        if not State.Master or not State.Settings.AimAssistEnabled then
            if AimSystem.CurrentTarget then AimSystem.Clear() end
            if Interface.UpdateAimAssistOverlay then Interface.UpdateAimAssistOverlay(nil) end
            return
        end
        local now = os.clock()
        if now - AimSystem.LastSelection >= 0.12 then
            AimSystem.LastSelection = now
            local target,part,alias,distance = AimSystem.SelectTarget()
            AimSystem.CurrentTarget=target; AimSystem.CurrentPart=part; AimSystem.CurrentAlias=alias; AimSystem.CurrentDistance=distance
            if Interface.SetAimAssistStatus then
                if target and part then
                    local suffix = ""
                    if alias == "Mourner" then
                        local heavy = AimSystem.IsHeavyWeaponEquipped()
                        suffix = heavy and "  •  HEAVY WEAPON READY" or "  •  MOURNER RESISTS ORDINARY GUNS"
                    end
                    Interface.SetAimAssistStatus(string.format("TRACKING  •  %s  •  %d STUDS%s",tostring(alias),math.floor((distance or 0)+0.5),suffix))
                else
                    Interface.SetAimAssistStatus("SEARCHING  •  No matching creature inside range / FOV / line of sight.")
                end
            end
        end
        local target,part= AimSystem.CurrentTarget,AimSystem.CurrentPart
        local camera=Workspace.CurrentCamera
        if not target or not target.Parent or not part or not part.Parent or not camera then
            AimSystem.Clear(); return
        end
        if Interface.UpdateAimAssistOverlay then Interface.UpdateAimAssistOverlay(part) end
        local look=CFrame.lookAt(camera.CFrame.Position,part.Position)
        local smoothness=math.clamp(tonumber(State.Settings.AimAssistSmoothness) or 12,1,24)
        local alpha=math.clamp(1-math.exp(-smoothness*math.max(deltaTime,1/240)),0.015,0.55)
        camera.CFrame=camera.CFrame:Lerp(look,alpha)
    end

    Interface.ClearAimAssistTarget = AimSystem.Clear
    Interface.GetAimAssistSuggestion = function()
        local target,part=AimSystem.CurrentTarget,AimSystem.CurrentPart
        if not target or not target.Parent or not part or not part.Parent then return nil end
        return {Target=target,Part=part,Position=part.Position,Entity=AimSystem.CurrentAlias,Distance=AimSystem.CurrentDistance,ClientSuggestionOnly=true}
    end

    -- Entity Detector reports nearby tracked creatures by default. The separate
    -- TargetingYou flag is set only when explicit AI state identifies this player.
    local function PulseEntityDetector(manual)
        if Engine.Stopped or not State.Master then
            return {Checked = 0, InRange = 0, Occluded = 0, Error = "Scanner inactive"}
        end
        local root = GetLocalRootPart()
        if not root then
            if Interface.SetEntityDetectorStatus then
                Interface.SetEntityDetectorStatus("Waiting for your character root to load.")
            end
            return {Checked = 0, InRange = 0, Occluded = 0, Error = "Character unavailable"}
        end

        local range = math.clamp(tonumber(State.Settings.EntityDetectorRange) or 125, 25, 250)
        local rangeSquared = range * range
        local onlyOccluded = State.Settings.EntityDetectorOccludedOnly == true
        local requireAggro = State.Settings.EntityDetectorRequireAggro == true
        local creatureTargets = CollectTrackedCreatureTargets()
        local total = #creatureTargets
        local checked, inRange, occluded = 0, 0, 0
        local reports = {}
        local maximumChecks = manual and 160 or 64
        local detectorCycles = math.max(1, math.ceil(total / maximumChecks))
        Engine.EntityDetectorThreatFreshness = math.clamp(detectorCycles * 0.9 + 0.55, 1.45, 8.0)
        local pulseTimestamp = os.clock()
        if total == 0 then
            Engine.EntityDetectorPulseCount += 1
            Engine.EntityDetectorLastPulse = os.clock()
            if Interface.SetEntityDetectorStatus then
                Interface.SetEntityDetectorStatus("No creature targets found yet. Check NPC names / tags or run a rescan.")
            end
            return {Checked = 0, InRange = 0, Occluded = 0}
        end

        local startCursor = Engine.EntityDetectorCursor or 1
        local processed = math.min(total, maximumChecks)
        for offset = 0, processed - 1 do
            local index = ((startCursor + offset - 1) % total) + 1
            local tracked = creatureTargets[index]
            local target = tracked and tracked.Target
            local entry = tracked and tracked.Entry
            local tracking = tracked and tracked.Tracking
            if target and target.Parent and not IsPlayerRelated(target)
                and not (entry and entry.IsMerchant) and not IsMerchantRelated(target) then
                local part = entry and entry.Part or ResolvePart(target)
                if not part or not part.Parent or not part:IsDescendantOf(Workspace) then
                    part = ResolvePart(target)
                    if entry then entry.Part = part end
                end
                if part then
                    checked += 1
                    local offsetVector = part.Position - root.Position
                    local distanceSquared = offsetVector:Dot(offsetVector)
                    local noticedYou, threatEvidence = AimSystem.IsTargetingLocalPlayer(target)
                    if entry then
                        entry.TargetingLocalPlayer = noticedYou == true
                        entry.TargetingLocalPlayerAt = pulseTimestamp
                        entry.TargetingLocalPlayerEvidence = noticedYou and threatEvidence or nil
                    end
                    if tracking then
                        tracking.TargetingLocalPlayer = noticedYou == true
                        tracking.TargetingLocalPlayerAt = pulseTimestamp
                        tracking.TargetingLocalPlayerEvidence = noticedYou and threatEvidence or nil
                    end
                    if distanceSquared <= rangeSquared and (not requireAggro or noticedYou) then
                        inRange += 1
                        local origin = root.Position + Vector3.new(0, 1.35, 0)
                        local rayDirection = part.Position - origin
                        local params = RaycastParams.new()
                        params.FilterType = Enum.RaycastFilterType.Exclude
                        local targetContainer = FindRigModel(target) or FindNearestModel(target) or target
                        local filter = {targetContainer}
                        if Player.Character then
                            filter[#filter + 1] = Player.Character
                        end
                        -- Other player rigs should not count as world geometry
                        -- blocking a detector ray; map parts remain valid blockers.
                        for _, otherPlayer in ipairs(Players:GetPlayers()) do
                            if otherPlayer.Character then
                                filter[#filter + 1] = otherPlayer.Character
                            end
                        end
                        params.FilterDescendantsInstances = filter
                        params.IgnoreWater = true
                        local result = Workspace:Raycast(origin, rayDirection, params)
                        local isOccluded = result ~= nil
                        if isOccluded then
                            occluded += 1
                        end
                        if not onlyOccluded or isOccluded then
                            local sector = GetRelativeDirectionInfo(part)
                            reports[#reports + 1] = {
                                Name = (entry and entry.DisplayName) or tracked.Alias or GetCreatureDisplayAlias(target),
                                Distance = math.sqrt(distanceSquared),
                                Direction = sector or "UNRESOLVED",
                                Occluded = isOccluded,
                                Target = target,
                                TargetingYou = noticedYou == true,
                                Evidence = threatEvidence,
                            }
                        end
                    end
                end
            end
        end
        Engine.EntityDetectorCursor = (startCursor + processed - 1) % math.max(total, 1) + 1
        Engine.EntityDetectorPulseCount += 1
        Engine.EntityDetectorLastPulse = os.clock()

        table.sort(reports, function(a, b)
            return a.Distance < b.Distance
        end)
        local now = os.clock()
        local freshReports = {}
        for _, report in ipairs(reports) do
            local previous = Engine.EntityDetectorLastAlerts[report.Target] or -math.huge
            if now - previous >= 5.0 then
                Engine.EntityDetectorLastAlerts[report.Target] = now
                freshReports[#freshReports + 1] = report
                Engine.EntityDetectorAlertCount += 1
            end
        end

        local nearest = reports[1]
        local mainText
        local metaText
        if nearest then
            mainText = string.format("%s  •  %d STUDS", tostring(nearest.Name), math.floor(nearest.Distance + 0.5))
            metaText = string.format("%s  •  %s  •  %d IN RANGE", nearest.Direction,
                nearest.Occluded and "OCCLUDED" or "LINE OF SIGHT", inRange)
        else
            mainText = onlyOccluded and "No obscured entities found" or "No creatures in range"
            metaText = string.format("%d CHECKED  •  %d IN RANGE  •  %d OCCLUDED", checked, inRange, occluded)
        end

        if #freshReports > 0 then
            local shown = freshReports[1]
            mainText = string.format("%s  •  %d STUDS", tostring(shown.Name), math.floor(shown.Distance + 0.5))
            metaText = string.format("%s  •  %s  •  %s", shown.TargetingYou and "TARGETING YOU" or "NEARBY CREATURE",
                shown.Direction, shown.Occluded and "BEHIND COVER" or "LINE OF SIGHT")
            Interface.ShowEntityDetectorAlert(mainText, metaText, not shown.TargetingYou)
        end

        if Interface.SetEntityDetectorStatus then
            Interface.SetEntityDetectorStatus(string.format(
                "%d checked • %d detected within %d studs • %d confirmed targeting you • %d obscured%s",
                checked, inRange, range,
                (function() local count = 0; for _, report in ipairs(reports) do if report.TargetingYou then count += 1 end end; return count end)(),
                occluded, onlyOccluded and " • hidden-only" or ""
            ))
        end
        return {
            Checked = checked,
            InRange = inRange,
            Occluded = occluded,
            Reports = reports,
            Alerts = #freshReports,
        }
    end
    Interface.PulseEntityDetector = PulseEntityDetector
    Connect(RunService.RenderStepped, function(deltaTime)
        AimSystem.UpdateFrame(deltaTime)
    end)

    local function GetCreatureDirectionLabel(targetPart)
        local mode = State.Settings.CreatureDirectionMode or "Behind Only"
        if mode == "Off" then
            return nil
        end
        local sector, forwardDot, rightDot = GetRelativeDirectionInfo(targetPart)
        if not sector then
            return nil
        end
        if mode == "Behind Only" then
            return forwardDot <= -0.35 and "BEHIND" or nil
        elseif mode == "4-Way" then
            if math.abs(forwardDot) >= math.abs(rightDot) then
                return forwardDot >= 0 and "FRONT" or "BEHIND"
            end
            return rightDot >= 0 and "RIGHT" or "LEFT"
        elseif mode == "8-Way" then
            return sector
        end
        return nil
    end

    local function UpdateBillboard(entry, distance)
        local billboard = entry.Billboard
        if not billboard or not billboard.Parent then
            return
        end

        local label = billboard:FindFirstChild("Text")
        if not label then
            return
        end

        local text = entry.DisplayName
        if entry.Category == "CraftingFocus" then
            local ingredient = CraftingGetSelectedIngredient()
            text = "CRAFT MATERIAL  //  " .. string.upper(entry.DisplayName)
                .. "\nNEEDED x" .. tostring(ingredient and ingredient.Amount or 1) .. "  •  PRIORITY FIND"
        elseif entry.Category == "Locations" then
            text = "LOCATION NODE  //  " .. string.upper(text)
                .. "\nLIVE AREA ANCHOR"
        elseif State.Settings.ShowCategory then
            text = string.upper(entry.Category) .. "  •  " .. text
        end

        local wantsDistance = entry.Category == "Locations"
            and State.Settings.LocationDistance
            or entry.Category ~= "Locations" and State.Settings.Distance
        if wantsDistance and distance then
            if entry.Category == "Locations" then
                text ..= string.format("\n%d STUDS AWAY", math.floor(distance + 0.5))
            else
                text ..= "  •  " .. tostring(math.floor(distance + 0.5)) .. " studs"
            end
        elseif entry.Category == "Locations" then
            text ..= "\nTRACKED LOCATION"
        end
        if State.Settings.ShowConfidence and entry.ClassificationInfo
            and entry.Category ~= "Players" and entry.Category ~= "Locations" then
            local confidence = math.floor((tonumber(entry.ClassificationInfo.Confidence) or 0) * 100 + 0.5)
            text ..= string.format("  •  %d%%", math.clamp(confidence, 0, 100))
        end

        local isLocation = entry.Category == "Locations"
        local isCraftingFocus = entry.Category == "CraftingFocus"
        local labelSize = isLocation
            and math.clamp(math.floor(tonumber(State.Settings.LocationLabelSize) or 17), 12, 22)
            or isCraftingFocus and 15
            or math.clamp(math.floor(tonumber(State.Settings.LabelSize) or 13), 10, 18)
        local isCreature = entry.Category == "Creatures"
        local isPlayer = entry.Category == "Players"
        local healthTrack = billboard:FindFirstChild("HealthTrack")
        if isCreature then
            healthTrack = healthTrack or EnsureHealthTrack(billboard)
        elseif healthTrack then
            -- Player ESP is text-only by design; never retain or create a bar.
            healthTrack:Destroy()
            healthTrack = nil
        end

        if isCreature then
            local directionLabel = GetCreatureDirectionLabel(entry.Part)
            if directionLabel then
                text ..= "  •  [" .. directionLabel .. "]"
            end
        elseif isPlayer and State.Settings.PlayerHealthText then
            local humanoid = entry.Target and entry.Target:FindFirstChildOfClass("Humanoid")
            if humanoid and humanoid.Parent then
                local maxHealth = math.max(tonumber(humanoid.MaxHealth) or 100, 1)
                local currentHealth = math.clamp(tonumber(humanoid.Health) or 0, 0, maxHealth)
                text ..= string.format("  •  HP %d/%d", math.floor(currentHealth + 0.5), math.floor(maxHealth + 0.5))
            else
                local currentHealth, maxHealth
                for _, node in ipairs(GetAncestors(entry.Target or entry.Source or entry.Part)) do
                    currentHealth = currentHealth or tonumber(node:GetAttribute("CurrentHealth")) or tonumber(node:GetAttribute("Health")) or tonumber(node:GetAttribute("HP"))
                    maxHealth = maxHealth or tonumber(node:GetAttribute("MaxHealth")) or tonumber(node:GetAttribute("MaxHP"))
                end
                if currentHealth ~= nil then
                    text ..= string.format("  •  HP %d/%d", math.floor(currentHealth + 0.5), math.floor(math.max(maxHealth or 100, 1) + 0.5))
                else
                    text ..= "  •  HP --"
                end
            end
        end

        local hasHealth = false
        local healthFraction = nil
        if isCreature then
            local rig = FindRigModel(entry.Source or entry.Target or entry.Part)
            local rigInfo = rig and GetRigInfo(rig) or nil
            local humanoid = rigInfo and rigInfo.Humanoid or nil
            local currentHealth, maximumHealth

            if humanoid and humanoid.Parent then
                currentHealth = tonumber(humanoid.Health)
                maximumHealth = tonumber(humanoid.MaxHealth)
            else
                for _, node in ipairs(GetAncestors(entry.Source or entry.Target or entry.Part)) do
                    currentHealth = currentHealth
                        or tonumber(node:GetAttribute("CurrentHealth"))
                        or tonumber(node:GetAttribute("Health"))
                        or tonumber(node:GetAttribute("HP"))
                    maximumHealth = maximumHealth
                        or tonumber(node:GetAttribute("MaxHealth"))
                        or tonumber(node:GetAttribute("MaxHP"))
                end
            end

            if currentHealth ~= nil then
                maximumHealth = math.max(maximumHealth or 100, 1)
                currentHealth = math.clamp(currentHealth, 0, maximumHealth)
                healthFraction = currentHealth / maximumHealth
                hasHealth = true
            end

            if healthTrack then
                healthTrack.Visible = hasHealth
                if hasHealth then
                    local fill = healthTrack:FindFirstChild("Fill")
                    if fill then
                        fill.Size = UDim2.fromScale(healthFraction, 1)
                        fill.BackgroundColor3 = Color3.fromRGB(235, 70, 78):Lerp(T.Green, healthFraction)
                    end
                end
            end

            if healthFraction then
                text ..= string.format("  •  %d%% HP", math.floor(healthFraction * 100 + 0.5))
            else
                text ..= "  •  HP --"
            end
        end

        label.TextSize = labelSize
        label.Text = text
        label.TextColor3 = GetCategoryColor(entry.Category)
        if isLocation or isCraftingFocus then
            label.Position = UDim2.fromOffset(isLocation and 43 or 10, 0)
            label.Size = UDim2.new(1, isLocation and -49 or -18, 1, 0)
            label.TextSize = isLocation and math.clamp(labelSize - 3, 10, 17) or 12
            label.TextWrapped = true
            label.TextXAlignment = Enum.TextXAlignment.Left
            label.TextYAlignment = Enum.TextYAlignment.Center
        else
            label.Position = UDim2.fromOffset(4, 0)
            label.Size = (isCreature and hasHealth)
                and UDim2.new(1, -8, 0, 23)
                or UDim2.new(1, -8, 1, 0)
        end
        local labelWidth = isLocation
            and math.clamp(labelSize * 18, 280, 380)
            or isCraftingFocus and 285
            or math.clamp(labelSize * ((entry.Category == "Creatures" or isPlayer) and 24 or 17), isPlayer and 250 or 190, isPlayer and 420 or 360)
        billboard.Size = UDim2.fromOffset(
            labelWidth,
            isLocation and 64 or isCraftingFocus and 42 or (isCreature and hasHealth) and 38 or 30
        )
    end

    --==========================================================
    -- REGISTRATION / ENTITY ALIAS UPGRADES
    --==========================================================

    local function RegisterTarget(target, category, alias, source, aliasEvidence, classificationInfo)
        if Engine.Stopped or not State.Master or not target or not target.Parent then
            return
        end
        if category == "Creatures" and CreatureTrackingRequested() then
            local creatureAlias = alias
            if not creatureAlias or creatureAlias == "" or creatureAlias == "Unknown" then
                creatureAlias = GetCreatureDisplayAlias(source or target)
            end
            Engine.CreatureTargets[target] = {
                Alias = creatureAlias,
                LastSeen = os.clock(),
                TargetingLocalPlayer = false,
                TargetingLocalPlayerAt = -math.huge,
            }
        end
        if IsVisualBlocked(target, category) or IsVisualBlocked(source, category) then
            return
        end
        if not CategoryEnabled(category) then
            return
        end
        -- Keep a pending entry even if the model has not streamed its BaseParts yet.
        -- The visual updater retries ResolvePart without losing the classification.
        local part = ResolvePart(target)

        if category == "Creatures" and (not alias or alias == "" or alias == "Unknown") then
            alias = GetCreatureDisplayAlias(source or target)
        end
        if category == "Creatures" and not KnownEntityNames[alias] then
            if classificationInfo and classificationInfo.Method == "ApprovedMemory"
                and type(alias) == "string" and alias ~= "" then
                KnownEntityNames[alias] = true
                Engine.EntityCounts[alias] = Engine.EntityCounts[alias] or 0
            end
            -- Keep useful model/metadata names instead of replacing every
            -- non-roster NPC with the same literal "Unknown" label.
        end

        local entry = Engine.Entries[target]

        if entry then
            Engine.DuplicateMergeCount += 1
            local oldCategory = entry.Category
            local oldPart = entry.Part
            local oldSource = entry.Source
            local oldAliasEvidence = entry.AliasEvidence

            if entry.Category ~= category then
                RemoveVisuals(entry)
                if entry.Category == "Creatures" and entry.EntityAlias then
                    UpdateEntityStatus(entry.EntityAlias, -1)
                end
                entry.Category = category
                entry.EntityAlias = nil
                entry.AliasEvidence = nil
                entry.AliasEvidenceInvalidated = false
            end

            if category == "Creatures" then
                local oldAlias = entry.EntityAlias
                local nextAlias = alias or GetCreatureDisplayAlias(source or target)
                local nextEvidence = aliasEvidence

                -- A generic Humanoid pass must never downgrade a target's
                -- known alias unless the original evidence node itself changed.
                if oldAlias and oldAlias ~= "Unknown"
                    and nextAlias == "Unknown"
                    and entry.AliasEvidence ~= source
                    and not entry.AliasEvidenceInvalidated then
                    nextAlias = oldAlias
                    nextEvidence = entry.AliasEvidence
                end

                if nextAlias ~= oldAlias then
                    if oldAlias then
                        UpdateEntityStatus(oldAlias, -1)
                    end
                    UpdateEntityStatus(nextAlias, 1)
                end

                entry.EntityAlias = nextAlias
                entry.AliasEvidence = nextEvidence
                entry.AliasEvidenceInvalidated = false
            end

            entry.Part = part
            entry.Source = source or entry.Source
            entry.DisplayName = GetDisplayName(
                target,
                source or entry.Source,
                entry.EntityAlias or alias,
                category
            )
            entry.MatchedAlias = alias or entry.MatchedAlias
            entry.ClassificationInfo = classificationInfo or entry.ClassificationInfo
            entry.LastClassified = os.clock()
            if oldCategory ~= entry.Category
                or oldPart ~= entry.Part
                or oldSource ~= entry.Source
                or oldAliasEvidence ~= entry.AliasEvidence then
                RebuildEntryIndex(target, entry)
            end
            if ItemCategoryLookup[category] then
                pcall(function()
                    local notified = Interface.NotifyWantedItem(
                        entry.DisplayName, category, GetDistance(part), target, "World"
                    )
                    if not notified and type(entry.MatchedAlias) == "string" then
                        Interface.NotifyWantedItem(
                            entry.MatchedAlias, category, GetDistance(part), target, "World"
                        )
                    end
                end)
            end
            return
        end

        local displayName = GetDisplayName(target, source, alias, category)

        entry = {
            Target = target,
            Category = category,
            EntityAlias = category == "Creatures" and alias or nil,
            AliasEvidence = category == "Creatures" and aliasEvidence or nil,
            AliasEvidenceInvalidated = false,
            ClassificationInfo = classificationInfo,
            DisplayName = displayName,
            MatchedAlias = alias,
            Source = source,
            Part = part,
            Highlight = nil,
            Billboard = nil,
            LastLabelUpdate = 0,
            NextHighlightAttempt = 0,
            LastClassified = os.clock(),
            InRange = nil,
            DistanceSquared = nil,
            NextPartResolve = 0,
        }

        Engine.Entries[target] = entry
        Engine.EntryList[#Engine.EntryList + 1] = target
        Engine.EntryIndex[target] = #Engine.EntryList
        RebuildEntryIndex(target, entry)

        if category == "Creatures" then
            UpdateEntityStatus(alias, 1)
        end

        if category ~= "Locations" then
            pcall(function()
                Interface.AddDetection(displayName, category, GetDistance(part))
            end)
        end
        if ItemCategoryLookup[category] then
            pcall(function()
                local notified = Interface.NotifyWantedItem(
                    displayName, category, GetDistance(part), target, "World"
                )
                -- Explicit metadata/tag aliases can be more useful than a
                -- generic source label, so try the matched alias as a fallback.
                if not notified and type(alias) == "string" and alias ~= displayName then
                    Interface.NotifyWantedItem(alias, category, GetDistance(part), target, "World")
                end
            end)
        end
    end

    -- Adding a watch after an item is already tracked should still produce
    -- an alert. Existing entries are inspected without starting a new scan.
    Interface.OnWantedItemAdded = function()
        for target, entry in pairs(Engine.Entries) do
            if ItemCategoryLookup[entry.Category] and target and target.Parent then
                local notified = Interface.NotifyWantedItem(
                    entry.DisplayName,
                    entry.Category,
                    GetDistance(entry.Part),
                    target,
                    "World"
                )
                if not notified and type(entry.MatchedAlias) == "string" then
                    Interface.NotifyWantedItem(
                        entry.MatchedAlias,
                        entry.Category,
                        GetDistance(entry.Part),
                        target,
                        "World"
                    )
                end
            end
        end

        local backpack = Player:FindFirstChildOfClass("Backpack")
        if backpack then
            for _, child in ipairs(backpack:GetChildren()) do
                if child:IsA("Tool") then
                    Interface.NotifyWantedItem(child.Name, "Inventory", nil, child, "Inventory")
                end
            end
        end
        local character = Player.Character
        if character then
            for _, child in ipairs(character:GetChildren()) do
                if child:IsA("Tool") then
                    Interface.NotifyWantedItem(child.Name, "Equipped", nil, child, "Equipped")
                end
            end
        end
    end

    -- Watch the local inventory/equipment too, so selecting or acquiring a
    -- watched Tool is called out independently of its earlier world detection.
    local LocalInventoryWatchers = {}
    local function DisconnectInventoryWatcher(slotName)
        local previous = LocalInventoryWatchers[slotName]
        if not previous then
            return
        end
        pcall(function()
            previous:Disconnect()
        end)
        for index = #Connections, 1, -1 do
            if Connections[index] == previous then
                table.remove(Connections, index)
                break
            end
        end
        LocalInventoryWatchers[slotName] = nil
    end

    local function WatchLocalInventory(container, eventType, slotName)
        if not container then
            return
        end
        slotName = slotName or eventType
        DisconnectInventoryWatcher(slotName)
        for _, child in ipairs(container:GetChildren()) do
            if child:IsA("Tool") then
                Interface.NotifyWantedItem(child.Name, eventType, nil, child, eventType)
            end
        end
        local connection = Connect(container.ChildAdded, function(child)
            if child:IsA("Tool") then
                Interface.NotifyWantedItem(child.Name, eventType, nil, child, eventType)
            end
        end)
        LocalInventoryWatchers[slotName] = connection
    end

    local currentBackpack = Player:FindFirstChildOfClass("Backpack")
    if currentBackpack then
        WatchLocalInventory(currentBackpack, "Inventory", "Backpack")
    end
    local function WatchLocalCharacter(character)
        WatchLocalInventory(character, "Equipped", "Character")
    end
    if Player.Character then
        WatchLocalCharacter(Player.Character)
    end
    Connect(Player.CharacterAdded, WatchLocalCharacter)
    Connect(Player.CharacterRemoving, function()
        DisconnectInventoryWatcher("Character")
    end)
    Connect(Player.ChildAdded, function(child)
        if child:IsA("Backpack") then
            WatchLocalInventory(child, "Inventory", "Backpack")
        end
    end)

    --==========================================================
    -- CLASSIFICATION AND RE-EVALUATION
    --==========================================================

    local ReevaluateAncestors

    local function IsInterestingFolder(instance)
        if not instance:IsA("Folder") then
            return false
        end

        -- Inspect only the folder's own name. Ancestor names are evaluated
        -- separately when its children are classified.
        for _, alias in ipairs(EntityAliases) do
            if NameMatches(instance.Name, alias) then
                return true
            end
        end
        for _, hint in ipairs(NPCHints) do
            if NameMatches(instance.Name, hint) then
                return true
            end
        end
        if LocationLookup[Normalize(instance.Name)] then
            return true
        end

        for _, tagName in ipairs(CollectionService:GetTags(instance)) do
            if TagMap[tagName] or LocationTags[tagName] or tagName == "DevESP_Target"
                or tagName == "DevESP_Excluded" or tagName == "Pickup"
                or tagName == "Collectible" or tagName == "Interactable" then
                return true
            end
        end

        for attributeName in pairs(instance:GetAttributes()) do
            if RelevantAttributeLookup[attributeName] then
                return true
            end
        end

        return false
    end

    local function IsInterestingNestedMetadata(instance)
        local isSupported = instance:IsA("ObjectValue")
            or instance:IsA("Attachment")
            or instance:IsA("Bone")
            or instance:IsA("Accessory")
            or instance:IsA("Configuration")

        if not isSupported then
            return false
        end

        -- Check only this node's own identity/metadata. Looking through its
        -- ancestors here would make every attachment inside a Worker model
        -- a separate queue candidate.
        for _, alias in ipairs(EntityAliases) do
            if NameMatches(instance.Name, alias) then
                return true
            end
        end
        for _, hint in ipairs(NPCHints) do
            if NameMatches(instance.Name, hint) then
                return true
            end
        end

        local attributes = instance:GetAttributes()
        for attributeName, value in pairs(attributes) do
            if RelevantAttributeLookup[attributeName] then
                return true
            end
            if DisplayAttributeLookup[attributeName] and typeof(value) == "string" then
                for _, alias in ipairs(EntityAliases) do
                    if NameMatches(value, alias) then
                        return true
                    end
                end
            end
        end

        for _, tagName in ipairs(CollectionService:GetTags(instance)) do
            if TagMap[tagName] or tagName == "DevESP_Target"
                or tagName == "DevESP_Excluded" or tagName == "Pickup"
                or tagName == "Collectible" or tagName == "Interactable" then
                return true
            end
        end

        if instance:IsA("ObjectValue") and instance.Value then
            if instance.Value:IsA("Model") or instance.Value:IsA("BasePart")
                or instance.Value:IsA("Tool") then
                return true
            end
        end

        return false
    end

    local function HasAliasOrItemCandidate(value)
        if typeof(value) ~= "string" or value == "" then
            return false
        end
        -- A watched exact/phrase name is a scan candidate even when its normal
        -- ESP category is disabled. The notifier must not depend on a visual toggle.
        if FindWantedMatch(value) then
            return true
        end
        for _, alias in ipairs(EntityAliases) do
            if NameMatches(value, alias) then
                return true
            end
        end
        local normalized = Normalize(value)
        if ClassificationMemoryLookup[normalized] then
            return true
        end
        for token in string.gmatch(normalized, "%S+") do
            local records = ItemAliasIndex[token]
            if records then
                for _, record in ipairs(records) do
                    if NameMatches(value, record.Alias) then
                        return true
                    end
                end
            end
        end
        return false
    end

    local function HasExplicitScannerEvidence(instance)
        for _, tagName in ipairs(CollectionService:GetTags(instance)) do
            if TagMap[tagName] or tagName == "DevESP_Target"
                or tagName == "DevESP_Excluded" or tagName == "Pickup"
                or tagName == "Collectible" or tagName == "Interactable" then
                return true
            end
        end
        for attributeName in pairs(instance:GetAttributes()) do
            if RelevantAttributeLookup[attributeName] then
                return true
            end
        end
        return false
    end

    local function HasWantedNameCandidate(instance)
        if #WantedItems == 0 or not instance then
            return false
        end
        if FindWantedMatch(instance.Name) then
            return true
        end
        for _, attributeName in ipairs(DisplayAttributes) do
            local value = instance:GetAttribute(attributeName)
            if typeof(value) == "string" and FindWantedMatch(value) then
                return true
            end
        end
        return false
    end

    local function IsCandidate(instance)
        -- The selected crafting ingredient is a high-priority candidate even
        -- when its ordinary ESP category is disabled.
        if CraftingIsActive() then
            local focusedIngredient = CraftingGetSelectedIngredient()
            if focusedIngredient then
                if CraftingNameMatches(instance.Name, focusedIngredient.Aliases) then
                    return true
                end
                for _, attributeName in ipairs(DisplayAttributes) do
                    local value = instance:GetAttribute(attributeName)
                    if typeof(value) == "string" and CraftingNameMatches(value, focusedIngredient.Aliases) then
                        return true
                    end
                end
            end
        end
        -- A watched item must enter the candidate queue even when its ordinary
        -- category toggle is OFF; the notifier is an independent feature.
        if HasWantedNameCandidate(instance) then
            return true
        end
        -- Explicit location folders can otherwise be skipped by the normal
        -- interesting-folder prefilter. Limit this check to Folders so the
        -- scanner does not walk ancestry/tags for every streamed BasePart.
        if instance:IsA("Folder") and (State.Settings.LocationText or State.Settings.LocationMarkers) then
            if HasExplicitScannerEvidence(instance) or LocationLookup[Normalize(instance.Name)] then
                return true
            end
            if instance:GetAttribute("IsLocation") == true
                or instance:GetAttribute("IsArea") == true
                or instance:GetAttribute("IsZone") == true
                or instance:GetAttribute("LocationAnchor") == true then
                return true
            end
            for _, attributeName in ipairs(LocationNameAttributes) do
                local value = instance:GetAttribute(attributeName)
                if typeof(value) == "string" and value ~= "" then
                    return true
                end
            end
        end
        if instance:IsA("Model") and State.Categories.Players then
            local playerOwner = Engine.PlayerCharacterOwners[instance] or Players:GetPlayerFromCharacter(instance)
            if not playerOwner then
                for _, candidate in ipairs(Players:GetPlayers()) do
                    if candidate.Character == instance then
                        playerOwner = candidate
                        break
                    end
                end
            end
            if playerOwner and playerOwner ~= Player then
                return true
            end
        end
        if instance:IsA("Model") or instance:IsA("Tool") then
            -- Keep traversal separate from classification: every Model is
            -- still expanded by the queue worker, but generic map containers
            -- no longer pay the full alias/attribute classification cost.
            if HasExplicitScannerEvidence(instance) then
                return true
            end
            if LocationLookup[Normalize(instance.Name)] then
                return true
            end
            if CreatureTrackingRequested() and HasAliasOrItemCandidate(instance.Name) then
                return true
            end
            -- Crafting focus may discover its selected ingredient even when
            -- every ordinary item ESP category is off. The indexed alias check
            -- still filters unrelated names before they enter the work queue.
            if (ItemCategoryEnabledCount > 0 or CraftingIsActive())
                and HasAliasOrItemCandidate(instance.Name) then
                return true
            end
            if instance:IsA("Model") then
                if CreatureTrackingRequested() then
                    local directHumanoid = instance:FindFirstChildOfClass("Humanoid")
                    local directAnimator = instance:FindFirstChildOfClass("AnimationController")
                    if directHumanoid or directAnimator then
                        return true
                    end
                end
                -- A model may be a container for recognized child models; its
                -- descendants are still visited by QueueExpansion either way.
                return false
            end
            -- Preserve the legacy unclassified Tool fallback only when it can
            -- produce a visible category, avoiding work when all item toggles are off.
            return State.Categories.Resources == true
        end

        if instance:IsA("Humanoid") then
            return CreatureTrackingRequested()
        end
        if instance:IsA("AnimationController") then
            return HasExplicitScannerEvidence(instance)
        end
        if instance:IsA("StringValue") or instance:IsA("ObjectValue") then
            return true
        end
        if instance:IsA("Folder") then
            if (State.Settings.LocationText or State.Settings.LocationMarkers)
                and FindLocationNode(instance) == instance then
                return true
            end
            return IsInterestingFolder(instance)
        end
        if instance:IsA("BasePart") then
            -- Parts can be explicit location anchors too; some maps use a
            -- single invisible/visible marker Part instead of a room Model.
            if LocationLookup[Normalize(instance.Name)] then
                return true
            end
            -- Parts are candidates only when metadata/tag/name evidence exists.
            if HasExplicitScannerEvidence(instance) then
                return true
            end
            if HasAliasOrItemCandidate(instance.Name) then
                return true
            end
            for _, attributeName in ipairs(DisplayAttributes) do
                if HasAliasOrItemCandidate(instance:GetAttribute(attributeName)) then
                    return true
                end
            end
            return false
        end
        return IsInterestingNestedMetadata(instance)
    end

    local function ConsiderInstance(instance, candidateKnown)
        if Engine.Stopped or not State.Master or not instance or not instance.Parent then
            return
        end

        if not candidateKnown and not IsCandidate(instance) then
            return
        end

        local category, target, alias, _, aliasEvidence, classificationInfo = Classify(instance)
        local isObjectValue = instance:IsA("ObjectValue")
        local previousReferenceTarget = isObjectValue and Engine.ObjectValueTargets[instance] or nil

        -- An ObjectValue can be retargeted after it is created. If it was the
        -- last source for the old target, reclassify that target without the
        -- reference before moving the reference to its new target.
        if isObjectValue and previousReferenceTarget and previousReferenceTarget ~= target then
            local oldEntry = Engine.Entries[previousReferenceTarget]
            if oldEntry and oldEntry.Source == instance then
                local oldCategory, oldTarget, oldAlias, _, oldEvidence, oldClassificationInfo = Classify(previousReferenceTarget)
                if oldCategory and oldTarget and CategoryEnabled(oldCategory) then
                    if oldTarget ~= previousReferenceTarget then
                        RemoveTarget(previousReferenceTarget)
                    end
                    RegisterTarget(oldTarget, oldCategory, oldAlias, previousReferenceTarget, oldEvidence, oldClassificationInfo)
                else
                    RemoveTarget(previousReferenceTarget)
                end
            end
        end

        if isObjectValue then
            Engine.ObjectValueTargets[instance] = target
        end

        if category and target then
            if category == "Creatures" and CreatureTrackingRequested() then
                local creatureAlias = alias
                if not creatureAlias or creatureAlias == "" or creatureAlias == "Unknown" then
                    creatureAlias = GetCreatureDisplayAlias(instance or target)
                end
                Engine.CreatureTargets[target] = {
                    Alias = creatureAlias,
                    LastSeen = os.clock(),
                    TargetingLocalPlayer = false,
                    TargetingLocalPlayerAt = -math.huge,
                }
            elseif category ~= "Creatures" then
                Engine.CreatureTargets[target] = nil
            end

            if CategoryEnabled(category) then
                RegisterTarget(target, category, alias, instance, aliasEvidence, classificationInfo)
            elseif Engine.Entries[target] then
                RemoveTarget(target)
            end
        else
            if Engine.CreatureTargets[instance] then
                Engine.CreatureTargets[instance] = nil
            end
            ReevaluateAncestors(instance)
        end
    end

    local function ReevaluateEntry(target)
        local entry = Engine.Entries[target]
        if not entry then
            return
        end

        local source = entry.Source
        if not source or not source.Parent then
            source = target
        end

        local category, newTarget, alias, _, aliasEvidence, classificationInfo = Classify(source)
        if not category or not newTarget then
            if target.Parent and target:IsDescendantOf(Workspace) and CategoryEnabled(entry.Category) then
                entry.Source = target
                entry.Part = ResolvePart(target)
                entry.NextPartResolve = os.clock() + 0.25
                RebuildEntryIndex(target, entry)
                if not entry.Part then
                    entry.WantsLabel = false
                    RemoveVisuals(entry)
                end
                return
            end
            RemoveTarget(target)
            return
        end
        if not CategoryEnabled(category) then
            RemoveTarget(target)
            return
        end

        if newTarget ~= target then
            RemoveTarget(target)
            RegisterTarget(newTarget, category, alias, source, aliasEvidence, classificationInfo)
        else
            RegisterTarget(target, category, alias, source, aliasEvidence, classificationInfo)
        end
    end

    ReevaluateAncestors = function(instance)
        for _, node in ipairs(GetAncestors(instance)) do
            if Engine.Entries[node] then
                ReevaluateEntry(node)
            end
        end
    end

    local ReevaluateGeneration = 0
    local RescanWorkspace

    local function ReevaluateAll()
        ReevaluateGeneration += 1
        local generation = ReevaluateGeneration
        local targets = {}
        for target in pairs(Engine.Entries) do
            targets[#targets + 1] = target
        end

        task.spawn(function()
            local processed = 0
            for _, target in ipairs(targets) do
                if Engine.Stopped or generation ~= ReevaluateGeneration then
                    return
                end
                if Engine.Entries[target] then
                    ReevaluateEntry(target)
                end
                processed += 1
                -- Yield in bounded chunks; do not block the UI thread on
                -- large maps when a global filter/validation option changes.
                if processed % 100 == 0 then
                    task.wait()
                end
            end
        end)
    end

    --==========================================================
    -- ATTRIBUTE / NAME WATCHERS
    --==========================================================

    local function HasRelevantAttributes(instance)
        for attributeName in pairs(instance:GetAttributes()) do
            if RelevantAttributeLookup[attributeName] then
                return true
            end
        end
        return false
    end

    local function IsRecognizedName(instance)
        -- For a BasePart watcher, inspect only its own name/attributes. Its
        -- owning Model already has its own Name/Attribute watchers.
        local candidates = {instance.Name}
        if instance:IsA("Humanoid") and instance.DisplayName ~= "" then
            table.insert(candidates, instance.DisplayName)
        end
        for _, attributeName in ipairs(DisplayAttributes) do
            local value = instance:GetAttribute(attributeName)
            if typeof(value) == "string" and value ~= "" then
                table.insert(candidates, value)
            end
        end

        if FindEntityAliasInCandidates(candidates) then
            return true
        end
        local category = FindItemCategoryInCandidates(candidates)
        return category ~= nil
    end

    local function WatchAttributes(instance)
        if Engine.Watched[instance] then
            return
        end

        local isModelOrTool = instance:IsA("Model") or instance:IsA("Tool")
        local isPart = instance:IsA("BasePart")
        local isStringValue = instance:IsA("StringValue")
        local isObjectValue = instance:IsA("ObjectValue")
        local isHumanoid = instance:IsA("Humanoid")
        local isAnimationController = instance:IsA("AnimationController")
        local isFolder = instance:IsA("Folder")
        local isInterestingFolder = IsInterestingFolder(instance)
        local isNestedMetadata = instance:IsA("Attachment")
            or instance:IsA("Bone")
            or instance:IsA("Accessory")
            or instance:IsA("Configuration")

        if not (isModelOrTool or isPart or isStringValue or isObjectValue
            or isHumanoid or isAnimationController or isFolder or isInterestingFolder or isNestedMetadata) then
            return
        end

        local hasRelevantAttributes = HasRelevantAttributes(instance)
        local watchAttributes = isModelOrTool or isHumanoid
            or isAnimationController or isFolder or isStringValue or isObjectValue
            or isInterestingFolder or hasRelevantAttributes
        local watchName = isModelOrTool
            or isFolder
            or isStringValue
            or isObjectValue
            or isInterestingFolder
            or (isPart and (hasRelevantAttributes or IsRecognizedName(instance)))
            or (isNestedMetadata and (hasRelevantAttributes or IsRecognizedName(instance)))
            or (isHumanoid and true)
            or (isAnimationController and true)

        if not watchAttributes and not watchName and not isStringValue and not isObjectValue then
            return
        end

        Engine.Watched[instance] = true

        if watchAttributes then
            ConnectWatched(instance, instance.AttributeChanged, function()
                if not Engine.Stopped and State.Master then
                    InvalidateRigCache(instance)
                    InvalidateNameCandidateCache(instance)
                    ConsiderInstance(instance)
                    ReevaluateAncestors(instance)
                end
            end)
        end

        if watchName then
            ConnectWatched(instance, instance:GetPropertyChangedSignal("Name"), function()
                if not Engine.Stopped and State.Master then
                    InvalidateRigCache(instance)
                    InvalidateNameCandidateCache(instance)
                    ConsiderInstance(instance)
                    ReevaluateAncestors(instance)
                end
            end)
        end

        if isHumanoid then
            ConnectWatched(instance, instance:GetPropertyChangedSignal("DisplayName"), function()
                if not Engine.Stopped and State.Master then
                    InvalidateNameCandidateCache(instance)
                    ConsiderInstance(instance)
                    ReevaluateAncestors(instance)
                end
            end)
        end

        if isStringValue or isObjectValue then
            ConnectWatched(instance, instance:GetPropertyChangedSignal("Value"), function()
                if not Engine.Stopped and State.Master then
                    InvalidateNameCandidateCache(instance)
                    ConsiderInstance(instance)
                    ReevaluateAncestors(instance)
                end
            end)
        end
    end

    --==========================================================
    -- INCREMENTAL SCAN QUEUE
    --==========================================================

    local StartWorker
    local Enqueue

    local function CanExpandForScan(instance)
        return instance == Workspace
            or instance:IsA("Model")
            or instance:IsA("Folder")
            or instance:IsA("Tool")
            or instance:IsA("Accessory")
            or instance:IsA("Configuration")
            or instance:IsA("Attachment")
            or instance:IsA("Bone")
            or instance:IsA("BasePart")
    end

    local function QueueExpansion(instance)
        -- Values, Humanoids, Animators, constraints and other leaf instances
        -- cannot contribute useful scanner children; avoid allocating an empty
        -- GetChildren array for every one of them.
        if not CanExpandForScan(instance) or Engine.Expanded[instance] then
            return
        end

        -- Check capacity BEFORE marking this node expanded. The previous order
        -- could mark a node as completed, fail to queue its children, and then
        -- permanently skip that subtree until a manual full rescan.
        local pendingJobs = math.max(0, Engine.ExpansionTail - Engine.ExpansionHead + 1)
        if pendingJobs >= MAX_EXPANSION_JOBS then
            if not Engine.QueueOverflowed then
                Engine.QueueOverflowCount += 1
            end
            Engine.QueueOverflowed = true
            return
        end

        local ok, children = pcall(function()
            return instance:GetChildren()
        end)
        if not ok or type(children) ~= "table" then
            return
        end

        Engine.Expanded[instance] = true
        if #children == 0 then
            return
        end

        Engine.ExpansionTail += 1
        Engine.ExpansionQueue[Engine.ExpansionTail] = {
            Children = children,
            Index = 1,
        }
        Engine.ExpansionQueueHighWatermark = math.max(
            Engine.ExpansionQueueHighWatermark,
            Engine.ExpansionTail - Engine.ExpansionHead + 1
        )
    end

    local function ProcessOneExpansion()
        while Engine.ExpansionHead <= Engine.ExpansionTail do
            local job = Engine.ExpansionQueue[Engine.ExpansionHead]
            if not job then
                Engine.ExpansionHead += 1
            else
                local child = job.Children[job.Index]
                if child then
                    job.Index += 1
                    Enqueue(child, false)
                    if job.Index > #job.Children then
                        Engine.ExpansionQueue[Engine.ExpansionHead] = nil
                        Engine.ExpansionHead += 1
                        if Engine.ExpansionHead > Engine.ExpansionTail then
                            table.clear(Engine.ExpansionQueue)
                            Engine.ExpansionHead = 1
                            Engine.ExpansionTail = 0
                        end
                    end
                    return true
                end
                Engine.ExpansionQueue[Engine.ExpansionHead] = nil
                Engine.ExpansionHead += 1
                if Engine.ExpansionHead > Engine.ExpansionTail then
                    table.clear(Engine.ExpansionQueue)
                    Engine.ExpansionHead = 1
                    Engine.ExpansionTail = 0
                end
            end
        end
        return false
    end

    Enqueue = function(instance, force, priority)
        if Engine.Stopped or not State.Master or not instance or instance == Workspace then
            return
        end
        if not instance:IsDescendantOf(Workspace) then
            return
        end
        if Engine.Queued[instance] then
            return
        end
        if Engine.Scanned[instance] and not force then
            return
        end

        if priority then
            if Engine.PriorityTail - Engine.PriorityHead + 1 >= MAX_PRIORITY_QUEUE then
                if not Engine.QueueOverflowed then
                    Engine.QueueOverflowCount += 1
                end
                Engine.QueueOverflowed = true
                return
            end
            Engine.PriorityTail += 1
            Engine.PriorityQueue[Engine.PriorityTail] = instance
            Engine.PriorityQueueHighWatermark = math.max(
                Engine.PriorityQueueHighWatermark,
                Engine.PriorityTail - Engine.PriorityHead + 1
            )
        else
            if Engine.Tail - Engine.Head + 1 >= MAX_QUEUE then
                if not Engine.QueueOverflowed then
                    Engine.QueueOverflowCount += 1
                end
                Engine.QueueOverflowed = true
                return
            end
            Engine.Tail += 1
            Engine.Queue[Engine.Tail] = instance
            Engine.QueueHighWatermark = math.max(
                Engine.QueueHighWatermark,
                Engine.Tail - Engine.Head + 1
            )
        end
        Engine.Queued[instance] = true

        if not Engine.ScanRunning and StartWorker then
            if State.Settings.StreamBurstGuard then
                if not Engine.StartScheduled then
                    Engine.StartScheduled = true
                    task.defer(function()
                        Engine.StartScheduled = false
                        if not Engine.ScanRunning and not Engine.Stopped then
                            StartWorker()
                        end
                    end)
                end
            else
                StartWorker()
            end
        end
    end

    EnqueueWithAncestors = function(instance, force, priority)
        if not instance then
            return
        end
        Enqueue(instance, force == true, priority == true)

        local cursor = instance.Parent
        local depth = 0
        while cursor and cursor ~= Workspace and depth < 10 do
            if cursor:IsA("Model") or cursor:IsA("Tool") then
                Enqueue(cursor, false, false)
            end
            cursor = cursor.Parent
            depth += 1
        end
    end

    QueueCurrentPlayerCharacters = function()
        if not State.Master or not State.Categories.Players then
            return 0
        end
        local queuedCount = 0
        local registeredCount = 0
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= Player then
                local character = player.Character
                if character and character.Parent and character:IsDescendantOf(Workspace) then
                    Engine.PlayerCharacters[character] = true
                    Engine.PlayerCharacterOwners[character] = player

                    -- Register the character root immediately rather than
                    -- waiting for the generic descendant candidate pass. This
                    -- makes existing players visible as soon as Players ESP is
                    -- toggled, while duplicate registration safely merges.
                    RegisterTarget(
                        character,
                        "Players",
                        player.DisplayName .. "  (@" .. player.Name .. ")",
                        character
                    )
                    registeredCount += 1
                    EnqueueWithAncestors(character, true, true)
                    queuedCount += 1
                end
            end
        end
        return queuedCount, registeredCount
    end
    Interface.RescanPlayers = QueueCurrentPlayerCharacters

    StartWorker = function()
        if Engine.ScanRunning or Engine.Stopped then
            return
        end

        Engine.ScanRunning = true

        task.spawn(function()
            local rateWindowStart = os.clock()
            local rateWindowCount = 0

            while not Engine.Stopped do
                local processed = 0
                local scannedInBurst = 0
                local batchStarted = os.clock()

                local scanBatch = math.clamp(
                    math.floor(tonumber(State.Settings.ScanBatchSize) or 24),
                    10,
                    100
                )
                local scanBudgetSeconds = math.clamp(
                    (tonumber(State.Settings.ScanBudgetMs) or 2.5) / 1000,
                    0.001,
                    0.008
                )
                local scanDelay = math.clamp(
                    (tonumber(State.Settings.ScanDelayMs) or 20) / 1000,
                    0.01,
                    0.15
                )
                local pendingWork = math.max(0, Engine.PriorityTail - Engine.PriorityHead + 1)
                    + math.max(0, Engine.Tail - Engine.Head + 1)
                    + math.max(0, Engine.ExpansionTail - Engine.ExpansionHead + 1)

                if State.Settings.AdaptiveThrottle then
                    local visualCost = Engine.LastUpdateWorkMs or 0
                    if visualCost >= 4.5 then
                        scanBatch = math.max(10, math.floor(scanBatch * 0.65))
                        scanBudgetSeconds = math.max(0.001, scanBudgetSeconds * 0.65)
                        scanDelay = math.min(0.15, scanDelay * 1.45)
                    elseif visualCost >= 2.8 then
                        scanBatch = math.max(10, math.floor(scanBatch * 0.82))
                        scanBudgetSeconds = math.max(0.001, scanBudgetSeconds * 0.82)
                        scanDelay = math.min(0.15, scanDelay * 1.18)
                    elseif visualCost <= 1.2 and pendingWork > scanBatch * 4 then
                        scanBatch = math.min(100, math.floor(scanBatch * 1.12))
                        scanBudgetSeconds = math.min(0.008, scanBudgetSeconds * 1.10)
                        scanDelay = math.max(0.01, scanDelay * 0.88)
                    end
                end

                Engine.EffectiveScanBatch = scanBatch
                Engine.EffectiveScanBudgetMs = scanBudgetSeconds * 1000
                Engine.EffectiveScanDelayMs = scanDelay * 1000

                while (Engine.PriorityHead <= Engine.PriorityTail or Engine.Head <= Engine.Tail
                    or Engine.ExpansionHead <= Engine.ExpansionTail)
                    and processed < scanBatch
                    and (processed == 0 or os.clock() - batchStarted < scanBudgetSeconds) do
                    processed += 1

                    -- Freshly streamed/tagged candidates use a bounded priority
                    -- lane so meaningful targets are classified before a long
                    -- background traversal finishes. Expansion still interleaves
                    -- with the ordinary queue to keep wide models progressing.
                    local instance = nil
                    local hasPriority = Engine.PriorityHead <= Engine.PriorityTail
                    local hasRegularWork = Engine.Head <= Engine.Tail
                        or Engine.ExpansionHead <= Engine.ExpansionTail

                    -- Freshly streamed targets stay responsive, but an endless
                    -- arrival stream must not starve the background traversal.
                    -- After eight priority items, service one normal item or one
                    -- expansion job before returning to the priority lane.
                    if hasPriority and (Engine.PriorityBurstCount < 8 or not hasRegularWork) then
                        instance = Engine.PriorityQueue[Engine.PriorityHead]
                        Engine.PriorityQueue[Engine.PriorityHead] = nil
                        Engine.PriorityHead += 1
                        Engine.PriorityBurstCount += 1
                    else
                        local didExpand = false
                        if Engine.ExpansionHead <= Engine.ExpansionTail
                            and (Engine.Head > Engine.Tail or processed % 2 == 0) then
                            didExpand = ProcessOneExpansion()
                        end

                        if didExpand then
                            Engine.PriorityBurstCount = 0
                        elseif Engine.Head <= Engine.Tail then
                            instance = Engine.Queue[Engine.Head]
                            Engine.Queue[Engine.Head] = nil
                            Engine.Head += 1
                            Engine.PriorityBurstCount = 0
                        elseif Engine.ExpansionHead <= Engine.ExpansionTail then
                            if ProcessOneExpansion() then
                                Engine.PriorityBurstCount = 0
                            end
                        end
                    end

                    if instance then
                        Engine.Queued[instance] = nil
                        if instance.Parent and instance:IsDescendantOf(Workspace) then
                            Engine.Scanned[instance] = true
                            Engine.ScannedCount += 1
                            scannedInBurst += 1
                            local prefiltered = Engine.CandidatePrefilter[instance]
                            Engine.CandidatePrefilter[instance] = nil
                            if prefiltered or IsCandidate(instance) then
                                Engine.CandidateAcceptedCount += 1
                                WatchAttributes(instance)
                                ConsiderInstance(instance, true)
                            else
                                Engine.CandidateFilteredCount += 1
                            end
                            QueueExpansion(instance)
                        end
                    end
                end

                rateWindowCount += scannedInBurst
                local rateElapsed = os.clock() - rateWindowStart
                if rateElapsed >= 1 then
                    Engine.ScanRate = rateWindowCount / rateElapsed
                    rateWindowCount = 0
                    rateWindowStart = os.clock()
                end

                Engine.LastScanBurstMs = (os.clock() - batchStarted) * 1000
                if Engine.PriorityHead > Engine.PriorityTail and Engine.Head > Engine.Tail
                    and Engine.ExpansionHead > Engine.ExpansionTail then
                    if rateWindowCount > 0 then
                        Engine.ScanRate = rateWindowCount / math.max(os.clock() - rateWindowStart, 0.01)
                    end
                    Engine.Head = 1
                    Engine.Tail = 0
                    Engine.PriorityHead = 1
                    Engine.PriorityTail = 0
                    Engine.PriorityBurstCount = 0
                    table.clear(Engine.ExpansionQueue)
                    Engine.ExpansionHead = 1
                    Engine.ExpansionTail = 0
                    Engine.ScanRunning = false
                    return
                end

                task.wait(scanDelay)
            end

            Engine.ScanRunning = false
        end)
    end

    RescanWorkspace = function()
        if Engine.Stopped or not State.Master then
            return
        end

        Engine.QueueOverflowed = false
        Engine.ScanRate = 0
        table.clear(Engine.Queue)
        Engine.Head = 1
        Engine.Tail = 0
        table.clear(Engine.PriorityQueue)
        Engine.PriorityHead = 1
        Engine.PriorityTail = 0
        Engine.PriorityBurstCount = 0
        table.clear(Engine.ExpansionQueue)
        Engine.ExpansionHead = 1
        Engine.ExpansionTail = 0
        table.clear(Engine.Queued)
        table.clear(Engine.Scanned)
        table.clear(Engine.CandidatePrefilter)
        table.clear(Engine.Expanded)
        Engine.ScannedCount = 0

        for _, child in ipairs(Workspace:GetChildren()) do
            Enqueue(child, true)
        end

        if not Engine.ScanRunning then
            StartWorker()
        end
    end

    -- A queue-cap hit no longer leaves the scanner permanently incomplete.
    -- Once the current worker drains, this monitor performs a paced full rescan.
    local overflowWindowStarted = os.clock()
    local overflowRecoveryCount = 0
    local lastOverflowRecovery = 0

    task.spawn(function()
        while not Engine.Stopped do
            task.wait(2)
            if Engine.QueueOverflowed and not Engine.ScanRunning and State.Master then
                local now = os.clock()
                if now - overflowWindowStarted >= 60 then
                    overflowWindowStarted = now
                    overflowRecoveryCount = 0
                end

                local backoff = math.min(24, 3 * (2 ^ overflowRecoveryCount))
                if overflowRecoveryCount < 3 and now - lastOverflowRecovery >= backoff then
                    overflowRecoveryCount += 1
                    lastOverflowRecovery = now
                    Engine.OverflowRecoveryCount = overflowRecoveryCount
                    RescanWorkspace()
                end
            end
        end
    end)

    local KnownRescanRunning = false
    local function RescanKnownInstances()
        if Engine.Stopped or not State.Master or KnownRescanRunning then
            return
        end
        KnownRescanRunning = true
        task.spawn(function()
            local visited = 0
            for instance in pairs(Engine.Scanned) do
                if Engine.Stopped then break end
                if instance and instance.Parent and instance:IsDescendantOf(Workspace) then
                    Enqueue(instance, true)
                end
                visited += 1
                if visited >= 120 then
                    visited = 0
                    task.wait()
                end
            end
            KnownRescanRunning = false
        end)
    end

    --==========================================================
    -- VISUAL UPDATE
    --==========================================================

    local function UpdateEntry(target, entry, cameraPosition, now)
        if not target or not target.Parent or not target:IsDescendantOf(Workspace) then
            RemoveTarget(target)
            return
        end

        if not State.Master or not CategoryEnabled(entry.Category) then
            RemoveVisuals(entry)
            return
        end

        local part = entry.Part
        local needsPartRefresh = not part
            or not part.Parent
            or not part:IsDescendantOf(Workspace)

        if not needsPartRefresh and (target:IsA("Model") or target:IsA("Tool")) then
            needsPartRefresh = not part:IsDescendantOf(target)
        elseif not needsPartRefresh and target:IsA("BasePart") then
            needsPartRefresh = part ~= target
        end

        if needsPartRefresh and now >= (entry.NextPartResolve or 0) then
            part = ResolvePart(target)
            entry.Part = part
            entry.NextPartResolve = now + 0.25
            RebuildEntryIndex(target, entry)
        end

        if not part or not part.Parent or not part:IsDescendantOf(Workspace) then
            -- A streamed model may temporarily have no client-side BasePart.
            -- Keep its record and retry; do not delete/recreate the entry.
            entry.Part = nil
            entry.WantsLabel = false
            RemoveVisuals(entry)
            return
        end

        -- A visual removed outside this engine is accounted for and recreated.
        if entry.Highlight and not entry.Highlight.Parent then
            entry.Highlight = nil
            Engine.Highlights = math.max(0, Engine.Highlights - 1)
            Engine.HighlightDestroyCount += 1
        end
        if entry.Billboard and not entry.Billboard.Parent then
            entry.Billboard = nil
            Engine.Labels = math.max(0, Engine.Labels - 1)
            Engine.LabelDestroyCount += 1
        end

        local desiredAdornee = (target:IsA("Model") or target:IsA("BasePart")) and target or part
        if entry.Highlight and desiredAdornee then
            if entry.Highlight.Adornee ~= desiredAdornee then
                entry.Highlight.Adornee = desiredAdornee
                Engine.HighlightRepairCount += 1
            end
            local color = GetCategoryColor(entry.Category)
            if entry.Highlight.FillColor ~= color then
                entry.Highlight.FillColor = color
                Engine.HighlightRepairCount += 1
            end
            if entry.Highlight.OutlineColor ~= color then
                entry.Highlight.OutlineColor = color
                Engine.HighlightRepairCount += 1
            end
            local expectedDepth = entry.Category == "CraftingFocus"
                or (entry.Category == "Locations" and State.Settings.LocationXray)
                or (entry.Category ~= "Locations" and entry.Category ~= "CraftingFocus" and State.Settings.AlwaysOnTop)
            local depthMode = expectedDepth and Enum.HighlightDepthMode.AlwaysOnTop
                or Enum.HighlightDepthMode.Occluded
            if entry.Highlight.DepthMode ~= depthMode then
                entry.Highlight.DepthMode = depthMode
                Engine.HighlightRepairCount += 1
            end
            local fillTransparency = entry.Category == "CraftingFocus" and 0.14
                or (entry.Category == "Creatures" or entry.Category == "Players") and 1
                or entry.Category == "Locations" and 0.94
                or GetFillTransparency()
            if entry.Highlight.FillTransparency ~= fillTransparency then
                entry.Highlight.FillTransparency = fillTransparency
                Engine.HighlightRepairCount += 1
            end
            if entry.Highlight.OutlineTransparency ~= 0 then
                entry.Highlight.OutlineTransparency = 0
                Engine.HighlightRepairCount += 1
            end
        end
        if entry.Billboard and entry.Billboard.Adornee ~= part then
            entry.Billboard.Adornee = part
            Engine.LabelRepairCount += 1
        end

        local offset = cameraPosition - part.Position
        local distanceSquared = offset:Dot(offset)
        local maximum = GetCategoryMaxDistance(entry.Category)
        local hysteresis = math.clamp(maximum * 0.04, DISTANCE_HYSTERESIS_MIN, DISTANCE_HYSTERESIS_MAX)
        local outerDistance = maximum + hysteresis
        local innerDistance = math.max(10, maximum - hysteresis)
        entry.DistanceSquared = distanceSquared

        if entry.InRange == nil then
            entry.InRange = distanceSquared <= maximum * maximum
        elseif entry.InRange then
            entry.InRange = distanceSquared <= outerDistance * outerDistance
        else
            entry.InRange = distanceSquared <= innerDistance * innerDistance
        end

        if not entry.InRange then
            entry.WantsLabel = false
            RemoveVisuals(entry)
            return
        end

        entry.NextHighlightAttempt = entry.NextHighlightAttempt or 0

        local wantsHighlight = entry.Category ~= "Locations" or State.Settings.LocationMarkers == true
        -- When object names are enabled, only label-selected targets get an
        -- outline too. This prevents distant/random scan-order highlights with
        -- no corresponding name after the label budget is reached.
        if entry.Category ~= "Locations" and entry.Category ~= "CraftingFocus" and State.Settings.Names
            and State.Settings.PairHighlightsWithLabels ~= false then
            wantsHighlight = wantsHighlight and entry.Billboard ~= nil
        end
        if not wantsHighlight and entry.Highlight then
            entry.Highlight:Destroy()
            entry.Highlight = nil
            Engine.Highlights = math.max(0, Engine.Highlights - 1)
        elseif wantsHighlight and not entry.Highlight
            and Engine.ExternalHighlightScanReady and now >= entry.NextHighlightAttempt then
            entry.Highlight = CreateHighlight(target, entry)
            if not entry.Highlight then
                entry.NextHighlightAttempt = now + 1
            end
        end

        local wantsLabel = entry.Category == "CraftingFocus"
            or (entry.Category == "Locations" and State.Settings.LocationText)
            or (entry.Category == "Players" and (State.Settings.Names or State.Settings.PlayerHealthText))
            or (entry.Category ~= "Locations" and entry.Category ~= "Players" and State.Settings.Names)
        entry.WantsLabel = wantsLabel

        -- Labels are allocated centrally by distance below. This avoids the
        -- old pairs() iteration-order bias that left some detections unnamed.
        if not wantsLabel and entry.Billboard then
            entry.Billboard:Destroy()
            entry.Billboard = nil
            Engine.Labels = math.max(0, Engine.Labels - 1)
        end

        if entry.Highlight and not entry.Highlight.Enabled then
            entry.Highlight.Enabled = true
        end

        if entry.Billboard then
            if entry.Billboard.Adornee ~= part then
                entry.Billboard.Adornee = part
            end
            local billboardRange = maximum + hysteresis
            if entry.Billboard.MaxDistance ~= billboardRange then
                entry.Billboard.MaxDistance = billboardRange
            end
            local labelRefreshInterval = entry.Category == "Players" and 0.25 or LABEL_INTERVAL
            if now - entry.LastLabelUpdate >= labelRefreshInterval then
                entry.LastLabelUpdate = now
                UpdateBillboard(entry, math.sqrt(distanceSquared))
            end
        end
    end

    --==========================================================
    -- LABEL ALLOCATION
    -- Keep the existing hard cap, but assign labels to the nearest eligible
    -- detections instead of whichever entries happen to appear first in pairs().
    -- Rebalancing is throttled so sorting does not run every visual frame.
    --==========================================================

    local LABEL_REBALANCE_INTERVAL = 0.55
    local lastLabelRebalance = -math.huge

    local function RebalanceLabels(now)
        local rebalanceInterval = LABEL_REBALANCE_INTERVAL
        if State.Settings.AdaptiveThrottle and (Engine.LastUpdateWorkMs or 0) >= 3.5 then
            rebalanceInterval = 1.35
        elseif State.Settings.AdaptiveThrottle and (Engine.LastUpdateWorkMs or 0) >= 2.5 then
            rebalanceInterval = 1.0
        end
        if now - lastLabelRebalance < rebalanceInterval then
            return
        end
        lastLabelRebalance = now
        local rebalanceStarted = os.clock()

        local candidates = {}
        local labelLimit = GetMaxLabels()

        local visualPriority = {
            CraftingFocus = 0,
            Creatures = 1,
            Players = 2,
            Terminals = 3,
            ["Old PCs"] = 2,
            Locations = 3,
            Shields = 4,
            Backpacks = 4,
            Weapons = 4,
            Medical = 4,
            Armor = 5,
            Ammo = 5,
            Beartraps = 4,
            Barricades = 5,
            Furniture = 6,
            Pallets = 7,
            Vents = 6,
            Unknown = 8,
        }

        local function IsBetter(a, b)
            local aPriority = visualPriority[a.Entry.Category] or 8
            local bPriority = visualPriority[b.Entry.Category] or 8
            if aPriority ~= bPriority then
                return aPriority < bPriority
            end
            if a.DistanceSquared == b.DistanceSquared then
                return tostring(a.Entry.DisplayName) < tostring(b.Entry.DisplayName)
            end
            return a.DistanceSquared < b.DistanceSquared
        end

        local function SiftDown(index)
            local count = #candidates
            while true do
                local left = index * 2
                local right = left + 1
                if left > count then
                    break
                end
                local worseChild = left
                if right <= count and IsBetter(candidates[left], candidates[right]) then
                    worseChild = right
                end
                -- The heap root is the worst currently selected candidate.
                if IsBetter(candidates[index], candidates[worseChild]) then
                    candidates[index], candidates[worseChild] = candidates[worseChild], candidates[index]
                    index = worseChild
                else
                    break
                end
            end
        end

        local function ConsiderLabel(entry)
            local candidate = {
                Entry = entry,
                DistanceSquared = entry.DistanceSquared,
            }

            if #candidates < labelLimit then
                candidates[#candidates + 1] = candidate
                local index = #candidates
                while index > 1 do
                    local parent = math.floor(index / 2)
                    if IsBetter(candidates[parent], candidates[index]) then
                        candidates[parent], candidates[index] = candidates[index], candidates[parent]
                        index = parent
                    else
                        break
                    end
                end
            elseif IsBetter(candidate, candidates[1]) then
                candidates[1] = candidate
                SiftDown(1)
            end
        end

        if State.Master then
            -- Keep only the nearest K candidates in a max-heap. This bounds
            -- temporary memory and reduces sorting work for very large rooms.
            for index = 1, #Engine.EntryList do
                local target = Engine.EntryList[index]
                local entry = target and Engine.Entries[target]
                local part = entry and entry.Part
                if entry and entry.WantsLabel
                    and CategoryEnabled(entry.Category)
                    and target.Parent and part and part.Parent
                    and entry.InRange == true
                    and entry.DistanceSquared then
                    ConsiderLabel(entry)
                end
            end
        end

        -- Sort at most the configured label cap for stable, deterministic order.
        table.sort(candidates, IsBetter)
        Engine.LastRebalanceCandidates = #candidates
        local selected = {}
        for index = 1, #candidates do
            selected[candidates[index].Entry] = true
        end

        -- Release labels outside the current nearest-target budget.
        for index = 1, #Engine.EntryList do
            local target = Engine.EntryList[index]
            local entry = target and Engine.Entries[target]
            if entry and entry.Billboard and not selected[entry] then
                entry.Billboard:Destroy()
                entry.Billboard = nil
                Engine.Labels = math.max(0, Engine.Labels - 1)
                Engine.LabelDestroyCount += 1
                if State.Settings.Names and State.Settings.PairHighlightsWithLabels
                    and entry.Highlight then
                    entry.Highlight:Destroy()
                    entry.Highlight = nil
                    Engine.Highlights = math.max(0, Engine.Highlights - 1)
                    Engine.HighlightDestroyCount += 1
                end
            end
        end

        for index = 1, #candidates do
            local candidate = candidates[index]
            local entry = candidate.Entry
            local part = entry.Part
            if not entry.Billboard then
                entry.Billboard = CreateBillboard(entry)
            end

            if entry.Billboard then
                if entry.Billboard.Adornee ~= part then
                    entry.Billboard.Adornee = part
                end
                local maximum = GetCategoryMaxDistance(entry.Category)
                local labelRange = maximum
                    + math.clamp(maximum * 0.04, DISTANCE_HYSTERESIS_MIN, DISTANCE_HYSTERESIS_MAX)
                if entry.Billboard.MaxDistance ~= labelRange then
                    entry.Billboard.MaxDistance = labelRange
                end
                UpdateBillboard(entry, math.sqrt(candidate.DistanceSquared))
                entry.LastLabelUpdate = now
            end
        end
        Engine.LastRebalanceWorkMs = (os.clock() - rebalanceStarted) * 1000
    end

    --==========================================================
    -- CREATURE AWARENESS HUD
    --==========================================================

    local lastCreatureHUDUpdate = 0
    local function UpdateCreatureAwarenessHUD(now)
        if not State.Master or not State.Settings.CreatureBehindAlert or not State.Settings.EntityDetectorEnabled then
            CreatureAlertHUD.Visible = false
            return
        end
        if now - lastCreatureHUDUpdate < 0.45 then
            return
        end
        lastCreatureHUDUpdate = now

        local root = GetLocalRootPart()
        if not root then
            CreatureAlertHUD.Visible = false
            return
        end

        local count = 0
        local threatFreshness = Engine.EntityDetectorThreatFreshness or 1.6
        local threatRange = math.clamp(tonumber(State.Settings.EntityDetectorRange) or 125,25,250)
        for _, tracked in ipairs(CollectTrackedCreatureTargets()) do
            local target = tracked.Target
            local entry = tracked.Entry
            local tracking = tracked.Tracking
            local part = (entry and entry.Part) or (target and ResolvePart(target))
            local targeting = (entry and entry.TargetingLocalPlayer)
                or (tracking and tracking.TargetingLocalPlayer)
            local timestamp = (entry and entry.TargetingLocalPlayerAt)
                or (tracking and tracking.TargetingLocalPlayerAt)
            local threatAge = now - (timestamp or -math.huge)
            local distance = part and part.Parent and (part.Position - root.Position).Magnitude or math.huge
            if target and target.Parent and targeting == true
                and threatAge >= 0 and threatAge <= threatFreshness
                and distance <= threatRange and distance > 0.05 then
                local offset = part.Position - root.Position
                if root.CFrame.LookVector:Dot(offset.Unit) <= -0.35 then
                    count += 1
                end
            end
        end

        if count > 0 then
            CreatureAlertText.Text = count == 1
                and "⚠  CREATURE BEHIND YOU"
                or string.format("⚠  %d CREATURES BEHIND YOU", count)
            CreatureAlertHUD.Visible = true
        else
            CreatureAlertHUD.Visible = false
        end
    end

    --==========================================================
    -- VISUAL UPDATE SCHEDULER
    --==========================================================

    task.spawn(function()
        while not Engine.Stopped do
            if State.Master and State.Settings.EntityDetectorEnabled then
                PulseEntityDetector(false)
            end
            task.wait(0.9)
        end
    end)

    local function StartVisualUpdater()
        task.spawn(function()
            while not Engine.Stopped do
                if State.Master then
                    local camera = Workspace.CurrentCamera
                    if camera then
                        local cameraPosition = camera.CFrame.Position
                        local now = os.clock()
                        local updateWorkStarted = os.clock()
                        local updateBatch = math.clamp(
                            math.floor(tonumber(State.Settings.UpdateBatchSize) or 40),
                            10,
                            80
                        )
                        if State.Settings.AdaptiveThrottle then
                            local priorCost = Engine.LastUpdateWorkMs or 0
                            if priorCost >= 4.5 then
                                updateBatch = math.max(8, math.floor(updateBatch * 0.65))
                            elseif priorCost >= 2.8 then
                                updateBatch = math.max(8, math.floor(updateBatch * 0.82))
                            elseif priorCost <= 1.2 and #Engine.EntryList > updateBatch then
                                updateBatch = math.min(80, math.floor(updateBatch * 1.10))
                            end
                        end
                        Engine.EffectiveUpdateBatch = updateBatch
                        local total = #Engine.EntryList
                        local processed = math.min(updateBatch, total)

                        for _ = 1, processed do
                            if Engine.Stopped or not State.Master or #Engine.EntryList == 0 then
                                break
                            end
                            if Engine.VisualCursor > #Engine.EntryList then
                                Engine.VisualCursor = 1
                            end

                            local target = Engine.EntryList[Engine.VisualCursor]
                            Engine.VisualCursor += 1
                            local entry = target and Engine.Entries[target]
                            if entry then
                                UpdateEntry(target, entry, cameraPosition, now)
                            end
                        end

                        if not Engine.Stopped and State.Master then
                            RebalanceLabels(now)
                            UpdateCreatureAwarenessHUD(now)
                            UpdateCraftingGuide(now)
                        else
                            CreatureAlertHUD.Visible = false
                        end
                        Engine.LastUpdateWorkMs = (os.clock() - updateWorkStarted) * 1000
                    end
                end

                local rate = math.clamp(tonumber(State.Settings.RefreshRate) or 8, 1, 30)
                task.wait(1 / rate)
            end
        end)
    end
    --==========================================================
    -- HOOKS — connect the GUI's real callback contract
    --==========================================================

    Hooks.Master = function(enabled)
        if ApplyingPreset then
            return
        end

        if not enabled then
            EntityDetectorHUD.Visible = false
            Interface.HideWantedPointer()
            table.clear(Engine.Queue)
            Engine.Head = 1
            Engine.Tail = 0
            table.clear(Engine.PriorityQueue)
            Engine.PriorityHead = 1
            Engine.PriorityTail = 0
            Engine.PriorityBurstCount = 0
            table.clear(Engine.ExpansionQueue)
            Engine.ExpansionHead = 1
            Engine.ExpansionTail = 0
            table.clear(Engine.Queued)
            Engine.QueueOverflowed = false

            local targets = {}
            for target in pairs(Engine.Entries) do
                table.insert(targets, target)
            end
            for _, target in ipairs(targets) do
                RemoveTarget(target)
            end
            -- The detector/aim registry is intentionally independent of ESP,
            -- but it should not retain live targets while the whole scanner is off.
            for target in pairs(Engine.CreatureTargets) do
                Engine.CreatureTargets[target] = nil
            end
            Engine.EntityDetectorHUDLastTarget = nil
            CreatureAlertHUD.Visible = false
        else
            RescanWorkspace()
        end
    end

    Hooks.Category = function(name, enabled)
        -- CategorySetters writes State before it invokes this hook.
        if State.Categories[name] ~= enabled then
            return
        end

        if ItemCategoryLookup[name] then
            ItemCategoryEnabledCount = math.max(
                0,
                ItemCategoryEnabledCount + (enabled and 1 or -1)
            )
        end
        if name == "Creatures" and not enabled then
            ClearCreatureTrackingIfIdle()
        end

        if not enabled then
            RemoveCategoryTargets(name)
        elseif not ApplyingPreset then
            if name == "Players" then
                QueueCurrentPlayerCharacters()
            end
            RescanKnownInstances()
        end
    end

    Hooks.Setting = function(name, value)
        if name == "ExcludePlayers" then
            State.Settings.ExcludePlayers = true
            return
        elseif name == "HealthBars" then
            State.Settings.HealthBars = true
            return
        elseif name == "HealthPercentage" then
            State.Settings.HealthPercentage = true
            return
        elseif name == "PairHighlightsWithLabels" then
            State.Settings.PairHighlightsWithLabels = true
            lastLabelRebalance = -math.huge
            return
        elseif name == "CreatureDirectionMode" or name == "PlayerHealthText" then
            if name == "CreatureDirectionMode" then
                local valid = value == "Off" or value == "Behind Only" or value == "4-Way" or value == "8-Way"
                if not valid then
                    State.Settings.CreatureDirectionMode = "Behind Only"
                end
            end
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Creatures" or entry.Category == "Players" then
                    entry.LastLabelUpdate = 0
                end
            end
            if name == "CreatureDirectionMode" and Interface.RefreshCreatureDirectionChoices then
                Interface.RefreshCreatureDirectionChoices()
            end
            lastLabelRebalance = 0
            return
        elseif name == "CreatureBehindAlert" then
            if not value then
                CreatureAlertHUD.Visible = false
            end
            return
        elseif name == "EntityDetectorEnabled" then
            if not value then
                EntityDetectorHUD.Visible = false
                CreatureAlertHUD.Visible = false
                for _, entry in pairs(Engine.Entries) do
                    entry.TargetingLocalPlayer = false
                end
                for _, tracking in pairs(Engine.CreatureTargets) do
                    tracking.TargetingLocalPlayer = false
                    tracking.TargetingLocalPlayerAt = -math.huge
                end
                ClearCreatureTrackingIfIdle()
            elseif RescanWorkspace then
                RescanWorkspace()
            end
            return
        elseif name == "EntityDetectorRange" or name == "EntityDetectorOccludedOnly"
            or name == "EntityDetectorRequireAggro" then
            return
        elseif name == "CraftingFocusEnabled" then
            if not value and Interface.HideCraftingGuide then Interface.HideCraftingGuide() end
            ReevaluateAll()
            if value then RescanWorkspace() end
        elseif name == "CraftingFocusRange" or name == "CraftingGuideLine" then
            if name == "CraftingGuideLine" and not value and Interface.HideCraftingGuide then
                Interface.HideCraftingGuide()
            end
        elseif name == "AimAssistEnabled" or name == "AimAssistTargetEntity"
            or name == "AimAssistTargetPart" or name == "AimAssistPriority"
            or name == "AimAssistRange" or name == "AimAssistFOV"
            or name == "AimAssistSmoothness" or name == "AimAssistRequireLOS"
            or name == "AimAssistShowFOV" then
            if name == "AimAssistEnabled" and not value and Interface.ClearAimAssistTarget then
                Interface.ClearAimAssistTarget()
                ClearCreatureTrackingIfIdle()
            elseif name == "AimAssistEnabled" and value and RescanWorkspace then
                RescanWorkspace()
            end
            if Interface.UpdateAimAssistOverlay then
                Interface.UpdateAimAssistOverlay(AimSystem and AimSystem.CurrentPart or nil)
            end
            return
        end
        if ApplyingPreset then
            return
        end
        if name == "Names" then
            if not value then
                for _, entry in pairs(Engine.Entries) do
                    if entry.Billboard and entry.Category ~= "Locations"
                        and not (entry.Category == "Players" and State.Settings.PlayerHealthText) then
                        entry.Billboard:Destroy()
                        entry.Billboard = nil
                        Engine.Labels = math.max(0, Engine.Labels - 1)
                    end
                end
            else
                lastLabelRebalance = 0
            end

        elseif name == "Distance" then
            -- Text is refreshed on the next normal label-update pass.
            for _, entry in pairs(Engine.Entries) do
                entry.LastLabelUpdate = 0
            end

        elseif name == "LocationText" then
            local hasLocationEntry = false
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Locations" then
                    hasLocationEntry = true
                    entry.LastLabelUpdate = 0
                    if not value and entry.Billboard then
                        entry.Billboard:Destroy()
                        entry.Billboard = nil
                        Engine.Labels = math.max(0, Engine.Labels - 1)
                    end
                end
            end
            if not value and not State.Settings.LocationMarkers then
                RemoveCategoryTargets("Locations")
            elseif value then
                lastLabelRebalance = 0
                if not hasLocationEntry then
                    RescanKnownInstances()
                end
            end

        elseif name == "LocationMarkers" then
            local hasLocationEntry = false
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Locations" then
                    hasLocationEntry = true
                    if not value and entry.Highlight then
                        entry.Highlight:Destroy()
                        entry.Highlight = nil
                        Engine.Highlights = math.max(0, Engine.Highlights - 1)
                    end
                    entry.NextHighlightAttempt = 0
                end
            end
            if not value and not State.Settings.LocationText then
                RemoveCategoryTargets("Locations")
            elseif value and not hasLocationEntry then
                RescanKnownInstances()
            end

        elseif name == "LocationXray" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Locations" then
                    if entry.Highlight then
                        entry.Highlight.DepthMode = value
                            and Enum.HighlightDepthMode.AlwaysOnTop
                            or Enum.HighlightDepthMode.Occluded
                    end
                    if entry.Billboard then
                        entry.Billboard.AlwaysOnTop = value == true
                    end
                end
            end

        elseif name == "LocationDistance" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Locations" then
                    entry.LastLabelUpdate = 0
                end
            end

        elseif name == "LocationLabelSize" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Locations" and entry.Billboard then
                    UpdateBillboard(entry, entry.DistanceSquared and math.sqrt(entry.DistanceSquared) or nil)
                end
            end

        elseif name == "LocationMaxDistance" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Locations" and entry.Billboard then
                    entry.Billboard.MaxDistance = value + math.clamp(value * 0.04, DISTANCE_HYSTERESIS_MIN, DISTANCE_HYSTERESIS_MAX)
                end
            end

        elseif name == "AlwaysOnTop" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Highlight and entry.Category ~= "Locations" then
                    entry.Highlight.DepthMode = value
                        and Enum.HighlightDepthMode.AlwaysOnTop
                        or Enum.HighlightDepthMode.Occluded
                end
            end

        elseif name == "OutlineOnly" or name == "FillOpacity" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Highlight and entry.Category ~= "Locations" then
                    entry.Highlight.FillTransparency = (entry.Category == "Creatures") and 1 or GetFillTransparency()
                end
            end

        elseif name == "LabelOffset" then
            local offset = Vector3.new(0, math.clamp(tonumber(value) or 27, 10, 50) / 10, 0)
            for _, entry in pairs(Engine.Entries) do
                if entry.Billboard then
                    entry.Billboard.StudsOffset = offset
                end
            end

        elseif name == "ShowCategory" or name == "ShowConfidence" or name == "HealthBars" or name == "HealthPercentage" or name == "LabelSize" then
            for _, entry in pairs(Engine.Entries) do
                entry.LastLabelUpdate = 0
            end

        elseif name == "MaxLabels" then
            lastLabelRebalance = 0

        elseif name == "MaxHighlights" then
            -- Keep the nearest existing effects when the user lowers the cap.
            local highlighted = {}
            for _, entry in pairs(Engine.Entries) do
                if entry.Highlight then
                    highlighted[#highlighted + 1] = {
                        Entry = entry,
                        DistanceSquared = entry.DistanceSquared or math.huge,
                    }
                end
            end
            table.sort(highlighted, function(a, b)
                return a.DistanceSquared < b.DistanceSquared
            end)
            for index = GetMaxHighlights() + 1, #highlighted do
                local entry = highlighted[index].Entry
                if entry.Highlight then
                    entry.Highlight:Destroy()
                    entry.Highlight = nil
                    Engine.Highlights = math.max(0, Engine.Highlights - 1)
                    entry.NextHighlightAttempt = os.clock() + 0.25
                end
            end

        elseif name == "ScanBatchSize" or name == "ScanDelayMs" or name == "ScanBudgetMs"
            or name == "UpdateBatchSize" or name == "AdaptiveThrottle"
            or name == "StreamBurstGuard" then
            -- Read directly by the corresponding worker/updater on its next cycle.

        elseif name == "HumanoidValidation" or name == "ExcludePlayers" or name == "IgnoreFurniture" then
            ReevaluateAll()
            RescanKnownInstances()

        elseif name == "MaxDistance" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Billboard and entry.Category ~= "Locations" then
                    entry.Billboard.MaxDistance = value + math.clamp(value * 0.04, DISTANCE_HYSTERESIS_MIN, DISTANCE_HYSTERESIS_MAX)
                end
            end

        elseif name == "RefreshRate" then
            -- Read directly from State in the update loop.
        end
    end


    -- Reclassify only when recipe/focus changes; selection is user-driven and
    -- does not trigger a periodic full Workspace walk.
    local LastCraftingGuideUpdate = 0
    local function UpdateCraftingGuide(now)
        if not CraftingIsActive() or not State.Master or not State.Settings.CraftingGuideLine then
            if Interface.HideCraftingGuide then Interface.HideCraftingGuide() end
            return
        end
        if now - LastCraftingGuideUpdate < 0.35 then return end
        LastCraftingGuideUpdate = now
        local root = GetLocalRootPart()
        if not root then
            Interface.HideCraftingGuide()
            return
        end
        local maxRange = math.clamp(tonumber(State.Settings.CraftingFocusRange) or 800,100,3000)
        local maxSquared = maxRange * maxRange
        local bestTarget, bestDistance
        for index = 1, #Engine.EntryList do
            local target = Engine.EntryList[index]
            local entry = target and Engine.Entries[target]
            if entry and entry.Category == "CraftingFocus" and target.Parent then
                local part = entry.Part or ResolvePart(target)
                if part and part.Parent then
                    local offset = part.Position - root.Position
                    local distanceSquared = offset:Dot(offset)
                    if distanceSquared <= maxSquared and (not bestDistance or distanceSquared < bestDistance) then
                        bestTarget, bestDistance = target, distanceSquared
                    end
                end
            end
        end
        local ingredient = CraftingGetSelectedIngredient()
        if bestTarget and ingredient then
            Interface.SetCraftingGuideTarget(bestTarget, ingredient.Name, ingredient.Amount)
        else
            Interface.HideCraftingGuide()
        end
    end

    Interface.OnCraftingFocusChanged = function()
        ReevaluateAll()
        if CraftingIsActive() then
            -- The recipe can be selected after the initial Workspace traversal;
            -- queue a paced rescan so already-present ingredients are discovered.
            RescanWorkspace()
        end
        LastCraftingGuideUpdate = 0
        if not CraftingIsActive() then Interface.HideCraftingGuide() end
    end

    --==========================================================
    -- WORKSPACE / ATTRIBUTE / TAG EVENTS
    --==========================================================

    -- Game-owned Highlights are counted exactly once. The initial inventory is
    -- traversed in small yielding chunks rather than calling GetDescendants()
    -- synchronously on a potentially huge Workspace.
    local function RegisterExternalHighlight(instance)
        if instance:IsA("Highlight") and instance.Name ~= "UnfoundESPHighlight"
            and not Engine.ExternalHighlightSeen[instance] then
            Engine.ExternalHighlightSeen[instance] = true
            Engine.ExternalHighlights += 1
        end
    end

    local function UnregisterExternalHighlight(instance)
        if Engine.ExternalHighlightSeen[instance] then
            Engine.ExternalHighlightSeen[instance] = nil
            Engine.ExternalHighlights = math.max(0, Engine.ExternalHighlights - 1)
        end
    end

    Connect(Workspace.DescendantAdded, function(instance)
        if instance:IsA("Highlight") then
            RegisterExternalHighlight(instance)
            return
        end
        InvalidateRigCache(instance)
        local parent = instance.Parent
        if parent == Workspace or (parent and Engine.Expanded[parent]) then
            local candidate = IsCandidate(instance)
            if candidate then
                Engine.CandidatePrefilter[instance] = true
            end
            -- Enqueue generic Model containers for expansion even when their
            -- own names are not ESP candidates. Otherwise a newly streamed
            -- unnamed folder/model could hide a named target nested inside it.
            -- BaseParts are still only queued when they carry target evidence.
            if candidate or instance:IsA("Model") or instance:IsA("Folder")
                or instance:IsA("Tool") or instance:IsA("Accessory")
                or instance:IsA("Configuration")
                or instance:IsA("Attachment") or instance:IsA("Bone") then
                EnqueueWithAncestors(instance, false, candidate)
            elseif instance:IsA("BasePart") then
                for _, node in ipairs(GetAncestors(instance)) do
                    local pending = Engine.Entries[node]
                    if pending and not pending.Part then
                        pending.NextPartResolve = 0
                    end
                end
            else
                ReevaluateAncestors(instance)
            end
        end
    end)

    Connect(Workspace.DescendantRemoving, function(instance)
        if instance:IsA("Highlight") then
            UnregisterExternalHighlight(instance)
            return
        end
        DisconnectWatched(instance)
        InvalidateNameCandidateCache(instance)
        Engine.Scanned[instance] = nil
        Engine.CandidatePrefilter[instance] = nil
        Engine.Expanded[instance] = nil
        Engine.RigCache[instance] = nil
        Engine.PlayerCharacters[instance] = nil
        Engine.ObjectValueTargets[instance] = nil
        InvalidateRigCache(instance)

        local removal = {}
        local reevaluate = {}
        local affected = {}
        local impactedTargets = Engine.DescendantEntries[instance]

        if impactedTargets then
            for target in pairs(impactedTargets) do
                affected[target] = true
            end
        end

        -- A rig's Humanoid can be a sibling of the Part used as its ESP source.
        -- Add entries indexed by the owning ancestor Model without scanning every target.
        if instance:IsA("Humanoid") or instance:IsA("AnimationController") then
            for _, node in ipairs(GetAncestors(instance)) do
                local ancestorTargets = Engine.DescendantEntries[node]
                if ancestorTargets then
                    for target in pairs(ancestorTargets) do
                        affected[target] = true
                    end
                end
            end
        end

        for target in pairs(affected) do
            local entry = Engine.Entries[target]
            if entry then
                if target == instance or target:IsDescendantOf(instance) then
                    table.insert(removal, target)
                else
                    if entry.Part == instance or (entry.Part and entry.Part:IsDescendantOf(instance)) then
                        entry.Part = nil
                    end

                    if entry.Source == instance or (entry.Source and entry.Source:IsDescendantOf(instance)) then
                        entry.Source = target
                        entry.NextPartResolve = 0
                    end

                    if entry.AliasEvidence == instance
                        or (entry.AliasEvidence and entry.AliasEvidence:IsDescendantOf(instance)) then
                        entry.AliasEvidence = nil
                        entry.AliasEvidenceInvalidated = true
                        entry.NextPartResolve = 0
                    end

                    if instance:IsA("Humanoid") or instance:IsA("AnimationController") then
                        table.insert(reevaluate, target)
                    end
                end
            end
        end

        for _, target in ipairs(removal) do
            RemoveTarget(target)
        end

        task.defer(function()
            if Engine.Stopped then
                return
            end
            local seen = {}
            for _, target in ipairs(reevaluate) do
                if not seen[target] and Engine.Entries[target] then
                    seen[target] = true
                    ReevaluateEntry(target)
                end
            end
        end)

        local parent = instance.Parent
        if parent then
            task.defer(function()
                if not Engine.Stopped and parent.Parent then
                    EnqueueWithAncestors(parent)
                end
            end)
        end
    end)

    task.spawn(function()
        local stack = {Workspace}
        local visited = 0
        local sliceStarted = os.clock()
        while #stack > 0 and not Engine.Stopped do
            local node = stack[#stack]
            stack[#stack] = nil
            if node == Workspace or CanExpandForScan(node) then
                local ok, children = pcall(function()
                    return node:GetChildren()
                end)
                if ok then
                    for _, child in ipairs(children) do
                        if child.Parent and child:IsDescendantOf(Workspace) then
                            RegisterExternalHighlight(child)
                            if CanExpandForScan(child) then
                                stack[#stack + 1] = child
                            end
                        end
                        visited += 1
                    end
                end
            end
            if visited >= 120 or os.clock() - sliceStarted >= 0.0025 then
                task.wait()
                visited = 0
                sliceStarted = os.clock()
            end
        end
        Engine.ExternalHighlightScanReady = true
    end)

    for tagName in pairs(TagMap) do
        Connect(CollectionService:GetInstanceAddedSignal(tagName), function(instance)
            InvalidateNameCandidateCache(instance)
            EnqueueWithAncestors(instance, true, true)
            ReevaluateAncestors(instance)
        end)
        Connect(CollectionService:GetInstanceRemovedSignal(tagName), function(instance)
            InvalidateNameCandidateCache(instance)
            EnqueueWithAncestors(instance, true, true)
            ReevaluateAncestors(instance)
        end)
    end

    for _, tagName in ipairs({"DevESP_Target", "DevESP_Excluded"}) do
        Connect(CollectionService:GetInstanceAddedSignal(tagName), function(instance)
            InvalidateNameCandidateCache(instance)
            EnqueueWithAncestors(instance, true, true)
            ReevaluateAncestors(instance)
        end)
        Connect(CollectionService:GetInstanceRemovedSignal(tagName), function(instance)
            InvalidateNameCandidateCache(instance)
            EnqueueWithAncestors(instance, true, true)
            ReevaluateAncestors(instance)
        end)
    end


    -- Existing excluded tags need to be respected on the first scan.
    -- The normal IsExcluded check reads all ancestors, so no separate table is needed.

    --==========================================================
    -- ENTITY STATUS INITIALIZATION
    --==========================================================

    for _, name in ipairs(EntityAliases) do
        pcall(function()
            Interface.SetEntityStatus(name, "SEARCHING", T.Muted)
        end)
    end

    --==========================================================
    -- PUBLIC DIAGNOSTICS / RESCAN API
    --==========================================================

    local function CountTracked()
        return #Engine.EntryList
    end

    -- A compact live readout and manual rescan control are added to
    -- Claude's existing Scanner page; the original visual design stays intact.
    local scanSection, scanActions = Section(
        Pages.Scanner.Scroll,
        "LIVE SCAN STATUS",
        "Workspace discovery and active ESP resource counts."
    )

    local scanStatusInfo = Info(
        scanSection,
        "Initializing Workspace scan...",
        76
    )

    ActionButton(scanActions, "Rescan", 74, 24, true, function()
        RescanWorkspace()
    end)

    task.spawn(function()
        while not Engine.Stopped do
            local tracked = CountTracked()
            scanStatusInfo.Text = string.format(
                "Scanned: %d    Tracked: %d\nQueues: %d main / %d priority / %d expansion%s\nHighlights: %d / %d own + %d game    Labels: %d / %d\nScan rate: %.0f objects/s    Burst: %.2f ms    Visual: %.2f ms\nProfile: %s    Adaptive: %s    Effective batches: %d scan / %d visual",
                Engine.ScannedCount,
                tracked,
                math.max(0, Engine.Tail - Engine.Head + 1),
                math.max(0, Engine.PriorityTail - Engine.PriorityHead + 1),
                math.max(0, Engine.ExpansionTail - Engine.ExpansionHead + 1),
                Engine.QueueOverflowed and "  (CAP HIT - RESCAN)" or "",
                Engine.Highlights,
                GetMaxHighlights(),
                Engine.ExternalHighlights,
                Engine.Labels,
                GetMaxLabels(),
                Engine.ScanRate,
                Engine.LastScanBurstMs,
                Engine.LastUpdateWorkMs,
                tostring(State.Settings.PerformanceProfile),
                State.Settings.AdaptiveThrottle and "ON" or "OFF",
                Engine.EffectiveScanBatch,
                Engine.EffectiveUpdateBatch
            )
            task.wait(1)
        end
    end)

    local intelligenceSection, intelligenceActions = Section(
        Pages.Scanner.Scroll,
        "PHASE 2  /  CLASSIFICATION INTELLIGENCE",
        "Evidence-based confidence, unclassified-object review and approved exact-name memory."
    )
    local intelligenceInfo = Info(
        intelligenceSection,
        "Waiting for classification metrics...",
        66
    )
    local unknownReviewInfo = Info(
        intelligenceSection,
        "Unclassified review is empty. Mark a custom pickup or interactable for developer review.",
        112
    )
    Info(
        intelligenceSection,
        "Developer review API: local rows = shared.UnfoundGUI.GetUnknownReview(); then approve a selected row with shared.UnfoundGUI.ApproveUnknown(rows[1].Instance, 'Furniture'). Approved exact names are remembered for this live client session only.",
        64
    )
    ActionButton(intelligenceActions, "Clear review", 92, 24, false, function()
        for _, record in ipairs(Engine.UnknownReview) do
            if record and record.Instance then
                Engine.UnknownReviewSeen[record.Instance] = nil
            end
        end
        table.clear(Engine.UnknownReview)
        unknownReviewInfo.Text = "Review cleared. Newly marked objects will appear here."
    end)
    ActionButton(intelligenceActions, "Rescan", 72, 24, true, function()
        RescanWorkspace()
        unknownReviewInfo.Text = "Rescan queued. Review results will refresh as candidates are processed."
    end)

    task.spawn(function()
        while not Engine.Stopped do
            local high, medium, low = 0, 0, 0
            for _, entry in pairs(Engine.Entries) do
                local info = entry.ClassificationInfo
                if info then
                    if (tonumber(info.Confidence) or 0) >= 0.90 then
                        high += 1
                    elseif (tonumber(info.Confidence) or 0) >= 0.65 then
                        medium += 1
                    else
                        low += 1
                    end
                end
            end
            local memoryCount = 0
            for _ in pairs(ClassificationMemoryLookup) do memoryCount += 1 end
            intelligenceInfo.Text = string.format(
                "Tracked confidence: %d high / %d medium / %d low\nApproved exact-name memory: %d   Memory matches: %d\nUnclassified candidates: %d retained / %d total   Trimmed: %d\nDuplicate target merges: %d",
                high, medium, low, memoryCount, Engine.MemoryMatchCount,
                #Engine.UnknownReview, Engine.UnknownReviewTotal,
                Engine.UnknownReviewTrimmed, Engine.DuplicateMergeCount
            )

            local lines = {}
            local added = 0
            for index = #Engine.UnknownReview, 1, -1 do
                local record = Engine.UnknownReview[index]
                if record and record.Instance and record.Instance.Parent then
                    lines[#lines + 1] = string.format(
                        "• %s  [%s]  — %s",
                        tostring(record.Name), tostring(record.Class), tostring(record.Reason)
                    )
                    added += 1
                    if added >= 6 then break end
                end
            end
            unknownReviewInfo.Text = added > 0
                and ("LATEST UNCLASSIFIED CANDIDATES\n" .. table.concat(lines, "\n"))
                or "Unclassified review is empty. Mark custom pickups/interactables for developer review; unclassified objects are never drawn as a normal ESP category."
            task.wait(1.5)
        end
    end)

    Interface.Rescan = RescanWorkspace

    Interface.GetDetectedLocations = function()
        local output = {}
        local camera = Workspace.CurrentCamera
        local origin = camera and camera.CFrame.Position or nil
        for index = 1, #Engine.EntryList do
            local target = Engine.EntryList[index]
            local entry = target and Engine.Entries[target]
            if entry and entry.Category == "Locations" and target.Parent and entry.Part and entry.Part.Parent then
                local distance = origin and (origin - entry.Part.Position).Magnitude or nil
                output[#output + 1] = {
                    Name = entry.DisplayName or target.Name,
                    Distance = distance,
                    Target = target,
                    Part = entry.Part,
                    Path = target:GetFullName(),
                }
            end
        end
        table.sort(output, function(a, b)
            return (a.Distance or math.huge) < (b.Distance or math.huge)
        end)
        return output
    end

    Interface.GetScannerStats = function()
        local entities = {}
        for name, count in pairs(Engine.EntityCounts) do
            entities[name] = count
        end
        local categoryCounts = {}
        local confidenceBuckets = {High = 0, Medium = 0, Low = 0}
        for _, entry in pairs(Engine.Entries) do
            categoryCounts[entry.Category] = (categoryCounts[entry.Category] or 0) + 1
            local info = entry.ClassificationInfo
            local confidence = info and tonumber(info.Confidence) or nil
            if confidence then
                if confidence >= 0.90 then
                    confidenceBuckets.High += 1
                elseif confidence >= 0.65 then
                    confidenceBuckets.Medium += 1
                else
                    confidenceBuckets.Low += 1
                end
            end
        end

        return {
            Scanned = Engine.ScannedCount,
            ScanRate = Engine.ScanRate,
            EntryCount = #Engine.EntryList,
            ScanBudgetMs = math.clamp(tonumber(State.Settings.ScanBudgetMs) or 2.5, 1, 8),
            LastUpdateWorkMs = Engine.LastUpdateWorkMs,
            Tracked = CountTracked(),
            Highlights = Engine.Highlights,
            ExternalHighlights = Engine.ExternalHighlights,
            Labels = Engine.Labels,
            MaxLabels = GetMaxLabels(),
            MaxHighlights = GetMaxHighlights(),
            ScanBatchSize = math.clamp(math.floor(tonumber(State.Settings.ScanBatchSize) or 24), 10, 100),
            ScanDelayMs = math.clamp(tonumber(State.Settings.ScanDelayMs) or 20, 10, 150),
            UpdateBatchSize = math.clamp(math.floor(tonumber(State.Settings.UpdateBatchSize) or 40), 10, 80),
            EffectiveScanBatch = Engine.EffectiveScanBatch,
            EffectiveScanBudgetMs = Engine.EffectiveScanBudgetMs,
            EffectiveScanDelayMs = Engine.EffectiveScanDelayMs,
            EffectiveUpdateBatch = Engine.EffectiveUpdateBatch,
            PerformanceProfile = State.Settings.PerformanceProfile,
            AdaptiveThrottle = State.Settings.AdaptiveThrottle,
            StreamBurstGuard = State.Settings.StreamBurstGuard,
            ExternalHighlightScanReady = Engine.ExternalHighlightScanReady,
            Queue = math.max(0, Engine.Tail - Engine.Head + 1),
            PriorityQueue = math.max(0, Engine.PriorityTail - Engine.PriorityHead + 1),
            PriorityBurstCount = Engine.PriorityBurstCount,
            ExpansionQueue = math.max(0, Engine.ExpansionTail - Engine.ExpansionHead + 1),
            QueueCapacity = MAX_QUEUE,
            ExpansionQueueCapacity = MAX_EXPANSION_JOBS,
            QueueOverflowed = Engine.QueueOverflowed,
            OverflowRecoveryCount = Engine.OverflowRecoveryCount,
            QueueHighWatermark = Engine.QueueHighWatermark,
            PriorityQueueHighWatermark = Engine.PriorityQueueHighWatermark,
            ExpansionQueueHighWatermark = Engine.ExpansionQueueHighWatermark,
            QueueOverflowCount = Engine.QueueOverflowCount,
            CandidateFilteredCount = Engine.CandidateFilteredCount,
            CandidateAcceptedCount = Engine.CandidateAcceptedCount,
            NameCacheHits = Engine.NameCacheHits,
            NameCacheMisses = Engine.NameCacheMisses,
            NameCacheInvalidations = Engine.NameCacheInvalidations,
            HighlightCreateCount = Engine.HighlightCreateCount,
            HighlightDestroyCount = Engine.HighlightDestroyCount,
            HighlightRepairCount = Engine.HighlightRepairCount,
            LabelCreateCount = Engine.LabelCreateCount,
            LabelDestroyCount = Engine.LabelDestroyCount,
            LabelRepairCount = Engine.LabelRepairCount,
            LastScanBurstMs = Engine.LastScanBurstMs,
            LastRebalanceWorkMs = Engine.LastRebalanceWorkMs,
            LastRebalanceCandidates = Engine.LastRebalanceCandidates,
            UnknownReviewCount = #Engine.UnknownReview,
            UnknownReviewTotal = Engine.UnknownReviewTotal,
            UnknownReviewTrimmed = Engine.UnknownReviewTrimmed,
            ClassificationMethodCounts = Engine.ClassificationMethodCounts,
            ConfidenceBuckets = confidenceBuckets,
            DuplicateMergeCount = Engine.DuplicateMergeCount,
            ClassificationMemoryCount = (function()
                local count = 0
                for _ in pairs(ClassificationMemoryLookup) do count += 1 end
                return count
            end)(),
            MemoryMatchCount = Engine.MemoryMatchCount,
            CategoryCounts = categoryCounts,
            EntityDetectorPulseCount = Engine.EntityDetectorPulseCount,
            EntityDetectorAlertCount = Engine.EntityDetectorAlertCount,
            EntityDetectorLastPulse = Engine.EntityDetectorLastPulse,
            CraftingFocusActive = CraftingIsActive(),
            CraftingFocusedMaterial = CraftingFocusState.MaterialName,
            CraftingFocusedRecipe = CraftingFocusState.RecipeId,
            PlayerTargets = categoryCounts.Players or 0,
            LocationTargets = categoryCounts.Locations or 0,
            CreatureTrackingCount = (function()
                local count = 0
                for target in pairs(Engine.CreatureTargets) do
                    if target and target.Parent and target:IsDescendantOf(Workspace) then
                        count += 1
                    end
                end
                return count
            end)(),
            CreatureTrackingIndependentOfESP = CreatureTrackingRequested(),
            Entities = entities,
        }
    end

    Interface.DebugClassify = function(instance)
        if typeof(instance) ~= "Instance" then
            return nil, "Expected an Instance"
        end
        local category, target, alias, _, aliasEvidence, classificationInfo = Classify(instance)
        return category, target, alias, aliasEvidence, classificationInfo
    end

    Interface.GetUnknownReview = function(limit)
        local output = {}
        local maximum = math.clamp(math.floor(tonumber(limit) or 20), 1, 80)
        for index = #Engine.UnknownReview, math.max(1, #Engine.UnknownReview - maximum + 1), -1 do
            local record = Engine.UnknownReview[index]
            local instance = record and record.Instance
            if instance and instance.Parent then
                output[#output + 1] = {
                    Name = record.Name,
                    Class = record.Class,
                    Path = record.Path,
                    Reason = record.Reason,
                    FirstSeen = record.FirstSeen,
                    LastSeen = record.LastSeen,
                    Instance = instance,
                }
            end
        end
        return output
    end

    Interface.ClearUnknownReview = function()
        for _, record in ipairs(Engine.UnknownReview) do
            if record and record.Instance then
                Engine.UnknownReviewSeen[record.Instance] = nil
            end
        end
        table.clear(Engine.UnknownReview)
        return true
    end

    Interface.RememberClassification = function(instance, category, displayName)
        if typeof(instance) ~= "Instance" or not instance.Parent then
            return false, "Select a live Workspace Instance first."
        end
        if type(category) ~= "string"
            or (category ~= "Creatures" and (not ItemCategoryLookup[category] or category == "Unknown")) then
            return false, "Unsupported classification category."
        end
        local candidates = GetNameCandidates(instance)
        local saved = 0
        local preferredName = (typeof(displayName) == "string" and displayName ~= "") and displayName or nil
        for _, candidate in ipairs(candidates) do
            if not IsGenericScannerName(candidate) then
                local key = Normalize(candidate)
                if key ~= "" then
                    ClassificationMemory[key] = {
                        Category = category,
                        DisplayName = preferredName or candidate,
                        ApprovedFrom = instance:GetFullName(),
                        ApprovedAt = os.time(),
                    }
                    saved += 1
                end
            end
        end
        local total = RefreshClassificationMemory()
        while total > MAX_CLASSIFICATION_MEMORY do
            local removedKey = next(ClassificationMemory)
            if not removedKey then break end
            ClassificationMemory[removedKey] = nil
            total = RefreshClassificationMemory()
        end
        if saved == 0 then
            return false, "No usable non-generic names were found on this object or its Model."
        end
        RescanWorkspace()
        return true, string.format("Approved %d exact name(s) as %s for this client session.", saved, category)
    end

    Interface.ApproveUnknown = function(instance, category, displayName)
        local ok, message = Interface.RememberClassification(instance, category, displayName)
        if not ok then
            return false, message
        end
        local reviewTarget = FindNearestTool(instance) or FindNearestModel(instance) or instance
        local record = Engine.UnknownReviewSeen[reviewTarget]
        if record then
            Engine.UnknownReviewSeen[reviewTarget] = nil
            for index = #Engine.UnknownReview, 1, -1 do
                if Engine.UnknownReview[index] == record then
                    table.remove(Engine.UnknownReview, index)
                    break
                end
            end
        end
        return true, message
    end

    Interface.ForgetClassification = function(name)
        if type(name) ~= "string" or Normalize(name) == "" then
            return false
        end
        local key = Normalize(name)
        ClassificationMemory[key] = nil
        RefreshClassificationMemory()
        RescanWorkspace()
        return true
    end

    Interface.GetClassificationMemory = function()
        local output = {}
        for name, record in pairs(ClassificationMemoryLookup) do
            output[#output + 1] = {
                Name = name,
                Category = record.Category,
                DisplayName = record.DisplayName,
            }
        end
        table.sort(output, function(a, b) return a.Name < b.Name end)
        return output
    end

    Interface.DebugEntity = function(instance)
        if typeof(instance) ~= "Instance" then
            return {Error = "Expected an Instance"}
        end

        local category, target, alias, source, aliasEvidence, classificationInfo = Classify(instance)
        local rig = FindRigModel(instance)
        local rigInfo = rig and GetRigInfo(rig) or nil

        return {
            Instance = instance:GetFullName(),
            Class = instance.ClassName,
            Category = category,
            Alias = alias,
            Target = target and target:GetFullName() or nil,
            Source = source and source:GetFullName() or nil,
            AliasEvidence = aliasEvidence and aliasEvidence:GetFullName() or nil,
            Confidence = classificationInfo and classificationInfo.Confidence or nil,
            ClassificationMethod = classificationInfo and classificationInfo.Method or nil,
            ClassificationEvidence = classificationInfo and classificationInfo.Evidence or nil,
            MatchedName = classificationInfo and classificationInfo.MatchedName or nil,
            Rig = rig and rig:GetFullName() or nil,
            HasHumanoid = rigInfo ~= nil and rigInfo.Humanoid ~= nil,
            HasAnimationController = rigInfo ~= nil and rigInfo.AnimationController ~= nil,
            PlayerCharacter = IsPlayerRelated(instance),
            LocalPlayerCharacter = IsLocalCharacterRelated(instance),
            PlayerOwner = (function()
                local _, owner = GetPlayerCharacterOwner(instance)
                return owner and owner.Name or nil
            end)(),
            Excluded = IsExcluded(instance),
        }
    end

    --==========================================================
    -- CLEANUP
    --==========================================================

    local function StopEngine()
        if Engine.Stopped then
            return
        end

        Engine.Stopped = true
        CreatureAlertHUD.Visible = false

        local targets = {}
        for target in pairs(Engine.Entries) do
            table.insert(targets, target)
        end
        for _, target in ipairs(targets) do
            RemoveTarget(target)
        end

        table.clear(Engine.Queue)
        table.clear(Engine.PriorityQueue)
        table.clear(Engine.ExpansionQueue)

        for _, connection in ipairs(Engine.Connections) do
            pcall(function()
                connection:Disconnect()
            end)
        end
        table.clear(Engine.Connections)

        for instance, connections in pairs(Engine.WatchConnections) do
            for _, connection in ipairs(connections) do
                pcall(function()
                    connection:Disconnect()
                end)
            end
            Engine.WatchConnections[instance] = nil
        end

        print("[UNFOUND ESP] Scanner engine stopped.")
    end

    local originalDestroy = Interface.Destroy
    Interface.Destroy = function()
        StopEngine()
        if originalDestroy then
            originalDestroy()
        end
    end

    Connect(GUI.Destroying, StopEngine)

    --==========================================================
    -- STARTUP
    --==========================================================

    Interface.ClearDetections()
    Interface.SetConnectionStatus(true, "SCANNER ACTIVE")

    StartVisualUpdater()
    RescanWorkspace()
    QueueCurrentPlayerCharacters()

    print("[UNFOUND ESP] Crimson GUI scanner connected (v3.2.6).")
    print("[UNFOUND ESP] Player ESP queues existing and newly spawned characters; the local character is excluded and player HP is text-only.")
    print("[UNFOUND ESP] Creature direction modes: Off / Behind Only / 4-Way / 8-Way, plus behind-you HUD alert.")
    print("[UNFOUND ESP] Creature recognition: aliases, names, attributes, tags, Humanoids, AnimationControllers.")
    print("[UNFOUND ESP] Hazmat, Shields, Backpacks, Terminals, Old PCs, Furniture, Beartraps, Barricades and Pallets are independent categories.")
    print("[UNFOUND ESP] Priority discovery, name-evidence caching and visual repair are active.")
    print("[UNFOUND ESP] Backpacks share one toggle and retain Small / Medium / Large subtype labels.")
    print("[UNFOUND ESP] Phase 2 classification evidence, confidence and exact-name review memory are active; unclassified review stays separate from normal ESP labels.")
    print("[UNFOUND ESP] Cabinets is retired; Beartraps, Barricades, Pallets and Vents have independent name, tag and attribute recognition.")
    print("[UNFOUND ESP] MycoStim is separate; wanted-item alerts include an on-screen directional guide and work independently of category visuals.")
    print("[UNFOUND ESP] Category group controls preserve each individual category toggle.")
    print("[UNFOUND ESP] Furniture/Shield recognition accepts names, subtype tags, and category metadata attributes.")
    print("[UNFOUND ESP] Entity Detector reports nearby tracked creatures by default; optional confirmed-aggro filtering is available.")
    print("[UNFOUND ESP] Current Lore Archive E-01..E-10 roster plus legacy wiki aliases are supported.")
    print("[UNFOUND ESP] Ceiling Crawler stays unverified and is not merged into Bacteria; legacy Roof Crawler remains a Bacteria alias.")
    print("[UNFOUND ESP] Creature tracking remains available to Entity Detector / Aim Lab while creature ESP visuals are hidden.")
    print("[UNFOUND ESP] Visual options: outline-only, category labels, health bars/percentage, label size/offset, fill opacity.")
    print("[UNFOUND ESP] Performance profiles: Light / Medium / High / Extreme, plus adaptive throttle and stream burst guard.")
end

AttachScannerEngine()


--==============================================================
-- v3.2.5 CORE BASELINE NOTES (carried forward unchanged)
-- GUI: eleven-page navigation, live location directory and Crafting tab with
-- BAG / BENCH / RECYCLE / DISMANTLE views.
-- Crafting: source-grounded recipes, best-effort inventory counts, priority
-- ingredient highlight and gold guidance line offset from the wanted-item line.
-- Detection: all 46 old-wiki Item pages and 20 Weapon pages are represented;
-- the newer Lore Archive supplies the current E-01..E-10 roster and confirmed
-- aliases. Legacy Miraheze names remain supported without reusing old E-numbers.
-- Roof Crawler is retained as the old Bacteria alias; Ceiling Crawler stays an
-- unverified generic creature and is never silently merged into Bacteria.
-- Generic NPCs receive a usable model/metadata name or the neutral Creature label.
-- Detector: nearby-creature pulse mode by default, optional confirmed-aggro-only
-- filter, occlusion filter, bounded round-robin checks and behind-you freshness.
-- Aim Lab: optional creature-only camera aim assist, Head default, adjustable
-- FOV radius and independently hideable FOV circle. No firing or damage changes.
-- Presets / profiles: server DataStore bridge retries remote discovery, validates
-- admin access per request, serializes same-player saves and reports persistence
-- state. Light / Medium / High / Extreme values align with actual slider steps.
-- Diagnostics now expose hidden creature-tracking count separately from ESP entries.
--==============================================================


--==============================================================
-- v3.2.6 GUI INTEGRATION NOTES
-- Claude's responsive GUI styling, dashboard quick navigation, scanner group cards,
-- category search, status tags and settings bands are integrated above. The v3.2.5
-- scanner, recognition aliases, Aim Lab, Crafting page, hooks and preset service remain.
--==============================================================
