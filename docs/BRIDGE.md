# The bridge between the addon and the companion app

The addon cannot reach the internet and cannot play a stream. The companion
app (a small Windows tray program, `companion/`) can do both, so SoundCloud
tracks are played by the app while the addon stays the place where players
see and control the station.

The two talk through one file the game already keeps: the character's
`AddOns.txt`, which records which addons are switched on. The addon ships
with several hundred empty "helper" addons. Whether a helper is switched on
or off is one bit; a row of helpers is a small frame of bytes.

- **Addon to app.** The addon switches helpers on and off and asks the game
  to save the list. The game writes `AddOns.txt`; the app watches that file.
- **App to addon.** The app rewrites the helper lines of `AddOns.txt`. The
  addon asks the game to read the list again and looks at the helpers.
- **Larger data, app to addon.** The app writes a Lua data file that a
  load-on-demand helper names in its TOC, and the addon loads that helper.
  A helper can be loaded once per interface session.

Nothing here touches the game's process, memory or input. The technique of
signalling through addon enable states is the one the Wisp AI addon uses on
this client; this is an independent implementation with its own format, and
no code is shared.

Protocol version: **1**. This file is the contract: the reference
implementations are `GuildListeningParty/Services/Link.lua` and
`companion/src/main/` (`frame.js`, `arq.js`, `messages.js`,
`addons-file.js`), and both are tested against
`tests/fixtures/bridge_vectors.txt`.

## 1. Files and helpers

Everything is under the game folder (`<WoW>\_forever_`).

| Thing | Where |
| --- | --- |
| State file | `WTF\Account\<account>\<realm>\<character>\AddOns.txt`, one per character |
| Link helpers | `Interface\AddOns\GuildListeningParty_Link001` ... `_Link448` |
| Slot helpers | `Interface\AddOns\GuildListeningParty_Slot001` ... `_Slot128` |
| Inbox | `Interface\AddOns\GuildListeningParty_Inbox\Inbox.lua` |

`AddOns.txt` is text, one addon per line: `<Name>: enabled` or
`<Name>: disabled`, with `\r\n` or `\n` line ends. A helper with no line is
enabled (the game may leave out addons that were never changed).

A link helper is a folder holding only a TOC, with no code:

```
## Interface: 16001
## Title: Guild Listening Party (link 001)
## Notes: Carries messages between Guild Listening Party and its companion app. Holds no code.
## Group: GuildListeningParty
## LoadOnDemand: 1
## Dependencies: GuildListeningParty
```

A slot helper is the same with title `(slot 001)` and one file line:

```
..\GuildListeningParty_Inbox\Inbox.lua
```

The inbox folder has no TOC; it only holds the file the slots name.
`Inbox.lua` must exist when the game starts (new files are only found at
startup); it is installed holding an empty delivery (section 6).

### Lanes

| Lane | Direction | Helpers | Bits | Frame |
| --- | --- | --- | --- | --- |
| UP | addon to app | Link001 ... Link256 | 256 | 32 bytes |
| DOWN | app to addon | Link257 ... Link448 | 192 | 24 bytes |

Bit `i` of a lane (counting from 0) is helper `first + i`. It is byte
`floor(i / 8)` of the frame, value `2 ^ (i mod 8)` (least significant bit
first). Enabled is 1, disabled is 0.

The addon reads and writes states for the logged-in character only
(`C_AddOns.GetAddOnEnableState(name, guid)`, where 2 means enabled, and
`EnableAddOn` / `DisableAddOn(name, guid)`).

## 2. Frames

Both lanes use the same layout; only the length differs (`L` = 32 or 24).

