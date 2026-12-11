-- Guild Listening Party: the Now Playing page of the main window.
--
-- The page for listening. Top: what is on air, how far it has got, and the
-- listener's own controls (tune in or out, vote to skip, SoundCloud
-- volume). Under the progress bar, one line says why the player hears what
-- they hear, or nothing, after the button that puts it right. Below: what
-- comes next, and who else listens to this station.
--
-- Everything a DJ sets is on the My station page (UI/MyStation.lua).

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Util = ns.Util
local L = ns.L

-- The SoundCloud volume: a slider from 0 to 100, five a notch of the mouse wheel.
local VOLUME_WIDTH = 90
local VOLUME_WHEEL_STEP = 5
-- The cover tile beside the song, and the space around the page.
local COVER = 112
local PAD = 16
-- The button that puts the sound right, before the line under the bar.
local FIX_WIDTH = 104
local LISTENER_ROW = 24
local GLOBAL = "global"
-- The DJ's box for a time to jump to ("1:02:30" fits), and its button.
local JUMP_BOX_WIDTH = 62
local JUMP_BUTTON_WIDTH = 46

local function module(name)
    return ns:GetModule(name)
end

-------------------------------------------------------------------------------
-- Why it is quiet, and what puts it right
-------------------------------------------------------------------------------

-- The buttons that clear what stands between the player and the sound.
-- ("tune" has none of its own: the Tune in button is right below the line,
-- and is drawn as the main action instead.)
local FIXES = {
    unmute = {
        label = "FIX_UNMUTE",
        tip = "FIX_UNMUTE_TIP",
        run = function()
            ns.Settings:Set("muted", false)
        end,
    },
    volume = {
        label = "FIX_VOLUME",
        tip = "FIX_VOLUME_TIP",
        run = function()
            ns.Settings:Set("volume", ns.Constants.DEFAULT_VOLUME)
        end,
    },
    app = {
        label = "WELCOME_GET_APP",
        tip = "WELCOME_GET_APP_TIP",
        style = "primary",
        run = function()
            UI:ShowAppLink()
        end,
    },
    stations = {
        label = "FIX_STATIONS",
        tip = "FIX_STATIONS_TIP",
        run = function()
            UI:ShowPage("stations")
        end,
    },
    start = {
        label = "FIX_START",
        tip = "FIX_START_TIP",
        run = function()
            UI:ShowPage("dj")
        end,
    },
}

--- The line under the bar: why the player hears what they hear, or
--- nothing. Returns the text, the key of what puts it right when a click
--- can (a key of FIXES, or "tune"), and whether it is a warning: something
--- is on and the player does not hear it.
function UI.QuietFor(view, booth)
    local status = view.status
    if status == "playing" then
        -- The SoundCloud volume is the player's own, and easy to forget.
        if view.remote and ns.Settings:Get("muted") then
            return L.HINT_MUTED, "unmute", true
        elseif view.remote and (ns.Settings:Get("volume") or 0) <= 0 then
            return L.HINT_VOLUME_ZERO, "volume", true
        elseif view.behind then
            return L.HINT_BEHIND
        end
        if booth.canSeek then
            return L.HINT_SEEK
        end
        -- A video plays in a window of the app, which may be out of sight.
        return view.youtube and L.HINT_VIDEO_WINDOW or ""
    elseif status == "refused" then
        if view.note == "nocompanion" then
            return view.youtube and L.HINT_NO_COMPANION_YOUTUBE or L.HINT_NO_COMPANION, "app", true
        elseif view.note == "oldapp" then
            return L.YT_ERR_OLD_APP, nil, true
        elseif view.note == "novideo" then
            return L.HINT_NO_VIDEO, nil, true
        elseif view.note == "closed" then
            return L.HINT_VIDEO_CLOSED, nil, true
        elseif view.note == "unavailable" then
            return view.youtube and L.HINT_UNAVAILABLE_YOUTUBE or L.HINT_UNAVAILABLE, nil, true
        end
        return string.format(L.HINT_REFUSED, ns.Settings:Get("channel")), nil, true
    elseif status == "joining" then
        return string.format(L.HINT_JOINING, math.max(1, math.ceil(view.joinIn or 0)))
    elseif status == "waiting" then
        if view.nextIn then
            return string.format(L.HINT_WAITING_NEXT, Util.FormatDuration(math.ceil(view.nextIn)))
        end
        return L.HINT_WAITING
    elseif status == "missing" then
        return L.HINT_MISSING, nil, true
    elseif status == "starting" then
        local wait = math.max(1, math.ceil(view.startsIn or 0))
        if view.startsAt then
            return string.format(L.HINT_STARTING_AT, Util.FormatDuration(view.startsAt), wait)
        end
        return string.format(L.HINT_STARTING, wait)
    elseif status == "tunedout" then
        return L.HINT_TUNED_OUT, "tune", true
    elseif status == "idle" then
        return L.HINT_IDLE
    end
    -- Nobody is on air here.
    if not view.tunedIn then
        return L.HINT_TUNED_OUT_OFF_AIR, "tune"
    elseif view.choosing then
        return L.HINT_OFF_AIR
    elseif module("Global"):IsAvailable() then
        -- There may be a global station to hear: the Stations page lists them.
        return L.HINT_OFF_AIR, "stations"
    end
    return L.HINT_OFF_AIR, booth.canDJ and "start" or nil
