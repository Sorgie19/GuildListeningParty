-- Guild Listening Party: English text. Every string the player can see is
-- here, so other languages can be added as further files that overwrite
-- these entries. A missing entry shows its own name rather than an error.

local _, ns = ...

local L = setmetatable({}, {
    __index = function(_, key)
        return tostring(key)
    end,
})
ns.L = L

L.ADDON_TITLE = "Guild Listening Party"
L.CLOSE = "Close"
L.YES = "Yes"
L.NO = "No"

-- Chat: general ---------------------------------------------------------------
L.MSG_WELCOME =
    "Loaded. Type /glp to open the station. Songs follow the game's %s volume slider (Options, Audio); you can pick another one in the settings."
L.MSG_ON_AIR = "%s is on air. Type /glp to open the station."
L.MSG_OFF_AIR = "%s went off air."
L.MSG_SIGNAL_LOST = "Lost contact with %s. The station is off air."
L.MSG_LEFT_PARTY = "You left the party, so you no longer hear %s."
L.MSG_DECKS_OPEN = "The decks are open: any guild member may DJ."
L.MSG_DECKS_CLOSED = "The decks are closed: only the guild master and officers may DJ."
L.MSG_UPDATE_AVAILABLE =
    "A guild member runs version %s; you have %s. Update the addon and restart the game to get the newest songs."
L.MSG_STATUS_COPY_HINT = "Type /glp status copy for a window you can copy this from."
L.MSG_WINDOWS_RESET = "Windows moved back to where they started."
L.MSG_DEBUG_ON = "Debug messages on."
L.MSG_DEBUG_OFF = "Debug messages off."
L.MSG_UNKNOWN_COMMAND = "Unknown command '%s'. Type /glp help."
L.MSG_NOT_READY = "Still loading; try again in a moment."
L.MSG_COMMAND_FAILED = "That did not work. Type /glp status copy and report what it shows."

-- Chat: commands --------------------------------------------------------------
L.CMD_MSG_TUNED_IN = "Tuned in: you will hear the station when a DJ is on air."
L.CMD_MSG_TUNED_OUT = "Tuned out: you will not hear the station until you tune in again."
L.CMD_MSG_ON_AIR_IDLE = "%s is on air. No song is playing right now."
L.CMD_MSG_ON_AIR_SONG = "%s is on air: %s"
L.CMD_MSG_ON_AIR_PARTY = "That set is played for your party."
L.CMD_MSG_ELSEWHERE_GUILD = "Your guild's station is on air too (%s). Type /glp prefer guild to hear it instead."
L.CMD_MSG_ELSEWHERE_PARTY = "Your party's station is on air too (%s). Type /glp prefer party to hear it instead."
L.CMD_MSG_PREFER_GUILD = "When your party and your guild are both on air, you hear your guild."
L.CMD_MSG_PREFER_PARTY = "When your party and your guild are both on air, you hear your party."
L.CMD_MSG_PREFER_USAGE = "Say which: /glp prefer party, or /glp prefer guild."
L.CMD_MSG_DJ_USAGE = "Say who to play for: /glp dj party, or /glp dj guild. Plain /glp dj picks for you."
L.CMD_MSG_SONGS = "%d song(s) in the library:"
L.CMD_MSG_SONG_NOT_FOUND = "No song matches that. Type /glp songs for the list."
L.CMD_MSG_SONG_AMBIGUOUS = "More than one song matches that. Use its number from /glp songs."
L.CMD_MSG_QUEUED = "Queued: %s"
L.CMD_MSG_QUEUE_CLEARED = "Queue cleared."
L.CMD_MSG_PLAYLISTS = "Playlists (playing from: %s). Pick one with /glp playlist and its number, or /glp playlist all:"
L.CMD_MSG_NO_PLAYLISTS = "The song library has no playlists."
L.CMD_MSG_PLAYLIST_SET = "Playing from: %s"
L.CMD_MSG_PLAYLIST_UNKNOWN = "No such playlist. Type /glp playlist for the list."
L.CMD_MSG_NUMBER_RANGE = "Give a whole number from %d to %d."
L.CMD_MSG_GAP = "Pause between songs: %d s"
L.CMD_MSG_LEAD = "A song you pick starts after: %d s"

