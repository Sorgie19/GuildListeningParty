-- Guild Listening Party: the player's SoundCloud likes as a playlist.
--
-- A player who is signed in to SoundCloud (through the companion app) can
-- have their station play what they liked there: My station's Playlist
-- drop-down offers "My SoundCloud likes". Picking it asks the app for the
-- likes, keeps those that can be played as the saved playlist "My Likes",
-- and makes that the station's playlist; a station that is on air with
-- nothing playing gets the first of them at once. It is the same playlist
-- the Music page's Save all makes of the Likes list (its source is
-- "mine:likes"), so there is only ever one.
--
-- The likes are asked for again each time a station starts with that
-- playlist, without a word, so that what was liked since is in it. The app
-- keeps the list for half an hour and asks SoundCloud at most 40 times a day
-- (companion/src/main/soundcloud-api.js): asking again costs nothing most
-- of the time, and when SoundCloud cannot be asked the list kept plays.

local _, ns = ...

local Constants = ns.Constants

local Likes = ns:NewModule("Likes")

--- Where the saved playlist of the player's own likes came from (as the
--- Music page names the lists of the player's SoundCloud: "mine:<kind>").
Likes.SOURCE = "mine:likes"

local function module(name)
    return ns:GetModule(name)
end

local function say(fmt, ...)
    ns.Logger:Print(fmt, ...)
end

-- Why the app could not give the likes, in the words there are for it.
local FAILURES = {
    nocompanion = "SC_ERR_NOCOMPANION",
    signedout = "SC_ERR_SIGNEDOUT",
    timeout = "SC_ERR_TIMEOUT",
}

function Likes:Initialize()
    self.loading = false -- the likes were asked for and have not come yet
    self.picking = false -- ... because the player picked them (not a quiet look)
    self.wasOnAir = false
end

--- Whether the likes can be asked for: the companion app is there and
--- signed in to SoundCloud.
function Likes:Available()
    local view = module("Companion"):GetView()
    return view.status == "ready" and view.signedIn == true
end

--- The saved playlist of the player's likes, or nil when none is kept.
function Likes:Playlist()
    return module("Library"):PlaylistFrom(Likes.SOURCE)
end

--- Whether the station plays from the player's likes, or is about to (the
--- player picked them and the app has not answered yet).
function Likes:IsChosen()
    if self.picking then
        return true
    end
    local playlist = self:Playlist()
    return playlist ~= nil and ns.Settings:Get("playlist") == playlist.id
end

--- Keeps the tracks of `items` (a list from the app) that can be played as
--- the playlist of the player's likes, bringing up to date the one kept
--- before. Returns the playlist and how many tracks were left out (a
--- preview only, or not playable at all); or nil and why not: "empty"
--- (nothing to play), "crate" (the song list is full) or "playlists" (as
--- many playlists as can be saved).
local function keep(items)
    local Library = module("Library")
    local entries, left, full = {}, 0, false
    for _, item in ipairs(items or {}) do
        if item.kind == "track" then
            if item.access ~= "playable" then
                left = left + 1
            elseif not full and #entries < Constants.SAVED_PLAYLIST_TRACKS then
                local entry, why = Library:AddRemote(item.scId, item.title, item.artist, item.duration)
                if entry then
                    entries[#entries + 1] = entry
                elseif why == "full" then
                    full = true -- what is in the song list by now is kept
                else
                    left = left + 1
                end
            end
        end
    end
    if #entries == 0 then
        return nil, full and "crate" or "empty"
    end
    local playlist, why = Library:SavePlaylist(ns.L.SC_LIST_NAME_LIKES, entries, Likes.SOURCE)
    if not playlist then
        return nil, why == "full" and "playlists" or "empty"
    end
    return playlist, left
end

--- Makes the player's SoundCloud likes the playlist their station plays
--- from: asks the companion app for them, keeps them and picks them, and
--- says how it went. Returns whether the app was asked.
function Likes:Use()
    if self.loading then
        return false
    end
    local L = ns.L
    self.loading, self.picking = true, true
    say(L.LIKES_MSG_LOADING)
    return module("Companion"):RequestList("likes", nil, function(ok, result)
        self.loading, self.picking = false, false
        if not ok then
            say(L[FAILURES[result] or "LIKES_MSG_FAILED"])
        else
            -- The playlist and how many were left out, or nil and why not.
            local playlist, detail = keep(result.items)
            if playlist then
                ns.Settings:Set("playlist", playlist.id)
                say(L.LIKES_MSG_SET, #playlist.tracks)
                if detail > 0 then
                    say(L.SC_MSG_SKIPPED, detail)
                end
                -- On air with nothing on: one of them goes on (as Next
                -- song would put it on). A song that is on plays on.
                local Booth = module("Booth")
                if Booth:IsOnAir() and Booth:GetView().trackId == 0 then
                    Booth:Skip()
                end
            elseif detail == "crate" then
                say(L.SC_MSG_FULL)
            elseif detail == "playlists" then
                say(L.SC_MSG_PLAYLISTS_FULL)
            else
                say(L.LIKES_MSG_NONE)
            end
        end
        -- Picked or not: My station shows what the station plays from.
        ns.Events:Publish("BOOTH_CHANGED")
    end)
end

--- With every change of the booth. A station that starts with the likes as
--- its playlist asks for them again, without a word: what was liked since
--- is in it, and when the app or SoundCloud cannot be asked, the list kept
--- plays as it is.
function Likes:OnBoothChanged()
    local onAir = module("Booth"):IsOnAir()
    local started = onAir and not self.wasOnAir
    self.wasOnAir = onAir
    if not started or self.loading or not self:IsChosen() or not self:Available() then
        return
    end
    self.loading = true
    module("Companion"):RequestList("likes", nil, function(ok, result)
        self.loading = false
        if ok then
            keep(result.items)
        end
    end)
end
