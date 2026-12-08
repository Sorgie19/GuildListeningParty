-- Guild Listening Party: the Global page of the main window.
--
-- The global stations: played for everybody who has the addon and the
-- companion app, whatever their guild or realm (docs/GLOBAL.md). The list
-- comes from the app while this page is open (Modules/Global.lua); a station
-- picked here is followed by the app and heard like any other.

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local L = ns.L

local ROW = 44
local ROWS = 6
local PAD = 16

local function module(name)
    return ns:GetModule(name)
end

-------------------------------------------------------------------------------
-- A station of the list
-------------------------------------------------------------------------------

local function createRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.fill = UI.Fill(row, "BACKGROUND", "panel")
    row.line = row:CreateTexture(nil, "BORDER")
    row.line:SetColorTexture(Theme.Color("borderDim"))
    row.line:SetHeight(1)
    row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.cover = UI.Cover(row, 30)
    row.cover:SetPoint("LEFT", row, "LEFT", 8, 0)

    row.report = UI.Button(row, L.GLOBAL_REPORT, 58, 22, function()
        local item = row.item
        if item then
            ns.SlashCommands.ReportGlobal(item.station, item.name)
        end
    end)
    row.report:SetStyle("ghost")
    row.report:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.report:SetTip(L.GLOBAL_REPORT, L.GLOBAL_REPORT_TIP)

    row.tune = UI.Button(row, L.STATIONS_TUNE, 72, 22, function()
        if row.item then
            ns.SlashCommands.TuneGlobal(row.item.station)
        end
    end)
    row.tune:SetPoint("RIGHT", row.report, "LEFT", -6, 0)
    row.tune:SetTip(L.STATIONS_TUNE, L.GLOBAL_TUNE_TIP)

    -- The station heard here (or the player's own, or one on its way): a
    -- tag where its Tune in would be.
    row.marker = CreateFrame("Frame", nil, row)
    row.marker:SetSize(72, 22)
    row.marker:SetPoint("RIGHT", row.report, "LEFT", -6, 0)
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

    row.name = UI.Label(row, "strong", "")
    row.name:SetPoint("TOPLEFT", row.cover, "TOPRIGHT", 10, 0)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -10, 0)
    row.name:SetWordWrap(false)

    row.dj = UI.Label(row, "small", "", "textDim")
    row.dj:SetPoint("BOTTOMLEFT", row.cover, "BOTTOMRIGHT", 10, 0)
    row.dj:SetWidth(120)
    row.dj:SetWordWrap(false)

    row.song = UI.Label(row, "small", "", "textFaint")
    row.song:SetPoint("LEFT", row.dj, "RIGHT", 8, 0)
    row.song:SetPoint("RIGHT", row.count, "LEFT", -10, 0)
    row.song:SetWordWrap(false)
    return row
end

local function updateRow(row, item)
    row.item = item
    local marked = item.tuned or item.mine or item.pending
    row.name:SetText(item.mine and string.format(L.STATIONS_YOURS, item.name) or item.name)
    row.name:SetTextColor(Theme.Color(item.tuned and "accent" or "text"))
    local r, g, b = Theme.Color(item.tuned and "panelRaised" or "panel")
    row.fill:SetColorTexture(r, g, b, 1)
    row.cover:SetTrack(item.track ~= 0 and item.track or nil)
    row.dj:SetText(item.dj or "")
    local song = item.title or ""
    if song == "" and item.track and item.track ~= 0 then
        song = L.NOW_UNKNOWN_SONG
    end
    row.song:SetText(song)
    row.count:SetText(string.format(L.STATIONS_LISTENING, item.listeners or 0))
    row.marker:SetShown(marked)
    if item.mine then
        row.marker.label:SetText(L.GLOBAL_YOURS)
    elseif item.pending then
        row.marker.label:SetText(L.GLOBAL_TUNING)
    else
        row.marker.label:SetText(L.STATIONS_HEARD)
    end
    row.tune:SetShown(not marked)
    row.tune:SetUsable(item.canTune == true)
    -- Nobody reports their own station.
    row.report:SetShown(not item.mine)
end

-------------------------------------------------------------------------------
-- The page
-------------------------------------------------------------------------------

function UI.BuildGlobal(page)
    page.header = UI.Section(page, "", 596)
    page.header:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -14)

    page.refresh = UI.Button(page, L.GLOBAL_REFRESH, 74, 22, function()
        module("Global"):Refresh()
    end)
    page.refresh:SetStyle("ghost")
    page.refresh:SetPoint("TOPRIGHT", page, "TOPRIGHT", -PAD, -8)
    page.refresh:SetTip(L.GLOBAL_REFRESH, L.GLOBAL_REFRESH_TIP)

    page.intro = UI.Label(page, "small", L.GLOBAL_INTRO, "textDim")
    page.intro:SetPoint("TOPLEFT", page.header, "BOTTOMLEFT", 0, -8)
    page.intro:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
    page.intro:SetWordWrap(true)

    page.list = UI.List(page, ROW, createRow, updateRow)
    page.list.fallbackHeight = ROW * ROWS
    page.list:SetPoint("TOPLEFT", page.intro, "BOTTOMLEFT", 0, -10)
    page.list:SetPoint("RIGHT", page, "RIGHT", -PAD + 8, 0)
    page.list:SetHeight(ROW * ROWS)

    page.empty = UI.Label(page, "small", "", "textDim")
    page.empty:SetPoint("TOPLEFT", page.intro, "BOTTOMLEFT", 0, -12)
    page.empty:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
    page.empty:SetWordWrap(true)

    page.hint = UI.Label(page, "small", "", "textFaint")
    page.hint:SetSize(596, 30)
    page.hint:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", PAD, 8)
    page.hint:SetWordWrap(true)
    page.hint:SetJustifyV("TOP")
    return page
end

function UI.RefreshGlobal(page)
    local Global = module("Global")
    local state = Global:GetListState()
    local list = Global:GetList()
    local onAir = module("Booth"):IsOnAir()
    for _, item in ipairs(list) do
        item.canTune = not onAir
    end
    page.header:SetText(string.format(L.GLOBAL_HEADER, #list))
    page.list:SetItems(list)
    page.refresh:SetShown(state ~= "none")
    page.refresh:SetUsable(state ~= "loading")

    local empty = ""
    if state == "none" then
        local app = module("Companion"):GetView()
        empty = app.status == "ready" and L.GLOBAL_EMPTY_OLD_APP or L.GLOBAL_EMPTY_NO_APP
    elseif #list == 0 then
        if state == "loading" then
            empty = L.GLOBAL_EMPTY_LOADING
        elseif state == "failed" then
            empty = L.GLOBAL_EMPTY_FAILED
        else
            empty = L.GLOBAL_EMPTY
        end
    end
    page.empty:SetText(empty)
    page.empty:SetShown(empty ~= "")

    local _, why = module("Global"):CanDJ()
    page.hint:SetText(why == "signin" and L.GLOBAL_HINT_SIGNIN or L.GLOBAL_HINT)
end