L.HELP_HEADER = "Guild Listening Party %s commands:"
L.HELP_TOGGLE = "open or close the station window"
L.HELP_TUNE = "tune in or out (also: /glp tune in, /glp tune out)"
L.HELP_NOW = "say what is on air"
L.HELP_WHO = "say who is on air and who is listening"
L.HELP_SONGS = "list the songs in the library"
L.HELP_DJ = "go on air, or off air when you are on (/glp dj party plays for your party, /glp dj guild for your guild)"
L.HELP_PREFER =
    "which station you hear when your party and your guild are both on air (/glp prefer party, /glp prefer guild)"
L.HELP_PLAY = "DJ: play a song now, by number or title; add a time to begin partway (/glp play 3, /glp play 3 30:00)"
L.HELP_SEEK = "DJ: jump to a spot in the song that is on, for everyone (/glp seek 30:00)"
L.HELP_QUEUE = "DJ: add a song to the queue (/glp queue 3), or /glp queue clear"
L.HELP_PLAYLIST = "DJ: list the playlists, or pick one to play from (/glp playlist 2, /glp playlist all)"
L.HELP_GAP = "DJ: seconds of pause between songs, 0 for none (/glp gap 0)"
L.HELP_LEAD = "DJ: seconds before a song you pick starts, 0 for at once (/glp lead 1)"
L.HELP_SKIP = "DJ: cut to the next song"
L.HELP_STOP = "DJ: stop the music but stay on air"
L.HELP_OPEN = "officers: /glp open on or off lets every guild member DJ, or not"
L.HELP_TEST = "play ten seconds of a song on your computer only"
L.HELP_STATUS = "show what the addon knows (add 'copy' for a copyable window)"
L.HELP_RESETWINDOWS = "move the windows back to where they started"
L.HELP_DEBUG = "switch debug messages on or off"
L.HELP_HELP = "show this list"

-- Sound test ------------------------------------------------------------------
L.TEST_MSG_EMPTY = "There are no songs in the library to test with."
L.TEST_MSG_ON_AIR = "A DJ is on air, so there is nothing to test: tune in and you should hear the station."
L.TEST_MSG_STARTED = "Playing ten seconds of '%s' on the %s channel. Only you hear this."
L.TEST_MSG_REFUSED =
    "The game refused to play the song. Check that game sound is on and that the %s channel is switched on. If you just installed or updated the addon, restart the game."
L.TEST_MSG_PROBE_YES = "The game reports the song as playing. If you hear nothing, raise that channel's volume slider."
L.TEST_MSG_PROBE_NO =
    "The game reports the song as not playing. Restart the game if the addon was installed or updated while it was running."
L.TEST_MSG_PROBE_UNKNOWN = "The game cannot say whether the song is playing. If you hear it, all is well."

-- Now playing -----------------------------------------------------------------
L.STATUS_OFF_AIR = "Off air"
L.NOW_ON_AIR = "On air: %s"
L.NOW_ON_AIR_YOU = "On air: you"
L.NOW_ON_AIR_PARTY = "On air for your party: %s"
L.NOW_ON_AIR_YOU_PARTY = "On air for your party: you"
L.NOW_ELSEWHERE_GUILD = "Your guild is on air too: %s"
L.NOW_ELSEWHERE_PARTY = "Your party is on air too: %s"
L.NOW_SIGNAL_LOST = "Lost contact with %s"
L.NOW_SILENCE = "Nobody is on air"
L.NOW_NOTHING = "No song is playing"
L.NOW_UNKNOWN_SONG = "A song this version does not have"
L.NOW_ENDED = "%s went off air."
L.NOW_ENDED_LOST = "Lost contact with %s."
L.NOW_ENDED_YOU = "You went off air."

L.HINT_OFF_AIR = "You will hear the station when a DJ goes on air."
L.HINT_IDLE = "The DJ is on air; the next song has not started yet."
L.HINT_STARTING = "Starts in %d s"
L.HINT_STARTING_AT = "Starts at %s in %d s"
L.HINT_SEEK = "DJ: click the bar to jump to another spot"
L.SEEK_TIP_TITLE = "Jump to a spot"
L.SEEK_TIP =
    "Click anywhere on the bar and the song jumps there for everyone, to the nearest ten seconds. From there it plays in ten-second pieces to its end."
