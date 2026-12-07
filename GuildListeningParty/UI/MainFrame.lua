-- Guild Listening Party: the main window.
--
-- Two pages. "Station" shows what is on air, the listener's tune in/out
-- button, the DJ booth (for those who may DJ) and the song list. "Settings"
-- holds the player's choices and, for guild leadership, the open decks
-- switch. A second small window shows the status report as copyable text.

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Events = ns.Events
local Constants = ns.Constants
local Util = ns.Util
local L = ns.L

local PROGRESS_KEY = "ui.progress"

local function module(name)
    return ns:GetModule(name)
end

-------------------------------------------------------------------------------
-- Station page: now playing
-------------------------------------------------------------------------------

local function buildNowPlaying(page)
    local box = UI.Box(page)
    box:SetPoint("TOPLEFT", page, "TOPLEFT", 2, 0)
    box:SetPoint("TOPRIGHT", page, "TOPRIGHT", -2, 0)
    box:SetHeight(104)

    box.status = UI.Label(box, "small", "", "textDim")
    box.status:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -8)
    box.status:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.status:SetWordWrap(false)

    box.title = UI.Label(box, "title", "")
    box.title:SetPoint("TOPLEFT", box.status, "BOTTOMLEFT", 0, -6)
    box.title:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.title:SetWordWrap(false)

    box.artist = UI.Label(box, "small", "", "textDim")
    box.artist:SetPoint("TOPLEFT", box.title, "BOTTOMLEFT", 0, -4)
    box.artist:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.artist:SetWordWrap(false)

    box.bar = UI.Bar(box, 8)
    box.bar.fallbackWidth = 380
    box.bar:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 10, 26)
    box.bar:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -10, 26)

    -- For the DJ the bar is also a control: a click jumps to that spot.
    -- The zone is taller than the bar, which would be hard to hit.
    box.seek = CreateFrame("Button", nil, box)
    box.seek:SetPoint("TOPLEFT", box.bar, "TOPLEFT", 0, 6)
    box.seek:SetPoint("BOTTOMRIGHT", box.bar, "BOTTOMRIGHT", 0, -6)
    box.seek:RegisterForClicks("LeftButtonUp")
    box.seek:SetScript("OnClick", function(self)
        local width = self:GetWidth()
        if not width or width <= 0 then
            width = box.bar.fallbackWidth
        end
        local left, scale = self:GetLeft(), self:GetEffectiveScale()
        local duration = self.duration
        if not left or not scale or scale <= 0 or not duration or duration <= 0 then
            return
        end
        local fraction = Util.Clamp((GetCursorPosition() / scale - left) / width, 0, 1)
        UI.ClickSound(true)
        ns.SlashCommands.Seek(fraction * duration)
    end)
    box.seek:SetScript("OnEnter", function(self)
        UI.ShowTooltip(self, L.SEEK_TIP_TITLE, L.SEEK_TIP)
    end)
    box.seek:SetScript("OnLeave", function()
        UI.HideTooltip()
    end)
    box.seek:Hide()

    box.time = UI.Label(box, "small", "", "textDim")
    box.time:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -10, 8)
    box.time:SetJustifyH("RIGHT")

    box.hint = UI.Label(box, "small", "", "textDim")
    box.hint:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 10, 8)
    box.hint:SetPoint("RIGHT", box.time, "LEFT", -8, 0)
    box.hint:SetWordWrap(false)
    return box
end

local function hintFor(view, booth)
    local status = view.status
    if status == "playing" then
        if view.behind then
            return L.HINT_BEHIND
        end
        return booth.canSeek and L.HINT_SEEK or ""
    elseif status == "refused" then
        return string.format(L.HINT_REFUSED, ns.Settings:Get("channel"))
    elseif status == "joining" then
        return string.format(L.HINT_JOINING, math.max(1, math.ceil(view.joinIn or 0)))
    elseif status == "waiting" then
        if view.nextIn then
            return string.format(L.HINT_WAITING_NEXT, Util.FormatDuration(math.ceil(view.nextIn)))
        end
        return L.HINT_WAITING
    elseif status == "missing" then
        return L.HINT_MISSING
    elseif status == "starting" then
        local wait = math.max(1, math.ceil(view.startsIn or 0))
        if view.startsAt then
            return string.format(L.HINT_STARTING_AT, Util.FormatDuration(view.startsAt), wait)
        end
        return string.format(L.HINT_STARTING, wait)
    elseif status == "tunedout" then
        return L.HINT_TUNED_OUT
    elseif status == "idle" then
        return L.HINT_IDLE
    end
    return L.HINT_OFF_AIR
