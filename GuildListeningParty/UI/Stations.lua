-- Guild Listening Party: the Stations page of the main window.
--
-- Every station the player can hear, in one list: their party's, their
-- guild's, and the global ones (for everybody with the addon and the
-- companion app; docs/GLOBAL.md). Each row says which room it is for;
-- buttons at the top show all of them or one room only. An empty list says
-- why, with the button that changes it (start a station, get the app).
-- Who listens to the station heard here is on the Now Playing page.
--
-- The guild's and the party's stations are the ones this copy hears
-- (Modules/Station.lua). The global ones come from a list the companion
-- app asks the website for while this page is open (Modules/Global.lua).

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local L = ns.L

local STATION_ROW = 44
local STATION_ROWS = 7
local PAD = 16
local SIGN_IN_WIDTH = 150
local GLOBAL = "global"
-- The list's order: the party's station, the guild's, the global ones.
local ROOM_ORDER = { party = 1, guild = 2, global = 3 }
local FILTERS = { "all", "guild", "party", "global" }
-- A global list younger than this is shown as it is when a filter is
-- picked; an older one is asked for again.
local LIST_FRESH = 15

local function module(name)
    return ns:GetModule(name)
end

-------------------------------------------------------------------------------
-- The stations
-------------------------------------------------------------------------------

--- Every station to show, whatever the filter: those this copy hears (its
--- own global station and the global one heard here included), then the
--- global ones of the list it does not hear. Each:
---   key, room, id, name, djName, listeners, trackId, song, tuned, mine,
---   pending (a global one picked, on its way), lost, crewMine
local function collect()
    local items, seen = {}, {}
    for _, station in ipairs(module("Station"):GetStations(true)) do
        local song = ""
        if station.lost then
            song = L.STATIONS_LOST
        elseif station.track then
            song = station.track.title
        elseif station.trackId then
            song = L.NOW_UNKNOWN_SONG
        end
        station.song = song
        items[#items + 1] = station
        seen[station.key] = true
    end
    for _, item in ipairs(module("Global"):GetList()) do
        if not seen[item.key] then
            local track = item.track ~= 0 and item.track or nil
            local song = item.title ~= "" and item.title or (track and L.NOW_UNKNOWN_SONG) or ""
            items[#items + 1] = {
                key = item.key,
                room = GLOBAL,
                id = item.station,
                name = item.name,
                djName = item.dj,
                listeners = item.listeners or 0,
                trackId = track,
                song = song,
                tuned = item.tuned,
                pending = item.pending,
                mine = item.mine,
            }
            seen[item.key] = true
        end
    end
    table.sort(items, function(a, b)
        if a.room ~= b.room then
            return (ROOM_ORDER[a.room] or 9) < (ROOM_ORDER[b.room] or 9)
        end
        if a.room == GLOBAL and a.listeners ~= b.listeners then
            return a.listeners > b.listeners -- the busiest global ones first
        end
        if a.id ~= b.id then
            return a.id < b.id
        end
        return a.key < b.key
    end)
    return items
end

local function createStationRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.fill = UI.Fill(row, "BACKGROUND", "panel")
    row.line = row:CreateTexture(nil, "BORDER")
    row.line:SetColorTexture(Theme.Color("borderDim"))
    row.line:SetHeight(1)
    row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.cover = UI.Cover(row, 30)
    row.cover:SetPoint("LEFT", row, "LEFT", 8, 0)

    -- At the right: End (a guild station, for officers) or Report (a
    -- global one), never both.
    row.close = UI.Button(row, L.STATIONS_END, 44, 22, function()
        local item = row.item
        if item then
            UI.Confirm(string.format(L.STATIONS_CONFIRM_END, item.name), function()
                ns.SlashCommands.CloseStation(item.key)
            end)
        end
    end)
    row.close:SetStyle("danger")
    row.close:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.close:SetTip(L.STATIONS_END, L.STATIONS_END_TIP)

    row.report = UI.Button(row, L.GLOBAL_REPORT, 58, 22, function()
        local item = row.item
        if item then
            ns.SlashCommands.ReportGlobal(item.id, item.name)
        end
    end)
    row.report:SetStyle("ghost")
    row.report:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.report:SetTip(L.GLOBAL_REPORT, L.GLOBAL_REPORT_TIP)

    row.tune = UI.Button(row, L.STATIONS_TUNE, 66, 22, function()
        local item = row.item
        if not item then
            return
        end
        if item.room == GLOBAL and not module("Station"):Knows(GLOBAL, item.id) then
            ns.SlashCommands.TuneGlobal(item.id)
        else
            ns.SlashCommands.TuneTo(item.key)
        end
    end)
    row.tune:SetTip(L.STATIONS_TUNE, L.STATIONS_TUNE_TIP)

    -- The station heard here (or the player's own, or a global one on its
    -- way): a tag where its Tune in would be.
    row.marker = CreateFrame("Frame", nil, row)
    row.marker:SetSize(72, 22)
    row.marker.fill = UI.Fill(row.marker, "BACKGROUND", "accentDim")
    row.marker.dot = row.marker:CreateTexture(nil, "ARTWORK")
    row.marker.dot:SetColorTexture(Theme.Color("accent"))
    row.marker.dot:SetSize(6, 6)
    row.marker.dot:SetPoint("LEFT", row.marker, "LEFT", 9, 0)
    row.marker.label = UI.Label(row.marker, "button", L.STATIONS_HEARD, "accent")
    row.marker.label:SetPoint("LEFT", row.marker.dot, "RIGHT", 6, 0)

    row.count = UI.Label(row, "small", "", "textFaint")
    row.count:SetPoint("RIGHT", row.tune, "LEFT", -12, 0)
    row.count:SetWidth(80)
    row.count:SetJustifyH("RIGHT")

    -- The station's name above; the room it is for, its DJ and song below.
    row.name = UI.Label(row, "strong", "")
    row.name:SetPoint("TOPLEFT", row.cover, "TOPRIGHT", 10, 0)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -10, 0)
    row.name:SetWordWrap(false)

    row.room = CreateFrame("Frame", nil, row)
    row.room:SetSize(44, 12)
    row.room:SetPoint("BOTTOMLEFT", row.cover, "BOTTOMRIGHT", 10, 1)
    row.room.fill = UI.Fill(row.room, "BACKGROUND", "panelHover")
    row.room.label = UI.Label(row.room, "eyebrow", "", "textDim")
    row.room.label:SetPoint("CENTER", row.room, "CENTER", 0, 0)

    row.dj = UI.Label(row, "small", "", "textDim")
    row.dj:SetPoint("LEFT", row.room, "RIGHT", 6, 0)
    row.dj:SetWidth(110)
    row.dj:SetWordWrap(false)

    row.song = UI.Label(row, "small", "", "textFaint")
    row.song:SetPoint("LEFT", row.dj, "RIGHT", 8, 0)
    row.song:SetPoint("RIGHT", row.count, "LEFT", -10, 0)
    row.song:SetWordWrap(false)
    return row