L.HINT_BEHIND = "You joined late and run behind until the next song."
L.HINT_JOINING = "Jumping in at the current spot in %d s"
L.HINT_WAITING = "You joined mid-song; waiting for the next one."
L.HINT_WAITING_NEXT = "You joined mid-song; the next one starts in %s."
L.HINT_MISSING = "Update the addon to get this song."
L.HINT_REFUSED = "The game would not play it: check the %s sound channel."
L.HINT_TUNED_OUT = "You are tuned out."

L.TUNE_IN = "Tune in"
L.TUNE_OUT = "Tune out"
L.TUNE_HINT_IN = "You hear the station whenever a DJ is on air."
L.TUNE_HINT_OUT = "You are tuned out and hear nothing."

-- DJ booth --------------------------------------------------------------------
L.BOOTH_TITLE = "DJ booth"
L.BOOTH_GO_ON_AIR = "Go on air"
L.BOOTH_GO_OFF_AIR = "Go off air"
L.BOOTH_CHECKING = "Checking..."
L.BOOTH_STOP = "Stop music"
L.BOOTH_STOP_TIP = "Stops the song for everyone. You stay on air."
L.BOOTH_SKIP = "Next song"
L.BOOTH_SKIP_TIP = "Cuts to the next song: the queue first, then whatever 'After each song' says."
L.BOOTH_PLAYLIST = "Playlist:"
L.BOOTH_PLAYLIST_TIP =
    "The songs the booth plays from. The list below shows them, and 'After each song' stays within them. Left click and right click step through the playlists."
L.PLAYLIST_ALL = "All songs"
L.BOOTH_AUTOPLAY = "After each song:"
L.BOOTH_AUTOPLAY_TIP =
    "What plays when a song ends and the queue is empty. Left click and right click step through the choices."
L.AUTOPLAY_ORDER = "Play the next in the list"
L.AUTOPLAY_SHUFFLE = "Play a random song"
L.AUTOPLAY_OFF = "Stop"
L.BOOTH_CLEAR_QUEUE = "Clear queue"
L.BOOTH_UP_NEXT = "Up next: %s"
L.BOOTH_UP_NEXT_NONE = "Up next: nothing. Click a song to play it."
L.BOOTH_QUEUED = "(%d queued)"
L.BOOTH_ROOM = "Play for:"
L.BOOTH_ROOM_TIP =
    "Who hears your set: everyone in your guild, or only the party or raid group you are in. In a party anyone may DJ. It cannot be changed while you are on air."
L.ROOM_GUILD = "My guild"
L.ROOM_PARTY = "My party"
L.BOOTH_NEXT_OFF_AIR = "Go on air, then click a song to play it for the guild."
L.BOOTH_NEXT_OFF_AIR_PARTY = "Go on air, then click a song to play it for your party."
L.BOOTH_NEXT_OPEN_DECKS = "The decks are open. Go on air, then click a song to play it for the guild."
L.BOOTH_HINT_NO_RANK =
    "Only the guild master and officers can DJ for the guild. An officer can open the decks to let every guild member DJ. In a party, anyone may DJ for the party."
L.BOOTH_HINT_NO_GUILD = "You are not in a guild."
L.BOOTH_HINT_NOWHERE =
    "You are in no guild and in no party: join a guild or a party to listen or to DJ. In a party, anyone may DJ."
L.BOOTH_CONFIRM_TAKEOVER = "%s is on air. Take over the station?"

