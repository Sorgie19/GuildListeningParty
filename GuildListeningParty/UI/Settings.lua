-- Guild Listening Party: the Settings page of the main window.
--
-- Five sections, one showing at a time, picked with the buttons along the
-- top: Listening, DJ (the timing of a station, and who may DJ in the
-- guild), SoundCloud (the companion app and the account), Tools, and
-- Built-in songs (the choices only the songs shipped with the addon need:
-- the companion app plays SoundCloud tracks, and none of these touch them).
-- Each section fits the page, so nothing scrolls and nothing is below the
-- fold.
--
-- What a DJ sets for a station (who can listen, the playlist, votes, fight
-- music) is on the My station page (UI/MyStation.lua).

local _, ns = ...

local UI = ns.UI
local Constants = ns.Constants
local L = ns.L

local PAD = 16
local WIDTH = 420
local ROW_GAP = 6
local SECTION_GAP = 18
-- A tool's button, and the room beside it for what the tool does.
local TOOL_WIDTH = 130
local TOOL_ABOUT_WIDTH = 440

local SECTIONS = { "listening", "dj", "soundcloud", "tools", "advanced" }
local SECTION_TEXT = {
    listening = "SET_HEADER_LISTENING",
    dj = "SET_HEADER_DJ",
    soundcloud = "SET_HEADER_SOUNDCLOUD",
    tools = "SET_HEADER_TOOLS",
    advanced = "SET_HEADER_ADVANCED",
}
-- What each section is for: its first line, and its button's tooltip.
local SECTION_NOTE = {
    listening = "SET_NOTE_LISTENING",
    dj = "SET_NOTE_DJ",
    soundcloud = "SET_NOTE_SOUNDCLOUD",
    tools = "SET_NOTE_TOOLS",
    advanced = "SET_ADVANCED_TIP",
}

local function module(name)
    return ns:GetModule(name)
end

