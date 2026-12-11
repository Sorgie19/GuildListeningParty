-- Guild Listening Party: constants shared by every module. docs/PROTOCOL.md
-- explains the wire format and why the timing values are what they are.

local _, ns = ...

local Constants = {}
ns.Constants = Constants

-------------------------------------------------------------------------------
-- Guild messaging
-------------------------------------------------------------------------------

Constants.COMM_PREFIX = "GLParty" -- at most 16 characters
Constants.COMM_CHANNEL = "GUILD"
-- A set is played for one "room": the DJ's guild, or the party (or raid
-- group) the DJ is in. Each room has its own chat channel for messages, so a
-- set is heard by the people of that room and nobody else.
Constants.ROOMS = { "guild", "party" }
Constants.ROOM_CHANNELS = { GUILD = "guild", PARTY = "party", RAID = "party" }
-- The third room has no chat channel: the companion app and the website
-- carry it, for everybody who has the addon and the app (docs/GLOBAL.md).
Constants.GLOBAL_ROOM = "global"
-- The rooms a DJ can play for.
Constants.DJ_ROOMS = { "guild", "party", "global" }
Constants.COMM_SEPARATOR = ";"
Constants.PROTOCOL_VERSION = 2
-- Copies of 0.3 and older speak protocol 1. Their messages are ignored, but
-- the version they carry is noted, and one QUERY in their protocol tells
-- them a newer version is about (see docs/PROTOCOL.md, "Compatibility").
Constants.LEGACY_PROTOCOL = 1
Constants.MAX_MESSAGE_BYTES = 255

Constants.MSG = {
    STATE = "S", -- the DJ's whole programme: what plays now and what comes next
    END = "E", -- the DJ went off air
    QUERY = "Q", -- "what is on?", sent after login
    POLICY = "O", -- the guild's open decks setting
    LISTEN = "L", -- "I am listening to this station", or "I have stopped"
    TRACK = "T", -- the title and artist of a SoundCloud track of the station
    CLOSE = "K", -- an officer ends somebody's guild station
    REQUEST = "R", -- a listener asks the DJ to play a SoundCloud track
    DECISION = "D", -- the DJ's answer to a request
    VOTE = "V", -- a listener's vote to skip the song that is on
    CREW = "C", -- the station's co-DJs, in takeover order
    UPNEXT = "U", -- the songs queued on a station, for its co-DJs
    FIGHT = "F", -- the station's fight music, for its listeners' fights
}

-- Co-DJs. A host names at most CREW_LIMIT of its listeners; they can queue,
-- skip and answer requests, and take the station over when the host goes.
Constants.CREW_LIMIT = 3
-- UPNEXT carries at most so many of the queued songs.
Constants.UPNEXT_LIMIT = 8
-- A co-DJ takes over this many seconds per place behind the first in line
-- (so that two do not claim the station at once), and, when somebody ahead
-- of them seems to be about, this much later still, in case they do not.
Constants.HANDOVER_STAGGER = 2
Constants.HANDOVER_BACKUP = 10
-- A station handed over (END "handover") whose crew has not taken it over
-- after this long has ended.
Constants.HANDOVER_WAIT = 30
-- Two stations under one number are told apart only while the one known is
-- this new (they began in the same second); later, a stranger's programme
-- under a known number is not believed.
Constants.COLLISION_WINDOW = 15
-- A co-DJ who could not hear for a while (chat lockdown) since it last heard
-- its host asks what is on once it can, and takes the station over only if
-- the host is still unheard this long after asking.
Constants.CLAIM_RECHECK = 10
-- A host counts as silent (FLAG_SILENT) for this long after its messages
-- were last blocked while on air, or after the game stood still for
-- STALL_GRACE beyond a heartbeat.
Constants.SILENT_WINDOW = 75
Constants.STALL_GRACE = 30
-- Messages kept whole in the send queue (answers to requests, a co-DJ's
-- songs) are at most this many; the oldest answers go first.
Constants.KEEP_ALL_LIMIT = 20