| Offset | Size | Field | Meaning |
| --- | --- | --- | --- |
| 0 | 1 | `magic` | UP: `0xC5`. DOWN: `0x5C`. UP `0xC6` is a closing frame (section 5) |
| 1 | 1 | `sid` | The sender's session, 1 to 255 |
| 2 | 1 | `toSid` | The peer session this frame is for, 0 when not known |
| 3 | 1 | `seq` | Number of the fragment in this frame, 1 to 255; 0 when none was sent yet |
| 4 | 1 | `ack` | Number of the last fragment taken from the peer, 0 for none |
| 5 | 1 | `ctl` | Bits 0 to 5: payload length. Bit 6: first fragment of a message. Bit 7: last fragment |
| 6 | L - 8 | `payload` | `length` bytes, then zero bytes to the end |
| L - 2 | 2 | `crc` | CRC-16/CCITT-FALSE of bytes 0 to L - 3, high byte first |

Payload capacity: 24 bytes UP, 16 bytes DOWN.

CRC-16/CCITT-FALSE: polynomial `0x1021`, start value `0xFFFF`, no bit
reversal, no final XOR. The check value of the ASCII text `123456789` is
`0x29B1`.

A frame is **valid** when the magic is right for its lane, `sid` is not 0,
the length fits the capacity, every payload byte after `length` is 0, and
the CRC matches. With `seq` 0 the length must be 0 and bits 6 and 7 clear.
Anything else is not a frame and is ignored: a lane nobody has written yet
reads as all ones, which fails the magic.

After 255 comes 1 (`next(n) = n mod 255 + 1`).

## 3. Sessions and reliable delivery

Each side keeps, for the peer it talks to:

- `sid`: its own session number, picked at random (1 to 255) when it starts.
  The addon starts a new session at every interface load; the app at every
  launch.
- `peerSid`: the peer's session as last seen, 0 at first.
- `sendSeq`: the number of the fragment in its frame, 0 before the first.
- `recvSeq`: the number of the last fragment it took, 0 before the first.
- an outgoing queue of messages, each cut into fragments of at most the
  lane's capacity, and at most one message being assembled from the peer.

**Its frame** always says: `sid`, `toSid = peerSid`, `seq = sendSeq` with
that fragment's bytes and flags (nothing when `sendSeq` is 0), and
`ack = recvSeq`. Whenever its frame differs from what the file holds for its
lane, it writes it again. That is all "sending" is, and it is what repairs a
write the other side overwrote.

**On reading a valid frame from the peer**, in this order:

1. `frame.sid` differs from `peerSid`: the peer is new. Set
   `peerSid = frame.sid`, `sendSeq = 0`, `recvSeq = 0`, drop the message
   being assembled, and put the message that was being sent (if any) back at
   the head of the queue, to be sent again from its first fragment.
2. `frame.toSid` is not this side's `sid`: the peer does not know this
   session yet. Take nothing else from the frame. (Writing our frame, which
   names us, is what tells it.)
3. Otherwise, `ack`: remember `frame.ack`. The fragment in our frame has
   arrived when `sendSeq` is 0 (there is none) or `frame.ack == sendSeq`.
   Only then may another fragment go, and only when there is one (the rest
   of the message, or the next message in the queue): then
   `sendSeq = next(sendSeq)` and the frame carries it. With nothing more to
   send, the frame keeps the acknowledged fragment unchanged. This is
   checked again whenever a message is queued, not only when a frame is
   read.
4. And `seq`: when `frame.seq == next(recvSeq)`, take the fragment and set
   `recvSeq = frame.seq`. A first fragment starts a new message; a fragment
   that is not first with no message started is dropped (but still taken,
   so the sender moves on). A last fragment completes the message, which is
   then handed to the application. When `frame.seq == recvSeq` it is a
   repeat and nothing is done. Any other number is ignored.

A side puts no fragment in its frame while it does not know the peer
(`peerSid` is 0): until then its frame has `seq` 0.

A message is at most 4,096 bytes. A longer one is dropped by the receiver.

After a session starts, and after the peer turns out to be new (step 1),
the first message a side sends is its HELLO (section 7), ahead of anything
still waiting in the queue.

