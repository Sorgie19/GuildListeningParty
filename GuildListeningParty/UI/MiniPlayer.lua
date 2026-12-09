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
    frame:SetSize(700, 46)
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

    -- From the right: close, open the window, tune in or out, the volume,
    -- then the DJ's back and forward arrows (or a listener's vote to skip),
    -- then the time. The song fills what is left, beside its cover tile.
    frame.close = UI.Button(frame, "", 22, 22, function()
        Mini:Dismiss()
    end)
    frame.close:SetStyle("ghost"):SetGlyph("close", 11)
    frame.close:SetPoint("RIGHT", frame, "RIGHT", -6, 0)
    frame.close:SetTip(L.MINI_CLOSE_TIP)

    frame.open = UI.Button(frame, "", 22, 22, function()
        UI:ShowPage("now")
    end)
    frame.open:SetStyle("ghost"):SetGlyph("expand", 12)
    frame.open:SetPoint("RIGHT", frame.close, "LEFT", -2, 0)
    frame.open:SetTip(L.MINI_OPEN, L.MINI_OPEN_TIP)

    frame.tune = UI.Button(frame, "", 70, 22, function()
        local Station = module("Station")
        if Station:IsTunedIn() then
            Station:TuneOut()
        else
            Station:TuneIn()
        end
    end)
    frame.tune:SetPoint("RIGHT", frame.open, "LEFT", -6, 0)
    UI.TuneTip(frame.tune)

    frame.volumeControls = UI.VolumeControls(frame)
    frame.volumeControls.mute:SetPoint("RIGHT", frame.tune, "LEFT", -10, 0)

    -- The DJ's arrows. Back: once starts the song again, twice quickly goes
    -- to the song before it. Forward: the next song.
    frame.forward = UI.Button(frame, "", 24, 22, function()
        ns.SlashCommands.BoothResult(module("Booth"):Skip())
    end)
    frame.forward:SetStyle("ghost"):SetGlyph("skip", 12)
    frame.forward:SetPoint("RIGHT", frame.volumeControls.left, "LEFT", -12, 0)
    frame.forward:SetTip(L.BOOTH_SKIP, L.BOOTH_SKIP_TIP)
    frame.back = UI.Button(frame, "", 24, 22, function()
        Mini:Back()
    end)
    frame.back:SetStyle("ghost"):SetGlyph("back", 12)
    frame.back:SetPoint("RIGHT", frame.forward, "LEFT", -2, 0)
    frame.back:SetTip(L.MINI_BACK, L.MINI_BACK_TIP)

    -- A listener's vote to skip, while there is one to cast.
    frame.vote = UI.VoteButton(frame, 86, 22, L.MINI_VOTE, L.MINI_VOTED)
    frame.vote:SetGlyph("skip", 10)
    frame.vote:SetPoint("RIGHT", frame.volumeControls.left, "LEFT", -12, 0)

    frame.time = UI.Label(frame, "small", "", "textFaint")
    frame.time:SetJustifyH("RIGHT")

    frame.cover = UI.Cover(frame, 32)
    frame.cover:SetPoint("LEFT", frame, "LEFT", 8, 0)

    frame.song = UI.Label(frame, "strong", "")
    frame.song:SetPoint("TOPLEFT", frame.cover, "TOPRIGHT", 10, -1)
    frame.song:SetPoint("RIGHT", frame.time, "LEFT", -10, 0)
    frame.song:SetWordWrap(false)

    frame.sub = UI.Label(frame, "small", "", "textDim")
    frame.sub:SetPoint("BOTTOMLEFT", frame.cover, "BOTTOMRIGHT", 10, 1)
    frame.sub:SetPoint("RIGHT", frame.time, "LEFT", -10, 0)
    frame.sub:SetWordWrap(false)

    -- The progress runs along the bottom edge.
    frame.bar = UI.Bar(frame, 2)
    frame.bar.fallbackWidth = 698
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

-- Two clicks on Back this close together go to the previous song.
local DOUBLE_CLICK = 0.4

--- The DJ's Back arrow: the first click starts the song again from its
--- beginning; a second click straight after goes to the song before it.
function Mini:Back()
    local now = ns.Compat.Uptime()
    if self.backAt and now - self.backAt <= DOUBLE_CLICK then
        self.backAt = nil
        ns.SlashCommands.Previous()
        return
    end
    self.backAt = now
    if module("Booth"):GetView().trackId ~= 0 then
        ns.SlashCommands.Restart()
    else
        -- Nothing on to start again: straight to the song before.
        self.backAt = nil
        ns.SlashCommands.Previous()
    end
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
    -- Top line: the song. Under it: which station (or fight music) and the
    -- artist.
    local title, artist = UI.SongText(view)
    frame.song:SetText(title)
    frame.cover:SetTrack(view.trackId, view.fight, view.remote)
    local parts = {}
    if view.fight then
        parts[#parts + 1] = Theme.Colorize(L.FIGHT_MUSIC, "fight")
    elseif view.stationName then
        parts[#parts + 1] = Theme.Colorize(view.stationName, "accent")
    end
    -- How many are tuned in to the station, for its DJ and for everybody
    -- who listens (a DJ wants to know that somebody is there).
    if view.listeners then
        parts[#parts + 1] = string.format(L.MINI_LISTENERS, view.listeners)
    end
    if view.remote then
        local youtube = module("Library").IsYouTubeId(view.trackId)
        parts[#parts + 1] = Theme.Colorize(youtube and L.LIBRARY_YOUTUBE or L.LIBRARY_SOUNDCLOUD, "textFaint")
    end
    if artist ~= "" then
        parts[#parts + 1] = artist
    end
    frame.sub:SetText(table.concat(parts, "  "))
    if view.elapsed and view.duration and view.duration > 0 then
        local elapsed = Util.Clamp(view.elapsed, 0, view.duration)
        frame.bar:SetProgress(elapsed / view.duration, view.status == "playing" and "accent" or "textFaint")
        frame.time:SetText(Util.FormatDuration(elapsed) .. " / " .. Util.FormatDuration(view.duration))
    else
        frame.bar:SetProgress(0)
        frame.time:SetText(UI.OnAirText(view))
    end
    frame.tune:SetLabel(view.tunedIn and L.TUNE_OUT or L.TUNE_IN)
    frame.tune:SetActive(view.tunedIn)

    -- The DJ's arrows on their own station; a listener's vote otherwise.
    local Booth = module("Booth")
    local dj = Booth:IsOnAir() and view.mine == true
    frame.back:SetShown(dj)
    frame.forward:SetShown(dj)
    if dj then
        local on = view.trackId ~= nil
        frame.back:SetUsable(on or Booth:HasPrevious())
        frame.forward:SetUsable(true)
    end
    local voting = not dj and frame.vote:Update(view)
    if dj then
        frame.vote:Hide()
    end
    local layout = dj and "dj" or (voting and "vote" or "none")
    if frame.layout ~= layout then
        frame.layout = layout
        frame.time:ClearAllPoints()
        local leftmost = dj and frame.back or (voting and frame.vote or frame.volumeControls.left)
        frame.time:SetPoint("RIGHT", leftmost, "LEFT", -12, 0)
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