end

--- The line alone.
function UI.HintFor(view, booth)
    return (UI.QuietFor(view, booth))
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
    card.status:SetPoint("RIGHT", card, "RIGHT", -120, 0)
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

    -- What puts the sound right, before the line that says what is wrong
    -- (clear of the zone around the bar that the DJ clicks to jump).
    card.fix = UI.Button(card, "", FIX_WIDTH, 16, function()
        local fix = FIXES[card.fixKey or ""]
        if fix then
            fix.run()
        end
    end)
    card.fix:SetPoint("TOPLEFT", card.bar, "BOTTOMLEFT", 0, -5)
    card.fix:Hide()

    card.hint = UI.Label(card, "small", "", "textFaint")
    card.hint:SetPoint("TOPLEFT", card.bar, "BOTTOMLEFT", 0, -6)
    card.hint:SetPoint("RIGHT", card.time, "LEFT", -8, 0)
    card.hint:SetWordWrap(false)
    return card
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

    -- The line under the bar, and the button that puts things right.
    local hint, fixKey, warning = UI.QuietFor(view, booth)
    card.hint:SetText(hint)
    card.hint:SetTextColor(Theme.Color(warning and "warn" or "textFaint"))
    card.quiet = fixKey
    local fix = FIXES[fixKey or ""]
    local key = fix and fixKey or nil
    if card.fixKey ~= key then
        card.fixKey = key
        card.fix:SetShown(fix ~= nil)
        if fix then
            card.fix:SetLabel(L[fix.label])
            card.fix:SetStyle(fix.style or "secondary")
            card.fix:SetTip(L[fix.label], L[fix.tip])
        end
        -- The line starts after the button, when there is one.
        card.hint:ClearAllPoints()
        card.hint:SetPoint("TOPLEFT", card.bar, "BOTTOMLEFT", fix and FIX_WIDTH + 8 or 0, -6)
        card.hint:SetPoint("RIGHT", card.time, "LEFT", -8, 0)
    end

    card.seek.duration = view.duration
    card.seek.remote = view.remote
    card.seek:SetShown(booth.canSeek and view.duration ~= nil)
    card.open:SetShown(view.remote == true and module("Companion"):IsReady())
    -- The page it opens: the track's on SoundCloud, or the video's on YouTube.
    local youtube = view.remote == true and module("Library").IsYouTubeId(view.trackId)
    card.open:SetLabel(youtube and L.NOW_OPEN_YOUTUBE or L.NOW_OPEN)
    card.open:SetTip(youtube and L.NOW_OPEN_YOUTUBE or L.NOW_OPEN, youtube and L.NOW_OPEN_YOUTUBE_TIP or L.NOW_OPEN_TIP)
end

-------------------------------------------------------------------------------
-- The listener's controls
-------------------------------------------------------------------------------

--- Gives a Tune in / Tune out button its tooltip: what a click would do
--- now. The page and the mini player share it.
function UI.TuneTip(button)
    button:SetTip(function()
        return module("Station"):IsTunedIn() and L.TUNE_OUT or L.TUNE_IN
    end, function()
        return module("Station"):IsTunedIn() and L.TUNE_OUT_TIP or L.TUNE_IN_TIP
    end)
