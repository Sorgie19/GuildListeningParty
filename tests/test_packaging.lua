-- What actually ships: the TOC, the files it lists, the songs and the icon.

local T = require("framework")
local H = require("helpers")

local files, metadata = H.ReadToc()

--- Every file below the addon folder, as forward-slash paths relative to it.
local function listAddonFiles()
    local windows = package.config:sub(1, 1) == "\\"
    local dir = H.ADDON_DIR
    local command
    if windows then
        command = 'dir /s /b /a-d "' .. dir:gsub("/", "\\") .. '" 2>nul'
    else
        command = 'find "' .. dir .. '" -type f 2>/dev/null'
    end
    local pipe = io.popen(command)
    if not pipe then
        return nil
    end
    local list = {}
    for line in pipe:lines() do
        local path = line:gsub("\r", ""):gsub("\\", "/")
        local relative = path:match("/" .. H.ADDON .. "/(.+)$")
        -- The folder name appears twice in the path when it is also the
        -- repository's name; keep what follows the last occurrence.
        while relative and relative:find(H.ADDON .. "/", 1, true) == 1 do
            relative = relative:sub(#H.ADDON + 2)
        end
        if relative then
            list[#list + 1] = relative
        end
    end
    pipe:close()
    table.sort(list)
    return list
end

local shipped = listAddonFiles()

T.describe("Packaging: the TOC", function()
    T.it("targets the Forever client and names what the game needs", function()
        T.equal(metadata.Interface, "16001")
        T.equal(metadata.Title, "Guild Listening Party")
        T.equal(metadata.SavedVariables, "GuildListeningPartyDB")
        T.equal(metadata.AddonCompartmentFunc, "GuildListeningParty_OnAddonCompartmentClick")
        T.truthy(
            metadata.Version and metadata.Version:match("^%d+%.%d+%.%d+"),
            "version: " .. tostring(metadata.Version)
        )
        T.truthy(metadata.Notes and #metadata.Notes > 20)
        T.truthy(metadata.Author and #metadata.Author > 0)
    end)

    T.it("agrees with the code about the version", function()
        local ctx = H.Boot({ login = false })
        T.equal(ctx.ns.VERSION, metadata.Version)
        T.truthy(ctx.ns.Util.ParseVersion(metadata.Version), "a version other copies can compare")
    end)

    T.it("lists only files that exist, each once", function()
        local seen = {}
        for _, relative in ipairs(files) do
            T.truthy(H.ReadFile(H.ADDON_DIR .. "/" .. relative), "listed but missing: " .. relative)
            T.falsy(seen[relative], "listed twice: " .. relative)
            seen[relative] = true
        end
        T.truthy(#files >= 25)
        T.equal(files[#files], "Core/Bootstrap.lua", "startup stays last")
        T.equal(files[1], "Core/Namespace.lua")
    end)

    T.it("lists every Lua file in the addon folder", function()
        T.truthy(shipped and #shipped > 0, "could not list the addon folder")
        local listed = {}
        for _, relative in ipairs(files) do
            listed[relative] = true
        end
        for _, relative in ipairs(shipped) do
            if relative:match("%.lua$") then
                T.truthy(listed[relative], "not in the TOC, so the game would never load it: " .. relative)
            end
        end
    end)

    T.it("ships only runtime files", function()
        local allowed = { lua = true, toc = true, tga = true, ttf = true, ogg = true, txt = true, md = true }
        for _, relative in ipairs(shipped) do
            local extension = relative:match("%.(%w+)$")
            T.truthy(extension and allowed[extension:lower()], "unexpected file in the addon folder: " .. relative)
            -- Development files, wherever they turn up. (A song may well be
            -- called "Testament"; only whole folder and file-name patterns count.)
            local lower = "/" .. relative:lower()
            local development = { "/tests/", "/test_", "/mocks/", "/fixtures/", "/scripts/", "/docs/", "/.git" }
            for _, fragment in ipairs(development) do
                T.falsy(lower:find(fragment, 1, true), "development file in the addon folder: " .. relative)
            end
        end
    end)

    T.it("has an icon the client can load", function()
        local icon = metadata.IconTexture
        T.truthy(icon and icon:find("^Interface\\AddOns\\GuildListeningParty\\"), "icon path: " .. tostring(icon))
        local relative = icon:gsub("^Interface\\AddOns\\GuildListeningParty\\", ""):gsub("\\", "/") .. ".tga"
        local data = assert(H.ReadFile(H.ADDON_DIR .. "/" .. relative), "icon file is missing: " .. relative)
        local width = data:byte(13) + 256 * data:byte(14)
        local height = data:byte(15) + 256 * data:byte(16)
        T.equal(data:byte(3), 2, "uncompressed true colour")
        T.equal(data:byte(17), 32, "32 bits per pixel")
        T.equal(width, 64)
        T.equal(height, 64)
        T.equal(#data, 18 + width * height * 4)
    end)
end)

T.describe("Packaging: the shipped songs", function()
    local ctx = H.Boot({ library = "shipped" })
    local Library = ctx:Module("Library")

    T.it("loads without skipping an entry or logging an error", function()
        T.equal(Library.skipped, 0)
        T.truthy(ctx.ns.Bootstrap.ready)
        ctx:AssertNoErrors()
    end)

    T.it("has an Ogg file in the Music folder for every song", function()
        for _, track in ipairs(Library:List()) do
            local data = H.ReadFile(H.ADDON_DIR .. "/Music/" .. track.file)
            T.truthy(data, track.title .. ": " .. track.file .. " is missing")
            T.equal(data:sub(1, 4), "OggS", track.file .. " is not an Ogg file")
            T.truthy(data:find("vorbis", 1, true), track.file .. " is not Ogg Vorbis (the game does not play Opus)")
            T.truthy(#data > 10000, track.file .. " is suspiciously small")
        end
    end)

    T.it("has only playlists that the addon can use in full", function()
        local raw = ctx.ns.LibraryData.playlists
        T.equal(type(raw), "table", "the song list has a playlists table, even if empty")
        T.equal(#Library:GetPlaylists(), #raw, "a playlist was dropped: bad number, no name or no songs")
        local names = {}
        for _, written in ipairs(raw) do
            local playlist = Library:GetPlaylist(written.id)
            T.truthy(playlist, "playlist " .. tostring(written.id) .. " was not taken")
            T.equal(playlist.name, written.name, "the name was changed on loading")
            T.equal(
                #playlist.tracks,
                #written.tracks,
                written.name .. " names a song that is missing, or one song twice"
            )
            T.falsy(names[written.name:lower()], "two playlists are called " .. written.name)
            names[written.name:lower()] = true
        end
    end)

    T.it("has every join piece the song list promises, and they are Ogg files", function()
        local length = Library:GetPartLength()
        T.truthy(length > 0, "the shipped library has join pieces")
        local pieces = 0
        for _, track in ipairs(Library:List()) do
            T.truthy(track.parts >= 1 or track.duration < 15, track.title .. " has no join pieces")
            T.truthy(track.parts * length < track.duration, track.title .. " has a join point past its end")
            for part = 1, track.parts do
                pieces = pieces + 1
                local relative =
                    Library:PartPath(track, part):gsub("^Interface.AddOns.GuildListeningParty.", ""):gsub("\\", "/")
                local file = io.open(H.ADDON_DIR .. "/" .. relative, "rb")
                T.truthy(file, track.title .. ": join piece " .. part .. " is missing (" .. relative .. ")")
                local magic = file:read(4)
                file:close()
                T.equal(magic, "OggS", relative .. " is not an Ogg file")
            end
        end
        T.truthy(pieces > 0)
    end)

    T.it("has no audio in the Music folder that the list does not know", function()
        local known = {}
        for _, track in ipairs(Library:List()) do
            known["Music/" .. track.file] = true
            for part = 1, track.parts do
                known[string.format("Music/parts/%03d-%04d.ogg", track.id, part)] = true
            end
        end
        for _, relative in ipairs(shipped) do
            if relative:match("^Music/.+%.ogg$") then
                T.truthy(known[relative], "not in the song list: " .. relative)
            end
        end
    end)

    T.it("uses file names the client cannot trip over", function()
        local seen = {}
        for _, track in ipairs(Library:List()) do
            T.truthy(track.file:match("^[a-z0-9][a-z0-9%-]*%.ogg$"), "file name: " .. track.file)
            T.falsy(seen[track.file], "file used twice: " .. track.file)
            seen[track.file] = true
            T.truthy(#track.title > 0 and #track.title <= 80)
            T.falsy(track.title:find("|", 1, true), "title would start a UI escape: " .. track.title)
            T.falsy(track.artist:find("|", 1, true))
        end
    end)

    T.it("credits every song", function()
        local credits = assert(H.ReadFile(H.ADDON_DIR .. "/Music/CREDITS.txt"), "Music/CREDITS.txt is missing")
        for _, track in ipairs(Library:List()) do
            T.truthy(credits:find(track.title, 1, true), "no credit for " .. track.title)
            T.truthy(credits:find(track.file, 1, true), "no credit for " .. track.file)
        end
        -- A missing licence is reported by `node scripts/library.mjs check`
        -- and written into the credits in capitals; it does not fail the
        -- tests, so songs can be tried before their paperwork is done.
    end)

    T.it("can run a whole set with the shipped songs", function()
        local dj = H.Boot({ library = "shipped", player = { name = "Olive", realm = "Officer", rankIndex = 1 } })
        if Library:Count() == 0 then
            T.equal(dj:Module("Booth"):Request(), "empty")
            return
        end
        dj:Slash("dj")
        dj.wow:Advance(4.5)
        dj:Slash("play 1")
        local total = 0
        for _, track in ipairs(Library:List()) do
            total = total + track.seconds + 1
        end
        dj.wow:Advance(total + 10)
        T.truthy(#dj.wow.played >= Library:Count(), "played " .. #dj.wow.played .. " of " .. Library:Count())
        for _, record in ipairs(dj.wow.played) do
            T.truthy(record.path:find("^Interface\\AddOns\\GuildListeningParty\\Music\\[a-z0-9%-]+%.ogg$"), record.path)
        end
        dj:AssertNoErrors()
    end)
end)
