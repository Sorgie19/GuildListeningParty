-- Guild Listening Party: the mini player.
--
-- A small bar, wherever the player drags it, that shows what is on air while
-- somebody is: the station, the song, how far it has got, the SoundCloud
-- volume, and a way to tune out or open the window. It appears by itself
-- when a station starts (setting "miniPlayer"); its x hides it until the
-- next one.

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Util = ns.Util
local L = ns.L

local TICK_KEY = "ui.mini"
local NAME = "GuildListeningPartyMiniPlayer"

local function module(name)
    return ns:GetModule(name)
end

local Mini = {}
UI.Mini = Mini

local function build()
    local frame = CreateFrame("Frame", NAME, UIParent)
    frame.layoutKey = NAME
    frame:SetSize(640, 40)
    frame.fill = UI.Fill(frame, "BACKGROUND", "window", 0.97)
    frame.border = UI.Border(frame, "panelHover")
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetDontSavePosition(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint(1)
        if point then
            ns.Database:SetWindowLayout(
                NAME,
                { point = point, relativePoint = relativePoint or point, x = x or 0, y = y or 0 }
            )
        end
    end)

    function frame:ApplyLayout()
        local layout = ns.Database:GetWindowLayout(NAME)
        self:ClearAllPoints()
        if layout then
            self:SetPoint(layout.point, UIParent, layout.relativePoint or layout.point, layout.x, layout.y)
        else
            self:SetPoint("TOP", UIParent, "TOP", 0, -120)
        end
    end

    frame.close = UI.Button(frame, "", 20, 20, function()
        Mini:Dismiss()
    end)
    frame.close:SetStyle("ghost"):SetGlyph("close", 11)
    frame.close:SetPoint("RIGHT", frame, "RIGHT", -6, 0)
    frame.close:SetTip(L.MINI_CLOSE_TIP)

    frame.open = UI.Button(frame, L.MINI_OPEN, 48, 20, function()
        UI:ShowPage("now")
    end)
    frame.open:SetPoint("RIGHT", frame.close, "LEFT", -6, 0)
    frame.open:SetTip(L.MINI_OPEN_TIP)

    frame.tune = UI.Button(frame, "", 72, 20, function()
        local Station = module("Station")
        if Station:IsTunedIn() then
            Station:TuneOut()
        else
            Station:TuneIn()
        end
    end)
    frame.tune:SetPoint("RIGHT", frame.open, "LEFT", -6, 0)

    -- Vote to skip, shown while there is a vote to cast; the volume moves
    -- along for it.
    frame.vote = UI.VoteButton(frame, 76, 20, L.MINI_VOTE, L.MINI_VOTED)
    frame.vote:SetPoint("RIGHT", frame.tune, "LEFT", -6, 0)

    frame.volumeControls = UI.VolumeControls(frame)
    frame.volumeControls.mute:SetPoint("RIGHT", frame.tune, "LEFT", -8, 0)

    frame.time = UI.Label(frame, "small", "", "textFaint")
    frame.time:SetPoint("RIGHT", frame.volumeControls.left, "LEFT", -12, 0)
    frame.time:SetJustifyH("RIGHT")

    frame.song = UI.Label(frame, "strong", "")
    frame.song:SetPoint("LEFT", frame, "LEFT", 14, 0)
    frame.song:SetPoint("RIGHT", frame.time, "LEFT", -10, 0)
    frame.song:SetWordWrap(false)

    -- The progress runs along the bottom edge.
    frame.bar = UI.Bar(frame, 2)
    frame.bar.fallbackWidth = 638
    frame.bar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
    frame.bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)

    frame:SetScript("OnShow", function()
        module("Scheduler"):StartTicker(TICK_KEY, 0.5, function()
            Mini:Refresh()
        end)
    end)
    frame:SetScript("OnHide", function()
        module("Scheduler"):StopTicker(TICK_KEY)
    end)
    frame:Hide()
    frame:ApplyLayout()
    UI.windows[#UI.windows + 1] = frame
    return frame
end

function Mini:GetFrame()
    self.frame = self.frame or build()
    return self.frame
end

--- Hides the bar until the next set begins.
function Mini:Dismiss()
    local session = module("Station"):GetSession()
    self.dismissed = session and session.id or true
    self:Refresh()
end

--- Shows, hides and redraws the bar as the station and the setting say.
function Mini:Refresh()
    if not ns.Bootstrap.ready then
        return
    end
    local session = module("Station"):GetSession()
    local wanted = ns.Settings:Get("miniPlayer") and session ~= nil and self.dismissed ~= session.id
    if not wanted then
        if self.frame then
            self.frame:Hide()
        end
        return
    end
    local frame = self:GetFrame()
    local view = module("Station"):GetView()
    UI.lastView = view
    local title, artist = UI.SongText(view)
    local text = title
    if artist ~= "" then
        text = text .. "  " .. Theme.Colorize(artist, "textDim")
    end
    if view.remote then
        text = Theme.Colorize(L.LIBRARY_SOUNDCLOUD, "textFaint") .. "  " .. text
    end
    if view.fight then
        text = Theme.Colorize(L.FIGHT_MUSIC, "fight") .. "  " .. text
    elseif view.stationName then
        -- Which of the stations this is.
        text = Theme.Colorize(view.stationName, "accent") .. "  " .. text
    end
    frame.song:SetText(text)
    if view.elapsed and view.duration and view.duration > 0 then
        local elapsed = Util.Clamp(view.elapsed, 0, view.duration)
        frame.bar:SetProgress(elapsed / view.duration, view.status == "playing" and "accent" or "accentDim")
        frame.time:SetText(Util.FormatDuration(elapsed) .. " / " .. Util.FormatDuration(view.duration))
    else
        frame.bar:SetProgress(0)
        frame.time:SetText(UI.OnAirText(view))
    end
    frame.tune:SetLabel(view.tunedIn and L.TUNE_OUT or L.TUNE_IN)
    frame.tune:SetActive(view.tunedIn)
    local voting = frame.vote:Update(view)
    if frame.voting ~= voting then
        frame.voting = voting
        local mute = frame.volumeControls.mute
        mute:ClearAllPoints()
        mute:SetPoint("RIGHT", voting and frame.vote or frame.tune, "LEFT", -8, 0)
    end
    UI.RefreshVolume(frame.volumeControls)
    frame:Show()
end

local function refreshSoon()
    ns:GetModule("Scheduler"):Debounce("ui.miniRefresh", 0.1, function()
        Mini:Refresh()
    end)
end

for _, event in ipairs({ "STATION_CHANGED", "SETTINGS_CHANGED", "COMPANION_CHANGED", "LIBRARY_CHANGED" }) do
    ns.Events:Subscribe(event, refreshSoon, Mini)
end