end

local function refreshNowPlaying(box, view, booth)
    if view.onAir then
        if view.lost then
            box.status:SetText(string.format(L.NOW_SIGNAL_LOST, view.djName))
            box.status:SetTextColor(Theme.Color("red"))
        else
            local text
            if view.room == "party" then
                text = view.mine and L.NOW_ON_AIR_YOU_PARTY or string.format(L.NOW_ON_AIR_PARTY, view.djName)
            else
                text = view.mine and L.NOW_ON_AIR_YOU or string.format(L.NOW_ON_AIR, view.djName)
            end
            box.status:SetText(text)
            box.status:SetTextColor(Theme.Color("accent"))
        end
    else
        box.status:SetText(L.STATUS_OFF_AIR)
        box.status:SetTextColor(Theme.Color("textDim"))
    end

    local title, artist = L.NOW_SILENCE, ""
    if view.trackId then
        title = view.track and view.track.title or L.NOW_UNKNOWN_SONG
        artist = view.track and view.track.artist or ""
    elseif view.onAir then
        title = L.NOW_NOTHING
    elseif view.lastEnded then
        if view.lastEnded.mine then
            artist = L.NOW_ENDED_YOU
        elseif view.lastEnded.reason == "lost" then
            artist = string.format(L.NOW_ENDED_LOST, view.lastEnded.name)
        else
            artist = string.format(L.NOW_ENDED, view.lastEnded.name)
        end
    end
    box.title:SetText(title)
    box.title:SetTextColor(Theme.Color(view.status == "playing" and "text" or "textDim"))
    box.artist:SetText(artist)

    if view.elapsed and view.duration and view.duration > 0 then
        local elapsed = Util.Clamp(view.elapsed, 0, view.duration)
        box.bar:SetProgress(elapsed / view.duration, view.status == "playing" and "accent" or "accentDim")
        box.time:SetText(Util.FormatDuration(elapsed) .. " / " .. Util.FormatDuration(view.duration))
    else
        box.bar:SetProgress(0)
        box.time:SetText("")
    end
    box.hint:SetText(hintFor(view, booth))
    box.seek.duration = view.duration
    box.seek:SetShown(booth.canSeek and view.duration ~= nil)
end

-------------------------------------------------------------------------------
-- Station page: DJ booth
-------------------------------------------------------------------------------

local function autoplayOptions()
    return {
        { value = "order", text = L.AUTOPLAY_ORDER },
        { value = "shuffle", text = L.AUTOPLAY_SHUFFLE },
        { value = "off", text = L.AUTOPLAY_OFF },
    }
end

local function roomOptions()
    return {
        { value = "guild", text = L.ROOM_GUILD },
        { value = "party", text = L.ROOM_PARTY },
    }
end

local BOOTH_HEIGHT = 140
local BOOTH_ROW = 28 -- one more row of controls