-- Fight music, the DJ's setting "fightMode", in the order of the FIGHT's
-- `mode` field (0, 1, 2): off, boss fights, any combat. Each listener's own
-- game starts it (chat is locked during encounters, so the DJ cannot).
Constants.FIGHT_MODES = { "off", "boss", "combat" }
-- FIGHT carries at most so many songs of the DJ's fight playlist.
Constants.FIGHT_LIMIT = 8
-- Any combat: fight music once the player has been in combat this long,
-- and back to the station this long after it (with no encounter running).
Constants.FIGHT_COMBAT_DELAY = 5
Constants.FIGHT_AFTER_COMBAT = 10
-- Seconds of silence between two fight songs.
Constants.FIGHT_GAP = 1
-- A DJ can say of so many songs where they begin as fight music.
Constants.FIGHT_STARTS_LIMIT = 500
-- A fight's songs play in a random order that every listener's copy works
-- out for itself: fights that begin within the same stretch of so many
-- seconds of realm time get the same order (see Modules/Fight.lua).
Constants.FIGHT_SHUFFLE_WINDOW = 30

-- Vote to skip, the DJ's setting "skipVotes", in the order of the STATE's
-- `skip` field (0, 1, 2): off, more than half of the listeners, at least
-- two-thirds of them. Either way it takes at least SKIP_MIN_VOTES.
Constants.SKIP_MODES = { "off", "half", "twothirds" }
Constants.SKIP_MIN_VOTES = 2
-- A song's key ("track:startAt") in a VOTE is at most this long.
Constants.SLOT_KEY_LENGTH = 32

-- Song requests. A DJ's answer is one of these outcomes.
Constants.REQUEST_OUTCOMES = { queued = true, next = true, declined = true }
-- A request the DJ has not answered is dropped after this long (seconds).
Constants.REQUEST_TTL = 900
-- A DJ keeps at most this many requests waiting (one per listener).
Constants.REQUEST_LIMIT = 30
-- The DJ is told in chat of a new request at most this often (seconds).
Constants.REQUEST_NOTICE_INTERVAL = 10

-- Why a station ended (the END message's `reason`): its DJ went off air, an
-- officer closed it, or (a later version) a co-DJ took it over.
Constants.END_REASONS = { off = true, closed = true, handover = true }

-- Bits of the `flags` field of a STATE message.
-- The sender's own client says it leads the room: guild leadership (or a
-- station owner) in the guild, the group's leader in a party.
Constants.FLAG_LEADER = 1
-- The station takes song requests.
Constants.FLAG_REQUESTS = 2
-- The host's messages could not get through lately (chat lockdown, or the
-- game stood still): the room may have taken it for gone. Two on air under
-- one number settle it by this first (see Modules/Crew.lua).
Constants.FLAG_SILENT = 4

-- Outgoing token bucket. The client allows a burst of 10 messages per prefix
-- refilling one per second; this stays well inside that.
Constants.SEND_BURST = 5
Constants.SEND_REFILL = 1.25
Constants.SEND_RETRY_MIN = 5
Constants.SEND_RETRY_MAX = 60

-- More messages than this from one sender inside the window are dropped.
Constants.FLOOD_LIMIT = 20
Constants.FLOOD_WINDOW = 10

Constants.VERSION_MAX_LENGTH = 24
Constants.NAME_MAX_LENGTH = 64
Constants.MAX_TIME = 4102444800 -- 2100-01-01, an upper bound for timestamps
Constants.MAX_TRACK_ID = 999999 -- the highest number of a song shipped in the addon
Constants.MAX_DURATION = 43200 -- twelve hours; longer "songs" are refused