end

local ROOM_TAGS = { guild = "ROOM_TAG_GUILD", party = "ROOM_TAG_PARTY", global = "ROOM_TAG_GLOBAL" }

local function updateStationRow(row, station)
    row.item = station
    local global = station.room == GLOBAL
    local marked = station.tuned or station.mine or station.pending
    local name = station.name
    if station.mine then
        name = string.format(L.STATIONS_YOURS, name)
    end
    if station.crewMine then
        name = string.format(L.STATIONS_CODJ, name)
    end
    row.name:SetText(name)
    row.name:SetTextColor(Theme.Color(station.tuned and "accent" or "text"))
    row.cover:SetTrack(station.trackId)
    local r, g, b = Theme.Color(station.tuned and "panelRaised" or "panel")
    row.fill:SetColorTexture(r, g, b, 1)
    row.room.label:SetText(L[ROOM_TAGS[station.room] or "ROOM_TAG_GUILD"])
    row.dj:SetText(station.djName or "")
    row.song:SetText(station.song or "")
    row.count:SetText(string.format(L.STATIONS_LISTENING, station.listeners or 0))

    -- End for a guild station an officer may end; Report for somebody
    -- else's global one. Tune in sits left of whichever there is.
    row.close:SetShown(station.closable == true)
    row.report:SetShown(global and not station.mine)
    local right = global and row.report or row.close
    row.tune:ClearAllPoints()
    row.tune:SetPoint("RIGHT", right, "LEFT", -6, 0)
    row.marker:ClearAllPoints()
    row.marker:SetPoint("RIGHT", right, "LEFT", -6, 0)

    row.marker:SetShown(marked)
    if station.mine then
        row.marker.label:SetText(L.GLOBAL_YOURS)
    elseif station.pending then
        row.marker.label:SetText(L.GLOBAL_TUNING)
    else
        row.marker.label:SetText(L.STATIONS_HEARD)
    end
    -- Tune in: any station but the one heard here (and the player's own).
    row.tune:SetShown(not marked)
    row.tune:SetUsable(station.canTune)
    row.tune:SetTip(L.STATIONS_TUNE, global and L.GLOBAL_TUNE_TIP or L.STATIONS_TUNE_TIP)
end

-------------------------------------------------------------------------------
-- The page
-------------------------------------------------------------------------------

local FILTER_TEXT = {
    all = "STATIONS_FILTER_ALL",
    guild = "ROOM_TAG_GUILD",
    party = "ROOM_TAG_PARTY",
    global = "ROOM_TAG_GLOBAL",
}
local FILTER_TIP = {
    all = "STATIONS_FILTER_ALL_TIP",
    guild = "STATIONS_FILTER_GUILD_TIP",
    party = "STATIONS_FILTER_PARTY_TIP",
    global = "STATIONS_FILTER_GLOBAL_TIP",
}

-- What an empty list offers: the button that fills it, under the line
-- that says why it is empty.
local ACTIONS = {
    start = {
        label = "FIX_START",
        tip = "FIX_START_TIP",
        style = "primary",
        run = function(page)
            -- The station would be for the room this list is showing.
            if page.filter ~= "all" and not module("Booth"):IsOnAir() then
                ns.Settings:Set("djRoom", page.filter)
            end
            UI:ShowPage("dj")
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
    retry = {
        label = "STATIONS_RETRY",
        tip = "STATIONS_RETRY_TIP",
        run = function()
            module("Global"):Refresh(0)
            UI:Refresh()
        end,
    },
}

function UI.BuildStations(page)
    page.filter = "all"

    page.stationsHeader = UI.Section(page, "", 300)
    page.stationsHeader:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -14)

    -- All, Guild, Party, Global: square buttons at the top right; the one
    -- showing is filled.
    page.filters = {}
    local previous
    for index = #FILTERS, 1, -1 do
        local value = FILTERS[index]
        local button = UI.Button(page, L[FILTER_TEXT[value]], 58, 22, function()
            page.filter = value
            if value == "all" or value == GLOBAL then
                module("Global"):Refresh(LIST_FRESH)
            end
            UI:Refresh()
        end)
        button:SetTip(L[FILTER_TEXT[value]], L[FILTER_TIP[value]])
        if previous then
            button:SetPoint("RIGHT", previous, "LEFT", -4, 0)
        else
            button:SetPoint("TOPRIGHT", page, "TOPRIGHT", -PAD, -8)
        end
        page.filters[value] = button
        previous = button
    end

    page.stations = UI.List(page, STATION_ROW, createStationRow, updateStationRow)
    page.stations.fallbackHeight = STATION_ROW * STATION_ROWS
    page.stations:SetPoint("TOPLEFT", page.stationsHeader, "BOTTOMLEFT", 0, -10)
    page.stations:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD + 8, 44)

    -- Nothing on air: why, and the button that changes it.
    page.stationsEmpty = UI.Label(page, "small", L.STATIONS_EMPTY, "textDim")
    page.stationsEmpty:SetPoint("TOPLEFT", page.stationsHeader, "BOTTOMLEFT", 0, -12)
    page.stationsEmpty:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
    page.stationsEmpty:SetWordWrap(true)
    page.action = UI.Button(page, "", 150, 24, function()
        local action = ACTIONS[page.actionKey or ""]
        if action then
            action.run(page)
        end
    end)
    page.action:SetPoint("TOPLEFT", page.stationsEmpty, "BOTTOMLEFT", 0, -12)
    page.action:Hide()

    -- Along the foot: how picking a station works, and for somebody who
    -- could play a global station once signed in, the way to sign in.
    page.signIn = UI.Button(page, L.MUSIC_SIGN_IN, SIGN_IN_WIDTH, 22, function()
        ns.SlashCommands.SignIn()
    end)
    page.signIn:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD, 12)
    page.signIn:SetTip(L.MUSIC_SIGN_IN, L.SC_SIGN_IN_TIP)
    page.signIn:Hide()
    page.hint = UI.Label(page, "small", "", "textFaint")
    page.hint:SetHeight(30)
    page.hint:SetWordWrap(true)
    page.hint:SetJustifyV("TOP")
    return page
