-- Guild Listening Party: the My station page of the main window.
--
-- Everything a DJ sets, in one place. Along the top: whether the station is
-- on air and how many listen, the buttons that start it, end it and move it
-- along, and the invitation to post in guild or group chat. On the left,
-- the station's choices: who can listen, its name, the playlist it plays
-- from, votes to skip, and fight music. On the right, the song requests to
-- answer and the queue (for a co-DJ, the host's); before the station
-- starts, how to begin.
--
-- The timing a DJ sets once (crossfade, the pause between songs, how soon a
-- picked song starts) is under Settings, DJ; a button here opens it.

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Util = ns.Util
local L = ns.L

local PAD = 16
local BAND_HEIGHT = 74
local BOOTH_WIDTH = 290
local ROW_GAP = 6
local SECTION_GAP = 12
local DROP_WIDTH = 150
-- The band's foot: the buttons that run the station, each this far from
-- its left edge, and the line of advice after the last of them.
local BAND_PAD = 10
local AIR_WIDTH, SKIP_WIDTH, STOP_WIDTH, FIX_WIDTH = 136, 80, 84, 170
local BUTTON_GAP = 6
local ADVICE_LEFT = BAND_PAD + AIR_WIDTH + BUTTON_GAP + SKIP_WIDTH + BUTTON_GAP + STOP_WIDTH + 12

local function module(name)
    return ns:GetModule(name)
end

-------------------------------------------------------------------------------
-- Choices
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

local function fightOptions()
    return {
        { value = "off", text = L.FIGHT_OFF },
        { value = "boss", text = L.FIGHT_BOSS },
        { value = "combat", text = L.FIGHT_COMBAT },
    }
end

-- The choice of the Playlist drop-down that stands for the player's
-- SoundCloud likes (see Modules/Likes.lua); every other choice is a number.
local LIKES = "likes"

--- "All songs", then every playlist: the song list's, then those saved from
--- SoundCloud. Read afresh each time a menu opens, as the player saves and
--- deletes them. A player signed in to SoundCloud has their likes there as
--- the last choice; the playlist kept of them stands there and not twice.
local function playlistOptions()
    local Likes = module("Likes")
    local signedIn = Likes:Available()
    local kept = signedIn and Likes:Playlist() or nil
    local options = { { value = 0, text = L.PLAYLIST_ALL } }
    for _, playlist in ipairs(module("Library"):GetPlaylists()) do
        if playlist ~= kept then
            options[#options + 1] = { value = playlist.id, text = playlist.name }
        end
    end
    if signedIn then
        options[#options + 1] = { value = LIKES, text = L.BOOTH_PLAYLIST_LIKES }
    end
    return options
end

--- "None", then every playlist, for the fight music.
local function fightPlaylistOptions()
    local options = { { value = 0, text = L.FIGHT_PLAYLIST_NONE } }
    for _, playlist in ipairs(module("Library"):GetPlaylists()) do
        options[#options + 1] = { value = playlist.id, text = playlist.name }
    end
    return options
end

--- A drop-down bound to a setting, one row of the booth.
local function settingRow(box, text, options, key, tip)
    local row = UI.LabeledDropdown(box, text, options, function()
        return ns.Settings:Get(key)
    end, function(value)
        ns.Settings:Set(key, value)
    end, BOOTH_WIDTH - 20, DROP_WIDTH)
    row:SetTip(text, tip)
    return row
end

-------------------------------------------------------------------------------
-- The band along the top: on air or not, and the invitation
-------------------------------------------------------------------------------

--- A button that posts the invitation in `target`'s chat. Its tooltip
--- shows the very line it would post.
local function inviteButton(parent, target, title)
    local button = UI.Button(parent, "", 92, 20, function()
        ns.SlashCommands.Invite(target)
    end)
    button:SetTip(title, function()
        local Invite = module("Invite")
        local lines = { L.INVITE_TIP, Theme.Colorize(Invite:Text(), "text") }
        local wait = Invite:WaitFor(target)
        if wait > 0 then
            lines[#lines + 1] = string.format(L.INVITE_TIP_WAIT, wait)
        end
        return lines
    end)
    return button
end

local function buildBand(page)
    local band = UI.Box(page)
    band:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -12)
    band:SetPoint("TOPRIGHT", page, "TOPRIGHT", -PAD, -12)
    band:SetHeight(BAND_HEIGHT)

    band.inviteParty = inviteButton(band, "party", L.INVITE_PARTY_TITLE)
    band.inviteParty:SetPoint("TOPRIGHT", band, "TOPRIGHT", -10, -10)
    band.inviteGuild = inviteButton(band, "guild", L.INVITE_GUILD_TITLE)
    band.inviteGuild:SetPoint("RIGHT", band.inviteParty, "LEFT", -6, 0)
    band.inviteGuild:SetLabel(L.INVITE_GUILD)

    -- A square marker and a line, in the accent while the station is on air.
    band.dot = band:CreateTexture(nil, "ARTWORK")
    band.dot:SetSize(6, 6)
    band.dot:SetPoint("TOPLEFT", band, "TOPLEFT", 10, -17)
    band.status = UI.Label(band, "strong", "", "textDim")
    band.status:SetPoint("LEFT", band.dot, "RIGHT", 7, 0)
    band.status:SetPoint("RIGHT", band.inviteGuild, "LEFT", -10, 0)
    band.status:SetWordWrap(false)
    return band
end

local function refreshBand(band, view, booth)
    local text, color = L.STATUS_OFF_AIR, "textFaint"
    if booth.onAir then
        text = string.format(L.DJ_STATUS_ON_AIR, booth.stationName, booth.listeners or 0)
        color = "accent"
    elseif booth.checking then
        text = L.BOOTH_MSG_CHECKING
        color = "textDim"
    elseif view.crew then
        text = string.format(L.DJ_STATUS_CODJ, view.stationName)
        color = "accent"
    end
    band.status:SetText(text)
    band.status:SetTextColor(Theme.Color(color))
    band.dot:SetColorTexture(Theme.Color(color))

    -- An invitation goes to a chat the player is in.
    local Invite = module("Invite")
    band.inviteGuild:SetUsable(Invite:ChatFor("guild") ~= nil)
    local group = Invite:ChatFor("party")
    band.inviteParty:SetLabel(group == "RAID" and L.INVITE_RAID or L.INVITE_PARTY)
    band.inviteParty:SetUsable(group ~= nil)
end

-------------------------------------------------------------------------------
-- The booth: starting and ending the station, and its choices
-------------------------------------------------------------------------------

-- What stands in the way of going on air, where a click can clear it.
local FIXES = {
    signin = {
        label = "MUSIC_SIGN_IN",
        tip = "SC_SIGN_IN_TIP",
        run = function()
            ns.SlashCommands.SignIn()
        end,
    },
    noapp = {
        label = "WELCOME_GET_APP",
        tip = "WELCOME_GET_APP_TIP",
        run = function()
            UI:ShowAppLink()
        end,
    },
}

local function buildBooth(page, band)
    local box = UI.Box(page)
    box:SetPoint("TOPLEFT", band, "BOTTOMLEFT", 0, -10)
    box:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", PAD, 14)
    box:SetWidth(BOOTH_WIDTH)
    local rowWidth = BOOTH_WIDTH - 20

    -- In the band: the buttons that run the station, and a line of advice.
    box.air = UI.Button(band, "", AIR_WIDTH, 24, function()
        -- A name still being typed goes on air with the station.
        if box.name:IsShown() then
            box.name.keep()
        end
        ns.SlashCommands.ToggleAir()
    end)
    box.air:SetPoint("BOTTOMLEFT", band, "BOTTOMLEFT", BAND_PAD, 10)
    box.air:SetTip(function()
        return module("Booth"):IsOnAir() and L.BOOTH_END_STATION or L.BOOTH_START_STATION
    end, function()
        return module("Booth"):IsOnAir() and L.BOOTH_END_TIP or L.BOOTH_START_TIP
    end)

    box.skip = UI.Button(band, L.BOOTH_SKIP, SKIP_WIDTH, 24, function()
        ns.SlashCommands.BoothResult(module("Booth"):Skip())
    end)
    box.skip:SetPoint("LEFT", box.air, "RIGHT", BUTTON_GAP, 0)
    box.skip:SetTip(L.BOOTH_SKIP, L.BOOTH_SKIP_TIP)

    box.stop = UI.Button(band, L.BOOTH_STOP, STOP_WIDTH, 24, function()
        ns.SlashCommands.BoothResult(module("Booth"):Stop())
    end)
    box.stop:SetPoint("LEFT", box.skip, "RIGHT", BUTTON_GAP, 0)
    box.stop:SetTip(L.BOOTH_STOP, L.BOOTH_STOP_TIP)

    -- Two lines at most, level with the buttons.
    box.next = UI.Label(band, "small", "", "textDim")
    box.next:SetPoint("BOTTOMLEFT", band, "BOTTOMLEFT", ADVICE_LEFT, 9)
    box.next:SetPoint("BOTTOMRIGHT", band, "BOTTOMRIGHT", -BAND_PAD, 9)
    box.next:SetHeight(26)
    box.next:SetWordWrap(true)

    -- For somebody who cannot go on air: why not, and the button that
    -- clears it where there is one (sign in, get the app).
    box.fix = UI.Button(band, "", FIX_WIDTH, 24, function()
        local fix = FIXES[box.fixKey or ""]
        if fix then
            fix.run()
        end
    end)
    box.fix:SetStyle("primary")
    box.fix:SetPoint("BOTTOMLEFT", band, "BOTTOMLEFT", BAND_PAD, 10)
    box.fix:Hide()
    box.hint = UI.Label(band, "small", "", "textDim")
    box.hint:SetHeight(26)
    box.hint:SetWordWrap(true)

    -- Shown only to somebody who could play for more than one: their guild,
    -- the party they are in, everybody.
    box.room = UI.LabeledDropdown(box, L.BOOTH_ROOM, roomOptions, function()
        return module("Booth"):GetRoom()
    end, function(value)
        ns.Settings:Set("djRoom", value)
    end, rowWidth, DROP_WIDTH)
    box.room:SetTip(L.BOOTH_ROOM, L.BOOTH_ROOM_TIP)
    box.room:Hide()
    box.roomShown = false

    -- A guild's or a global station has a name, which its DJ may change at
    -- any time (a party's station plays as it always did).
    box.name = CreateFrame("Frame", nil, box)
    box.name:SetSize(rowWidth, 22)
    box.name.label = UI.Label(box.name, "small", L.BOOTH_NAME)
    box.name.label:SetPoint("LEFT", box.name, "LEFT", 0, 0)
    box.name.box = UI.TextBox(box.name, DROP_WIDTH, ns.Constants.STATION_NAME_BYTES, "")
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

    -- What the station plays.
    box.musicHeader = UI.Section(box, L.DJ_HEADER_MUSIC, rowWidth)
    box.timing = UI.Button(box, L.DJ_TIMING, 74, 18, function()
        UI:ShowSettings("dj")
    end)
    box.timing:SetStyle("ghost"):SetGlyph("sliders", 10)
    box.timing:SetPoint("RIGHT", box.musicHeader, "RIGHT", 0, 1)
    box.timing:SetTip(L.DJ_TIMING, L.DJ_TIMING_TIP)

    box.playlist = UI.LabeledDropdown(box, L.BOOTH_PLAYLIST, playlistOptions, function()
        local Likes = module("Likes")
        if Likes:Available() and Likes:IsChosen() then
            return LIKES
        end
        local playlist = module("Library"):GetPlaylist(ns.Settings:Get("playlist"))
        return playlist and playlist.id or 0
    end, function(value)
        if value == LIKES then
            -- Asked of SoundCloud now, and picked when they have come.
            module("Likes"):Use()
        else
            ns.Settings:Set("playlist", value)
        end
    end, rowWidth, DROP_WIDTH)
    box.playlist:SetTip(L.BOOTH_PLAYLIST, L.BOOTH_PLAYLIST_TIP)
    box.autoplay = settingRow(box, L.BOOTH_AUTOPLAY, autoplayOptions(), "autoplay", L.BOOTH_AUTOPLAY_TIP)
    box.skipVotes = settingRow(box, L.BOOTH_SKIP_VOTES, skipOptions(), "skipVotes", L.BOOTH_SKIP_VOTES_TIP)

    -- Fight music: another playlist for the listeners while they fight.
    box.fightHeader = UI.Section(box, L.FIGHT_MUSIC, rowWidth)
    box.fightMode = settingRow(box, L.DJ_FIGHT_MODE, fightOptions(), "fightMode", L.SET_FIGHT_MODE_TIP)
    box.fightPlaylist =
        settingRow(box, L.SET_FIGHT_PLAYLIST, fightPlaylistOptions, "fightPlaylist", L.SET_FIGHT_PLAYLIST_TIP)
    box.fightHint = UI.Label(box, "small", "", "textFaint")
    box.fightHint:SetWidth(rowWidth)
    box.fightHint:SetWordWrap(false)
    -- Where each fight song begins is said on the Music page, on the fight
    -- playlist's rows: one click away.
    box.fightStarts = UI.Button(box, L.DJ_FIGHT_STARTS, 100, 18, function()
        local playlist = module("Library"):GetPlaylist(ns.Settings:Get("fightPlaylist"))
        if playlist then
            UI:ShowPage("music")
            UI.ShowMusicSource(UI:GetWindow().pages.music, "playlist:" .. playlist.id)
        end
    end)
    box.fightStarts:SetStyle("ghost"):SetGlyph("sliders", 10)
    box.fightStarts:SetPoint("RIGHT", box.fightHeader, "RIGHT", 0, 1)
    box.fightStarts:SetTip(L.DJ_FIGHT_STARTS, L.DJ_FIGHT_STARTS_TIP)
    box.fightStarts:Hide()
    return box
end

--- Stacks the booth's rows, those showing, from the top of the box.
local function layoutBooth(box, pickRoom, naming, running, voting)
    local layout = table.concat({ tostring(pickRoom), tostring(naming), tostring(running), tostring(voting) }, ",")
    if box.layout == layout then
        return
    end
    box.layout = layout
    local above
    local function put(control, gap)
        control:ClearAllPoints()
        if above then
            control:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -gap)
        else
            control:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -10)
        end
        above = control
    end
    box.roomShown = pickRoom
    box.room:SetShown(pickRoom)
    box.name:SetShown(naming)
    if pickRoom then
        put(box.room, ROW_GAP)
    end
    if naming then
        put(box.name, ROW_GAP)
    end
    for _, control in ipairs({
        box.musicHeader,
        box.timing,
        box.playlist,
        box.autoplay,
        box.fightHeader,
        box.fightMode,
        box.fightPlaylist,
        box.fightHint,
    }) do
        control:SetShown(running)
        -- A heading's line is a texture of its own.
        if control.line then
            control.line:SetShown(running)
        end
    end
    box.skipVotes:SetShown(running and voting)
    if not running then
        return
    end
    put(box.musicHeader, SECTION_GAP)
    put(box.playlist, 10)
    put(box.autoplay, ROW_GAP)
    if voting then
        put(box.skipVotes, ROW_GAP)
    end
    put(box.fightHeader, SECTION_GAP)
    put(box.fightMode, 10)
    put(box.fightPlaylist, ROW_GAP)
    put(box.fightHint, ROW_GAP)
end

--- The line of advice beside the buttons, and its colour.
local function adviceFor(booth, fightUnset)
    local guild = booth.room == "guild"
    local global = booth.room == "global"
    if fightUnset then
        -- Fight music is on with nothing to play: say so before anything else.
        return L.DJ_FIGHT_NO_PLAYLIST, "warn"
    end
    if booth.onAir then
        if booth.votes and booth.votes > 0 then
            return string.format(L.BOOTH_VOTES, booth.votes, booth.voteOf), "textDim"
        end
        return global and L.BOOTH_ON_AIR_GLOBAL_HINT or L.BOOTH_ON_AIR_HINT, "textDim"
    elseif #booth.queue > 0 and not booth.full then
        -- Songs picked on Music wait for the station: starting it is next.
        return string.format(L.BOOTH_NEXT_LINED_UP, #booth.queue), "text"
    elseif global then
        return L.BOOTH_NEXT_OFF_AIR_GLOBAL, "textDim"
    elseif not guild then
        return L.BOOTH_NEXT_OFF_AIR_PARTY, "textDim"
    elseif booth.full then
        return L.BOOTH_NEXT_FULL, "warn"
    end
    return booth.tier == 1 and L.BOOTH_NEXT_OPEN_DECKS or L.BOOTH_NEXT_OFF_AIR, "textDim"
end

local function refreshBooth(box, band, booth)
    local shown = booth.canDJ or booth.onAir
    local guild = booth.room == "guild"
    local global = booth.room == "global"
    -- The "Who can listen" row comes and goes with the choice it offers
    -- (also for a player who picked the global room but cannot go on air
    -- there yet: they may pick another), and the name with the guild and
    -- global rooms. A global station takes no votes.
    local offered = 0
    for _, open in pairs(booth.rooms) do
        offered = offered + (open and 1 or 0)
    end
    local pickRoom = (shown or global) and offered >= 2
    local naming = shown and (guild or global)
    layoutBooth(box, pickRoom, naming, shown, not global)

    for _, control in ipairs({ box.air, box.stop, box.skip, box.next }) do
        control:SetShown(shown)
    end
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
        -- The button that clears it, where there is one, before the words.
        local fix = FIXES[booth.reason or ""]
        box.fixKey = fix and booth.reason or nil
        box.fix:SetShown(fix ~= nil)
        if fix then
            box.fix:SetLabel(L[fix.label])
            box.fix:SetTip(L[fix.label], L[fix.tip])
        end
        box.hint:ClearAllPoints()
        box.hint:SetPoint("BOTTOMLEFT", band, "BOTTOMLEFT", BAND_PAD + (fix and FIX_WIDTH + 12 or 0), 9)
        box.hint:SetPoint("BOTTOMRIGHT", band, "BOTTOMRIGHT", -BAND_PAD, 9)
        if pickRoom then
            box.room:Refresh()
            box.room.button:SetUsable(true)
        end
        return
    end
    box.fixKey = nil
    box.fix:Hide()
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
        box.air:SetLabel(L.BOOTH_END_STATION)
    else
        box.air:SetLabel(booth.checking and L.BOOTH_CHECKING or L.BOOTH_START_STATION)
    end
    -- Starting the station is the main action; ending it is a red one.
    box.air:SetStyle(booth.onAir and "danger" or "primary")
    box.air:SetUsable(not booth.checking and not booth.full)
    box.stop:SetUsable(booth.onAir and booth.trackId ~= 0)
    box.skip:SetUsable(booth.onAir)
    for _, row in ipairs({ box.playlist, box.autoplay, box.skipVotes, box.fightMode, box.fightPlaylist }) do
        row:Refresh()
    end

    -- Fight music with no playlist plays nothing: the row says what is
    -- missing, and so does the line of advice.
    local fighting = ns.Settings:Get("fightMode") ~= "off"
    local fightList = module("Library"):GetPlaylist(ns.Settings:Get("fightPlaylist"))
    local fightUnset = fighting and fightList == nil
    if fightUnset then
        box.fightHint:SetText(L.DJ_FIGHT_HINT_UNSET)
    else
        box.fightHint:SetText(fighting and L.DJ_FIGHT_HINT_ON or L.DJ_FIGHT_HINT_OFF)
    end
    box.fightHint:SetTextColor(Theme.Color(fightUnset and "warn" or "textFaint"))
    -- With a fight playlist picked: the way to its songs' start times.
    box.fightStarts:SetShown(box.fightHeader:IsShown() and fightList ~= nil)

    local text, color = adviceFor(booth, fightUnset)
    box.next:SetText(text)
    box.next:SetTextColor(Theme.Color(color))
end

-------------------------------------------------------------------------------
-- Requests and the queue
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
    -- Asked for from a time in the song: it is queued to begin there.
    if request.offset then
        text = text .. "  " .. Theme.Colorize(string.format(L.STARTS_AT, Util.FormatDuration(request.offset)), "accent")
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
    -- A song that does not begin at its start says where it does: the
    -- DJ's own queue by place, a station's queue (a co-DJ's view) by entry.
    local offset = track.queuedOffset or (row.list.queueOffsets and row.list.queueOffsets[index])
    if offset then
        text = text .. "  " .. Theme.Colorize(string.format(L.STARTS_AT, Util.FormatDuration(offset)), "accent")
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

    box.header = UI.Section(box, L.UPNEXT_TITLE, 260)
    box.header:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -10)
    box.header:SetPoint("RIGHT", box, "RIGHT", -10, 0)

    -- Songs come from the Music page: one click away.
    box.add = UI.Button(box, L.DJ_ADD_SONGS, 88, 18, function()
        UI:ShowPage("music")
    end)
    box.add:SetGlyph("plus", 10)
    box.add:SetPoint("RIGHT", box.header, "RIGHT", 0, 1)
    box.add:SetTip(L.DJ_ADD_SONGS, L.DJ_ADD_SONGS_TIP)

    -- Before the station starts: how to begin.
    box.guide = UI.Label(box, "small", L.DJ_GUIDE, "textDim")
    box.guide:SetPoint("TOPLEFT", box.header, "BOTTOMLEFT", 0, -12)
    box.guide:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -10, 10)
    box.guide:SetWordWrap(true)
    box.guide:SetJustifyV("TOP")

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
    box.clear:SetTip(L.BOOTH_CLEAR_QUEUE, L.BOOTH_CLEAR_QUEUE_TIP)

    box.list = UI.List(box, 20, createQueueRow, updateQueueRow)
    box.list.fallbackHeight = 120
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
    -- A co-DJ sees the station's requests and queue too; the queue is the
    -- host's to reorder, and taking requests is the host's to decide.
    local crew = not dj and view.crew == true
    local running = dj or crew
    -- Off air, the songs lined up on Music wait here for the station to
    -- start: listed as the queue they become, in place of the guide.
    local waiting = not running and #booth.queue > 0
    box.header:SetText(running and L.UPNEXT_TITLE or (waiting and L.DJ_LINED_UP_TITLE or L.DJ_GUIDE_TITLE))
    box.guide:SetShown(not running and not waiting)
    box.add:SetShown(running or booth.canDJ == true)
    box.next:SetShown(running or waiting)

    local next = dj and booth.next or view.nextTrack
    local text = describe(next)
    local nextOffset = dj and booth.nextOffset or (not dj and view.nextOffset)
    if text and nextOffset then
        text = text .. "  " .. Theme.Colorize(string.format(L.STARTS_AT, Util.FormatDuration(nextOffset)), "accent")
    end
    if text and dj and booth.nextBy then
        text = text .. "  " .. Theme.Colorize(string.format(L.UPNEXT_REQUESTED_BY, booth.nextBy), "textFaint")
    end
    if waiting then
        box.next:SetText(L.DJ_LINED_UP_HINT)
        box.next:SetTextColor(Theme.Color("textDim"))
    else
        box.next:SetText(text or L.UPNEXT_NOTHING)
        box.next:SetTextColor(Theme.Color(text and "text" or "textDim"))
    end

    -- The queue stands under the requests, or right under the line above
    -- when there are none to show.
    box.queueHeader:ClearAllPoints()
    if waiting then
        box.queueHeader:SetPoint("TOPLEFT", box.next, "BOTTOMLEFT", 0, -12)
    else
        box.queueHeader:SetPoint("TOPLEFT", box.requestsHeader, "BOTTOMLEFT", 0, -64)
    end
    box.queueHeader:SetShown(running or waiting)
    box.clear:SetShown((dj or waiting) and #booth.queue > 0)
    box.list:SetShown(running or waiting)
    box.take:SetShown(dj)
    local requests = running and module("Requests"):GetPending() or {}
    for _, control in ipairs({ box.requestsHeader, box.requests }) do
        control:SetShown(running)
    end
    box.requestsEmpty:SetShown(running and #requests == 0)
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
                queuedOffset = entry.offset,
            }
        end
        box.requestsHeader:SetText(string.format(L.UPNEXT_REQUESTS, #requests))
        box.requestsEmpty:SetText(L.UPNEXT_REQUESTS_NONE)
        box.queueHeader:SetText(string.format(L.UPNEXT_STATION_QUEUE, #queue))
        box.list.queueBy, box.list.queueOffsets = nil, nil
        box.list:SetItems(queue)
        box.hint:SetText(L.NOW_CODJ)
    elseif dj then
        box.requestsHeader:SetText(string.format(L.UPNEXT_REQUESTS, #requests))
        box.requestsEmpty:SetText(booth.takeRequests and L.UPNEXT_REQUESTS_NONE or L.CMD_MSG_REQUESTS_OFF)
        box.take:Refresh()
        box.queueHeader:SetText(string.format(L.UPNEXT_QUEUE, #booth.queue))
        box.list.queueBy, box.list.queueOffsets = booth.queueBy, booth.queueOffsets
        box.list:SetItems(booth.queue)
        box.hint:SetText(#booth.queue == 0 and L.UPNEXT_HINT_EMPTY or L.UPNEXT_HINT_DJ)
    elseif waiting then
        box.queueHeader:SetText(string.format(L.UPNEXT_QUEUE, #booth.queue))
        box.list.queueBy, box.list.queueOffsets = nil, booth.queueOffsets
        box.list:SetItems(booth.queue)
        box.hint:SetText("")
    else
        box.list:SetItems({})
        box.hint:SetText("")
    end
end

-------------------------------------------------------------------------------
-- The page
-------------------------------------------------------------------------------

function UI.BuildMyStation(page)
    page.band = buildBand(page)
    page.booth = buildBooth(page, page.band)
    page.upnext = buildUpNext(page, page.booth)
    return page
end

function UI.RefreshMyStation(page, view, booth)
    refreshBand(page.band, view, booth)
    refreshBooth(page.booth, page.band, booth)
    refreshUpNext(page.upnext, view, booth)
end
