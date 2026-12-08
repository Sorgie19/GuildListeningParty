-- Guild Listening Party: the first-run guide and the download link.
--
-- The guide opens once, a few seconds after the first login with this
-- version of the addon, and again on `/glp setup` or from Settings. Three
-- steps: what the addon is, the companion app (with its live status and a
-- way to get it), and how to listen and DJ.
--
-- An addon cannot open a web page. Where the player needs the website (to
-- download the companion app), a small window shows its address in a text
-- box, already selected, ready for Ctrl+C and a paste into the browser.

local _, ns = ...

local UI = ns.UI
local Theme = UI.Theme
local Constants = ns.Constants
local L = ns.L

local WELCOME = "GuildListeningPartyWelcome"
local LINK = "GuildListeningPartyLink"
local GUIDE_DELAY = 4

local function module(name)
    return ns:GetModule(name)
end

-------------------------------------------------------------------------------
-- The address, ready to copy
-------------------------------------------------------------------------------

local function buildLink()
    local window = UI.Window(LINK, {
        title = L.LINK_TITLE,
        width = 460,
        height = 190,
        point = { "CENTER", 0, 120 },
        strata = "DIALOG",
        escClose = true,
    })
    local content = window.content
    window.text = UI.Label(content, "body", "")
    window.text:SetPoint("TOPLEFT", content, "TOPLEFT", 10, -8)
    window.text:SetPoint("RIGHT", content, "RIGHT", -10, 0)
    window.text:SetWordWrap(true)
    window.text:SetJustifyV("TOP")
    window.text:SetHeight(44)

    window.box = UI.TextBox(content, 420, 200, "")
    window.box:SetPoint("TOPLEFT", window.text, "BOTTOMLEFT", 0, -8)
    window.box:SetPoint("RIGHT", content, "RIGHT", -10, 0)
    -- The text is there to be copied, not changed: any edit puts it back.
    window.box.onChange = function(text)
        if text ~= window.address then
            window.box:SetText(window.address)
            window.box:HighlightText()
        end
    end
    window.box:SetScript("OnEditFocusGained", function(self)
        self.border.SetColor("accent")
        self:HighlightText()
    end)
    window.box:SetScript("OnMouseUp", function(self)
        self:HighlightText()
    end)

    window.hint = UI.Label(content, "small", L.LINK_HINT, "textDim")
    window.hint:SetPoint("TOPLEFT", window.box, "BOTTOMLEFT", 0, -8)
    window.hint:SetPoint("RIGHT", content, "RIGHT", -10, 0)
    window.hint:SetWordWrap(true)

    window.done = UI.Button(content, L.CLOSE, 90, 22, function()
        window:Hide()
    end)
    window.done:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -10, 6)
    window:SetScript("OnHide", function()
        window.box:ClearFocus()
    end)
    return window
end

--- Shows `address` selected in a text box, with `text` above it.
function UI:ShowLink(text, address)
    local window = self.linkWindow or buildLink()
    self.linkWindow = window
    window.address = address
    window.text:SetText(text)
    window.box:SetText(address)
    window:Show()
    window.box:SetFocus()
    window.box:HighlightText()
    return window
end

--- Where to get the companion app.
function UI:ShowAppLink()
    return self:ShowLink(L.LINK_APP_TEXT, Constants.WEBSITE_SETUP)
end

-------------------------------------------------------------------------------
-- The first-run guide
-------------------------------------------------------------------------------

local STEPS = 3

local function appLine()
    local view = module("Companion"):GetView()
    if view.status == "ready" then
        return string.format(L.SC_APP_READY, view.appVersion or "?"), "accent"
    elseif view.status == "searching" then
        return L.WELCOME_APP_WAITING, "gold"
    elseif view.status == "update" then
        return L.SC_APP_UPDATE, "red"
    elseif view.status == "client" then
        return L.SC_APP_CLIENT, "red"
    end
    return L.WELCOME_APP_MISSING, "textDim"
end