-- A song is a number. Numbers up to MAX_TRACK_ID are songs shipped in the
-- addon. A SoundCloud track is REMOTE_BASE plus SoundCloud's own number for
-- it, which the companion app plays (docs/BRIDGE.md). Nothing in between is
-- a song.
Constants.REMOTE_BASE = 1000000000000
Constants.MAX_REMOTE_ID = 999999999999
-- A YouTube video is a song number too (docs/YOUTUBE.md): YOUTUBE_BASE plus
-- a number worked out from its eleven-character id, modulo YOUTUBE_PRIME (the
-- largest prime below 500000000000). SoundCloud's own numbers stay under
-- YOUTUBE_BASE - REMOTE_BASE, so the two never meet. The companion app plays
-- both; only a copy that knows the id (the video) can have one played.
Constants.YOUTUBE_BASE = 1500000000000
Constants.YOUTUBE_PRIME = 499999999979
-- The videos a copy was told the id of (TRACK), kept for the session apart
-- from their titles: fight music and a queue taken over need them later.
Constants.VIDEO_LIMIT = 2000
-- A host says the videos of its fight music and of its queue again at most
-- this often (seconds), however often FIGHT and UPNEXT go out.
Constants.VIDEO_REPEAT = 20
-- What a DJ may say about a SoundCloud track (the TRACK message).
Constants.TITLE_MAX_LENGTH = 80
Constants.ARTIST_MAX_LENGTH = 40
-- SoundCloud tracks the player has saved to play from.
Constants.CRATE_LIMIT = 2000
-- Playlists the player saved from SoundCloud (a playlist link, or somebody's
-- likes): their numbers start above this, and there are at most so many,
-- of at most so many tracks each.
Constants.SAVED_PLAYLIST_BASE = 100000
Constants.SAVED_PLAYLIST_LIMIT = 50
Constants.SAVED_PLAYLIST_TRACKS = 500
Constants.PLAYLIST_NAME_LENGTH = 40
-- Where a saved playlist came from (Library.PlaylistSource), at most so long.
Constants.PLAYLIST_SOURCE_LENGTH = 160
-- Titles heard from DJs, kept for this session only.
Constants.HEARD_LIMIT = 200

-- Stations. A guild can have this many on air at once; a party has one.
Constants.STATION_LIMIT = 8
-- A station's name: at most so many characters, and so many bytes (the
-- characters of some languages take three), so that a STATE always fits.
Constants.STATION_NAME_LENGTH = 32
Constants.STATION_NAME_BYTES = 96
-- Fields a later phase fills in, sent as 0 until then: the DJ's crossfade
-- in seconds, the vote to skip setting (0 off, 1 half, 2 two-thirds), and
-- the votes counted for the song that is on.
Constants.MAX_CROSSFADE = 12
Constants.MAX_SKIP_MODE = 2
Constants.MAX_VOTES = 999
-- How many listeners a host may say its station has (the STATE's
-- `listeners`).
Constants.MAX_LISTENERS = 9999

-------------------------------------------------------------------------------
-- Station timing (seconds unless noted)
-------------------------------------------------------------------------------

-- A song the DJ starts is scheduled this far ahead, so the message reaches
-- every listener before the song begins. The DJ can change it (setting
-- "leadTime"); this is what it starts at, and the most it can be.
Constants.LEAD_TIME = 3
Constants.MAX_LEAD_TIME = 5
-- Silence between one song and the next one in a set. The DJ can change it
-- (setting "songGap"); this is what it starts at, and the most it can be.
Constants.TRACK_GAP = 1
Constants.MAX_SONG_GAP = 10
-- An announced "next song" is not changed this close to its start, because a
-- listener may already have started it.
Constants.NEXT_LOCK = 4
-- The DJ repeats the programme this often so that late arrivals catch up and
-- listeners notice when the DJ is gone.
Constants.HEARTBEAT = 30
-- A DJ not heard from for this long has lost the air.
Constants.SESSION_TIMEOUT = 75
-- A lost DJ's programme is forgotten this long after it ran out.
Constants.SESSION_FORGET = 120
-- A listener says "I am listening" this often, for the list of listeners...
Constants.LISTEN_BEAT = 60
-- ...and is taken off the list when not heard from for this long.
Constants.LISTEN_TIMEOUT = 150
-- It is first said a random moment after tuning in to a set, so that a whole
-- guild does not speak at once when a DJ goes on air.
Constants.LISTEN_JITTER_MIN = 1
Constants.LISTEN_JITTER_MAX = 6
-- Asked what is on, a listener says it again, but no more often than this.
Constants.LISTEN_REPLY_INTERVAL = 15
-- A listener who is at most this late starts the song as if on time.
Constants.LATE_GRACE = 2
-- A song with less than this left is never restarted for a late joiner.
Constants.MIN_REMAINING = 20
-- A join piece that began at most this long ago is still taken (the listener
-- then runs that little behind) rather than waiting for the next one.
Constants.JOIN_SLACK = 0.15
-- Before going on air the booth asks the room what is on, and waits this
-- long for the answers. It has to be longer than the slowest answer:
-- QUERY_SPREAD, plus SEND_REFILL, plus the time on the wire.
Constants.AIR_CHECK = 4
-- The DJ answers "what is on?" at most once per this many seconds...
Constants.REASSERT_INTERVAL = 1.5
-- ...and at a random moment within this many seconds of being asked, so
-- that the guild's stations do not all answer in the same instant.
Constants.QUERY_SPREAD = 2
-- A listener who has just logged in, or tuned in to silence, picks a
-- station this long after asking what is on: the stations answer within
-- QUERY_SPREAD, and each answer says how many listen to it...
Constants.STATION_PICK = 3
-- ...or, when no station has answered by then, this long after asking.
Constants.STATION_SETTLE = 10
-- A set numbered further into the future than this cannot be real (a set's
-- number is the realm time it began) and is refused.
Constants.SESSION_FUTURE_LIMIT = 300
-- Login greeting ("what is on?") delay after entering the world.
Constants.GREETING_DELAY = 8
-- A sender whose guild rank is not known yet is looked up for this long
-- before being treated as an ordinary member.
Constants.STANDING_WAIT = 8
-- A roster that has not arrived this long after it was asked for is treated
-- as unavailable on this client.
Constants.ROSTER_WAIT = 20
Constants.ROSTER_SCAN_INTERVAL = 5
-- The game reports a change to the party in bursts; it is read this long
-- after the last report.
Constants.GROUP_SCAN_DELAY = 0.5
-- Having joined a party, a copy asks it what is on this much later.
Constants.GROUP_GREETING_DELAY = 2

