-- Guild Listening Party: the Now Playing page of the main window.
--
-- Top: what is on air, how far it has got, and the listener's own controls
-- (tune in or out, SoundCloud volume). Below, side by side: the DJ booth,
-- shown only to somebody who may DJ, and what comes next (for the DJ, the
-- song requests to answer and the queue, which they can reorder).

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Util = ns.Util
local L = ns.L

-- The SoundCloud volume: a slider from 0 to 100, five a notch of the mouse wheel.
local VOLUME_WIDTH = 90
local VOLUME_WHEEL_STEP = 5
local BOOTH_WIDTH = 290
-- The cover tile beside the song, and the space around the page.
local COVER = 112
local PAD = 16

local function module(name)
    return ns:GetModule(name)
end

-------------------------------------------------------------------------------
-- What is on air
-------------------------------------------------------------------------------

local function buildCard(page)
    local card = CreateFrame("Frame", nil, page)
    card:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -14)
    card:SetPoint("TOPRIGHT", page, "TOPRIGHT", -PAD, -14)
    card:SetHeight(COVER)

    card.cover = UI.Cover(card, COVER)
    card.cover:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)

    -- Which station, and whose: a square marker and a line in the accent
    -- while somebody is on air.
    card.dot = card:CreateTexture(nil, "ARTWORK")
    card.dot:SetSize(6, 6)
    card.dot:SetPoint("TOPLEFT", card.cover, "TOPRIGHT", PAD, -4)
    card.status = UI.Label(card, "button", "", "textDim")
    card.status:SetPoint("LEFT", card.dot, "RIGHT", 7, 0)
    card.status:SetPoint("RIGHT", card, "RIGHT", -110, 0)
    card.status:SetWordWrap(false)

    -- A SoundCloud track links to its page there: the uploader gets the
    -- credit, and the listener a way to like it or follow them.
    card.open = UI.Button(card, L.NOW_OPEN, 112, 20, function()
        local view = UI.lastView
        if view and view.remote then
            module("Companion"):Open(view.trackId)
        end
    end)
    card.open:SetStyle("ghost"):SetGlyph("external", 11)
    card.open:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, 3)
    card.open:SetTip(L.NOW_OPEN, L.NOW_OPEN_TIP)
    card.open:Hide()
    card.getApp = UI.Button(card, L.WELCOME_GET_APP, 120, 20, function()
        UI:ShowAppLink()
    end)
    card.getApp:SetStyle("primary")
    card.getApp:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, 3)
    card.getApp:SetTip(L.WELCOME_GET_APP, L.WELCOME_GET_APP_TIP)
    card.getApp:Hide()

    card.title = UI.Label(card, "display", "")
    card.title:SetPoint("TOPLEFT", card.dot, "BOTTOMLEFT", 0, -9)
    card.title:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    card.title:SetWordWrap(false)

    card.artist = UI.Label(card, "body", "", "textDim")
    card.artist:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -4)
    card.artist:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    card.artist:SetWordWrap(false)

    card.bar = UI.Bar(card, 3)
    card.bar.fallbackWidth = 470
    card.bar:SetPoint("TOPLEFT", card.cover, "TOPRIGHT", PAD, -64)
    card.bar:SetPoint("RIGHT", card, "RIGHT", 0, 0)

    -- For the DJ the bar is also a control: a click jumps to that spot.
    -- The zone is taller than the bar, which would be hard to hit.
    card.seek = CreateFrame("Button", nil, card)
    card.seek:SetPoint("TOPLEFT", card.bar, "TOPLEFT", 0, 6)
    card.seek:SetPoint("BOTTOMRIGHT", card.bar, "BOTTOMRIGHT", 0, -6)
    card.seek:RegisterForClicks("LeftButtonUp")
    card.seek:SetScript("OnClick", function(self)
        local width = self:GetWidth()
        if not width or width <= 0 then
            width = card.bar.fallbackWidth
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
    card.seek:SetScript("OnEnter", function(self)
        UI.ShowTooltip(self, L.SEEK_TIP_TITLE, self.remote and L.SEEK_TIP_REMOTE or L.SEEK_TIP)
    end)
    card.seek:SetScript("OnLeave", function()
        UI.HideTooltip()
    end)
    card.seek:Hide()

    card.time = UI.Label(card, "small", "", "textFaint")
    card.time:SetPoint("TOPRIGHT", card.bar, "BOTTOMRIGHT", 0, -6)
    card.time:SetJustifyH("RIGHT")

    card.hint = UI.Label(card, "small", "", "textFaint")
    card.hint:SetPoint("TOPLEFT", card.bar, "BOTTOMLEFT", 0, -6)
    card.hint:SetPoint("RIGHT", card.time, "LEFT", -8, 0)
    card.hint:SetWordWrap(false)
    return card
end

--- The line under the bar: why the player hears what they hear, or nothing.
function UI.HintFor(view, booth)
    local status = view.status
    if status == "playing" then
        if view.behind then
            return L.HINT_BEHIND
        end
        return booth.canSeek and L.HINT_SEEK or ""
    elseif status == "refused" then
        if view.note == "nocompanion" then
            return L.HINT_NO_COMPANION
        elseif view.note == "unavailable" then
            return L.HINT_UNAVAILABLE
        end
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

--- Which station is heard, and who is on air, in a few words.
function UI.OnAirText(view)
    if not view.onAir then
        return view.choosing and L.NOW_CHOOSING or L.STATUS_OFF_AIR
    end
    if view.fight then
        -- The player is in a fight: the station's fight music plays.
        return string.format(L.NOW_FIGHT, view.stationName)
    end
    if view.lost then
        return string.format(L.NOW_SIGNAL_LOST, view.djName)
    end
    if view.room == "party" then
        if view.mine then
            return string.format(L.NOW_ON_AIR_YOU_PARTY, view.stationName)
        end
        return string.format(L.NOW_ON_AIR_PARTY, view.stationName, view.djName)
    end
    if view.room == "global" then
        if view.mine then
            return string.format(L.NOW_ON_AIR_YOU_GLOBAL, view.stationName)
        end
        return string.format(L.NOW_ON_AIR_GLOBAL, view.stationName, view.djName)
    end
    if view.mine then
        return string.format(L.NOW_ON_AIR_YOU, view.stationName)
    end
    return string.format(L.NOW_ON_AIR, view.stationName, view.djName)
end

--- The song's title and artist lines.
function UI.SongText(view)
    if view.trackId then
        return view.track and view.track.title or L.NOW_UNKNOWN_SONG, view.track and view.track.artist or ""
    end
    if view.onAir then
        return L.NOW_NOTHING, ""
    end
    local ended = view.lastEnded
    if ended then
        if ended.mine then
            return L.NOW_SILENCE, L.NOW_ENDED_YOU
        elseif ended.reason == "lost" then
            return L.NOW_SILENCE, string.format(L.NOW_ENDED_LOST, ended.name)
        elseif ended.reason == "closed" then
            return L.NOW_SILENCE, string.format(L.NOW_ENDED_CLOSED, ended.station)
        end
        return L.NOW_SILENCE, string.format(L.NOW_ENDED, ended.name)
    end
    return L.NOW_SILENCE, ""
end

local function refreshCard(card, view, booth)
    card.status:SetText(UI.OnAirText(view))
    local statusColor = view.onAir and (view.lost and "red" or (view.fight and "fight" or "accent")) or "textFaint"
    card.status:SetTextColor(Theme.Color(statusColor))
    card.dot:SetColorTexture(Theme.Color(statusColor))
    card.cover:SetTrack(view.trackId, view.fight, view.remote)
    -- A SoundCloud track says so on its cover tile.
    local title, artist = UI.SongText(view)
    card.title:SetText(title)
    card.title:SetTextColor(Theme.Color(view.status == "playing" and "text" or "textDim"))
    card.artist:SetText(artist)

    if view.elapsed and view.duration and view.duration > 0 then
        local elapsed = Util.Clamp(view.elapsed, 0, view.duration)
        card.bar:SetProgress(elapsed / view.duration, view.status == "playing" and "accent" or "textFaint")
        card.time:SetText(Util.FormatDuration(elapsed) .. " / " .. Util.FormatDuration(view.duration))
    else
        card.bar:SetProgress(0)
        card.time:SetText("")
    end
    card.hint:SetText(UI.HintFor(view, booth))
    card.seek.duration = view.duration
    card.seek.remote = view.remote
    card.seek:SetShown(booth.canSeek and view.duration ~= nil)
    local ready = module("Companion"):IsReady()
    card.open:SetShown(view.remote == true and ready)
    card.getApp:SetShown(view.remote == true and not ready)
end

-------------------------------------------------------------------------------
-- The listener's controls
-------------------------------------------------------------------------------

--- Tune in/out and the SoundCloud volume, for any frame: the page and the
--- mini player share them. Returns the controls.
function UI.VolumeControls(parent)
    local Settings = ns.Settings
    local controls = {}
    controls.mute = UI.Button(parent, L.MUTE, 44, 20, function()
        Settings:Toggle("muted")
    end)
    controls.mute:SetTip(L.MUTE, L.MUTE_TIP)
    controls.volume = UI.Label(parent, "small", "", "textDim")
    controls.volume:SetPoint("RIGHT", controls.mute, "LEFT", -6, 0)
    controls.volume:SetWidth(24)
    controls.volume:SetJustifyH("RIGHT")
    controls.slider = UI.Slider(parent, VOLUME_WIDTH, 0, 100, function(value)
        Settings:Set("volume", value)
    end, VOLUME_WHEEL_STEP)
    controls.slider:SetPoint("RIGHT", controls.volume, "LEFT", -6, 0)
    controls.slider:SetTip(L.VOLUME_TITLE, L.VOLUME_TIP)
    -- The leftmost control, for anything laid out beside them.
    controls.left = controls.slider
    return controls
end

--- The Vote to skip button, for any frame: the page and the mini player.
--- `format` and `votedFormat` are its labels before and after voting, with
--- the count ("%d of %d"). button:Update(view) shows it while there is a
--- vote to cast (a listener of a station that takes votes, a song on), and
--- returns whether it is shown.
function UI.VoteButton(parent, width, height, format, votedFormat)
    local button = UI.Button(parent, "", width, height, function()
        ns.SlashCommands.Vote()
    end)
    button:SetTip(L.VOTE_TIP_TITLE, L.VOTE_TIP)
    button:Hide()
    function button:Update(view)
        local shown = view.voteSlot ~= nil and view.tunedIn == true
        self:SetShown(shown)
        if shown and view.crew then
            -- A co-DJ skips outright.
            self:SetLabel(L.CODJ_SKIP)
            self:SetUsable(not view.voted)
        elseif shown then
            local votes = view.votes or 0
            local of = math.max(view.voteOf or 0, votes, 1)
            self:SetLabel(string.format(view.voted and votedFormat or format, votes, of))
            self:SetUsable(not view.voted)
        end
        return shown
    end
    return button
end

--- Shows the volume, and hides it where there is no companion app to play
--- SoundCloud (the game's own songs follow the game's sliders).
function UI.RefreshVolume(controls)
    local status = module("Companion"):GetView().status
    local hasApp = status ~= "helpers" and status ~= "client"
    for _, name in ipairs({ "mute", "volume", "slider" }) do
        controls[name]:SetShown(hasApp)
    end
    local muted = ns.Settings:Get("muted")
    local volume = ns.Settings:Get("volume")
    controls.volume:SetText(string.format(L.VOLUME, volume))
    controls.volume:SetTextColor(Theme.Color(muted and "locked" or "textDim"))
    controls.mute:SetActive(muted)
    -- Not while the player is dragging it: the setting is already this value.
    if controls.slider:GetValue() ~= volume then
        controls.slider:ShowValue(volume)
    end
end

-------------------------------------------------------------------------------
-- The DJ booth
-------------------------------------------------------------------------------

--- The rooms the player could play for: their guild, the party they are
--- in, and the global room while the companion app carries it (and the one
--- picked, whatever it is).
local function roomOptions()
    local Booth = module("Booth")
    local picked = Booth:GetRoom()
    local options = {}
    if Booth:GetTier("guild") > 0 or picked == "guild" then
        options[#options + 1] = { value = "guild", text = L.ROOM_GUILD }
    end
    if Booth:GetTier("party") > 0 or picked == "party" then
        options[#options + 1] = { value = "party", text = L.ROOM_PARTY }
    end
    if module("Global"):IsAvailable() or picked == "global" then
        options[#options + 1] = { value = "global", text = L.ROOM_GLOBAL }
    end
    return options
end

local function skipOptions()
    return {
        { value = "off", text = L.SKIP_OFF },
        { value = "half", text = L.SKIP_HALF },
        { value = "twothirds", text = L.SKIP_TWOTHIRDS },
    }
end

local function autoplayOptions()
    return {
        { value = "order", text = L.AUTOPLAY_ORDER },
        { value = "shuffle", text = L.AUTOPLAY_SHUFFLE },
        { value = "off", text = L.AUTOPLAY_OFF },
    }
end

--- "All songs", then every playlist: the song list's, then those saved from
--- SoundCloud.
function UI.PlaylistOptions()
    local options = { { value = 0, text = L.PLAYLIST_ALL } }
    for _, playlist in ipairs(module("Library"):GetPlaylists()) do
        options[#options + 1] = { value = playlist.id, text = playlist.name }
    end
    return options
end

local function buildBooth(page, anchor)
    local box = UI.Box(page)
    box:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14)
    box:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", PAD, 14)
    box:SetWidth(BOOTH_WIDTH)

    box.header = UI.Section(box, L.BOOTH_TITLE, BOOTH_WIDTH - 20)
    box.header:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -10)

    box.hint = UI.Label(box, "small", "", "textDim")
    box.hint:SetPoint("TOPLEFT", box.header, "BOTTOMLEFT", 0, -12)
    box.hint:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.hint:SetWordWrap(true)
    box.hint:SetJustifyV("TOP")

    box.air = UI.Button(box, "", 106, 22, function()
        -- A name still being typed goes on air with the station.
        if box.name:IsShown() then
            box.name.keep()
        end
        ns.SlashCommands.ToggleAir()
    end)
    box.air:SetPoint("TOPLEFT", box.header, "BOTTOMLEFT", 0, -12)

    box.skip = UI.Button(box, L.BOOTH_SKIP, 76, 22, function()
        ns.SlashCommands.BoothResult(module("Booth"):Skip())
    end)
    box.skip:SetPoint("LEFT", box.air, "RIGHT", 6, 0)
    box.skip:SetTip(L.BOOTH_SKIP, L.BOOTH_SKIP_TIP)

    box.stop = UI.Button(box, L.BOOTH_STOP, 76, 22, function()
        ns.SlashCommands.BoothResult(module("Booth"):Stop())
    end)
    box.stop:SetPoint("LEFT", box.skip, "RIGHT", 6, 0)
    box.stop:SetTip(L.BOOTH_STOP, L.BOOTH_STOP_TIP)

    local rowWidth = BOOTH_WIDTH - 20
    -- Shown only to somebody who could play for either: their guild or the
    -- party they are in.
    box.room = UI.LabeledDropdown(box, L.BOOTH_ROOM, roomOptions, function()
        return module("Booth"):GetRoom()
    end, function(value)
        ns.Settings:Set("djRoom", value)
    end, rowWidth, 150)
    box.room:SetTip(L.BOOTH_ROOM, L.BOOTH_ROOM_TIP)
    box.room:Hide()
    box.roomShown = false

    -- A guild station has a name, which its DJ may change at any time (a
    -- party's station plays as it always did).
    box.name = CreateFrame("Frame", nil, box)
    box.name:SetSize(rowWidth, 22)
    box.name.label = UI.Label(box.name, "small", L.BOOTH_NAME)
    box.name.label:SetPoint("LEFT", box.name, "LEFT", 0, 0)
    box.name.box = UI.TextBox(box.name, 150, ns.Constants.STATION_NAME_BYTES, "")
    box.name.box:SetPoint("RIGHT", box.name, "RIGHT", 0, 0)
    -- What was typed is kept however the player leaves the box: Enter,
    -- clicking elsewhere, or clicking "Start my station" straight away
    -- (players rarely press Enter first). Escape puts the saved name back.
    local function keepName(self)
        if self.cancelled then
            self.cancelled = nil
        else
            local typed = self:GetText() or ""
            if typed ~= ns.Settings:Get("stationName") then
                module("Booth"):SetStationName(typed)
            end
        end
        self:SetText(ns.Settings:Get("stationName"))
    end
    box.name.keep = function()
        local field = box.name.box
        if field:HasFocus() then
            field:ClearFocus() -- keeps it, through OnEditFocusLost
        else
            keepName(field)
        end
    end
    box.name.box:SetScript("OnEnterPressed", function(self)
        keepName(self)
        self:ClearFocus()
    end)
    box.name.box:SetScript("OnEscapePressed", function(self)
        self.cancelled = self:HasFocus()
        self:ClearFocus()
    end)
    -- After the text box's own handling (its border and hint).
    local focusLost = box.name.box:GetScript("OnEditFocusLost")
    box.name.box:SetScript("OnEditFocusLost", function(self)
        if focusLost then
            focusLost(self)
        end
        keepName(self)
    end)
    box.name.box:SetScript("OnEnter", function(self)
        UI.ShowTooltip(self, L.BOOTH_NAME, L.BOOTH_NAME_TIP)
    end)
    box.name.box:SetScript("OnLeave", function()
        UI.HideTooltip()
    end)
    box.name:Hide()

    box.playlist = UI.LabeledDropdown(box, L.BOOTH_PLAYLIST, UI.PlaylistOptions, function()
        local playlist = module("Library"):GetPlaylist(ns.Settings:Get("playlist"))
        return playlist and playlist.id or 0
    end, function(value)
        ns.Settings:Set("playlist", value)
    end, rowWidth, 150)
    box.playlist:SetPoint("TOPLEFT", box.air, "BOTTOMLEFT", 0, -10)
    box.playlist:SetTip(L.BOOTH_PLAYLIST, L.BOOTH_PLAYLIST_TIP)

    box.autoplay = UI.LabeledDropdown(box, L.BOOTH_AUTOPLAY, autoplayOptions(), function()
        return ns.Settings:Get("autoplay")
    end, function(value)
        ns.Settings:Set("autoplay", value)
    end, rowWidth, 150)
    box.autoplay:SetPoint("TOPLEFT", box.playlist, "BOTTOMLEFT", 0, -6)
    box.autoplay:SetTip(L.BOOTH_AUTOPLAY, L.BOOTH_AUTOPLAY_TIP)

    box.skipVotes = UI.LabeledDropdown(box, L.BOOTH_SKIP_VOTES, skipOptions(), function()
        return ns.Settings:Get("skipVotes")
    end, function(value)
        ns.Settings:Set("skipVotes", value)
    end, rowWidth, 150)
    box.skipVotes:SetPoint("TOPLEFT", box.autoplay, "BOTTOMLEFT", 0, -6)
    box.skipVotes:SetTip(L.BOOTH_SKIP_VOTES, L.BOOTH_SKIP_VOTES_TIP)

    box.next = UI.Label(box, "small", "", "textDim")
    box.next:SetPoint("TOPLEFT", box.skipVotes, "BOTTOMLEFT", 0, -10)
    box.next:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.next:SetWordWrap(true)
    box.next:SetJustifyV("TOP")
    return box
end

local function refreshBooth(box, booth)
    local shown = booth.canDJ or booth.onAir
    local guild = booth.room == "guild"
    local global = booth.room == "global"
    -- The "Play for" row comes and goes with the choice it offers (also for
    -- a player who picked the global room but cannot go on air there yet:
    -- they may pick another), and the name with the guild and global rooms.
    local offered = 0
    for _, open in pairs(booth.rooms) do
        offered = offered + (open and 1 or 0)
    end
    local pickRoom = (shown or global) and offered >= 2
    local naming = shown and (guild or global)
    local layout = tostring(pickRoom) .. tostring(naming)
    if box.layout ~= layout then
        box.layout = layout
        box.roomShown = pickRoom
        box.room:SetShown(pickRoom)
        box.name:SetShown(naming)
        local above, gap = box.air, -10
        for _, row in ipairs({ pickRoom and box.room or false, naming and box.name or false, box.playlist }) do
            if row then
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, gap)
                above, gap = row, -6
            end
        end
    end
    for _, control in ipairs({ box.air, box.stop, box.skip, box.playlist, box.autoplay, box.next }) do
        control:SetShown(shown)
    end
    -- A global station takes no votes.
    box.skipVotes:SetShown(shown and not global)
    box.hint:SetShown(not shown)
    if not shown then
        local hint = L.BOOTH_HINT_NO_RANK
        if booth.reason == "signin" then
            hint = L.BOOTH_HINT_GLOBAL_SIGNIN
        elseif booth.reason == "noapp" then
            hint = L.BOOTH_HINT_GLOBAL_NOAPP
        elseif booth.reason == "noguild" then
            hint = L.BOOTH_HINT_NOWHERE
        end
        box.hint:SetText(hint)
        if pickRoom then
            box.room:Refresh()
            box.room.button:SetUsable(true)
        end
        return
    end
    if pickRoom then
        box.room:Refresh()
        -- A station stays with the room it began in.
        box.room.button:SetUsable(not booth.onAir and not booth.checking)
    end
    if naming then
        local field = box.name.box
        field.hint:SetText(booth.defaultName)
        if not field:HasFocus() then
            field:SetText(ns.Settings:Get("stationName"))
        end
    end
    if booth.onAir then
        box.air:SetLabel(global and L.BOOTH_END_GLOBAL or guild and L.BOOTH_END_STATION or L.BOOTH_GO_OFF_AIR)
    elseif booth.checking then
        box.air:SetLabel(L.BOOTH_CHECKING)
    else
        box.air:SetLabel(global and L.BOOTH_START_GLOBAL or guild and L.BOOTH_START_STATION or L.BOOTH_GO_ON_AIR)
    end
    -- Going on air is the main action; ending the station is a red one.
    box.air:SetStyle(booth.onAir and "danger" or "primary")
    box.air:SetUsable(not booth.checking and not booth.full)
    box.stop:SetUsable(booth.onAir and booth.trackId ~= 0)
    box.skip:SetUsable(booth.onAir)
    box.playlist:Refresh()
    box.autoplay:Refresh()
    box.skipVotes:Refresh()

    local text
    if booth.onAir and global then
        text = string.format(L.BOOTH_ON_AIR_GLOBAL_HINT, booth.listeners or 0)
    elseif booth.onAir then
        text = L.BOOTH_ON_AIR_HINT
        if booth.votes and booth.votes > 0 then
            text = string.format(L.BOOTH_VOTES, booth.votes, booth.voteOf)
        end
    elseif global then
        text = L.BOOTH_NEXT_OFF_AIR_GLOBAL
    elseif not guild then
        text = L.BOOTH_NEXT_OFF_AIR_PARTY
    elseif booth.full then
        text = L.BOOTH_NEXT_FULL
    else
        text = booth.tier == 1 and L.BOOTH_NEXT_OPEN_DECKS or L.BOOTH_NEXT_OFF_AIR
    end
    box.next:SetText(text)
end

-------------------------------------------------------------------------------
-- Up next
-------------------------------------------------------------------------------

--- The songs listeners asked for, with the DJ's three answers.
local function createRequestRow(list)
    local row = CreateFrame("Frame", nil, list)
    local function answer(outcome)
        return function()
            if row.item then
                ns.SlashCommands.AnswerRequest(row.item.key, outcome)
            end
        end
    end
    row.decline = UI.Button(row, L.REQUEST_DECLINE, 50, 16, answer("declined"))
    row.decline:SetStyle("ghost")
    row.decline:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.decline:SetTip(L.REQUEST_DECLINE, L.REQUEST_DECLINE_TIP)
    row.playNext = UI.Button(row, L.REQUEST_NEXT, 38, 16, answer("next"))
    row.playNext:SetStyle("primary")
    row.playNext:SetPoint("RIGHT", row.decline, "LEFT", -3, 0)
    row.playNext:SetTip(L.REQUEST_NEXT, L.REQUEST_NEXT_TIP)
    row.add = UI.Button(row, L.REQUEST_ADD, 44, 16, answer("queued"))
    row.add:SetPoint("RIGHT", row.playNext, "LEFT", -3, 0)
    row.add:SetTip(L.REQUEST_ADD, L.REQUEST_ADD_TIP)

    row.title = UI.Label(row, "small", "")
    row.title:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.title:SetPoint("RIGHT", row.add, "LEFT", -6, 0)
    row.title:SetWordWrap(false)
    return row
end

local function updateRequestRow(row, request)
    row.item = request
    local text = request.title
    if request.artist ~= "" then
        text = text .. "  " .. Theme.Colorize(request.artist, "textDim")
    end
    row.title:SetText(text .. "  " .. Theme.Colorize(string.format(L.REQUEST_FROM, request.name), "textFaint"))
end

local function createQueueRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.list = list
    row.index = UI.Label(row, "small", "", "textDim")
    row.index:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.index:SetWidth(20)
    row.index:SetJustifyH("RIGHT")

    row.remove = UI.Button(row, "", 18, 16, function()
        if row.place then
            module("Booth"):RemoveQueued(row.place)
        end
    end)
    row.remove:SetStyle("ghost"):SetGlyph("close", 10)
    row.remove:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.remove:SetTip(L.QUEUE_REMOVE_TIP)
    row.down = UI.Button(row, "", 18, 16, function()
        if row.place then
            module("Booth"):MoveQueued(row.place, 1)
        end
    end)
    row.down:SetStyle("ghost"):SetGlyph("down", 10)
    row.down:SetPoint("RIGHT", row.remove, "LEFT", -1, 0)
    row.down:SetTip(L.QUEUE_DOWN_TIP)
    row.up = UI.Button(row, "", 18, 16, function()
        if row.place then
            module("Booth"):MoveQueued(row.place, -1)
        end
    end)
    row.up:SetStyle("ghost"):SetGlyph("up", 10)
    row.up:SetPoint("RIGHT", row.down, "LEFT", -1, 0)
    row.up:SetTip(L.QUEUE_UP_TIP)

    row.duration = UI.Label(row, "small", "", "textDim")
    row.duration:SetPoint("RIGHT", row.up, "LEFT", -6, 0)
    row.duration:SetJustifyH("RIGHT")

    row.title = UI.Label(row, "small", "")
    row.title:SetPoint("LEFT", row.index, "RIGHT", 6, 0)
    row.title:SetPoint("RIGHT", row.duration, "LEFT", -6, 0)
    row.title:SetWordWrap(false)
    return row
end

local function updateQueueRow(row, track, index)
    row.place = index
    row.index:SetText(index .. ".")
    local text = track.title
    if track.artist ~= "" then
        text = text .. "  " .. Theme.Colorize(track.artist, "textDim")
    end
    local by = row.list.queueBy and row.list.queueBy[index]
    if by then
        text = text .. "  " .. Theme.Colorize(string.format(L.UPNEXT_REQUESTED_BY, by), "textFaint")
    end
    row.title:SetText(text)
    -- Only the host reorders the queue.
    for _, button in ipairs({ row.up, row.down, row.remove }) do
        button:SetShown(not row.list.readOnly)
    end
    row.duration:SetText(Util.FormatDuration(track.duration))
end

local function buildUpNext(page, booth)
    local box = UI.Box(page)
    box:SetPoint("TOPLEFT", booth, "TOPRIGHT", 12, 0)
    box:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD, 14)

    box.header = UI.Section(box, L.UPNEXT_TITLE, 280)
    box.header:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -10)
    box.header:SetPoint("RIGHT", box, "RIGHT", -10, 0)

    box.next = UI.Label(box, "body", "")
    box.next:SetPoint("TOPLEFT", box.header, "BOTTOMLEFT", 0, -12)
    box.next:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.next:SetWordWrap(false)

    -- The DJ's song requests: who asked for what, and the answers.
    box.requestsHeader = UI.Label(box, "header", "", "heading")
    box.requestsHeader:SetPoint("TOPLEFT", box.next, "BOTTOMLEFT", 0, -12)
    box.take = UI.Checkbox(box, L.UPNEXT_TAKE_REQUESTS, function()
        return ns.Settings:Get("takeRequests")
    end, function(value)
        ns.Settings:Set("takeRequests", value)
    end)
    box.take:SetSize(110, 16)
    box.take:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.take:SetPoint("TOP", box.requestsHeader, "TOP", 0, 2)
    box.take:SetTip(L.UPNEXT_TAKE_REQUESTS, L.UPNEXT_TAKE_REQUESTS_TIP)
    box.requests = UI.List(box, 18, createRequestRow, updateRequestRow)
    box.requests.fallbackHeight = 54
    box.requests:SetPoint("TOPLEFT", box.requestsHeader, "BOTTOMLEFT", -4, -4)
    box.requests:SetPoint("RIGHT", box, "RIGHT", -4, 0)
    box.requests:SetHeight(54)
    box.requestsEmpty = UI.Label(box, "small", L.UPNEXT_REQUESTS_NONE, "textDim")
    box.requestsEmpty:SetPoint("TOPLEFT", box.requestsHeader, "BOTTOMLEFT", 0, -6)

    box.queueHeader = UI.Label(box, "header", "", "heading")
    box.queueHeader:SetPoint("TOPLEFT", box.requestsHeader, "BOTTOMLEFT", 0, -64)

    box.clear = UI.Button(box, L.BOOTH_CLEAR_QUEUE, 84, 18, function()
        module("Booth"):ClearQueue()
    end)
    box.clear:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.clear:SetPoint("TOP", box.queueHeader, "TOP", 0, 3)

    box.list = UI.List(box, 20, createQueueRow, updateQueueRow)
    box.list.fallbackHeight = 160
    box.list:SetPoint("TOPLEFT", box.queueHeader, "BOTTOMLEFT", -4, -6)
    box.list:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -4, 24)

    box.hint = UI.Label(box, "small", "", "textDim")
    box.hint:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 10, 8)
    box.hint:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.hint:SetWordWrap(false)
    return box