local function buildWelcome()
    local window = UI.Window(WELCOME, {
        title = L.WELCOME_TITLE,
        width = 520,
        height = 340,
        point = { "CENTER", 0, 60 },
        strata = "HIGH",
        escClose = true,
    })
    local content = window.content

    window.heading = UI.Section(content, "", 490)
    window.heading:SetPoint("TOPLEFT", content, "TOPLEFT", 16, -16)

    window.body = UI.Label(content, "body", "")
    window.body:SetPoint("TOPLEFT", window.heading, "BOTTOMLEFT", 0, -14)
    window.body:SetPoint("RIGHT", content, "RIGHT", -14, 0)
    window.body:SetWordWrap(true)
    window.body:SetJustifyV("TOP")
    window.body:SetHeight(150)

    -- Step two: the companion app.
    window.status = UI.Label(content, "body", "")
    window.status:SetPoint("TOPLEFT", window.body, "BOTTOMLEFT", 0, -6)
    window.status:SetPoint("RIGHT", content, "RIGHT", -14, 0)
    window.status:SetWordWrap(true)
    window.getApp = UI.Button(content, L.WELCOME_GET_APP, 150, 24, function()
        UI:ShowAppLink()
    end)
    window.getApp:SetStyle("primary")
    window.getApp:SetPoint("TOPLEFT", window.status, "BOTTOMLEFT", 0, -10)
    window.getApp:SetTip(L.WELCOME_GET_APP, L.WELCOME_GET_APP_TIP)

    window.stepText = UI.Label(content, "small", "", "textDim")
    window.stepText:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 16, 18)

    window.next = UI.Button(content, L.WELCOME_NEXT, 110, 24, function()
        if window.step < STEPS then
            window.step = window.step + 1
            UI:RefreshWelcome()
        else
            window:Hide()
            UI:ShowPage("now")
        end
    end)
    window.next:SetStyle("primary")
    window.next:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -12, 12)
    window.back = UI.Button(content, L.WELCOME_BACK, 90, 24, function()
        window.step = math.max(1, window.step - 1)
        UI:RefreshWelcome()
    end)
    window.back:SetPoint("RIGHT", window.next, "LEFT", -8, 0)
    window.skip = UI.Button(content, L.WELCOME_SKIP, 90, 24, function()
        window:Hide()
    end)
    window.skip:SetStyle("ghost")
    window.skip:SetPoint("RIGHT", window.back, "LEFT", -8, 0)

    window.step = 1
    return window
end

local STEP_TEXT = {
    { "WELCOME_STEP1_TITLE", "WELCOME_STEP1_BODY" },
    { "WELCOME_STEP2_TITLE", "WELCOME_STEP2_BODY" },
    { "WELCOME_STEP3_TITLE", "WELCOME_STEP3_BODY" },
}

function UI:RefreshWelcome()
    local window = self.welcome
    if not window or not window:IsShown() then
        return
    end
    local step = window.step
    window.heading:SetText(L[STEP_TEXT[step][1]])
    window.body:SetText(L[STEP_TEXT[step][2]])
    window.stepText:SetText(string.format(L.WELCOME_STEP_OF, step, STEPS))
    local onApp = step == 2
    window.status:SetShown(onApp)
    window.getApp:SetShown(onApp)
    if onApp then
        local text, color = appLine()
        window.status:SetText(text)
        window.status:SetTextColor(Theme.Color(color))
        window.getApp:SetShown(module("Companion"):GetView().status ~= "ready")
    end
    window.back:SetUsable(step > 1)
    window.next:SetLabel(step < STEPS and L.WELCOME_NEXT or L.WELCOME_DONE)
end

--- Opens the guide at its first step.
function UI:ShowWelcome()
    local window = self.welcome or buildWelcome()
    self.welcome = window
    window.step = 1
    window:Show()
    self:RefreshWelcome()
    return window
end

--- After login: the guide, once per player (saved data "onboarded").
function UI:OfferWelcome()
    local db = ns.Database:Get()
    if not db or db.onboarded then
        return
    end
    module("Scheduler"):After(GUIDE_DELAY, function()
        if not db.onboarded then
            db.onboarded = true
            UI:ShowWelcome()
        end
    end)
end

ns.Events:Subscribe("ADDON_READY", function()
    UI:OfferWelcome()
end, UI)

ns.Events:Subscribe("COMPANION_CHANGED", function()
    UI:RefreshWelcome()
end, UI)
