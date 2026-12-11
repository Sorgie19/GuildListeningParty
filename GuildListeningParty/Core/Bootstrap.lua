-- Guild Listening Party: bootstrap. Loaded last. Owns the single event
-- frame, turns game events into calls on the services, wires the modules to
-- each other through the internal event bus, and runs the module lifecycle
-- (Initialize -> Enable -> Shutdown).
--
-- Every game event handler runs inside pcall: a bug in one feature must
-- never break the player's UI or the other features.

local ADDON_NAME, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Events = ns.Events
local Logger = ns.Logger

local Bootstrap = {}
ns.Bootstrap = Bootstrap

Bootstrap.ready = false
Bootstrap.loadReport = nil

local GREET_KEY = "bootstrap.greet"
local GROUP_KEY = "bootstrap.group"
local GROUP_GREET_KEY = "bootstrap.groupGreet"
local RESTRICTION_KEY = "bootstrap.restriction"

local frame
local registered = {}
local enteredWorld = false

local function module(name)
    return ns:GetModule(name)
end

--- Asks what is on, a little later (the guild has to be known).
local function greetSoon(delay)
    module("Scheduler"):Debounce(GREET_KEY, delay, function()
        module("Station"):Greet()
    end)
end

-------------------------------------------------------------------------------
-- Game event handlers
-------------------------------------------------------------------------------

local handlers = {}

function handlers.PLAYER_ENTERING_WORLD()
    local Roster = module("Roster")
    Roster:RefreshIdentity()
    -- This event also fires after every loading screen; the greeting is a
    -- once-per-login matter.
    local firstTime = not enteredWorld
    enteredWorld = true
    Roster:RefreshGuild(false)
    Roster:RefreshGroup()
    -- A "not in a guild" answer is only believed once the world has loaded.
    module("Scheduler"):After(10, function()
        Roster:RefreshGuild(true)
    end)
    if firstTime then
        greetSoon(Constants.GREETING_DELAY)
    end
end

function handlers.PLAYER_LOGOUT()
    module("Booth"):OnLogout()
    module("Audience"):OnLogout()
    ns:ForEachModule("Shutdown", true)
end

function handlers.PLAYER_GUILD_UPDATE()
    local Roster = module("Roster")
    Roster:RefreshIdentity()
    Roster:RefreshGuild(enteredWorld)
end

function handlers.GUILD_ROSTER_UPDATE()
    module("Roster"):OnRosterUpdate()
end

--- The party or raid group changed. The game says so in bursts, and before
--- the unit functions have caught up: read it a moment later, once.
local function groupChanged()
    module("Scheduler"):Debounce(GROUP_KEY, Constants.GROUP_SCAN_DELAY, function()
        module("Roster"):RefreshGroup()
    end)
end

handlers.GROUP_ROSTER_UPDATE = groupChanged
handlers.GROUP_JOINED = groupChanged
handlers.GROUP_LEFT = groupChanged
handlers.PARTY_LEADER_CHANGED = groupChanged

function handlers.CHAT_MSG_ADDON(prefix, text, channel, sender)
    -- Values may be secret; they are passed along untouched and checked by
    -- the messaging service.
    module("Comm"):OnAddonMessage(prefix, text, channel, sender)
end

function handlers.ADDON_RESTRICTION_STATE_CHANGED()
    -- The event fires for every kind of restriction (combat too) and before
    -- the restriction applies, so look a moment later and ask the messaging
    -- service whether guild messages were ever actually blocked.
    module("Scheduler"):Debounce(RESTRICTION_KEY, 0.5, function()
        local Comm = module("Comm")
        if Comm:IsBlocked() then
            return
        end
        local was = Comm:WasBlocked()
        if was then
            -- A programme that waited is out of date: the one going out is
            -- the programme as it is now.
            module("Booth"):OnUnblocked()
        end
        Comm:Flush()
        if was then
            -- Out of a dungeon or raid: catch up with the stations.
            module("Station"):OnUnblocked()
        end
    end)
end

-- The player's fights, for fight music. Only that they happened is used:
-- what the events carry may be secret, and is never read.
function handlers.ENCOUNTER_START()
    module("Fight"):OnEncounterStart()
end

function handlers.ENCOUNTER_END()
    module("Fight"):OnEncounterEnd()
end

function handlers.PLAYER_REGEN_DISABLED()
    module("Fight"):OnCombatStart()