L.BOOTH_MSG_ON_AIR = "You are on air. Click a song in the list to play it for the guild."
L.BOOTH_MSG_ON_AIR_PARTY = "You are on air for your party. Click a song in the list to play it for them."
L.BOOTH_MSG_OFF_AIR = "You are off air."
L.BOOTH_MSG_REVOKED = "You are off air: you may no longer DJ in this guild."
L.BOOTH_MSG_LEFT_PARTY = "You are off air: you are no longer in the party."
L.BOOTH_MSG_TAKEN_OVER = "%s took over the station. You are off air."
L.BOOTH_MSG_CHECKING = "Checking that nobody else is on air..."
L.BOOTH_MSG_TAKEN = "%s is already on air."
L.BOOTH_MSG_TAKEN_LEADER = "%s is already on air. Click 'Go on air' again to take over."
L.BOOTH_MSG_NO_GUILD = "You are not in a guild."
L.BOOTH_MSG_NOWHERE = "You need to be in a guild or in a party to DJ."
L.BOOTH_MSG_NO_GROUP = "You are not in a party."
L.BOOTH_MSG_NO_RANK = "Only the guild master and officers can DJ, unless an officer opens the decks (/glp open on)."
L.BOOTH_MSG_EMPTY = "There are no songs in the library to play."
L.BOOTH_MSG_LOCKDOWN = "The game blocks addon messages here (dungeons, raids, encounters), so you cannot DJ right now."
L.BOOTH_MSG_NOT_ON_AIR = "Go on air first (/glp dj)."
L.BOOTH_MSG_UNKNOWN_SONG = "That song is not in the library."
L.BOOTH_MSG_NO_SEEK = "This song can only be played from its start: it has no join pieces."
L.BOOTH_MSG_NO_SONG = "No song is on."
L.CMD_MSG_SEEK = "Jumping to %s for everyone."
L.CMD_MSG_SEEK_USAGE = "Say where, as minutes:seconds or as seconds: /glp seek 30:00"
L.BOOTH_MSG_QUEUE_FULL = "The queue is full."
L.DECKS_MSG_NO_RANK = "Only the guild master and officers can open or close the decks."

-- Song list -------------------------------------------------------------------
L.LIBRARY_TITLE = "Songs (%d)"
L.LIBRARY_TITLE_PLAYLIST = "%s (%d)"
L.LIBRARY_HINT_DJ = "Click a song to play it now; + queues it."
L.LIBRARY_EMPTY = "The song library is empty. See the README: songs are added with scripts/library.mjs."
L.LIBRARY_ROW_TIP = "DJs click a song to play it for everyone listening."
L.LIBRARY_ROW_TIP_DJ = "Click to play this for everyone listening. The + button queues it instead."
L.LIBRARY_QUEUE_TIP = "Add to the queue"

-- Settings --------------------------------------------------------------------
L.TAB_STATION = "Station"
L.TAB_SETTINGS = "Settings"
L.TAB_LISTENERS = "Listeners"
L.TAB_LISTENERS_COUNT = "Listeners (%d)"

L.LISTENERS_DJ_HEADER = "On air"
L.LISTENERS_HEADER = "Listening now (%d)"
L.LISTENERS_EMPTY = "Nobody else is tuned in yet."
L.LISTENERS_EMPTY_OFF_AIR = "The list fills when a DJ goes on air."
L.LISTENERS_HINT =
    "People appear here a few seconds after they tune in. Someone inside a dungeon or raid can drop off the list and still be listening."
L.LISTENERS_HINT_HIDDEN =
    "You are listening but not on this list: you switched off 'Show me in the list of listeners' under Settings."
L.WHO_ON_AIR = "On air: %s"
L.WHO_ON_AIR_YOU = "On air: %s (you)"
L.WHO_LISTENING = "Listening (%d): %s"
L.WHO_NOBODY = "Nobody else is tuned in yet."
L.WHO_YOU = "%s (you)"
L.UPDATE_LABEL = "Update available: %s"

L.SET_HEADER_LISTENING = "Listening"
L.SET_TUNED_IN = "Play the station whenever a DJ is on air"
L.SET_TUNED_IN_TIP = "Switch this off to stop hearing the station. It is the same as the Tune out button."
L.SET_SHOW_LISTENING = "Show me in the list of listeners"
L.SET_SHOW_LISTENING_TIP =
    "While you are tuned in to a set, the others it is played for see your name under Listeners. Switch this off to listen without being listed."
L.SET_PREFER_ROOM = "If my party and guild are both on air:"
L.SET_PREFER_ROOM_TIP =
    "A set is played for a guild or for a party. When you are in both and both have a DJ on air, this says which one you hear. The other goes on without you."
