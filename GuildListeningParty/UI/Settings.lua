-- Guild Listening Party: the Settings page of the main window.
--
-- A scrolling column of sections: Listening, When you DJ (fight music too),
-- Guild, SoundCloud (the companion app and the account), Tools, and
-- Advanced, which holds the choices only the game's own songs need and stays
-- folded away until asked.

local _, ns = ...

local UI = ns.UI
local Constants = ns.Constants
local L = ns.L

local WIDTH = 420
local ROW_GAP = 6
local SECTION_GAP = 18

local function module(name)
    return ns:GetModule(name)
end

local function say(fmt, ...)
    ns.Logger:Print(fmt, ...)
end

--- The DJ's playlists, for the fight playlist: read afresh each time the
--- menu opens, as the player saves and deletes them.
local function fightPlaylistOptions()
    local options = { { value = 0, text = L.FIGHT_PLAYLIST_NONE } }
    for _, playlist in ipairs(module("Library"):GetPlaylists()) do
        options[#options + 1] = { value = playlist.id, text = playlist.name }
    end
    return options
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
    local scroll = UI.ScrollArea(page)
    scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -2, 0)
    local content = scroll.content
    content:SetWidth(600)
    page.scroll = scroll

    local controls = {}
    local previous
    local height = 8

    local function place(control, gap, rowHeight)
        gap = gap or ROW_GAP
        if previous then
            control:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -gap)
        else
            control:SetPoint("TOPLEFT", content, "TOPLEFT", 16, -8)
            gap = 0
        end
        previous = control
        height = height + gap + (rowHeight or 22)
        return control
    end

    -- Controls that show a setting and must be redrawn when it changes.
    local function track(control)
        controls[#controls + 1] = control
        return control
    end

    local function section(text)
        local header = UI.Section(content, text, WIDTH)
        place(header, previous and SECTION_GAP or 0, 18)
        -- Room for the line under the heading.
        previous = header
        height = height + 4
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
        return place(track(control), nil, 20)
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

    local function note(text, rowHeight)
        local label = UI.Label(content, "small", text or "", "textDim")
        label:SetSize(WIDTH, rowHeight or 14)
        label:SetWordWrap(true)
        label:SetJustifyV("TOP")
        return place(label, 2, rowHeight or 14)
    end

    local function seconds(key, most, zeroText, label, tip)
        local options = { { value = 0, text = zeroText } }
        for value = 1, most do
            options[#options + 1] = { value = value, text = string.format(L.SECONDS, value) }
        end
        return dropdown(label, options, key, tip)
    end

    -- Listening ---------------------------------------------------------------
    section(L.SET_HEADER_LISTENING)
    checkbox(L.SET_TUNED_IN, "tunedIn", L.SET_TUNED_IN_TIP)
    checkbox(L.SET_MINI_PLAYER, "miniPlayer", L.SET_MINI_PLAYER_TIP)
    checkbox(L.SET_SHOW_LISTENING, "showListening", L.SET_SHOW_LISTENING_TIP)
    checkbox(L.SET_CHAT_NOTICES, "chatNotices")
    checkbox(L.SET_PLAY_FIGHT_MUSIC, "playFightMusic", L.SET_PLAY_FIGHT_MUSIC_TIP)
    local minimap = UI.Checkbox(content, L.SET_MINIMAP, function()
        return not Settings:Get("minimapHide")
    end, function(value)
        Settings:Set("minimapHide", not value)
    end)
    place(track(minimap), nil, 20)
    dropdown(L.SET_PREFER_ROOM, {
        { value = "party", text = L.PREFER_PARTY },
        { value = "guild", text = L.PREFER_GUILD },
    }, "preferRoom", L.SET_PREFER_ROOM_TIP)

    -- When you DJ -------------------------------------------------------------
    section(L.SET_HEADER_DJ)
    seconds("leadTime", Constants.MAX_LEAD_TIME, L.LEAD_AT_ONCE, L.SET_LEAD_TIME, L.SET_LEAD_TIME_TIP)
    seconds("songGap", Constants.MAX_SONG_GAP, L.GAP_NONE, L.SET_SONG_GAP, L.SET_SONG_GAP_TIP)
    seconds("crossfade", Constants.MAX_CROSSFADE, L.CROSSFADE_OFF, L.SET_CROSSFADE, L.SET_CROSSFADE_TIP)
    page.fightMode = dropdown(L.SET_FIGHT_MODE, {
        { value = "off", text = L.FIGHT_OFF },
        { value = "boss", text = L.FIGHT_BOSS },
        { value = "combat", text = L.FIGHT_COMBAT },
    }, "fightMode", L.SET_FIGHT_MODE_TIP)
    page.fightPlaylist = dropdown(L.SET_FIGHT_PLAYLIST, fightPlaylistOptions, "fightPlaylist", L.SET_FIGHT_PLAYLIST_TIP)

    -- Guild -------------------------------------------------------------------
    section(L.SET_HEADER_GUILD)
    local decks = UI.Checkbox(content, L.SET_OPEN_DECKS, function()
        return module("Policy"):IsOpen()
    end, function(value)
        ns.SlashCommands.SetOpenDecks(value)
    end)
    decks:SetTip(L.SET_OPEN_DECKS, L.SET_OPEN_DECKS_TIP)
    place(track(decks), nil, 20)
    page.decks = decks
    page.decksHint = note("", 26)

    -- SoundCloud --------------------------------------------------------------
    section(L.SET_HEADER_SOUNDCLOUD)
    page.app = note("", 14)
    page.account = note("", 14)
    page.sign = UI.Button(content, L.SC_SIGN_IN, 96, 22, function()
        local Companion = module("Companion")
        if Companion:GetView().signedIn then
            Companion:SignOut()
            return
        end
        local asked, why = Companion:SignIn()
        if asked then
            say(L.SC_MSG_SIGNING_IN)
        elseif why == "unavailable" then
            say(L.SC_SIGNIN_UNAVAILABLE)
        end
    end)
    page.sign:SetTip(L.SC_SIGN_IN, L.SC_SIGN_IN_TIP)
    place(page.sign, 8)
    page.getApp = UI.Button(content, L.WELCOME_GET_APP, 150, 22, function()
        UI:ShowAppLink()
    end)
    page.getApp:SetStyle("primary")
    page.getApp:SetPoint("LEFT", page.sign, "RIGHT", 8, 0)
    page.getApp:SetTip(L.WELCOME_GET_APP, L.WELCOME_GET_APP_TIP)

    -- Tools -------------------------------------------------------------------
    section(L.SET_HEADER_TOOLS)
    local test = UI.Button(content, L.SET_SOUND_TEST, 120, 22, function()
        ns.SlashCommands.SoundTest()
    end)
    test:SetTip(L.SET_SOUND_TEST, L.SET_SOUND_TEST_TIP)
    place(test)
    local status = UI.Button(content, L.SET_STATUS, 120, 22, function()
        UI:ShowStatus()
    end)
    status:SetPoint("LEFT", test, "RIGHT", 8, 0)
    status:SetTip(L.SET_STATUS, L.SET_STATUS_TIP)
    local reset = UI.Button(content, L.SET_RESET_WINDOWS, 120, 22, function()
        UI:ResetWindows()
    end)
    reset:SetPoint("LEFT", status, "RIGHT", 8, 0)
    local guide = UI.Button(content, L.SET_GUIDE, 120, 22, function()
        UI:ShowWelcome()
    end)
    guide:SetPoint("LEFT", reset, "RIGHT", 8, 0)
    guide:SetTip(L.SET_GUIDE, L.SET_GUIDE_TIP)

    -- Advanced: folded away --------------------------------------------------
    section(L.SET_HEADER_ADVANCED)
    page.advancedToggle = UI.Button(content, L.SET_SHOW_ADVANCED, 180, 22, function()
        page.advancedShown = not page.advancedShown
        UI.RefreshSettings(page)
    end)
    page.advancedToggle:SetTip(L.SET_HEADER_ADVANCED, L.SET_ADVANCED_TIP)
    place(page.advancedToggle, 8)
    local folded = height
    local advanced = {}
    local first = #controls + 1
    dropdown(L.SET_CHANNEL, channelOptions(), "channel", L.SET_CHANNEL_TIP)
    note(L.SET_CHANNEL_HINT)
    advanced[#advanced + 1] = previous
    checkbox(L.SET_MUTE_GAME_MUSIC, "muteGameMusic", L.SET_MUTE_GAME_MUSIC_TIP)
    checkbox(L.SET_PLAY_IN_BACKGROUND, "playInBackground", L.SET_PLAY_IN_BACKGROUND_TIP)
    dropdown(L.SET_JOIN_POLICY, {
        { value = "jump", text = L.JOIN_JUMP },
        { value = "restart", text = L.JOIN_RESTART },
        { value = "wait", text = L.JOIN_WAIT },
    }, "joinPolicy", L.SET_JOIN_POLICY_TIP)
    for index = first, #controls do
        advanced[#advanced + 1] = controls[index]
    end
    page.advanced = advanced
    page.heights = { folded = folded + 16, open = height + 16 }

    page.controls = controls
    page.advancedShown = false
    return page
end

local APP_TEXT = {
    searching = "SC_APP_SEARCHING",
    helpers = "SC_APP_HELPERS",
    update = "SC_APP_UPDATE",
    client = "SC_APP_CLIENT",
}

function UI.RefreshSettings(page)
    for _, control in ipairs(page.controls) do
        control:Refresh()
    end
    for _, control in ipairs(page.advanced) do
        control:SetShown(page.advancedShown)
    end
    page.advancedToggle:SetLabel(page.advancedShown and L.SET_HIDE_ADVANCED or L.SET_SHOW_ADVANCED)
    page.scroll.content:SetHeight(page.advancedShown and page.heights.open or page.heights.folded)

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
end
