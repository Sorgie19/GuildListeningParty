-- Guild Listening Party: minimap button. A small native implementation (no
-- library): a button on the minimap rim that can be dragged around it. Its
-- OnUpdate script runs only while the button is being dragged. The addon is
-- also listed in the minimap's addon menu through the AddonCompartmentFunc
-- entry in the TOC.

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Events = ns.Events
local L = ns.L

local function tooltipLines()
    local lines = {}
    local view = ns:GetModule("Station"):GetView()
    if view.onAir then
        lines[#lines + 1] = view.mine and L.NOW_ON_AIR_YOU or string.format(L.NOW_ON_AIR, view.djName)
        if view.track then
            lines[#lines + 1] = view.track.title
        end
    else
        lines[#lines + 1] = L.STATUS_OFF_AIR
    end
    lines[#lines + 1] = view.tunedIn and L.TUNE_HINT_IN or L.TUNE_HINT_OUT
    lines[#lines + 1] = L.MINIMAP_TIP_LEFT
    lines[#lines + 1] = L.MINIMAP_TIP_RIGHT
    lines[#lines + 1] = L.MINIMAP_TIP_DRAG
    return lines
end

local function create()
    local button = CreateFrame("Button", "GuildListeningPartyMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture(Theme.textures.minimapHighlight)

    button.background = button:CreateTexture(nil, "BACKGROUND")
    button.background:SetTexture(Theme.textures.minimapBackground)
    button.background:SetSize(20, 20)
    button.background:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -5)

    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetTexture(Theme.textures.icon)
    button.icon:SetSize(20, 20)
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 6, -5)

    button.rim = button:CreateTexture(nil, "OVERLAY")
    button.rim:SetTexture(Theme.textures.minimapBorder)
    button.rim:SetSize(53, 53)
    button.rim:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)

    function button:UpdatePosition()
        local angle = math.rad(ns.Settings:Get("minimapAngle"))
        local radius = (Minimap:GetWidth() or 140) / 2 + 5
        self:ClearAllPoints()
        self:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
    end

    local function followCursor(self)
        local centerX, centerY = Minimap:GetCenter()
        local cursorX, cursorY = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        if not centerX or not cursorX or not scale or scale == 0 then
            return
        end
        local angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)) % 360
        ns.Settings:Set("minimapAngle", angle)
        self:UpdatePosition()
    end

    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", followCursor)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    button:SetScript("OnClick", function(_, mouseButton)
        if not ns.Bootstrap.ready then
            return
        end
        if mouseButton == "RightButton" then
            local Station = ns:GetModule("Station")
            if Station:IsTunedIn() then
                Station:TuneOut()
                ns.Logger:Print(L.CMD_MSG_TUNED_OUT)
            else
                Station:TuneIn()
                ns.Logger:Print(L.CMD_MSG_TUNED_IN)
            end
        else
            UI:Toggle()
        end
    end)

    button:SetScript("OnEnter", function(self)
        UI.ShowTooltip(self, L.ADDON_TITLE .. " " .. ns.Compat.GetAddOnVersion(), tooltipLines())
    end)
    button:SetScript("OnLeave", UI.HideTooltip)

    button:UpdatePosition()
    return button
end

local function apply()
    local hidden = ns.Settings:Get("minimapHide")
    if not UI.minimapButton then
        if hidden then
            return
        end
        UI.minimapButton = create()
    end
    UI.minimapButton:SetShown(not hidden)
    UI.minimapButton:UpdatePosition()
end

Events:Subscribe("ADDON_READY", apply, UI)
Events:Subscribe("SETTINGS_CHANGED", function(key)
    if key == "minimapHide" then
        apply()
    end
end, UI)