end

--- The SoundCloud volume, for any frame: the page and the mini player
--- share it. Returns the controls.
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

--- The DJ's box for a time to jump to, with its button: "42:10", Enter (or
--- Jump), and the song that is on jumps there for everyone. The same jump
--- as a click on the bar and `/glp seek`, but to the second, which a click
--- on the bar of a two-hour set cannot be. frame:Update(view, booth) shows
--- it while the player's own song can be jumped in, and returns whether it
--- is shown.
local function buildJump(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(JUMP_BOX_WIDTH + 4 + JUMP_BUTTON_WIDTH, 22)

    frame.box = UI.TextBox(frame, JUMP_BOX_WIDTH, 9, L.JUMP_HINT)
    frame.box:SetHeight(22)
    frame.box:SetPoint("LEFT", frame, "LEFT", 0, 0)

    -- A built-in song can only be begun at its ten-second pieces: said so.
    local function tipText()
        return frame.remote and L.JUMP_TIP or { L.JUMP_TIP, L.JUMP_TIP_BUILTIN }
    end
    local function tip(owner)
        UI.ShowTooltip(owner, L.JUMP_TIP_TITLE, tipText)
    end

    local function go()
        local box = frame.box
        local text = Util.Trim(box:GetText() or "")
        if text == "" then
            box:SetFocus() -- the button, with nothing typed: the box is next
            return
        end
        local position = Util.ParseDuration(text)
        if not position then
            ns.Logger:Print(L.JUMP_MSG_BAD)
            return
        end
        local duration = frame.duration
        if duration and position >= duration then
            ns.Logger:Print(L.JUMP_MSG_PAST_END, Util.FormatDuration(duration))
            return
        end
        if ns.SlashCommands.Seek(position) then
            box:SetText("")
            box:ClearFocus()
        end
    end

    frame.box:SetScript("OnEnterPressed", go)
    frame.box:SetScript("OnEnter", tip)
    frame.box:SetScript("OnLeave", function()
        UI.HideTooltip()
    end)

    frame.go = UI.Button(frame, L.JUMP_GO, JUMP_BUTTON_WIDTH, 22, go)
    frame.go:SetPoint("LEFT", frame.box, "RIGHT", 4, 0)
    frame.go:SetTip(L.JUMP_TIP_TITLE, tipText)
    frame:Hide()

    function frame:Update(view, booth)
        local shown = booth.canSeek == true and view.duration ~= nil
        self.duration = view.duration
        self.remote = view.remote == true
        if not shown and self:IsShown() then
            -- Nothing to jump in any more: what was typed goes with it.
            self.box:SetText("")
            self.box:ClearFocus()
        end
        self:SetShown(shown)
        return shown
    end
    return frame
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
-- Up next
-------------------------------------------------------------------------------

--- One line: the song that follows. For the DJ and their co-DJs, a way to
--- the page where the queue is.
local function buildUpNext(page, anchor)
    local box = UI.Box(page)
    box:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14)
    box:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
    box:SetHeight(30)

    box.label = UI.Label(box, "header", L.UPNEXT_TITLE, "textDim")
    box.label:SetPoint("LEFT", box, "LEFT", 10, 0)

    box.manage = UI.Button(box, L.TAB_DJ, 100, 20, function()
        UI:ShowPage("dj")
    end)
    box.manage:SetStyle("ghost"):SetGlyph("mic", 11)
    box.manage:SetPoint("RIGHT", box, "RIGHT", -5, 0)
    box.manage:SetTip(L.TAB_DJ, L.NOW_MANAGE_TIP)
    box.manage:Hide()

    box.next = UI.Label(box, "body", "")
    box.next:SetPoint("LEFT", box.label, "RIGHT", 12, 0)
    box.next:SetPoint("RIGHT", box.manage, "LEFT", -8, 0)
    box.next:SetWordWrap(false)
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
    -- A song that will not begin at its start says where it will.
    local nextOffset = dj and booth.nextOffset or (not dj and view.nextOffset)
    if text and nextOffset then
        text = text .. "  " .. Theme.Colorize(string.format(L.STARTS_AT, Util.FormatDuration(nextOffset)), "accent")
    end
    if text and dj and booth.nextBy then
        text = text .. "  " .. Theme.Colorize(string.format(L.UPNEXT_REQUESTED_BY, booth.nextBy), "textFaint")
    end
    box.next:SetText(text or (view.onAir and L.UPNEXT_NOTHING or L.UPNEXT_OFF_AIR))
    box.next:SetTextColor(Theme.Color(text and "text" or "textDim"))
    box.manage:SetShown(dj or view.crew == true)