local function channelOptions()
    local options = {}
    for _, entry in ipairs(Constants.CHANNELS) do
        options[#options + 1] = { value = entry.value, text = L["CHANNEL_" .. entry.value:upper()] }
    end
    return options
end

function UI.BuildSettings(page)
    local Settings = ns.Settings
    page.section = "listening"
    page.tabs, page.sections = {}, {}

    -- The sections' buttons, along the top: the one showing is filled.
    local before
    for _, name in ipairs(SECTIONS) do
        local tab = UI.Button(page, L[SECTION_TEXT[name]], 92, 22, function()
            page.section = name
            UI.RefreshSettings(page)
        end)
        tab:SetTip(L[SECTION_TEXT[name]], L[SECTION_NOTE[name]])
        if before then
            tab:SetPoint("LEFT", before, "RIGHT", 4, 0)
        else
            tab:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -12)
        end
        page.tabs[name] = tab
        before = tab
    end

    -- Controls that show a setting and must be redrawn when it changes.
    local controls = {}
    local function track(control)
        controls[#controls + 1] = control
        return control
    end

    -- The section being built, and the last thing placed in it.
    local content, previous

    local function place(control, gap)
        if previous then
            control:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -(gap or ROW_GAP))
        else
            control:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        end
        previous = control
        return control
    end

    local function note(text, rowHeight)
        local label = UI.Label(content, "small", text or "", "textDim")
        label:SetSize(WIDTH + 170, rowHeight or 14)
        label:SetWordWrap(true)
        label:SetJustifyV("TOP")
        return place(label, 4)
    end

    --- Starts a section: a frame of its own, opening with what it is for.
    local function section(name)
        content = CreateFrame("Frame", nil, page)
        content:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -48)
        content:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD, 10)
        content:Hide()
        page.sections[name] = content
        previous = nil
        note(L[SECTION_NOTE[name]])
        -- A little air between the note and the first choice.
        local spacer = CreateFrame("Frame", nil, content)
        spacer:SetSize(10, 4)
        place(spacer, 0)
        return content
    end

    local function heading(text)
        local header = UI.Section(content, text, WIDTH)
        place(header, SECTION_GAP)
        local spacer = CreateFrame("Frame", nil, content)
        spacer:SetSize(10, 4)
        place(spacer, 0)
        return header
    end

    local function checkbox(text, key, tip)
        local control = UI.Checkbox(content, text, function()
            return Settings:Get(key)
        end, function(value)
            Settings:Set(key, value)
        end)
        if tip then
            control:SetTip(text, tip)
        end
        return place(track(control))
    end

    local function dropdown(text, options, key, tip)
        local control = UI.LabeledDropdown(content, text, options, function()
            return Settings:Get(key)
        end, function(value)
            Settings:Set(key, value)
        end, WIDTH, 170)
        control:SetTip(text, tip)
        return place(track(control))
    end

    local function seconds(key, most, zeroText, label, tip)
        local options = { { value = 0, text = zeroText } }
        for value = 1, most do
            options[#options + 1] = { value = value, text = string.format(L.SECONDS, value) }
        end
        return dropdown(label, options, key, tip)
    end

    -- Listening ---------------------------------------------------------------
    section("listening")
    checkbox(L.SET_TUNED_IN, "tunedIn", L.SET_TUNED_IN_TIP)
    -- Which station that is, when the player's own rooms are quiet.
    checkbox(L.SET_AUTO_GLOBAL, "autoGlobal", L.SET_AUTO_GLOBAL_TIP)
    checkbox(L.SET_MINI_PLAYER, "miniPlayer", L.SET_MINI_PLAYER_TIP)
    checkbox(L.SET_SHOW_LISTENING, "showListening", L.SET_SHOW_LISTENING_TIP)
    checkbox(L.SET_CHAT_NOTICES, "chatNotices", L.SET_CHAT_NOTICES_TIP)
    checkbox(L.SET_PLAY_FIGHT_MUSIC, "playFightMusic", L.SET_PLAY_FIGHT_MUSIC_TIP)
    -- For every song, a SoundCloud track too: the game's music would play
    -- over either.
    checkbox(L.SET_MUTE_GAME_MUSIC, "muteGameMusic", L.SET_MUTE_GAME_MUSIC_TIP)
    local minimap = UI.Checkbox(content, L.SET_MINIMAP, function()
        return not Settings:Get("minimapHide")
    end, function(value)
        Settings:Set("minimapHide", not value)
    end)
    minimap:SetTip(L.SET_MINIMAP, L.SET_MINIMAP_TIP)
    place(track(minimap))
    dropdown(L.SET_PREFER_ROOM, {
        { value = "party", text = L.PREFER_PARTY },
        { value = "guild", text = L.PREFER_GUILD },
    }, "preferRoom", L.SET_PREFER_ROOM_TIP)

    -- DJ: timing, and who may DJ in the guild --------------------------------
    section("dj")
    seconds("leadTime", Constants.MAX_LEAD_TIME, L.LEAD_AT_ONCE, L.SET_LEAD_TIME, L.SET_LEAD_TIME_TIP)
    seconds("songGap", Constants.MAX_SONG_GAP, L.GAP_NONE, L.SET_SONG_GAP, L.SET_SONG_GAP_TIP)
    seconds("crossfade", Constants.MAX_CROSSFADE, L.CROSSFADE_OFF, L.SET_CROSSFADE, L.SET_CROSSFADE_TIP)
    -- The rest of a station's choices are a click away.
    page.openStation = UI.Button(content, L.TAB_DJ, 120, 22, function()
        UI:ShowPage("dj")
    end)
    page.openStation:SetGlyph("mic", 11)
    page.openStation:SetTip(L.TAB_DJ, L.TAB_DJ_TIP)
    place(page.openStation, 10)

    heading(L.SET_HEADER_GUILD)
    local decks = UI.Checkbox(content, L.SET_OPEN_DECKS, function()
        return module("Policy"):IsOpen()
    end, function(value)
        ns.SlashCommands.SetOpenDecks(value)
    end)
    decks:SetTip(L.SET_OPEN_DECKS, L.SET_OPEN_DECKS_TIP)
    place(track(decks))
    page.decks = decks
    page.decksHint = note("", 26)

    -- SoundCloud --------------------------------------------------------------
    section("soundcloud")
    page.app = note("", 14)
    page.account = note("", 14)
    page.sign = UI.Button(content, L.SC_SIGN_IN, 96, 22, function()
        if module("Companion"):GetView().signedIn then
            module("Companion"):SignOut()
        else
            ns.SlashCommands.SignIn()
        end
    end)
    page.sign:SetTip(L.SC_SIGN_IN, L.SC_SIGN_IN_TIP)
    place(page.sign, 10)
    page.getApp = UI.Button(content, L.WELCOME_GET_APP, 150, 22, function()
        UI:ShowAppLink()
    end)
    page.getApp:SetStyle("primary")
    page.getApp:SetPoint("LEFT", page.sign, "RIGHT", 8, 0)
    page.getApp:SetTip(L.WELCOME_GET_APP, L.WELCOME_GET_APP_TIP)

    -- Tools: each with what it does beside it ---------------------------------
    section("tools")
    page.tools = {}
    local function tool(key, label, tip, onClick)
        local button = UI.Button(content, label, TOOL_WIDTH, 22, onClick)
        button:SetTip(label, tip)
        place(button, 10)
        button.about = UI.Label(content, "small", tip, "textDim")
        button.about:SetPoint("LEFT", button, "RIGHT", 12, 0)
        button.about:SetSize(TOOL_ABOUT_WIDTH, 26)
        button.about:SetWordWrap(true)
        page.tools[key] = button
        return button
    end
    tool("test", L.SET_SOUND_TEST, L.SET_SOUND_TEST_TIP, function()
        ns.SlashCommands.SoundTest()
    end)
    tool("status", L.SET_STATUS, L.SET_STATUS_TIP, function()
        UI:ShowStatus()
    end)
    tool("reset", L.SET_RESET_WINDOWS, L.SET_RESET_WINDOWS_TIP, function()
        UI:ResetWindows()
    end)
    tool("guide", L.SET_GUIDE, L.SET_GUIDE_TIP, function()
        UI:ShowWelcome()
    end)

    -- Built-in songs: only the songs shipped with the addon need these ---------
    section("advanced")
    dropdown(L.SET_CHANNEL, channelOptions(), "channel", L.SET_CHANNEL_TIP)
    note(L.SET_CHANNEL_HINT)
    checkbox(L.SET_PLAY_IN_BACKGROUND, "playInBackground", L.SET_PLAY_IN_BACKGROUND_TIP)
    dropdown(L.SET_JOIN_POLICY, {
        { value = "jump", text = L.JOIN_JUMP },
        { value = "restart", text = L.JOIN_RESTART },
        { value = "wait", text = L.JOIN_WAIT },
    }, "joinPolicy", L.SET_JOIN_POLICY_TIP)

    page.controls = controls
    return page
end

local APP_TEXT = {
    searching = "SC_APP_SEARCHING",
    helpers = "SC_APP_HELPERS",
    update = "SC_APP_UPDATE",
    client = "SC_APP_CLIENT",
}

function UI.RefreshSettings(page)
    for name, tab in pairs(page.tabs) do
        tab:SetStyle(name == page.section and "secondary" or "ghost")
    end
    for name, content in pairs(page.sections) do
        content:SetShown(name == page.section)
    end
    for _, control in ipairs(page.controls) do
        control:Refresh()
    end

    local Policy = module("Policy")
    local forced = Policy:IsForcedOpen()
    local canChange = Policy:CanChange() and not forced
    page.decks:SetUsable(canChange)
    if not module("Roster"):HasGuild() then
        page.decksHint:SetText(L.BOOTH_HINT_NO_GUILD)
    elseif forced then
        page.decksHint:SetText(L.SET_OPEN_DECKS_HINT_FORCED)
    elseif canChange then
        page.decksHint:SetText(L.SET_OPEN_DECKS_HINT_LEADER)
    else
        page.decksHint:SetText(L.SET_OPEN_DECKS_HINT_MEMBER)
    end

    local view = module("Companion"):GetView()
    local ready = view.status == "ready"
    page.app:SetText(ready and string.format(L.SC_APP_READY, view.appVersion or "?") or L[APP_TEXT[view.status]])
    if not ready then
        page.account:SetText("")
    elseif view.signedIn then
        local name = view.username and view.username ~= "" and view.username
        page.account:SetText(name and string.format(L.SC_SIGNED_IN, name) or L.SC_SIGNED_IN_NONAME)
    elseif view.signInAvailable then
        page.account:SetText(L.SC_SIGNED_OUT)
    else
        page.account:SetText(L.SC_SIGNIN_UNAVAILABLE)
    end
    page.sign:SetLabel(view.signedIn and L.SC_SIGN_OUT or L.SC_SIGN_IN)
    page.sign:SetStyle(view.signedIn and "secondary" or "primary")
    page.sign:SetUsable(ready and (view.signedIn or view.signInAvailable))
    -- With the app connected there is nothing to get.
    page.getApp:SetShown(not ready)
end

--- Opens the Settings page at one of its sections ("listening", "dj",
--- "soundcloud", "tools", "advanced").
function UI:ShowSettings(name)
    local page = self:GetWindow().pages.settings
    if page.sections[name] then
        page.section = name
    end
    self:ShowPage("settings")
end