--- "All songs", then every playlist the song list has.
local function playlistOptions()
    local options = { { value = 0, text = L.PLAYLIST_ALL } }
    for _, playlist in ipairs(module("Library"):GetPlaylists()) do
        options[#options + 1] = { value = playlist.id, text = playlist.name }
    end
    return options
end

local function buildBooth(page, anchor)
    local box = UI.Box(page)
    box:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
    box:SetPoint("RIGHT", page, "RIGHT", -2, 0)
    box:SetHeight(BOOTH_HEIGHT)

    box.header = UI.Label(box, "header", L.BOOTH_TITLE, "gold")
    box.header:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -8)

    box.hint = UI.Label(box, "small", "", "textDim")
    box.hint:SetPoint("TOPLEFT", box.header, "BOTTOMLEFT", 0, -8)
    box.hint:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.hint:SetWordWrap(true)
    box.hint:SetJustifyV("TOP")

    box.air = UI.Button(box, "", 112, 22, function()
        ns.SlashCommands.ToggleAir()
    end)
    box.air:SetPoint("TOPLEFT", box.header, "BOTTOMLEFT", 0, -6)

    box.stop = UI.Button(box, L.BOOTH_STOP, 96, 22, function()
        ns.SlashCommands.BoothResult(module("Booth"):Stop())
    end)
    box.stop:SetPoint("LEFT", box.air, "RIGHT", 6, 0)
    box.stop:SetTip(L.BOOTH_STOP, L.BOOTH_STOP_TIP)

    box.skip = UI.Button(box, L.BOOTH_SKIP, 96, 22, function()
        ns.SlashCommands.BoothResult(module("Booth"):Skip())
    end)
    box.skip:SetPoint("LEFT", box.stop, "RIGHT", 6, 0)
    box.skip:SetTip(L.BOOTH_SKIP, L.BOOTH_SKIP_TIP)

    -- Shown only to somebody who could play for either: their guild or the
    -- party they are in (see refreshBooth).
    box.room = UI.Cycle(box, L.BOOTH_ROOM, roomOptions(), function()
        return module("Booth"):GetRoom()
    end, function(value)
        ns.Settings:Set("djRoom", value)
    end, 270, 130)
    box.room:SetPoint("TOPLEFT", box.air, "BOTTOMLEFT", 0, -6)
    box.room:SetTip(L.BOOTH_ROOM, L.BOOTH_ROOM_TIP)
    box.room:Hide()
    box.roomShown = false

    box.playlist = UI.Cycle(box, L.BOOTH_PLAYLIST, playlistOptions(), function()
        local playlist = module("Library"):GetPlaylist(ns.Settings:Get("playlist"))
        return playlist and playlist.id or 0
    end, function(value)
        ns.Settings:Set("playlist", value)
    end, 270, 130)
    box.playlist:SetPoint("TOPLEFT", box.air, "BOTTOMLEFT", 0, -6)
    box.playlist:SetTip(L.BOOTH_PLAYLIST, L.BOOTH_PLAYLIST_TIP)

    box.autoplay = UI.Cycle(box, L.BOOTH_AUTOPLAY, autoplayOptions(), function()
        return ns.Settings:Get("autoplay")
    end, function(value)
        ns.Settings:Set("autoplay", value)
    end, 270, 130)
    box.autoplay:SetPoint("TOPLEFT", box.playlist, "BOTTOMLEFT", 0, -6)
    box.autoplay:SetTip(L.BOOTH_AUTOPLAY, L.BOOTH_AUTOPLAY_TIP)

    box.clear = UI.Button(box, L.BOOTH_CLEAR_QUEUE, 96, 20, function()
        module("Booth"):ClearQueue()
    end)
    box.clear:SetPoint("LEFT", box.autoplay, "RIGHT", 8, 0)

    box.next = UI.Label(box, "small", "", "textDim")
    box.next:SetPoint("TOPLEFT", box.autoplay, "BOTTOMLEFT", 0, -6)
    box.next:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.next:SetWordWrap(false)
    return box
end