end

-------------------------------------------------------------------------------
-- Who listens to the station heard here
-------------------------------------------------------------------------------

local function createListenerRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.line = row:CreateTexture(nil, "BORDER")
    row.line:SetColorTexture(Theme.Color("borderDim"))
    row.line:SetHeight(1)
    row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    -- A square of colour before each name: the accent for you and the crew.
    row.dot = row:CreateTexture(nil, "ARTWORK")
    row.dot:SetSize(8, 8)
    row.dot:SetPoint("LEFT", row, "LEFT", 8, 0)
    -- The host makes a listener a co-DJ, or no longer one.
    row.codj = UI.Button(row, "", 64, 20, function()
        local item = row.item
        if item then
            ns.SlashCommands.SetCoDJ(item.key, item.crew ~= nil)
        end
    end)
    row.codj:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.name = UI.Label(row, "small", "")
    row.name:SetPoint("LEFT", row.dot, "RIGHT", 10, 0)
    row.name:SetPoint("RIGHT", row.codj, "LEFT", -6, 0)
    row.name:SetWordWrap(false)
    return row
end

local function updateListenerRow(row, listener)
    row.item = listener
    local name = listener.me and string.format(L.WHO_YOU, listener.name) or listener.name
    if listener.crew then
        name = string.format(L.LISTENER_CODJ, name, listener.crew)
    end
    row.name:SetText(name)
    local marked = listener.me or listener.crew
    row.name:SetTextColor(Theme.Color(marked and "accent" or "text"))
    row.dot:SetColorTexture(Theme.Color(marked and "accent" or "borderHover"))
    row.codj:SetShown(listener.hosting == true and not listener.me)
    if listener.crew then
        row.codj:SetLabel(L.STATIONS_CODJ_REMOVE)
        row.codj:SetTip(L.STATIONS_CODJ_REMOVE, L.STATIONS_CODJ_REMOVE_TIP)
    else
        row.codj:SetLabel(L.STATIONS_CODJ_ADD)
        row.codj:SetTip(L.STATIONS_CODJ_ADD, L.STATIONS_CODJ_ADD_TIP)
    end
end

local function buildListeners(page, anchor)
    page.listHeader = UI.Section(page, "", 596)
    page.listHeader:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14)

    page.empty = UI.Label(page, "small", "", "textDim")
    page.empty:SetPoint("TOPLEFT", page.listHeader, "BOTTOMLEFT", 0, -12)
    page.empty:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
    page.empty:SetWordWrap(true)

    page.hint = UI.Label(page, "small", "", "textFaint")
    page.hint:SetSize(596, 30)
    page.hint:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", PAD, 8)
    page.hint:SetWordWrap(true)
    page.hint:SetJustifyV("TOP")

    page.list = UI.List(page, LISTENER_ROW, createListenerRow, updateListenerRow)
    page.list.fallbackHeight = LISTENER_ROW * 6
    page.list:SetPoint("TOPLEFT", page.listHeader, "BOTTOMLEFT", 0, -8)
    page.list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD + 8, 42)
end