L.PREFER_PARTY = "Hear my party"
L.PREFER_GUILD = "Hear my guild"
L.SET_CHANNEL = "Play songs through:"
L.SET_CHANNEL_TIP =
    "A song has no volume of its own: it is as loud as the game volume slider you pick here. A change applies from the next song."
L.SET_CHANNEL_HINT = "Loudness follows that slider in the game's Options, Audio."
L.CHANNEL_DIALOG = "Dialog volume"
L.CHANNEL_MASTER = "Master volume"
L.CHANNEL_SFX = "Effects volume"
L.CHANNEL_AMBIENCE = "Ambience volume"
L.CHANNEL_MUSIC = "Music volume"
L.SET_MUTE_GAME_MUSIC = "Switch the game's own music off while a song plays"
L.SET_MUTE_GAME_MUSIC_TIP =
    "Otherwise zone music and the station play over each other. The game's music is switched back on a few seconds after the last song. Does nothing when songs play through Music volume."
L.SET_PLAY_IN_BACKGROUND = "Keep playing while the game is in the background"
L.SET_PLAY_IN_BACKGROUND_TIP =
    "The game silences an addon's sound when you switch to another window, and the song does not come back. With this on, the game's 'Sound in Background' option is switched on while the station is on air and put back afterwards. Other game sounds are then heard in the background too."
L.SET_JOIN_POLICY = "When I join mid-song:"
L.SET_JOIN_POLICY_TIP =
    "The game can only play a file from its start, so every song is also stored in ten-second pieces. Jump in: wait for the next piece (ten seconds at most), then hear the song from the right spot, in step with everyone. Or hear it from the top (you run behind the others until the next song), or wait in silence for the next song."
L.JOIN_JUMP = "Jump in where it is"
L.JOIN_RESTART = "Play it from the top"
L.JOIN_WAIT = "Wait for the next song"
L.SET_CHAT_NOTICES = "Tell me in chat when a DJ goes on or off air"
L.SET_MINIMAP = "Show the minimap button"

L.SET_HEADER_DJ = "When you DJ"
L.SET_LEAD_TIME = "A song I pick starts:"
L.SET_LEAD_TIME_TIP =
    "How long after you click a song it starts for everyone. The wait gives your message time to reach every listener, so they all start together. With a short wait, or none, the song starts sooner but some listeners may begin a moment late."
L.SET_SONG_GAP = "Pause between songs:"
L.SET_SONG_GAP_TIP =
    "The silence between one song and the next when the set plays on by itself. With none, the next song starts on the first whole second after the last one ends."
L.LEAD_AT_ONCE = "At once"
L.GAP_NONE = "None"
L.SECONDS = "%d s"

L.SET_HEADER_GUILD = "Guild"
L.SET_OPEN_DECKS = "Open decks: any guild member may DJ"
L.SET_OPEN_DECKS_TIP =
    "Off: only the guild master and officers may DJ. On: every member may, while nobody else is on air. Officers can always take over. The setting applies to the whole guild."
L.SET_OPEN_DECKS_HINT_LEADER = "You set this for the whole guild. It stays as you leave it until an officer changes it."
L.SET_OPEN_DECKS_HINT_MEMBER = "Only the guild master and officers can change this."
L.SET_OPEN_DECKS_HINT_FORCED =
    "Switched on by this version of the addon for testing: every guild member may DJ (Data/Owners.lua)."

L.SET_HEADER_TOOLS = "Tools"
L.SET_SOUND_TEST = "Sound test"
L.SET_SOUND_TEST_TIP = "Plays ten seconds of a song on your computer only, to check that you can hear the station."
L.SET_STATUS = "Status report"
L.SET_STATUS_TIP = "Everything the addon knows right now, as text you can copy."
L.SET_RESET_WINDOWS = "Reset windows"

L.STATUS_TITLE = "Guild Listening Party status"
L.STATUS_HINT = "Press Ctrl+A, then Ctrl+C to copy."

-- Minimap ---------------------------------------------------------------------
L.MINIMAP_TIP_LEFT = "Left click: open the station"
L.MINIMAP_TIP_RIGHT = "Right click: tune in or out"
L.MINIMAP_TIP_DRAG = "Drag: move this button"