local function refreshBooth(box, booth)
    local shown = booth.canDJ or booth.onAir
    -- The "Play for" row comes and goes with the choice it offers.
    local pickRoom = shown and booth.rooms.guild and booth.rooms.party or false
    if box.roomShown ~= pickRoom then
        box.roomShown = pickRoom
        box.room:SetShown(pickRoom)
        box.playlist:ClearAllPoints()
        box.playlist:SetPoint("TOPLEFT", pickRoom and box.room or box.air, "BOTTOMLEFT", 0, -6)
        box:SetHeight(BOOTH_HEIGHT + (pickRoom and BOOTH_ROW or 0))
    end
    box.air:SetShown(shown)
    box.stop:SetShown(shown)
    box.skip:SetShown(shown)
    box.playlist:SetShown(shown)
    box.autoplay:SetShown(shown)
    box.next:SetShown(shown)
    box.hint:SetShown(not shown)
    if not shown then
        box.clear:Hide()
        box.hint:SetText(booth.reason == "noguild" and L.BOOTH_HINT_NOWHERE or L.BOOTH_HINT_NO_RANK)
        return
    end
    if pickRoom then
        box.room:Refresh()
        -- A set stays with the room it began in.
        box.room.button:SetUsable(not booth.onAir and not booth.checking)
    end

    if booth.onAir then
        box.air:SetLabel(L.BOOTH_GO_OFF_AIR)
    elseif booth.checking then
        box.air:SetLabel(L.BOOTH_CHECKING)
    else
        box.air:SetLabel(L.BOOTH_GO_ON_AIR)
    end
    box.air:SetActive(booth.onAir)
    box.air:SetUsable(not booth.checking)
    box.stop:SetUsable(booth.onAir and booth.trackId ~= 0)
    box.skip:SetUsable(booth.onAir)
    box.playlist:Refresh()
    box.autoplay:Refresh()
    box.clear:SetShown(booth.onAir and #booth.queue > 0)

    local text
    if not booth.onAir then
        if booth.room == "party" then
            text = L.BOOTH_NEXT_OFF_AIR_PARTY
        else
            text = booth.tier == 1 and L.BOOTH_NEXT_OPEN_DECKS or L.BOOTH_NEXT_OFF_AIR
        end
    elseif booth.next then
        text = string.format(L.BOOTH_UP_NEXT, booth.next.title)
    else
        text = L.BOOTH_UP_NEXT_NONE
    end
    if booth.onAir and #booth.queue > 0 then
        text = text .. "  " .. string.format(L.BOOTH_QUEUED, #booth.queue)
    end
    box.next:SetText(text)
end

-------------------------------------------------------------------------------
-- Station page: song list
-------------------------------------------------------------------------------

local function createRow(list)
    local row = CreateFrame("Button", nil, list)
    row.fill = UI.Fill(row, "BACKGROUND", "panelHover", 0)
    row:RegisterForClicks("LeftButtonUp")

    row.index = UI.Label(row, "small", "", "textDim")
    row.index:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.index:SetWidth(24)
    row.index:SetJustifyH("RIGHT")

    row.add = UI.Button(row, "+", 18, 16, function()
        local track = row.item
        if track and ns.SlashCommands.BoothResult(module("Booth"):Enqueue(track.id)) then
            ns.Logger:Print(L.CMD_MSG_QUEUED, track.title)
        end
    end)
    row.add:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.add:SetTip(L.LIBRARY_QUEUE_TIP)

    row.duration = UI.Label(row, "small", "", "textDim")
    row.duration:SetPoint("RIGHT", row.add, "LEFT", -6, 0)
    row.duration:SetJustifyH("RIGHT")

    row.title = UI.Label(row, "small", "")
    row.title:SetPoint("LEFT", row.index, "RIGHT", 6, 0)
    row.title:SetPoint("RIGHT", row.duration, "LEFT", -6, 0)
    row.title:SetWordWrap(false)

    row:SetScript("OnClick", function(self)
        local track = self.item
        if track then
            ns.SlashCommands.BoothResult(module("Booth"):Play(track.id))
        end
    end)
    row:SetScript("OnEnter", function(self)
        local r, g, b = Theme.Color("panelHover")
        self.fill:SetColorTexture(r, g, b, 0.7)
        local track = self.item
        if track then
            local lines = {}
            if track.artist ~= "" then
                lines[#lines + 1] = track.artist
            end
            lines[#lines + 1] = module("Booth"):IsOnAir() and L.LIBRARY_ROW_TIP_DJ or L.LIBRARY_ROW_TIP
            UI.ShowTooltip(self, track.title, lines)
        end
    end)
    row:SetScript("OnLeave", function(self)
        local r, g, b = Theme.Color("panelHover")
        self.fill:SetColorTexture(r, g, b, 0)
        UI.HideTooltip()
    end)
    return row
end

local function updateRow(row, track, index)
    row.item = track
    row.index:SetText(index .. ".")
    local text = track.title
    if track.artist ~= "" then
        text = text .. "  " .. Theme.Colorize(track.artist, "textDim")
    end
    row.title:SetText(text)
    row.duration:SetText(Util.FormatDuration(track.duration))
    row.add:SetShown(module("Booth"):IsOnAir())
    local view = UI.lastView
    local current = view and view.trackId == track.id and view.status ~= "offair"
    row.title:SetTextColor(Theme.Color(current and "accent" or "text"))
end

-------------------------------------------------------------------------------
-- Settings page
-------------------------------------------------------------------------------

local function channelOptions()
    local options = {}
    for _, entry in ipairs(Constants.CHANNELS) do
        options[#options + 1] = { value = entry.value, text = L["CHANNEL_" .. entry.value:upper()] }
    end
    return options
end

local function buildSettings(page)
    local Settings = ns.Settings
    local controls = {}
    local previous

    local function place(control, gap)
        if previous then
            control:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -(gap or 8))
        else
            control:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -8)
        end
        previous = control
        return control
    end

    -- Controls that show a setting and must be redrawn when it changes.
    local function track(control)
        controls[#controls + 1] = control
        return control
    end

    local function checkbox(text, key, tip)
        local control = UI.Checkbox(page, text, function()
            return Settings:Get(key)
        end, function(value)
            Settings:Set(key, value)
        end)
        if tip then
            control:SetTip(text, tip)
        end
        return place(track(control))
    end

    local header = UI.Label(page, "header", L.SET_HEADER_LISTENING, "gold")
    header:SetSize(340, 16)
    place(header)

    checkbox(L.SET_TUNED_IN, "tunedIn", L.SET_TUNED_IN_TIP)
    checkbox(L.SET_SHOW_LISTENING, "showListening", L.SET_SHOW_LISTENING_TIP)

    local channel = UI.Cycle(page, L.SET_CHANNEL, channelOptions(), function()
        return Settings:Get("channel")
    end, function(value)
        Settings:Set("channel", value)
    end, 360, 150)
    channel:SetTip(L.SET_CHANNEL, L.SET_CHANNEL_TIP)
    place(track(channel))

    local channelHint = UI.Label(page, "small", L.SET_CHANNEL_HINT, "textDim")
    channelHint:SetSize(370, 14)
    channelHint:SetWordWrap(true)
    channelHint:SetJustifyV("TOP")
    place(channelHint, 4)

    checkbox(L.SET_MUTE_GAME_MUSIC, "muteGameMusic", L.SET_MUTE_GAME_MUSIC_TIP)
    checkbox(L.SET_PLAY_IN_BACKGROUND, "playInBackground", L.SET_PLAY_IN_BACKGROUND_TIP)

    local join = UI.Cycle(page, L.SET_JOIN_POLICY, {
        { value = "jump", text = L.JOIN_JUMP },
        { value = "restart", text = L.JOIN_RESTART },
        { value = "wait", text = L.JOIN_WAIT },
    }, function()
        return Settings:Get("joinPolicy")
    end, function(value)
        Settings:Set("joinPolicy", value)
    end, 360, 150)
    join:SetTip(L.SET_JOIN_POLICY, L.SET_JOIN_POLICY_TIP)
    place(track(join))

    local prefer = UI.Cycle(page, L.SET_PREFER_ROOM, {
        { value = "party", text = L.PREFER_PARTY },
        { value = "guild", text = L.PREFER_GUILD },
    }, function()
        return Settings:Get("preferRoom")
    end, function(value)
        Settings:Set("preferRoom", value)
    end, 360, 150)
    prefer:SetTip(L.SET_PREFER_ROOM, L.SET_PREFER_ROOM_TIP)
    place(track(prefer))

    checkbox(L.SET_CHAT_NOTICES, "chatNotices")

    local minimap = UI.Checkbox(page, L.SET_MINIMAP, function()
        return not Settings:Get("minimapHide")
    end, function(value)
        Settings:Set("minimapHide", not value)
    end)
    place(track(minimap))

    local djHeader = UI.Label(page, "header", L.SET_HEADER_DJ, "gold")
    djHeader:SetSize(340, 16)
    place(djHeader, 16)

    local function seconds(key, most, zeroText, label, tip)
        local options = { { value = 0, text = zeroText } }
        for value = 1, most do
            options[#options + 1] = { value = value, text = string.format(L.SECONDS, value) }
        end
        local control = UI.Cycle(page, label, options, function()
            return Settings:Get(key)
        end, function(value)
            Settings:Set(key, value)
        end, 360, 150)
        control:SetTip(label, tip)
        return place(track(control))
    end
    seconds("leadTime", Constants.MAX_LEAD_TIME, L.LEAD_AT_ONCE, L.SET_LEAD_TIME, L.SET_LEAD_TIME_TIP)
    seconds("songGap", Constants.MAX_SONG_GAP, L.GAP_NONE, L.SET_SONG_GAP, L.SET_SONG_GAP_TIP)

    local guildHeader = UI.Label(page, "header", L.SET_HEADER_GUILD, "gold")
    guildHeader:SetSize(340, 16)
    place(guildHeader, 16)

    local decks = UI.Checkbox(page, L.SET_OPEN_DECKS, function()
        return module("Policy"):IsOpen()
    end, function(value)
        ns.SlashCommands.SetOpenDecks(value)
    end)
    decks:SetTip(L.SET_OPEN_DECKS, L.SET_OPEN_DECKS_TIP)
    place(track(decks))
    page.decks = decks

    local decksHint = UI.Label(page, "small", "", "textDim")
    decksHint:SetSize(370, 26)
    decksHint:SetWordWrap(true)
    decksHint:SetJustifyV("TOP")
    place(decksHint, 4)
    page.decksHint = decksHint

    local toolsHeader = UI.Label(page, "header", L.SET_HEADER_TOOLS, "gold")
    toolsHeader:SetSize(340, 16)
    place(toolsHeader, 16)

    local test = UI.Button(page, L.SET_SOUND_TEST, 120, 22, function()
        ns.SlashCommands.SoundTest()
    end)
    test:SetTip(L.SET_SOUND_TEST, L.SET_SOUND_TEST_TIP)
    place(test)

    local status = UI.Button(page, L.SET_STATUS, 120, 22, function()
        UI:ShowStatus()
    end)
    status:SetPoint("LEFT", test, "RIGHT", 8, 0)
    status:SetTip(L.SET_STATUS, L.SET_STATUS_TIP)

    local reset = UI.Button(page, L.SET_RESET_WINDOWS, 120, 22, function()
        UI:ResetWindows()
    end)
    reset:SetPoint("LEFT", status, "RIGHT", 8, 0)

    page.controls = controls
    return page
end

local function refreshSettings(page)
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
end

-------------------------------------------------------------------------------
-- Listeners page: who is on air and who is listening
-------------------------------------------------------------------------------

local function createListenerRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.name = UI.Label(row, "small", "")
    row.name:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.name:SetWordWrap(false)
    return row
end

local function updateListenerRow(row, listener)
    row.name:SetText(listener.me and string.format(L.WHO_YOU, listener.name) or listener.name)
    row.name:SetTextColor(Theme.Color(listener.me and "gold" or "text"))
end

local function buildListeners(page)
    page.djHeader = UI.Label(page, "header", L.LISTENERS_DJ_HEADER, "gold")
    page.djHeader:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -8)

    page.dj = UI.Label(page, "title", "")
    page.dj:SetPoint("TOPLEFT", page.djHeader, "BOTTOMLEFT", 0, -6)
    page.dj:SetPoint("RIGHT", page, "RIGHT", -12, 0)
    page.dj:SetWordWrap(false)

    page.listHeader = UI.Label(page, "header", "", "gold")
    page.listHeader:SetPoint("TOPLEFT", page.dj, "BOTTOMLEFT", 0, -16)

    page.empty = UI.Label(page, "small", "", "textDim")
    page.empty:SetPoint("TOPLEFT", page.listHeader, "BOTTOMLEFT", 0, -8)
    page.empty:SetPoint("RIGHT", page, "RIGHT", -12, 0)
    page.empty:SetWordWrap(true)

    page.hint = UI.Label(page, "small", "", "textDim")
    page.hint:SetSize(380, 40)
    page.hint:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 12, 4)
    page.hint:SetWordWrap(true)
    page.hint:SetJustifyV("TOP")

    page.list = UI.List(page, 20, createListenerRow, updateListenerRow)
    page.list.fallbackHeight = 360
    page.list:SetPoint("TOPLEFT", page.listHeader, "BOTTOMLEFT", -2, -6)
    page.list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -2, 50)
    return page
end

local function refreshListeners(page, view)
    if view.onAir then
        page.dj:SetText(view.mine and string.format(L.WHO_YOU, view.djName) or view.djName)
        page.dj:SetTextColor(Theme.Color("text"))
    else
        page.dj:SetText(L.NOW_SILENCE)
        page.dj:SetTextColor(Theme.Color("textDim"))
    end
    page.listHeader:SetText(string.format(L.LISTENERS_HEADER, #view.listeners))
    page.list:SetItems(view.listeners)
    if not view.onAir then
        page.empty:SetText(L.LISTENERS_EMPTY_OFF_AIR)
    elseif #view.listeners == 0 then
        page.empty:SetText(L.LISTENERS_EMPTY)
    else
        page.empty:SetText("")
    end
    page.hint:SetText(view.hidden and L.LISTENERS_HINT_HIDDEN or L.LISTENERS_HINT)
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------

local function build()
    local window = UI.Window("GuildListeningPartyWindow", {
        title = L.ADDON_TITLE,
        width = 420,
        height = 650,
        point = { "CENTER", 0, 40 },
        escClose = true,
    })
    local content = window.content

    window.tabs = {}
    local previous
    for _, name in ipairs({ "station", "listeners", "settings" }) do
        local tab = UI.Button(content, L["TAB_" .. name:upper()], 92, 20, function()
            UI:ShowPage(name)
        end)
        if previous then
            tab:SetPoint("LEFT", previous, "RIGHT", 4, 0)
        else
            tab:SetPoint("TOPLEFT", content, "TOPLEFT", 2, 0)
        end
        window.tabs[name] = tab
        previous = tab
    end

    window.version = UI.Label(content, "dim", "v" .. ns.Compat.GetAddOnVersion())
    window.version:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, -4)
    window.version:SetJustifyH("RIGHT")

    window.pages = {}
    for _, name in ipairs({ "station", "listeners", "settings" }) do
        local page = CreateFrame("Frame", nil, content)
        page:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -28)
        page:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, 0)
        page:Hide()
        window.pages[name] = page
    end

    local station = window.pages.station
    station.now = buildNowPlaying(station)

    station.tune = UI.Button(station, "", 112, 22, function()
        local Station = module("Station")
        if Station:IsTunedIn() then
            Station:TuneOut()
        else
            Station:TuneIn()
        end
    end)
    station.tune:SetPoint("TOPLEFT", station.now, "BOTTOMLEFT", 0, -8)
    station.tuneHint = UI.Label(station, "small", "", "textDim")
    station.tuneHint:SetPoint("LEFT", station.tune, "RIGHT", 8, 0)
    station.tuneHint:SetPoint("RIGHT", station, "RIGHT", -4, 0)
    station.tuneHint:SetWordWrap(false)

    station.booth = buildBooth(station, station.tune)

    station.listHeader = UI.Label(station, "header", "", "gold")
    station.listHeader:SetPoint("TOPLEFT", station.booth, "BOTTOMLEFT", 2, -10)
    station.listHint = UI.Label(station, "small", "", "textDim")
    station.listHint:SetPoint("LEFT", station.listHeader, "RIGHT", 8, 0)
    station.listHint:SetPoint("RIGHT", station, "RIGHT", -4, 0)
    station.listHint:SetWordWrap(false)

    station.list = UI.List(station, 20, createRow, updateRow)
    station.list.fallbackHeight = 200
    station.list:SetPoint("TOPLEFT", station.listHeader, "BOTTOMLEFT", -2, -6)
    station.list:SetPoint("BOTTOMRIGHT", station, "BOTTOMRIGHT", -2, 2)

    buildListeners(window.pages.listeners)
    buildSettings(window.pages.settings)

    function window:Refresh()
        UI:Refresh()
    end
    window:SetScript("OnShow", function()
        module("Scheduler"):StartTicker(PROGRESS_KEY, 0.5, function()
            UI:RefreshProgress()
        end)
        UI:Refresh()
    end)
    window:SetScript("OnHide", function()
        module("Scheduler"):StopTicker(PROGRESS_KEY)
    end)

    UI.window = window
    UI.page = "station"
    return window
end

function UI:GetWindow()
    return self.window or build()
end

--- Redraws the page that is showing.
function UI:Refresh()
    local window = self.window
    if not window or not window:IsVisible() then
        return
    end
    for name, tab in pairs(window.tabs) do
        tab:SetActive(name == self.page)
        window.pages[name]:SetShown(name == self.page)
    end
    local newest = module("Updates"):GetNewest()
    local version = "v" .. ns.Compat.GetAddOnVersion()
    if newest then
        version = Theme.Colorize(string.format(L.UPDATE_LABEL, newest), "gold")
    end
    window.version:SetText(version)

    -- The tab says how many are listening, whichever page is showing.
    local audience = module("Audience"):GetView()
    window.tabs.listeners:SetLabel(
        audience.onAir and string.format(L.TAB_LISTENERS_COUNT, #audience.listeners) or L.TAB_LISTENERS
    )

    if self.page == "settings" then
        refreshSettings(window.pages.settings)
        return
    end
    if self.page == "listeners" then
        refreshListeners(window.pages.listeners, audience)
        return
    end
    local page = window.pages.station
    local view = module("Station"):GetView()
    local booth = module("Booth"):GetView()
    self.lastView = view
    refreshNowPlaying(page.now, view, booth)
    page.tune:SetLabel(view.tunedIn and L.TUNE_OUT or L.TUNE_IN)
    page.tune:SetActive(view.tunedIn)
    if view.elsewhere then
        -- The other room has a set too; say so where the eye already is.
        local also = view.elsewhere.room == "party" and L.NOW_ELSEWHERE_PARTY or L.NOW_ELSEWHERE_GUILD
        page.tuneHint:SetText(string.format(also, view.elsewhere.djName))
    else
        page.tuneHint:SetText(view.tunedIn and L.TUNE_HINT_IN or L.TUNE_HINT_OUT)
    end
    refreshBooth(page.booth, booth)
    local Library = module("Library")
    -- The list shows what the booth plays from: a playlist, or every song.
    -- Someone who cannot DJ has no way to pick one, and sees every song.
    local playlist = (booth.canDJ or booth.onAir) and booth.playlist or nil
    local songs = Library:ListFor(playlist and playlist.id or 0)
    if playlist then
        page.listHeader:SetText(string.format(L.LIBRARY_TITLE_PLAYLIST, playlist.name, #songs))
    else
        page.listHeader:SetText(string.format(L.LIBRARY_TITLE, #songs))
    end
    if Library:Count() == 0 then
        page.listHint:SetText(L.LIBRARY_EMPTY)
    else
        page.listHint:SetText(booth.onAir and L.LIBRARY_HINT_DJ or "")
    end
    page.list:SetItems(songs)
end

--- Twice a second while the window is open: the clock, the bar, the hint.
function UI:RefreshProgress()
    local window = self.window
    if not window or not window:IsVisible() or self.page ~= "station" then
        return
    end
    local view = module("Station"):GetView()
    self.lastView = view
    refreshNowPlaying(window.pages.station.now, view, module("Booth"):GetView())
end

function UI:ShowPage(name)
    local window = self:GetWindow()
    if window.pages[name] then
        self.page = name
    end
    window:Show()
    self:Refresh()
end

function UI:Toggle()
    local window = self:GetWindow()
    if window:IsShown() then
        window:Hide()
    else
        window:Show()
        self:Refresh()
    end
end

-------------------------------------------------------------------------------
-- Status window: a copyable summary
-------------------------------------------------------------------------------

function UI:ShowStatus()
    local window = self.statusWindow
    if not window then
        window = UI.Window("GuildListeningPartyStatusWindow", {
            title = L.STATUS_TITLE,
            width = 580,
            height = 440,
            point = { "CENTER", 0, 0 },
            strata = "DIALOG",
            escClose = true,
        })
        window.hint = UI.Label(window.content, "dim", L.STATUS_HINT)
        window.hint:SetPoint("BOTTOMLEFT", window.content, "BOTTOMLEFT", 6, 2)
        window.hint:SetPoint("RIGHT", window.content, "RIGHT", -6, 0)

        local scroll = CreateFrame("ScrollFrame", nil, window.content)
        scroll:SetPoint("TOPLEFT", window.content, "TOPLEFT", 6, -4)
        scroll:SetPoint("BOTTOMRIGHT", window.content, "BOTTOMRIGHT", -6, 20)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(frame, delta)
            local range = frame:GetVerticalScrollRange() or 0
            local current = frame:GetVerticalScroll() or 0
            frame:SetVerticalScroll(Util.Clamp(current - delta * 40, 0, math.max(0, range)))
        end)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject(_G[Theme.fonts.small])
        edit:SetWidth(540)
        edit:SetScript("OnEscapePressed", function(box)
            box:ClearFocus()
        end)
        scroll:SetScrollChild(edit)
        window.edit = edit
        self.statusWindow = window
    end
    window.edit:SetText(ns.Diagnostics:BuildText())
    window.edit:SetCursorPosition(0)
    window:Show()
end

-------------------------------------------------------------------------------
-- Keeping the window current
-------------------------------------------------------------------------------

local function refreshSoon()
    if UI.window then
        UI.RefreshSoon("main", UI.window)
    end
end

for _, event in ipairs({
    "STATION_CHANGED",
    "BOOTH_CHANGED",
    "POLICY_CHANGED",
    "AUDIENCE_CHANGED",
    "SETTINGS_CHANGED",
    "ROSTER_UPDATED",
    "GUILD_CHANGED",
    "GROUP_CHANGED",
    "UPDATE_AVAILABLE",
}) do
    Events:Subscribe(event, refreshSoon, UI)
end