--- `audience` is Audience:GetView(): who listens to the station heard here.
local function refreshListeners(page, audience)
    -- A global station's listeners are counted by the website, not named.
    local session = module("Station"):GetSession()
    local global = audience.onAir and session ~= nil and session.room == GLOBAL
    if global then
        local count = 0
        for _, station in ipairs(module("Station"):GetStations(true)) do
            if station.key == session.key then
                count = station.listeners
            end
        end
        page.listHeader:SetText(string.format(L.LISTENERS_HEADER, audience.stationName, count))
    elseif audience.onAir then
        page.listHeader:SetText(string.format(L.LISTENERS_HEADER, audience.stationName, #audience.listeners))
    else
        page.listHeader:SetText(L.LISTENERS_HEADER_NONE)
    end
    -- Who is on the crew: the host's own list, or the one its host said.
    local crew = audience.mine and module("Crew"):GetList() or (session or {}).crew or {}
    for _, listener in ipairs(audience.listeners) do
        listener.hosting = audience.mine
        for index, key in ipairs(crew) do
            if key == listener.key then
                listener.crew = index
            end
        end
    end
    -- No names for a global station: the line below says why.
    page.list:SetItems(global and {} or audience.listeners)
    if not audience.onAir then
        page.empty:SetText(L.LISTENERS_EMPTY_OFF_AIR)
    elseif global then
        page.empty:SetText(L.LISTENERS_GLOBAL)
    elseif #audience.listeners == 0 then
        page.empty:SetText(L.LISTENERS_EMPTY)
    else
        page.empty:SetText("")
    end
    if audience.hidden then
        page.hint:SetText(L.LISTENERS_HINT_HIDDEN)
    else
        page.hint:SetText(audience.onAir and not global and L.LISTENERS_HINT or "")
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
    UI.TuneTip(page.tune)

    local volume = UI.VolumeControls(page)
    volume.mute:SetPoint("BOTTOMRIGHT", page.now, "BOTTOMRIGHT", 0, 1)
    page.volumeControls = volume
    page.mute, page.volume, page.volumeSlider = volume.mute, volume.volume, volume.slider

    page.vote = UI.VoteButton(page, 140, 22, L.VOTE_SKIP, L.VOTE_VOTED)
    page.vote:SetPoint("LEFT", page.tune, "RIGHT", 6, 0)

    -- The DJ's way to an exact spot in a long song: a time, typed. It
    -- stands where a listener's Vote to skip does (a DJ has none to cast).
    page.jump = buildJump(page)
    page.jump:SetPoint("LEFT", page.tune, "RIGHT", 6, 0)

    page.tuneHint = UI.Label(page, "small", "", "textFaint")
    page.tuneHint:SetPoint("LEFT", page.tune, "RIGHT", 8, 0)
    page.tuneHint:SetPoint("RIGHT", volume.left, "LEFT", -8, 0)
    page.tuneHint:SetWordWrap(false)

    page.upnext = buildUpNext(page, page.now)
    buildListeners(page, page.upnext)
    return page
end

--- The card alone, twice a second while the page shows (the clock and bar).
function UI.RefreshNowCard(page, view, booth)
    refreshCard(page.now, view, booth)
end

--- `audience` is who listens to the station heard here (Audience:GetView()).
function UI.RefreshNowPlaying(page, view, booth, audience)
    refreshCard(page.now, view, booth)
    page.tune:SetLabel(view.tunedIn and L.TUNE_OUT or L.TUNE_IN)
    -- Tuned out, Tune in is the thing to do: it is drawn as the main action.
    page.tune:SetStyle(view.tunedIn and "secondary" or "primary")
    page.tune:SetActive(view.tunedIn)
    -- The vote button, when there is a vote to cast, pushes the hint along;
    -- so does the DJ's box for a time to jump to.
    local voting = page.vote:Update(view)
    local jumping = page.jump:Update(view, booth)
    local before = (voting and page.vote) or (jumping and page.jump) or page.tune
    if page.hintAfter ~= before then
        page.hintAfter = before
        page.tuneHint:ClearAllPoints()
        page.tuneHint:SetPoint("LEFT", before, "RIGHT", 8, 0)
        page.tuneHint:SetPoint("RIGHT", page.volumeControls.left, "LEFT", -8, 0)
    end
    if view.elsewhere then
        -- The other room has a set too; say so where the eye already is.
        local also = view.elsewhere.room == "party" and L.NOW_ELSEWHERE_PARTY or L.NOW_ELSEWHERE_GUILD
        page.tuneHint:SetText(string.format(also, view.elsewhere.djName))
    else
        page.tuneHint:SetText(view.crew and L.NOW_CODJ or "")
    end
    UI.RefreshVolume(page.volumeControls)
    refreshUpNext(page.upnext, view, booth)
    refreshListeners(page, audience or module("Audience"):GetView())
end