end

function handlers.PLAYER_REGEN_ENABLED()
    module("Fight"):OnCombatEnd()
end

function handlers.LOADING_SCREEN_DISABLED()
    module("Fight"):OnLoadingScreen()
    module("Scheduler"):After(1, function()
        module("Station"):OnLoadingScreenEnd()
    end)
end

-- Events needed while the addon runs, in registration order.
local runtimeEvents = {
    "PLAYER_ENTERING_WORLD",
    "PLAYER_LOGOUT",
    "PLAYER_GUILD_UPDATE",
    "GUILD_ROSTER_UPDATE",
    "GROUP_ROSTER_UPDATE",
    "GROUP_JOINED",
    "GROUP_LEFT",
    "PARTY_LEADER_CHANGED",
    "CHAT_MSG_ADDON",
    "ADDON_RESTRICTION_STATE_CHANGED",
    "LOADING_SCREEN_DISABLED",
    "ENCOUNTER_START",
    "ENCOUNTER_END",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
}

local function registerEvent(event)
    if registered[event] then
        return
    end
    -- An event unknown to this client raises; that must not stop the rest.
    if pcall(frame.RegisterEvent, frame, event) then
        registered[event] = true
    else
        Logger:Error("event not available on this client: %s", event)
    end
end

function Bootstrap:GetRegisteredEvents()
    local list = {}
    for event in pairs(registered) do
        list[#list + 1] = event
    end
    table.sort(list)
    return list
end

-------------------------------------------------------------------------------
-- Wiring between modules
-------------------------------------------------------------------------------

local function wire()
    Events:Subscribe("ROSTER_UPDATED", function()
        module("Policy"):OnRosterUpdated()
        module("Station"):Reevaluate()
        module("Booth"):Reevaluate()
    end, Bootstrap)

    Events:Subscribe("POLICY_CHANGED", function(isOpen)
        module("Station"):Reevaluate()
        module("Booth"):Reevaluate()
        if ns.Settings:Get("chatNotices") then
            Logger:Print(isOpen and ns.L.MSG_DECKS_OPEN or ns.L.MSG_DECKS_CLOSED)
        end
    end, Bootstrap)

    Events:Subscribe("STATION_CHANGED", function()
        -- The global station the companion app follows for the player.
        module("Global"):SyncFollow()
        -- Following a set, or no longer: the guild's list of listeners.
        module("Audience"):Sync()
        -- And what the companion app should be playing, if anything.
        module("Companion"):Sync()
    end, Bootstrap)

    Events:Subscribe("BOOTH_CHANGED", function()
        -- The queue may have changed: the co-DJs hear of it.
        module("Crew"):OnBoothChanged()
        -- A station that starts with the player's SoundCloud likes as its
        -- playlist looks for what was liked since.
        module("Likes"):OnBoothChanged()
    end, Bootstrap)

    Events:Subscribe("LIBRARY_CHANGED", function()
        -- The DJ's fight playlist may have changed: the room hears of it.
        module("Fight"):OnOwnChanged()
    end, Bootstrap)

    Events:Subscribe("AUDIENCE_CHANGED", function()
        -- A listener came or went: the votes to skip are measured afresh.
        module("Booth"):CheckVotes()
    end, Bootstrap)

    Events:Subscribe("COMPANION_CHANGED", function(readyChanged)
        if readyChanged then
            module("Station"):OnCompanionChanged()
        end
        -- The global room comes and goes with the app; a DJ on air there
        -- needs it (and the SoundCloud sign-in).
        module("Global"):OnCompanionChanged()
        local Booth = module("Booth")
        if Booth:IsOnAir() and Booth:GetRoom() == Constants.GLOBAL_ROOM then
            Booth:Reevaluate()
        end
    end, Bootstrap)

    Events:Subscribe("GUILD_CHANGED", function(guildKey)
        -- Whatever was on air for the guild belonged to the guild we were in
        -- before. A party's station is none of its business.
        local Booth, Station = module("Booth"), module("Station")
        -- The old guild's stations go first, so that going off air does not
        -- pick one of them.
        Station:DropRoom("guild", "ended")
        if Booth:IsOnAir() and Booth:GetRoom() == "guild" then
            Booth:GoOffAir("revoked")
        end
        if guildKey then
            greetSoon(3)
        end
    end, Bootstrap)

    Events:Subscribe("GROUP_CHANGED", function(inGroup, wasInGroup)
        -- Out of the party: its station is no longer ours to play or to
        -- follow. Otherwise somebody came, went or took the lead.
        local Booth, Station = module("Booth"), module("Station")
        Station:Reevaluate()
        Booth:Reevaluate()
        if not inGroup then
            return
        end
        if wasInGroup then
            -- Somebody may have joined: say again what is on, for them.
            Booth:Reassert("party")
        else
            module("Scheduler"):Debounce(GROUP_GREET_KEY, Constants.GROUP_GREETING_DELAY, function()
                Station:Greet("party")
            end)
        end
    end, Bootstrap)

    Events:Subscribe("SETTINGS_CHANGED", function(key, value)
        if key == "debug" then
            Logger:SetDebug(value)
        end
        module("Player"):OnSettingChanged(key, value)
        module("Fight"):OnSettingChanged(key, value)
        module("Station"):OnSettingChanged(key, value)
        module("Global"):OnSettingChanged(key, value)
        module("Booth"):OnSettingChanged(key, value)
        module("Audience"):OnSettingChanged(key, value)
        module("Companion"):OnSettingChanged(key, value)
    end, Bootstrap)
end

-------------------------------------------------------------------------------
-- Startup
-------------------------------------------------------------------------------

function Bootstrap:OnAddonLoaded()
    Logger.sink = Compat.Print

    local db, report = ns.Database:Load(_G.GuildListeningPartyDB)
    _G.GuildListeningPartyDB = db
    self.loadReport = report

    Logger:SetDebug(db.settings.debug)
    ns:ForEachModule("Initialize")
    wire()
    ns.SlashCommands:Register()
    if report.repairs > 0 then
        Logger:Debug("saved data needed %d repair(s)", report.repairs)
    end
end

function Bootstrap:OnLogin()
    module("Roster"):RefreshIdentity()
    for _, event in ipairs(runtimeEvents) do
        registerEvent(event)
    end
    ns:ForEachModule("Enable")
    -- Put the game's own music back if an earlier session could not.
    module("Player"):OnLogin()
    self.ready = true
    Events:Publish("ADDON_READY")

    local db = ns.Database:Get()
    if not db.welcomeShown then
        db.welcomeShown = true
        Logger:Print(ns.L.MSG_WELCOME, ns.Settings:Get("channel"))
    end
    if module("Library"):Count() == 0 then
        Logger:Print(ns.L.LIBRARY_EMPTY)
    end
end

local function onEvent(_, event, ...)
    if event == "ADDON_LOADED" then
        if Compat.ReadString((...)) == ADDON_NAME then
            frame:UnregisterEvent("ADDON_LOADED")
            local ok, err = pcall(Bootstrap.OnAddonLoaded, Bootstrap)
            if not ok then
                Logger:Error("startup failed: %s", tostring(err))
            end
        end
        return
    end
    if event == "PLAYER_LOGIN" then
        local ok, err = pcall(Bootstrap.OnLogin, Bootstrap)
        if not ok then
            Logger:Error("login handling failed: %s", tostring(err))
        end
        return
    end
    local handler = handlers[event]
    if handler and Bootstrap.ready then
        local ok, err = pcall(handler, ...)
        if not ok then
            Logger:Error("%s handler failed: %s", event, tostring(err))
        end
    end
end

frame = _G.CreateFrame("Frame")
frame:SetScript("OnEvent", onEvent)
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")

-- The shared clock watches for the instant the realm's whole-second time
-- changes, which takes a look on every frame (see Services/Clock.lua).
local clockFrame = _G.CreateFrame("Frame")
clockFrame:SetScript("OnUpdate", function()
    if Bootstrap.ready then
        module("Clock"):Sample()
    end
end)

-------------------------------------------------------------------------------
-- The addon's only global: a small, stable public surface.
-------------------------------------------------------------------------------

_G.GuildListeningParty = {
    --- Addon version string.
    GetVersion = function()
        return Compat.GetAddOnVersion()
    end,
    --- Opens or closes the window.
    Toggle = function()
        if ns.UI and Bootstrap.ready then
            ns.UI:Toggle()
        end
    end,
}

-- Addon compartment (minimap addon menu) entry point named in the TOC.
function _G.GuildListeningParty_OnAddonCompartmentClick()
    _G.GuildListeningParty.Toggle()
end