-- Fade-out lengths in milliseconds (the unit StopSound takes).
Constants.FADE_STOP_MS = 1500
Constants.FADE_SWITCH_MS = 600
Constants.FADE_CUT_MS = 1000

-- Client settings the addon changed are put back this long after they were
-- last needed, so they do not flicker between two songs of a set.
Constants.SETTINGS_RESTORE_DELAY = 5

-- The open decks setting is repeated to newcomers after a random delay in
-- this range, unless somebody else said it first.
Constants.POLICY_REPLY_MIN = 1
Constants.POLICY_REPLY_MAX = 6
Constants.POLICY_REPLY_INTERVAL = 20
-- A setting stamped further in the future than this is refused.
Constants.POLICY_FUTURE_LIMIT = 300
-- A change stamped within this many seconds of now counts as "made just
-- now", which is when its author's rank can be checked.
Constants.POLICY_FRESH = 300

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------

-- Sound channels PlaySoundFile accepts, and the client settings that switch
-- each one on and set its loudness.
Constants.CHANNELS = {
    { value = "Dialog", enable = "Sound_EnableDialog", volume = "Sound_DialogVolume" },
    { value = "Master", enable = "Sound_EnableAllSound", volume = "Sound_MasterVolume" },
    { value = "SFX", enable = "Sound_EnableSFX", volume = "Sound_SFXVolume" },
    { value = "Ambience", enable = "Sound_EnableAmbience", volume = "Sound_AmbienceVolume" },
    { value = "Music", enable = "Sound_EnableMusic", volume = "Sound_MusicVolume" },
}

-- What a listener who arrives mid-song does: "jump" in at the current spot
-- (at the next join piece), "restart" the song from the top, or "wait" for
-- the next song.
Constants.JOIN_POLICIES = { "jump", "restart", "wait" }
Constants.AUTOPLAY_MODES = { "order", "shuffle", "off" }

Constants.MUSIC_FOLDER = "Interface\\AddOns\\GuildListeningParty\\Music\\"
-- Every song again, cut into pieces that start every few seconds: what a
-- late listener joins with (see Services/Library.lua).
Constants.PARTS_FOLDER = Constants.MUSIC_FOLDER .. "parts\\"
-- The two client settings the addon changes while it needs them changed
-- (see Services/Player.lua).
Constants.CVAR_GAME_MUSIC = "Sound_EnableMusic"
Constants.CVAR_BACKGROUND_SOUND = "Sound_EnableSoundWhenGameIsInBG"

Constants.MAX_ERROR_LOG = 20
Constants.QUEUE_LIMIT = 50
-- Songs the DJ's booth remembers having played, for "previous song".
Constants.HISTORY_LIMIT = 20

-------------------------------------------------------------------------------
-- The bridge to the companion app (docs/BRIDGE.md is the contract)
-------------------------------------------------------------------------------