end

--- What the list says when a filter shows nothing, and the key of the
--- button that goes with it (ACTIONS), if there is one.
local function emptyState(filter, booth)
    local rooms = booth.rooms
    local offAir = not booth.onAir
    if filter == GLOBAL then
        local state = module("Global"):GetListState()
        if state == "none" then
            if module("Companion"):GetView().status == "ready" then
                return L.GLOBAL_EMPTY_OLD_APP
            end
            return L.GLOBAL_EMPTY_NO_APP, "app"
        elseif state == "loading" then
            return L.GLOBAL_EMPTY_LOADING
        elseif state == "failed" then
            return L.GLOBAL_EMPTY_FAILED, "retry"
        end
        return L.GLOBAL_EMPTY, offAir and rooms.global and "start" or nil
    elseif filter == "guild" then
        return L.STATIONS_EMPTY_GUILD, offAir and rooms.guild and "start" or nil
    elseif filter == "party" then
        if not module("Roster"):InGroup() then
            return L.STATIONS_EMPTY_NO_PARTY
        end
        return L.STATIONS_EMPTY_PARTY, offAir and rooms.party and "start" or nil
    end
    return L.STATIONS_EMPTY, offAir and (rooms.guild or rooms.party or rooms.global) and "start" or nil
end

function UI.RefreshStations(page)
    local Booth = module("Booth")
    local booth = Booth:GetView()
    local officer = Booth:GetTier("guild") == 2
    local onAir = booth.onAir
    local filter = page.filter or "all"
    local shown = {}
    for _, station in ipairs(collect()) do
        if filter == "all" or station.room == filter then
            station.canTune = not onAir
            station.closable = officer and station.room == "guild" and not station.mine
            shown[#shown + 1] = station
        end
    end
    for value, button in pairs(page.filters) do
        button:SetStyle(value == filter and "secondary" or "ghost")
    end
    page.stationsHeader:SetText(string.format(L.STATIONS_HEADER, #shown))
    page.stations:SetItems(shown)

    local empty = #shown == 0
    local text, actionKey = emptyState(filter, booth)
    local action = empty and ACTIONS[actionKey or ""] or nil
    page.stationsEmpty:SetText(text)
    page.stationsEmpty:SetShown(empty)
    page.actionKey = action and actionKey or nil
    page.action:SetShown(action ~= nil)
    if action then
        page.action:SetLabel(L[action.label])
        page.action:SetStyle(action.style or "secondary")
        page.action:SetTip(L[action.label], L[action.tip])
    end

    -- The foot of the page. On air, the Tune in buttons are greyed: say why.
    local _, why = module("Global"):CanDJ()
    local signIn = filter == GLOBAL and why == "signin" and not onAir
    if onAir then
        page.hint:SetText(L.STATIONS_HINT_ON_AIR)
    elseif filter == GLOBAL then
        page.hint:SetText(signIn and L.GLOBAL_HINT_SIGNIN or L.GLOBAL_HINT)
    else
        -- The rule that picks a station, as the player has set it.
        local auto = ns.Settings:Get("autoGlobal") and module("Global"):IsAvailable()
        page.hint:SetText(auto and L.STATIONS_HINT or L.STATIONS_HINT_NO_AUTO)
    end
    page.signIn:SetShown(signIn)
    -- The line stops short of the button, when it shows.
    page.hint:ClearAllPoints()
    page.hint:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", PAD, 8)
    page.hint:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -PAD - (signIn and SIGN_IN_WIDTH + 10 or 0), 8)
end