**Stalled.** A side whose fragment has not been acknowledged for 5 seconds,
although the peer's frame changed within those 5 seconds (the peer is
alive, but the two disagree about where they are), picks a new `sid` and
starts over (`sendSeq = 0`, `recvSeq = 0`, nothing assembled, the message
in flight back in the queue). The peer sees a new session and does the
same. At most once per 5 seconds. A peer whose frame does not change at
all is simply gone: nothing is restarted, and nothing more is written for
it.

**Gone.** The addon treats the app as gone when the DOWN lane has not
changed for 75 seconds. The app acknowledges every PING, which changes its
frame, so a running app is never taken for gone.

**Messages already delivered are not repeated** by a restart, but one in
flight is sent again from the start, so the application must tolerate
receiving a message twice. Every message below is either a complete state
(the newer one replaces the older) or carries a request number.

**Coalescing.** A message waiting in the queue, not yet started, may be
replaced by a newer one of the same kind (STATE, STATUS, PING).

### Who writes when

The addon is the only writer from inside the game, and it decides the pace.

*Addon*, on a timer (never per frame): unless the game's addon list window
is open (reading would throw away the player's unsaved ticks), it asks the
game to read `AddOns.txt` again, reads the DOWN lane, handles the frame,
and then, if its own frame is not what the helpers show, sets the helpers
and saves. Reading again and saving happen in one call each, with no yield
between setting helpers and saving.

| Addon is | Reads every |
| --- | --- |
| Searching: no app seen in this session | 3 s (0.5 s for the first 30 s after login) |
| Idle: app known, nothing in flight | 1 s |
| Busy: a fragment unacknowledged, a message half assembled, a reply expected, or any of those in the last 2 s | 0.1 s |

*App*: watches the folder of every `AddOns.txt` and also looks at each file
every 250 ms. On a change it reads the whole file. A read that is empty, or
does not end with a line end, is the game still writing: look again shortly.
It handles the UP frame and then, if the DOWN lane in the file is not its
frame, rewrites the file:

1. Build the new text: every line kept byte for byte, except that the DOWN
   helpers' lines say what the frame needs; a DOWN helper with no line gets
   one appended. Line ends are those the file already uses.
2. Write it to `AddOns.txt.glp.tmp` beside the file.
3. Read `AddOns.txt` again. If it is no longer the text from step 1's
   input, the game saved meanwhile: delete the temporary file and start
   over from the new content.
4. Rename the temporary file over `AddOns.txt`. A sharing or permission
   error is retried a few times a few milliseconds apart, with step 3
   repeated before each try.

The app never writes a file whose UP lane does not hold a valid frame: such
a character has no copy of the addon running the bridge.

When it starts, the app writes its frame (with `seq` 0) into every state
file whose UP lane holds a valid frame, so that a game already running
finds it. It must not use a `sid` equal to the `toSid` of any UP frame it
found, so that a frame meant for an earlier run of the app is never taken
as new.

Several characters can have state files. The app keeps one link per file.
The link whose UP frame changed most recently is the one whose STATE it
plays.

## 4. Clocks

Songs are timed in realm time: epoch seconds as the game reports them,
which every player's client shares. The addon knows it to a fraction of a
second (`Services/Clock.lua`). The app learns it from PING messages, each
stamped with the addon's realm time in milliseconds at the moment the frame
carrying it is written (not when it was queued).

For each PING the app notes `d = local - stamp`, where `local` is its own
monotonic clock in milliseconds when it first saw that frame. The file took
some milliseconds to arrive, so every `d` is a little too large; the
smallest `d` of the last ten minutes is the estimate, and

```
realm now = local now - smallest d
```

A PING marked "not calibrated" (the addon only knows whole seconds yet) is
used only when nothing better has been seen. If five PINGs in a row give a
`d` more than one second away from the estimate, the estimate starts over
(the realm clock or the addon's reading of it jumped).

## 5. Closing

On logout or interface reload the addon writes one last frame with magic
`0xC6` (otherwise a normal frame). The app then expects a new session in
that file within 20 seconds (an interface reload); if none comes, it stops
that link's music. A link whose file has not changed for 120 seconds is
treated the same way (the game ended without saying so).

## 6. Bulk delivery (app to addon)

For a message too long to send in a few frames (more than 48 bytes), while
the addon reported free slots:

1. The app gives the delivery the next serial number (1 to 65,535, then 1
   again) and writes `Inbox.lua`, through a temporary file and a rename, as
   exactly this one line, where `<data>` is the message in standard base64
   (`A-Z a-z 0-9 + /`, padded with `=`):

   ```lua
   local receive = GuildListeningParty_Inbox if receive then receive(<serial>, "<data>") end
   ```

2. It sends a BULK message (section 7) through the DOWN lane.
3. The addon loads the next slot helper it has not used in this interface
   session. The game runs `Inbox.lua`, which hands the serial and the data
   to the addon's global function. The addon checks the serial, the length
   and the CRC against the BULK message, and then treats the decoded bytes
   exactly as a message that arrived through the lane.
4. The addon answers BULKACK, saying whether it worked and how many slots
   it has left. The app does not start another delivery before the answer,
   or 5 seconds.

A bulk delivery is at most 262,144 bytes.

When it did not work, or no slots are left, the app sends the message
through the lane instead, where a message is at most 4,096 bytes: an ITEMS
list that is longer is then sent as several ITEMS messages (section 7). An
installed, never-used `Inbox.lua` holds serial 0 and empty data.

## 7. Messages

The first byte is the type. Numbers are unsigned, high byte first.
`str` is one length byte, then that many bytes of UTF-8. "rest" is every
byte to the end of the message. Unknown types are ignored; extra bytes
after the fields of a known type are ignored, so later versions can add to
the end.

A track is identified by SoundCloud's numeric track id (6 bytes). No web
address is ever sent to the addon, and the only one the addon sends is the
text a player pasted (RESOLVE).

A time in a pasted link (`?t=754`, `#t=12:34`) is the addon's to read, from
that text; the app says what the link is and nothing about the time. The
track then begins there through a slot's `offsetS`, which is as old as the
bridge ([PROTOCOL.md](PROTOCOL.md), "A queued song begun partway").

### Addon to app

| Type | Name | Fields |
| --- | --- | --- |
| `0x01` | HELLO | `proto`(1) = 1, addon version `major`(1) `minor`(1) `patch`(1), `slotsLeft`(1), `flags`(1): bit 0 = clock calibrated. First message of every session |
| `0x02` | PING | `flags`(1): bit 0 = clock calibrated; `realmMs`(6). Every 10 s while a programme is set, every 30 s otherwise, and three times half a second apart after HELLO |
| `0x03` | STATE | `flags`(1): bit 0 = a current slot follows, bit 1 = a next slot follows, bit 2 = muted; `volume`(1) 0 to 100; then the slots present, current first. See below |
| `0x04` | RESOLVE | `req`(1), `url`(rest): the text a player pasted, at most 300 bytes |
| `0x05` | OPEN | `track`(6): show that track's SoundCloud page in the player's browser |
| `0x06` | BULKACK | `serial`(2), `ok`(1): 1 or 0, `slotsLeft`(1) |
| `0x07` | VIDEO | `track`(6), `video`(str): that track is this YouTube video, 11 characters. See "YouTube" below |
| `0x10` | SIGNIN | none: open SoundCloud's sign-in page in the player's browser |
| `0x11` | SIGNOUT | none |
| `0x12` | LIST | `req`(1), `kind`(1): 1 my playlists, 2 liked tracks, 3 my uploads, 4 the tracks of a playlist, 5 new from people I follow; `playlist`(6), 0 unless kind is 4 |
| `0x13` | SEARCH | `req`(1), `query`(rest), at most 80 bytes |

A **slot** is `track`(6), `startAtMs`(6), `durationS`(3), `offsetS`(3):
18 bytes.

- `startAtMs`: realm time of the song's first second, in milliseconds.
- `durationS`: its length in whole seconds.
- `offsetS`: where in the song the sound begins; 0 for its start. The sound
  begins at `startAtMs + offsetS * 1000`.

STATE is the whole of what this player should hear, never a command:

- The current slot is sounding now: its position is `realm now - startAtMs`.
- The next slot is to start by itself when its beginning comes; the app
  should load it ahead of time.
- A slot is over at `startAtMs + durationS * 1000`.
- When the next slot begins before the current one is over, the two overlap:
  that is a crossfade (the DJ's setting, at most 12 s). Both play across the
  overlap, the current one fading out and the next one fading in; the app's
  is equal-power (the cosine and the sine of how far through the overlap),
  times the player's volume and the app's own. The current one still stops
  at its end.
- A STATE with no slots is silence. The app stops whatever is not in the
  newest STATE, and leaves playing whatever is in it (same `track` and
  `startAtMs`) undisturbed.

### App to addon

| Type | Name | Fields |
| --- | --- | --- |
| `0x81` | HELLO | `proto`(1) = 1, app version `major`(1) `minor`(1) `patch`(1), `flags`(1): bit 0 = signed in to SoundCloud, bit 1 = sign-in is set up in this copy of the app (a client ID and a sign-in server), bit 2 = the app carries the global room (from 0.6.0), bit 3 = the app plays YouTube videos (see "YouTube" below). First message of every session |
| `0x82` | STATUS | `player`(1), `track`(6), `reason`(1), `flags`(1): bit 0 = signed in, bit 1 = the realm clock is known. Sent when any of it changes |
| `0x83` | RESOLVED | `req`(1), `status`(1), `track`(6), `durationS`(3), `title`(str), `artist`(str); for `status` 7 `video`(str) follows, for `status` 9 `list`(str), and for `status` 8 nothing follows `status` (see "YouTube" below) |
| `0x84` | BULK | `serial`(2), `length`(3): bytes of the message, `crc`(2): CRC-16/CCITT-FALSE of the message |
| `0x85` | ACCOUNT | `signedIn`(1), `username`(str) |
| `0x86` | ITEMS | `req`(1), `status`(1): 0 ok and complete, 1 not signed in, 2 failed, 3 ok and more follows (the next ITEMS with this `req` continues the list); `body`(rest) |

STATUS `player`: 0 idle, 1 loading, 2 playing, 3 buffering, 4 failed,
5 finished. `track` is the track it is about (0 when idle). `reason` for a
failure: 1 not found, 2 the uploader does not allow it to be played here,
3 only a preview is available, 4 no connection, 5 the player could not
start.

RESOLVED `status`: 0 a track (the fields describe it), 1 a playlist (the
tracks follow in ITEMS messages with the same `req`; `title` is its
name), 2 not found, 3 not a SoundCloud link, 4 failed, 5 the link is to
something that cannot be played (a site page), 6 a person's likes: the
link was to someone's profile (or their likes page), `title` is their
name, and the tracks they liked follow in ITEMS messages as for 1.

For 1 and 6, from 0.4.4, `track` is the playlist's or the person's own
number on SoundCloud (0 when the app does not know it; older addons ignore
it). The addon keeps it with the saved playlist, so that saving the same
one again brings it up to date and a different one of the same name never
replaces it. SoundCloud's player does not say what a playlist is called:
the app asks SoundCloud's public embed service (oEmbed) for its name and
number, and names it after its link (`.../sets/late-night` is "late
night") when that fails.

The app finds a person's likes through SoundCloud's API when the player is
signed in (up to 500), and otherwise through SoundCloud's public embed
service and player, which may return only their most recent likes.

ITEMS `body` is UTF-8 text, one item per line, lines ended by `\n`, fields
separated by a tab:

```
T <tab> track <tab> durationS <tab> access <tab> title <tab> artist
P <tab> playlist <tab> trackCount <tab> title
Y <tab> video <tab> durationS <tab> access <tab> title <tab> artist
```

`access`: 0 playable, 1 preview only, 2 blocked. The app removes tabs, line
ends and control characters from titles and names, and cuts a title to 80
bytes and an artist to 40 (on a character boundary). At most 500 items.
A `Y` line is a video of a YouTube playlist (see "YouTube" below): `video`
is its 11-character id, and `access` is 0 or 2.

### The global room (from 0.6.0)

Six more types carry global stations: GSEND (`0x14`), GFOLLOW (`0x15`),
GLIST (`0x16`) and GREPORT (`0x17`) from the addon, GRECV (`0x87`) and
GSTATUS (`0x88`) from the app, plus `G` lines in ITEMS. They are
specified in [GLOBAL.md](GLOBAL.md), section 2. An older peer ignores
them, as every unknown type.

### YouTube (from 0.8.0)

A YouTube video has a song number worked out from its 11-character id, and
a `track` of 500000000000 or more is a video, not a SoundCloud track. The
number cannot say the id, so the id travels beside it:

- VIDEO (`0x07`) from the addon: "this track is that video". It comes with
  the STATE or OPEN that names the track, before it or after it, and may
  come twice. The app keeps the newest 256, ignores one whose number is not
  that video's, and goes by the newest STATE again whenever one arrives.
- HELLO from the app, `flags` bit 3: it plays YouTube videos.
- RESOLVED `status` 7: the pasted link is a YouTube video. The fields
  describe it (`artist` is its channel's name), and `video`(str), its id, is
  added to the end. `status` 8: a video that cannot be played outside
  YouTube; the message ends after `status`.
- RESOLVED `status` 9: the pasted link is a YouTube playlist. `track` and
  `durationS` are 0, `title` is its name (empty when YouTube does not say),
  `artist` its owner's name, and `list`(str), its id (2 to 64 characters),
  is added to the end. Its first 100 videos follow in ITEMS messages with
  the same `req`, as `Y` lines in the playlist's order. A video that cannot
  be played outside YouTube, or is gone, is listed with `access` 2,
  `durationS` 1 and whatever title is known. The app has to ask about every
  video, so the list comes as it is found out: ITEMS with `status` 3 for
  every ten videos and at least every 5 s (with an empty `body` when there
  is nothing new), and the last with `status` 0. When it fails partway the
  list ends with what there is (`status` 0), or with `status` 2 when there
  is nothing. An empty or unknown playlist is RESOLVED `status` 2. YouTube
  links are looked up one at a time: one pasted meanwhile waits its turn.

STATE, STATUS and OPEN are what they were: a slot or a `track` in the
videos' range is a video, which the app plays in a window of its own,
holding YouTube's own player. What the player does with that window shows
in STATUS in two cases only: closed, the video is failed with `reason` 5;
paused on YouTube's own controls, it is buffering until they press play.
Minimised, the video plays on and STATUS says nothing of it. The only
YouTube addresses the app fetches or opens are ones it builds itself from a
checked id. All of it is specified in [YOUTUBE.md](YOUTUBE.md): the number in
section 2, the messages in section 3, the rules the app's player keeps in
section 4. An older peer ignores VIDEO, as every unknown type, and plays
nothing for a video.

Text from the app is shown to the player and nothing else: the addon strips
the game's escape character before it draws any of it, and never runs it.

## 8. What each side may assume

- The addon never waits for the app. With no app it plays nothing for
  SoundCloud tracks and says why.
- The app never trusts the file: every frame is checked, every number is
  range-checked, and the only address it opens is one it built itself from
  a numeric track id, or the pasted text after checking it is a SoundCloud
  address.
- Neither side sends anything about the game other than what is listed
  here: no character names, no combat or unit information. For the global
  room the app passes the player's own station messages to the website
  (docs/GLOBAL.md): what they contain is what a guild station sends, and
  its default name is built from the SoundCloud name, not the character's.