end

local function describe(track)
    if not track then
        return nil
    end
    if track.artist and track.artist ~= "" then
        return track.title .. "  " .. Theme.Colorize(track.artist, "textDim")
    end
    return track.title
end

local function refreshUpNext(box, view, booth)
    local dj = booth.onAir
    local next = dj and booth.next or view.nextTrack
    local text = describe(next)
    if text and dj and booth.nextBy then
        text = text .. "  " .. Theme.Colorize(string.format(L.UPNEXT_REQUESTED_BY, booth.nextBy), "textFaint")
    end
    box.next:SetText(text or (view.onAir and L.UPNEXT_NOTHING or L.UPNEXT_OFF_AIR))
    box.next:SetTextColor(Theme.Color(text and "text" or "textDim"))
    -- A co-DJ sees the station's requests and queue too; the queue is the
    -- host's to reorder, and taking requests is the host's to decide.
    local crew = not dj and view.crew
    box.queueHeader:SetShown(dj or crew)
    box.clear:SetShown(dj and #booth.queue > 0)
    box.list:SetShown(dj or crew)
    box.take:SetShown(dj)
    local requests = (dj or crew) and module("Requests"):GetPending() or {}
    for _, control in ipairs({ box.requestsHeader, box.requests }) do
        control:SetShown(dj or crew)
    end
    box.requestsEmpty:SetShown((dj or crew) and #requests == 0)
    box.requests:SetItems(requests)
    box.list.readOnly = crew
    if crew then
        local Library = module("Library")
        local queue = {}
        for index, entry in ipairs(view.upnext or {}) do
            local known = Library:Describe(entry.track)
            queue[index] = {
                title = known and known.title
                    or (Library.IsRemoteId(entry.track) and L.TRACK_UNNAMED or L.NOW_UNKNOWN_SONG),
                artist = known and known.artist or "",
                duration = entry.duration,
            }
        end
        box.requestsHeader:SetText(string.format(L.UPNEXT_REQUESTS, #requests))
        box.requestsEmpty:SetText(L.UPNEXT_REQUESTS_NONE)
        box.queueHeader:SetText(string.format(L.UPNEXT_STATION_QUEUE, #queue))
        box.list.queueBy = nil
        box.list:SetItems(queue)
        box.hint:SetText(L.NOW_CODJ)
    elseif dj then
        box.requestsHeader:SetText(string.format(L.UPNEXT_REQUESTS, #requests))
        box.requestsEmpty:SetText(booth.takeRequests and L.UPNEXT_REQUESTS_NONE or L.CMD_MSG_REQUESTS_OFF)
        box.take:Refresh()
        box.queueHeader:SetText(string.format(L.UPNEXT_QUEUE, #booth.queue))
        box.list.queueBy = booth.queueBy
        box.list:SetItems(booth.queue)
        box.hint:SetText(#booth.queue == 0 and L.UPNEXT_HINT_EMPTY or L.UPNEXT_HINT_DJ)
    else
        box.list:SetItems({})
        box.hint:SetText("")
    end
end

-------------------------------------------------------------------------------
-- The page
-------------------------------------------------------------------------------

function UI.BuildNowPlaying(page)
    page.now = buildCard(page)

    -- The listener's controls, along the foot of the song.
    page.tune = UI.Button(page, "", 96, 22, function()
        local Station = module("Station")
        if Station:IsTunedIn() then
            Station:TuneOut()
        else
            Station:TuneIn()
        end
    end)
    page.tune:SetPoint("BOTTOMLEFT", page.now.cover, "BOTTOMRIGHT", PAD, 0)

    local volume = UI.VolumeControls(page)
    volume.mute:SetPoint("BOTTOMRIGHT", page.now, "BOTTOMRIGHT", 0, 1)
    page.volumeControls = volume
    page.mute, page.volume, page.volumeSlider = volume.mute, volume.volume, volume.slider

    page.vote = UI.VoteButton(page, 140, 22, L.VOTE_SKIP, L.VOTE_VOTED)
    page.vote:SetPoint("LEFT", page.tune, "RIGHT", 6, 0)

    page.tuneHint = UI.Label(page, "small", "", "textFaint")
    page.tuneHint:SetPoint("LEFT", page.tune, "RIGHT", 8, 0)
    page.tuneHint:SetPoint("RIGHT", volume.left, "LEFT", -8, 0)
    page.tuneHint:SetWordWrap(false)

    page.booth = buildBooth(page, page.now)
    page.upnext = buildUpNext(page, page.booth)
    return page
end

--- The card alone, twice a second while the page shows (the clock and bar).
function UI.RefreshNowCard(page, view, booth)
    refreshCard(page.now, view, booth)
end

function UI.RefreshNowPlaying(page, view, booth)
    refreshCard(page.now, view, booth)
    page.tune:SetLabel(view.tunedIn and L.TUNE_OUT or L.TUNE_IN)
    page.tune:SetActive(view.tunedIn)
    -- The vote button, when there is a vote to cast, pushes the hint along.
    local voting = page.vote:Update(view)
    if page.voting ~= voting then
        page.voting = voting
        page.tuneHint:ClearAllPoints()
        page.tuneHint:SetPoint("LEFT", voting and page.vote or page.tune, "RIGHT", 8, 0)
        page.tuneHint:SetPoint("RIGHT", page.volumeControls.left, "LEFT", -8, 0)
    end
    if view.elsewhere then
        -- The other room has a set too; say so where the eye already is.
        local also = view.elsewhere.room == "party" and L.NOW_ELSEWHERE_PARTY or L.NOW_ELSEWHERE_GUILD
        page.tuneHint:SetText(string.format(also, view.elsewhere.djName))
    else
        local hint = view.tunedIn and L.TUNE_HINT_IN or L.TUNE_HINT_OUT
        page.tuneHint:SetText(view.crew and L.NOW_CODJ or hint)
    end
    UI.RefreshVolume(page.volumeControls)
    refreshBooth(page.booth, booth)
    refreshUpNext(page.upnext, view, booth)
end
