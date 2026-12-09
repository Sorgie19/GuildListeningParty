-- Guild Listening Party: `/glp status`. Builds a plain-text summary of what
-- the addon knows, for checking it against the live game and for reporting
-- problems. Player names are shown as layouts ("w w"), never as text, apart
-- from the local player's own standing.

local _, ns = ...

local Compat = ns.Compat
local Constants = ns.Constants
local Util = ns.Util

local Diagnostics = {}
ns.Diagnostics = Diagnostics

local function yesNo(value)
    if value == nil then
        return "unknown"
    end
    return value and "yes" or "no"
end

local function countMap(map)
    local keys = {}
    for key in pairs(map) do
        keys[#keys + 1] = key
    end
    table.sort(keys)
    local parts = {}
    for _, key in ipairs(keys) do
        parts[#parts + 1] = key .. "=" .. tostring(map[key])
    end
    if #parts == 0 then
        return "none"
    end
    return table.concat(parts, " ")
end

--- Returns the report as a list of lines.
function Diagnostics:BuildReport()
    local lines = {}
    local function add(fmt, ...)
        lines[#lines + 1] = string.format(fmt, ...)
    end
    local module = function(name)
        return ns:GetModule(name)
    end
    local Roster, Library, Player, Comm = module("Roster"), module("Library"), module("Player"), module("Comm")
    local Station, Booth, Policy, Clock = module("Station"), module("Booth"), module("Policy"), module("Clock")
    local Settings = ns.Settings

    local build = Compat.GetBuildInfo()
    add("Guild Listening Party %s", Compat.GetAddOnVersion())
    add(
        "Client: %s build %s, interface %s, Forever: %s",
        build.version or "?",
        build.build or "?",
        build.interface and tostring(build.interface) or "?",
        yesNo(Compat.IsForeverClient())
    )

    add("[Player and guild]")
    add("  identity ready: %s, surnames: %s", yesNo(Roster:IsReady()), yesNo(Roster.surnames))
    add("  in a guild: %s", yesNo(Roster:HasGuild()))
    add(
        "  roster: %s, %d member(s), name layout: %s, ranks from: %s",
        Roster:GetReadiness(),
        Roster:GetCount(),
        Roster.nameShape or "not seen",
        Roster.rankSource
    )
    add("  my standing: %s", Roster:GetSelfStanding() or "none")
    local policy = Policy:Get()
    add(
        "  open decks: %s (set at %.0f), every member may DJ in this version: %s",
        yesNo(policy and policy.on),
        policy and policy.at or 0,
        yesNo(Policy:IsForcedOpen())
    )
    add(
        "  in a party or raid: %s, others listed: %d, I lead it: %s",
        Roster:GetGroupKind() or "no",
        Roster:GetGroupCount(),
        yesNo(Roster:IsSelfGroupLeader())
    )
    add("  if both are on air I hear: my %s; a set of mine is for: my %s", Settings:Get("preferRoom"), Booth:GetRoom())

    add("[Library]")
    add("  %d song(s), revision %d, %d entry(ies) skipped", Library:Count(), Library:GetRevision(), Library.skipped)
    local withPieces = 0
    for _, track in ipairs(Library:List()) do
        if track.parts > 0 then
            withPieces = withPieces + 1
        end
    end
    add("  join pieces: every %s s, %d song(s) have them", tostring(Library:GetPartLength()), withPieces)
    add("  joining mid-song: %s", Settings:Get("joinPolicy"))
    local Audience = ns:GetModule("Audience")
    add(
        "  listeners known: %d, on the list myself: %s, said so %d time(s), heard %d",
        Audience:GetCount(),
        yesNo(Audience.wanted ~= nil),
        Audience.counters.said,
        Audience.counters.heard
    )
    add(
        "  playlists: %d, playing from: %s",
        #Library:GetPlaylists(),
        Library:GetPlaylist(Settings:Get("playlist")) and "a playlist" or "all songs"
    )
    add(
        "  DJ timing: a picked song starts after %d s, %d s between songs",
        Settings:Get("leadTime"),
        Settings:Get("songGap")
    )

    add("[Station]")
    local view = Station:GetView()
    add("  tuned in: %s, status: %s", yesNo(view.tunedIn), view.status)
    local stations = Station:GetStations()
    local guildCount, partyCount = 0, 0
    for _, station in ipairs(stations) do
        if station.room == "guild" then
            guildCount = guildCount + 1
        else
            partyCount = partyCount + 1
        end
    end
    add(
        "  stations known: %d for the guild (at most %d), %d for the party; picked by: %s",
        guildCount,
        Constants.STATION_LIMIT,
        partyCount,
        Station.choice and "me" or "the addon (busiest)"
    )
    for index, station in ipairs(stations) do
        add(
            "    %d: %s station %.0f, %d listening, lost: %s%s",
            index,
            station.room,
            station.id,
            station.listeners,
            yesNo(station.lost),
            station.tuned and " (heard here)" or ""
        )
    end
    local session = Station:GetSession()
    if session then
        add(
            "  on air: %s, for the %s, station %.0f rev %d, tier %s, lost: %s, songs on the programme: %d",
            session.mine and "me" or "somebody else",
            session.room,
            session.id,
            session.rev,
            tostring(session.tier),
            yesNo(session.lost),
            #session.slots
        )
        for index, slot in ipairs(session.slots) do
            add(
                "    %d: song %.0f at %.0f for %ds, begun %ds in (in library: %s)",
                index,
                slot.track,
                slot.startAt,
                slot.duration,
                slot.offset,
                yesNo(Library:Get(slot.track) ~= nil)
            )
        end
    elseif Station.lastEnded then
        add("  last set ended: %s", Station.lastEnded.reason)
    end
    add(
        "  programmes adopted=%d refused=%d lost=%d closed=%d",
        Station.counters.adopted,
        Station.counters.refused,
        Station.counters.lost,
        Station.counters.closed
    )
    local booth = Booth:GetView()
    add(
        "  booth: on air: %s, may DJ: %s%s, queue: %d, after each song: %s",
        yesNo(booth.onAir),
        yesNo(booth.canDJ),
        booth.reason and (" (" .. booth.reason .. ")") or "",
        #booth.queue,
        booth.autoplay
    )

    local Requests = module("Requests")
    add(
        "  requests: taken: %s, waiting %d, received=%d refused=%d answered=%d; asked by me=%d",
        yesNo(Settings:Get("takeRequests")),
        #Requests:GetPending(),
        Requests.counters.received,
        Requests.counters.refused,
        Requests.counters.answered,
        Requests.counters.asked
    )

    add(
        "  vote to skip: %s; this song %s of %s",
        Settings:Get("skipVotes"),
        tostring(booth.votes or view.votes or 0),
        tostring(booth.voteOf or view.voteOf or 0)
    )

    local crew = module("Crew"):Describe()
    add(
        "  co-DJs: mine=%d; I am one here: %s; named=%d takeovers=%d",
        crew.hostCrew,
        yesNo(crew.coDJ),
        crew.added,
        crew.takeovers
    )

    local fight = module("Fight"):Describe()
    add(
        "  fight music: mine=%s playlist=%s; playing: %s; encounter=%s combat=%s; fights=%d nothing=%d",
        fight.mode,
        tostring(fight.playlist),
        fight.active,
        yesNo(fight.encounter),
        yesNo(fight.inCombat),
        fight.fights,
        fight.nothing
    )

    add("[Sound]")
    local channel = Settings:Get("channel")
    add("  can play files: %s, channel: %s", yesNo(Compat.CanPlayFiles()), channel)
    for _, entry in ipairs(Constants.CHANNELS) do
        if entry.value == channel then
            add(
                "  %s=%s %s=%s",
                entry.enable,
                Compat.GetCVar(entry.enable) or "?",
                entry.volume,
                Compat.GetCVar(entry.volume) or "?"
            )
        end
    end
    add(
        "  Sound_EnableAllSound=%s Sound_MasterVolume=%s Sound_EnableMusic=%s Sound_EnableSoundWhenGameIsInBG=%s",
        Compat.GetCVar("Sound_EnableAllSound") or "?",
        Compat.GetCVar("Sound_MasterVolume") or "?",
        Compat.GetCVar("Sound_EnableMusic") or "?",
        Compat.GetCVar("Sound_EnableSoundWhenGameIsInBG") or "?"
    )
    add(
        "  quiet the game's music: %s, switched off by the addon right now: %s",
        yesNo(Settings:Get("muteGameMusic")),
        yesNo(ns.Database:Get().restoreMusic)
    )
    add(
        "  play in the background: %s, switched on by the addon right now: %s",
        yesNo(Settings:Get("playInBackground")),
        yesNo(ns.Database:Get().restoreBackground)
    )
    local stats = Player.stats
    add(
        "  songs started=%d refused=%d cut off=%d; still-playing check: yes=%d no=%d unknown=%d (usable: %s)",
        stats.plays,
        stats.refused,
        stats.cut,
        stats.probeTrue,
        stats.probeFalse,
        stats.probeUnknown,
        yesNo(Player.canProbe)
    )
    local current = Player:GetCurrent()
    if current then
        add(
            "  playing song %.0f, %s of %s",
            current.trackId,
            Util.FormatDuration(Player:GetElapsed()),
            Util.FormatDuration(current.duration)
        )
    end

    add("[Companion app]")
    local Link, Companion = ns:GetModule("Link"), ns:GetModule("Companion")
    local app = Companion:GetView()
    local linkStats = Link:GetStats()
    add(
        "  link: %s%s, app: %s%s, signed in: %s",
        Link:IsAvailable() and "yes" or "no",
        Link:GetReason() and (" (" .. Link:GetReason() .. ")") or "",
        app.status,
        app.appVersion and (" " .. app.appVersion) or "",
        yesNo(app.signedIn)
    )
    add(
        "  session %d, app session %d, frame %d/%d, peer alive: %s, slots left: %d",
        Link.sid,
        Link.peerSid,
        Link.sendSeq,
        Link.recvSeq,
        yesNo(Link:IsPeerAlive()),
        Link:SlotsLeft()
    )
    add(
        "  reads=%d saves=%d sent=%d received=%d restarts=%d apps met=%d deliveries=%d failed=%d",
        linkStats.reads,
        linkStats.saves,
        linkStats.sent,
        linkStats.received,
        linkStats.restarts,
        linkStats.peers,
        linkStats.bulk,
        linkStats.bulkFailed
    )
    add(
        "  app's player: state %d, track %.0f, reason %d, clock known: %s; volume %d%s",
        app.player.state,
        app.player.track,
        app.player.reason,
        yesNo(app.player.clock),
        Settings:Get("volume"),
        Settings:Get("muted") and " (muted)" or ""
    )
    add("  SoundCloud tracks saved: %d", #(ns.Database:Get().crate or {}))

    add("[Global room]")
    local global = ns:GetModule("Global"):Describe()
    add(
        "  carried by the app: %s, following: %s, waiting for: %s, list: %s (%d stations, asked %d times)",
        yesNo(global.available),
        tostring(global.following or "-"),
        tostring(global.pending or "-"),
        global.listState,
        global.listed,
        global.lists
    )
    add("  messages received: %d, own station: %s", global.received, global.status or "-")

    add("[Invitation]")
    local invite = ns:GetModule("Invite"):Describe()
    add(
        "  the game lets addons post: %s, guild chat: %s (wait %d s), group chat: %s (wait %d s)",
        yesNo(Compat.CanChat()),
        invite.guild,
        invite.waitGuild,
        invite.party,
        invite.waitParty
    )

    add("[Clock]")
    add(
        "  realm second: %.0f, precise: %s, second changes seen: %d",
        Compat.ServerTime(),
        yesNo(Clock:IsCalibrated()),
        Clock:GetTicks()
    )

    add("[Messages]")
    add("  protocol %d", Constants.PROTOCOL_VERSION)
    add("  state: %s%s", Comm:GetState(), Comm.lastFailure and (", last failure: " .. Comm.lastFailure) or "")
    -- Copies of 0.3 and older cannot hear this version's stations. Who they
    -- are is said by /glp stations; this report keeps to their versions.
    local old, versions = Comm:GetOldCopies(), {}
    for index, copy in ipairs(old) do
        versions[index] = copy.version
    end
    table.sort(versions)
    add(
        "  on an old version (protocol %d, cannot hear the stations): %d%s",
        Constants.LEGACY_PROTOCOL,
        #old,
        #versions > 0 and (" (" .. table.concat(versions, ", ") .. ")") or ""
    )
    add("  sent: %s", countMap(Comm.counters.sent))
    add("  received: %s", countMap(Comm.counters.received))
    add("  rejected: %s, dropped: %d", countMap(Comm.counters.rejected), Comm.counters.dropped)
    local restrictions = Compat.GetRestrictionReport()
    add(
        "  restrictions: chat lockdown=%s encounter=%s map=%s",
        yesNo(restrictions.ChatLockdown),
        yesNo(restrictions.Encounter),
        yesNo(restrictions.Map)
    )

    local errors = ns.Logger:GetRecentErrors()
    add("[Errors] %d", #errors)
    for _, text in ipairs(errors) do
        add("  %s", text)
    end
    return lines
end

function Diagnostics:BuildText()
    return table.concat(self:BuildReport(), "\n")
end
