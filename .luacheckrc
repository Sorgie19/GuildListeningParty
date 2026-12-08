-- Luacheck configuration. World of Warcraft embeds Lua 5.1.
std = "lua51"
max_line_length = 120
codes = true

exclude_files = {
    ".tools/**",
    "dist/**",
    -- The companion app's build: a copy of the addon unpacked from the zip.
    "companion/build/**",
    "companion/dist/**",
    "companion/node_modules/**",
    -- Generated from Blizzard's API documentation.
    "tests/fixtures/forever_api.lua",
}

-- Methods keep an unused `self` for a consistent call style.
ignore = { "212/self" }

-- Addon runtime files. Nearly every WoW API is reached through
-- GuildListeningParty/Core/Compatibility.lua via _G lookups, so only the
-- handful of UI globals that are used directly are listed here.
-- tests/test_api_usage.lua checks every name below against the Forever API
-- manifest or the reviewed list in tests/fixtures/verified_globals.lua.
files["GuildListeningParty/**/*.lua"] = {
    globals = {
        -- The addon's own globals.
        "GuildListeningParty",
        "GuildListeningPartyDB",
        "GuildListeningParty_OnAddonCompartmentClick",
        -- Called by the companion app's delivery file (docs/BRIDGE.md).
        "GuildListeningParty_Inbox",
        "SLASH_GUILDLISTENINGPARTY1",
        "SLASH_GUILDLISTENINGPARTY2",
        -- Tables owned by the client that addons are expected to add to.
        "StaticPopupDialogs",
        "UISpecialFrames",
    },
    read_globals = {
        "CreateFrame",
        "UIParent",
        "Minimap",
        "GameTooltip",
        "GetCursorPosition",
        "GetPhysicalScreenSize",
        "GetScreenHeight",
        "StaticPopup_Show",
    },
}

-- Text and generated data hold long lines.
files["GuildListeningParty/Localization/*.lua"] = {
    max_line_length = false,
}
files["GuildListeningParty/Data/Library.lua"] = {
    max_line_length = false,
}
files["tests/fixtures/verified_globals.lua"] = {
    max_line_length = false,
}

files["tests/**/*.lua"] = {
    globals = { "TEST_ROOT" },
}
