-- Client globals, templates and built-in textures the addon references that
-- are NOT part of Blizzard's generated API documentation (and so are absent
-- from forever_api.lua).
--
-- Every entry was checked by hand and records where. Unless noted otherwise
-- the source is Blizzard's own interface code for the Forever client:
-- https://github.com/Gethe/wow-ui-source, branch "forever", build
-- 1.60.1.71139 (paths below are relative to Interface/AddOns/).
--
-- tests/test_api_usage.lua fails when the addon references a name that is
-- in neither file, so adding an API means verifying it first.

return {
    -- Functions: "Name" for globals, "Namespace.Name" otherwise.
    functions = {
        PlaySoundFile = "undocumented and unused by Blizzard's own UI on this branch. Called with a file path under "
            .. "Interface\\AddOns and a channel name, returning willPlay and a sound handle, by Forever-specific addon "
            .. "code installed in the live client: EnhanceQoLClassBuffReminder/ClassBuffReminder_Camelot.lua:4572, "
            .. "EnhanceQoLCooldownPanels/CooldownPanels_Camelot.lua:2776, Plater/Plater_Audio.lua:42. Those play "
            .. "short effects; a multi-minute song NEEDS LIVE VALIDATION (/glp test). Compat.PlayFile tolerates "
            .. "its absence",
        StopSound = "called by Blizzard_FrameXML/TalkingHeadUI.lua:226 as StopSound(self.voHandle, 2000) (handle, "
            .. "fade-out in milliseconds) and Blizzard_SharedXML/LoopingSoundEffect.lua:39",
        PlaySound = "global used throughout Blizzard's UI, e.g. Blizzard_AnimaDiversionUI/"
            .. "Blizzard_AnimaDiversionUI.lua:249; used here only for interface clicks",
        GetGuildInfo = 'called by Blizzard_FrameXML/InstanceDifficulty.lua:219 as GetGuildInfo("player")',
        GetNumGuildMembers = "called by Blizzard_Calendar/Mainline/Blizzard_Calendar.lua:4162",
        GetGuildRosterInfo = "undocumented and unused by Blizzard's own UI on this branch; called by "
            .. "Forever-compatible releases of other addons (Details, EnhanceQoL) and in live use by the author's "
            .. "Kissing Boys addon. The third return (rankIndex, 0 = guild master) is the classic signature and "
            .. "NEEDS LIVE VALIDATION; Compat.GetGuildRosterEntry tolerates its absence",
        IsInGroup = "undocumented (not in Blizzard's generated API documentation). Called without arguments by "
            .. "Forever-specific addon code installed in the live client: EnhanceQoL/Submodules/"
            .. "GroupTools_Camelot.lua:245 and :1322, EnhanceQoL/EnhanceQoL_Camelot.lua:4046. NEEDS LIVE VALIDATION "
            .. "in a party; Compat.GetGroupKind falls back on the documented UnitExists('party1') when it is absent",
        IsInRaid = "undocumented, as IsInGroup. Called without arguments by EnhanceQoL/Submodules/"
            .. "GroupTools_Camelot.lua:240, EnhanceQoL/EnhanceQoL_Camelot.lua:4041 and EnhanceQoL/Core/RangeDisplay/"
            .. "Runtime_Camelot.lua:82. Without it a raid group is treated as a party (messages reach the player's "
            .. "subgroup only)",
        time = "Lua global provided by the client; Blizzard_ChatFrameBase/Mainline/ChatFrameOverrides.lua:437",
        CreateFrame = "core widget constructor, e.g. Blizzard_AccountStore/Blizzard_AccountStoreItemDisplay.lua:138",
        GetCursorPosition = "called by Blizzard_ArtifactUI/Blizzard_ArtifactUI.lua:322",
        StaticPopup_Show = "defined in Blizzard_StaticPopup/StaticPopup.lua",
        print = "Lua global provided by the client; Blizzard_APIDocumentation/Blizzard_APIDocumentation.lua:311",
    },

    -- Tables, frames and constants.
    globals = {
        DEFAULT_CHAT_FRAME = "assigned in Blizzard_ChatFrameBase/Mainline/FloatingChatFrame.lua:354",
        Enum = "table of documented enumerations; values used are in forever_api.lua (enums)",
        SOUNDKIT = "table defined in Blizzard_SharedXML/Mainline/SoundKitConstants.lua",
        SlashCmdList = "table used by Blizzard_ChatFrame/Shared/ClassTalentHelper.lua:57",
        WOW_PROJECT_ID = "assigned in Blizzard_ProjectConstants/Camelot/ProjectConstants.lua:2",
        WOW_PROJECT_CAMELOT = "assigned (18) in Blizzard_ProjectConstants/Camelot/ProjectConstants.lua:1",
        UIParent = "root frame; parent of e.g. Blizzard_AccountStore/Blizzard_AccountStore.xml:78",
        Minimap = "minimap frame; parent of Blizzard_HybridMinimap/Blizzard_HybridMinimap.xml:5",
        GameTooltip = "shared tooltip; Blizzard_AchievementUI/Cata/Blizzard_AchievementUI.lua:2350",
        StaticPopupDialogs = "table extended by e.g. Blizzard_AccountSaveUI/Blizzard_AccountSaveUI.lua:3",
        UISpecialFrames = "table defined in Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua:21",
        AddonList = "frame of the game's own addon list window. Not checked in Blizzard's source; read as "
            .. "AddonList:IsShown() by Forever-specific addon code in live use on this client (Wisp AI, "
            .. "WispAI/Transport/Transport.lua, seen running against the user's game on 2026-12-07). "
            .. "Compat.IsAddOnListOpen tolerates its absence",
    },

    templates = {
        BackdropTemplate = "defined in Blizzard_SharedXML/Backdrop.xml:5 with BackdropTemplateMixin (Backdrop.lua:142)",
    },

    -- Built-in art referenced by path. The addon never ships these files.
    textures = {
        ["Interface\\Buttons\\UI-CheckBox-Check"] = "Blizzard_AchievementUI/Cata/Blizzard_AchievementUI.xml:199",
        ["Interface\\ChatFrame\\ChatFrameBackground"] = "Blizzard_ChatFrameBase/Mainline/FloatingChatFrame.xml:6",
        ["Interface\\Minimap\\MiniMap-TrackingBorder"] = "Blizzard_ArtifactUI/Blizzard_ArtifactUI.xml:137",
        ["Interface\\Minimap\\UI-Minimap-Background"] = "Blizzard_WorldMap/Blizzard_WorldMapTemplates.xml:18",
        ["Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"] = "Blizzard_AuctionHouseBuyDialog.xml:31",
        ["Interface\\TargetingFrame\\UI-StatusBar"] = "Blizzard_AchievementUI/Cata/Blizzard_AchievementUI.xml:635",
        ["Interface\\Tooltips\\UI-Tooltip-Border"] = "Blizzard_SharedXML/Backdrop.lua:134",
    },

    -- Client settings (CVars) the addon reads; the last two it also writes.
    cvars = {
        Sound_EnableAllSound = "Blizzard_SettingsDefinitions_Shared/Audio.lua",
        Sound_EnableDialog = "Blizzard_SettingsDefinitions_Shared/Audio.lua",
        Sound_EnableSFX = "Blizzard_SettingsDefinitions_Shared/Audio.lua",
        Sound_EnableAmbience = "Blizzard_SettingsDefinitions_Shared/Audio.lua",
        Sound_MasterVolume = "Blizzard_SettingsDefinitions_Shared/Audio.lua",
        Sound_DialogVolume = "Blizzard_SettingsDefinitions_Shared/Audio.lua",
        Sound_SFXVolume = "Blizzard_SettingsDefinitions_Shared/Audio.lua",
        Sound_AmbienceVolume = "Blizzard_SettingsDefinitions_Shared/Audio.lua",
        Sound_MusicVolume = "Blizzard_SettingsDefinitions_Shared/Audio.lua:526",
        Sound_EnableSoundWhenGameIsInBG = "Blizzard_SettingsDefinitions_Shared/Audio.lua:607 (the game's own 'Sound in "
            .. "Background' checkbox). Seen live on 2026-12-04: with it off, a song stops when the game window loses "
            .. "focus and does not resume",
        Sound_EnableMusic = "Blizzard_SettingsDefinitions_Shared/Audio.lua:544; Blizzard's own toggle writes it with "
            .. "SetCVar in Blizzard_SharedXML/Mainline/Sound.lua:10",
    },
}