Constants.LINK = {
    PROTOCOL = 1,
    HELPER_FORMAT = "GuildListeningParty_Link%03d",
    SLOT_FORMAT = "GuildListeningParty_Slot%03d",
    -- Lanes: the first helper, and the frame's length in bytes (8 helpers
    -- carry one byte).
    UP_FIRST = 1,
    UP_BYTES = 32,
    DOWN_FIRST = 257,
    DOWN_BYTES = 24,
    SLOTS = 128,
    MAGIC_UP = 197, -- 0xC5
    MAGIC_UP_CLOSING = 198, -- 0xC6
    MAGIC_DOWN = 92, -- 0x5C
    HEADER_BYTES = 6,
    CRC_BYTES = 2,
    MAX_MESSAGE_BYTES = 4096,
    -- How often the addon looks at the app's lane (seconds).
    PACE_BUSY = 0.1,
    PACE_IDLE = 1,
    PACE_SEARCH = 3,
    PACE_LOGIN = 0.5,
    LOGIN_WINDOW = 30,
    BUSY_LINGER = 2,
    -- A fragment not acknowledged for this long starts the session over.
    STALL = 5,
    -- The app counts as gone when its lane has not changed for this long.
    PEER_TIMEOUT = 45,
}

-- Message types (the first byte).
Constants.LINK_MSG = {
    HELLO = 1,
    PING = 2,
    STATE = 3,
    RESOLVE = 4,
    OPEN = 5,
    BULKACK = 6,
    VIDEO = 7, -- "this track is that YouTube video" (docs/YOUTUBE.md)
    SIGNIN = 16,
    SIGNOUT = 17,
    LIST = 18,
    SEARCH = 19,
    APP_HELLO = 129,
    APP_STATUS = 130,
    APP_RESOLVED = 131,
    APP_BULK = 132,
    APP_ACCOUNT = 133,
    APP_ITEMS = 134,
    -- The global room (docs/GLOBAL.md, section 2).
    GSEND = 20,
    GFOLLOW = 21,
    GLIST = 22,
    GREPORT = 23,
    APP_GRECV = 135,
    APP_GSTATUS = 136,
}

-- How the app says publishing the player's own global station goes
-- (GSTATUS).
Constants.GLOBAL_RESULT = {
    LISTED = 0,
    SIGNIN = 1,
    NAME = 2,
    TAKEN = 3,
    BANNED = 4,
    OFFLINE = 5,
    ENDED = 6,
    RATE = 7,
    FULL = 8,
}
-- Why a player reports a global station (GREPORT).
Constants.REPORT_REASONS = { name = 1, music = 2, spam = 3, other = 4 }
-- The list of global stations is asked for again this often (seconds)
-- while the player looks at it, and holds at most this many.
Constants.GLOBAL_LIST_REFRESH = 60
Constants.GLOBAL_LIST_LIMIT = 50
-- A global station the player picked has this long to send its programme.
Constants.GLOBAL_TUNE_WAIT = 20
-- A global DJ's key: this, then the sender the app names ("@sc123456").
Constants.GLOBAL_KEY_PREFIX = "@"
Constants.GLOBAL_DJ_MAX_LENGTH = 40

-- The addon tells the app the realm time this often (seconds): while a
-- SoundCloud track is on the programme, and otherwise.
Constants.PING_PLAYING = 10
Constants.PING_IDLE = 30
-- A pasted link the app has not answered for this long is given up.
Constants.RESOLVE_TIMEOUT = 15
-- For this long after login (or /reload) the app is not told "silence": the
-- station first has to hear the stations again and pick one (the login
-- greeting, at most GREETING_DELAY, then STATION_PICK), and meanwhile the
-- app plays on what it was playing.
Constants.SILENCE_GRACE = 15
Constants.URL_MAX_BYTES = 300

-- The project's website, where the companion app is downloaded. The addon
-- never opens it (it cannot): it only shows it for the player to copy into
-- a browser. This is the one web address in the addon's code
-- (tests/test_api_usage.lua checks that).
Constants.WEBSITE = "https://guildlisteningparty.com"
Constants.WEBSITE_SETUP = Constants.WEBSITE .. "/setup"
Constants.DEFAULT_VOLUME = 70

-- The invitation a player posts in guild or group chat (Modules/Invite.lua):
-- one line of at most CHAT_MAX_BYTES bytes, and no more than one per chat
-- every INVITE_COOLDOWN seconds.
Constants.INVITE_COOLDOWN = 60
Constants.CHAT_MAX_BYTES = 255
