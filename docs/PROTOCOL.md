# Station protocol

Copies of Guild Listening Party in the same guild, or in the same party or
raid group, talk to each other through the game's addon-message channels.
There is no server, no web request and no telemetry, and no audio is ever
sent. The reference implementation is
`GuildListeningParty/Services/Comm.lua`; who is believed is decided in
`Modules/Station.lua` and `Modules/Policy.lua`.

Protocol version: **2** (from addon version 0.4.0; 0.3 and older speak
protocol 1, see [Compatibility](#compatibility))

## Transport

| Property | Value |
| --- | --- |
| API | `C_ChatInfo.SendAddonMessage` / `CHAT_MSG_ADDON` |
| Prefix | `GLParty` |
| Distribution | `GUILD`, and `PARTY` or `RAID` for the group the player is in (see [Rooms](#rooms)). Messages on any other channel are rejected. |
| Size | At most 255 bytes. Every message fits; nothing is split. |

A message is one line of printable text, fields separated by `;`:

```
<protocol>;<type>;<field>;<field>;...
```

Numbers are non-negative base-10 digits only. Signs, decimals, exponents and
anything else are rejected. Extra trailing fields are ignored, so a later
revision can append data. **Nothing received is ever evaluated as code.**

## Rooms

A **station** is played for one **room**: the DJ's guild, or the party or
raid group the DJ is in. The room is not a field of any message. It is the
channel the message travels on, which the game itself restricts to the
members of that guild or that group:

| Room | Channel | Stations | Who may DJ |
| --- | --- | --- | --- |
| guild | `GUILD` | Up to **8** at once, each with a name | Leadership and owners; every member while the decks are open (see [Who is on air](#who-is-on-air)) |
| party | `PARTY`; `RAID` when the group is a raid, so that the whole raid hears it | One | Everybody in the group; its leader may take the air from anyone |

A third room, **global**, has no chat channel: the companion app and the
website carry it, for everybody who has the addon and the app. Its
messages are these same ones, as text; which of them it carries and who
may DJ there is in [GLOBAL.md](GLOBAL.md).

- Every message of a station (STATE, END, LISTEN, TRACK, and the QUERY that
  asks for them) stays in the station's room. A QUERY asked in the guild is
  not answered by the DJ of a party's station, and the lists of listeners
  are those of the room.
- POLICY (open decks) and CLOSE belong to a guild and are refused on any
  other channel.
- The two rooms are independent: a party's station takes no guild station's
  air, nor the other way round.
- A player hears one station at a time: their own when they DJ, otherwise
  the one they picked or, by default, the busiest (see
  [Which station is heard](#which-station-is-heard)). The others are only
  remembered, and listed in the window.
- On joining a group a copy asks it what is on, 2 s later. A DJ whose group
  changes repeats the programme, for whoever has just joined.
- A player who leaves the group stops following its station. A DJ who
  leaves it is off air; they can no longer tell the group, so listeners end
  the station when their own group roster stops showing a DJ it has shown
  before. A roster that cannot name the DJ (names are secret in restricted
  places) ends nothing; the station then runs out the way a lost DJ's does.

## Messages

| Type | Name | Fields | Sent by |
| --- | --- | --- | --- |
| `S` | STATE | `station`, `rev`, `track`, `startAt`, `duration`, `next`, `nextStartAt`, `nextDuration`, `flags`, `version`, `offset`, `name`, `crossfade`, `skip`, `votes`, `listeners`, `nextOffset` | The DJ: on every change, every 30 s, and when asked |
| `E` | END | `station`, `rev`, `reason` | The DJ, going off air (`reason`: `off`, `closed` by an officer, or `handover` to its co-DJs) |
| `Q` | QUERY | `version` | Anyone: 8 s after login, 2 s after joining a group, 3 s after joining a guild, on tuning in to silence, before going on air, and after having been cut off by a restricted area |
| `L` | LISTEN | `station`, `on`, `version` | A listener: a few seconds after tuning in to a station, every 60 s after that, when somebody asks what is on, and on tuning out, going over to another station or logging out |
| `T` | TRACK | `station`, `track`, `title`, `artist`, `video` | The DJ, with every STATE whose current song is a SoundCloud track or a YouTube video, and for a video that is up next |
| `O` | POLICY | `on`, `at`, `by` | An officer changing the open decks setting; anyone passing it on |
| `K` | CLOSE | `station`, `host` | An officer ending somebody else's guild station (see [Closing a station](#closing-a-station)) |
| `R` | REQUEST | `station`, `req`, `track`, `duration`, `title`, `artist`, `playNext`, `video`, `offset` | A listener asking the station's DJ for a SoundCloud track or a YouTube video (see [Song requests](#song-requests)); a co-DJ putting a song on |
| `D` | DECISION | `station`, `req`, `requester`, `outcome` | The DJ, answering a request |
| `V` | VOTE | `station`, `slot` | A listener voting to skip the song that is on (see [Vote to skip](#vote-to-skip)); a co-DJ skipping it |
| `C` | CREW | `station`, `rev`, `codjs`, `ahead` | The DJ of a station with co-DJs: on every change, with every 4th heartbeat, and when asked (see [Co-DJs](#co-djs)) |
| `U` | UPNEXT | `station`, `rev`, `tracks`, `offsets` | The same DJ: what is queued, a second after it changes, with every 4th heartbeat, and when asked |
| `F` | FIGHT | `station`, `mode`, `tracks`, `offsets` | A DJ with fight music: a second after it changes, with every 4th heartbeat, when the station begins, and when asked (see [Fight music](#fight-music)) |

In protocol 1 the first field of STATE, END, LISTEN and TRACK was called
`session` (a "set"); it is the same number. The fields after `offset`, the
END's `reason` and the CLOSE, REQUEST, DECISION, VOTE, CREW, UPNEXT and
FIGHT messages are new in protocol 2. STATE's `nextOffset`, REQUEST's
`offset` and UPNEXT's `offsets` were appended in 0.9.0 (see
[A queued song begun partway](#a-queued-song-begun-partway)), FIGHT's
`offsets` in 0.9.1 (see [Fight music](#fight-music)).

### STATE: the whole programme

A STATE message is not a command. It is the DJ's complete programme, so any
one of them brings a listener fully up to date and a lost one does no harm.

| Field | Meaning |
| --- | --- |
| `station` | The station's number: the realm time (epoch seconds) it began (see [Stations and their numbers](#stations-and-their-numbers)). One more than 300 s in the future is refused |
| `rev` | Counts changes within the station. A lower one than already seen is ignored |
| `track` | Number of the song playing, `0` for none |
| `startAt` | Realm time of the song's first second, always a whole second. When the song is begun partway (`offset`), that moment lies in the past and nothing sounded then |
| `duration` | Its length in whole seconds (rounded up) |
| `next`, `nextStartAt`, `nextDuration` | The song after it, when known; `0` otherwise |
| `flags` | Bit 1: the sender's own client says it is guild leadership. Bit 2: the station takes song requests. Bit 4 (silent): the host's messages could not get through lately: they were blocked (chat lockdown) while it was on air within the last 75 s, or the game stood still (a heartbeat more than 60 s late, and for 75 s after). See [Co-DJs](#co-djs) |
| `version` | The sender's addon version, for the update notice |
| `offset` | Where in the song the DJ began it, in whole seconds; `0` for its start. The sound begins at `startAt + offset` |
| `name` | What the station is called: at most 32 characters (and 96 bytes), no control characters, no `;` and no `\|`. Empty means "not named", which a listener shows as "<first name>'s Station". The DJ's copy sends "<first name>'s Station" itself until the DJ names it |
| `crossfade` | The DJ's crossfade, 0 to 12 s (or the overlap already announced, when that is more): how much the next song may overlap the end of the current one. See [Crossfade](#crossfade) |
| `skip` | Vote to skip: `0` off, `1` more than half of the listeners, `2` at least two-thirds |
| `votes` | Votes to skip the song that is on, as the host counts them (0 to 999) |
| `listeners` | How many listen to the station, as its host counts them (fresh LISTEN messages naming it, see [Who is listening](#who-is-listening)), 0 to 9999. Counted afresh for every STATE, heartbeats and answers to QUERY included, so that a copy that has just asked knows the busiest station from the answers alone |
| `nextOffset` | Where in the next song it will begin, in whole seconds, when that is not its start (from 0.9.0). Left off for its start: `0` is never written. With it, `nextStartAt` is the moment the next song begins to sound and `nextDuration` how long it is heard from there. See [A queued song begun partway](#a-queued-song-begun-partway) |

Every field from `offset` on may be left off the end of the message, which
means `0` (and an empty `name`); a 0.4 copy always sends them all, up to
`listeners`. `listeners` was appended to protocol 2 during its development,
and `nextOffset` in 0.9.0; the number stayed 2, as for any appended field.
Renaming a station on air is a change: the DJ sends a new STATE with a
higher `rev`.

Example, song 12 playing and song 4 announced, on the station "Raid Night"
with five listeners:

```
2;S;1796000000;3;12;1796000100;187;4;1796000288;95;1;0.4.0;0;Raid Night;0;0;0;5
```

A programme that contradicts itself (a start time without a song, a next
song that starts more than `crossfade` seconds before the current one ends,
or before it has begun, a beginning that is not inside the song, a
`nextOffset` without a next song, or one that with `nextDuration` makes more
than twelve hours) is rejected whole.

### Crossfade

With the DJ's setting `crossfade` above 0, a SoundCloud track that follows
another SoundCloud track starts that many seconds **before** the other one
ends, instead of after the pause: the two slots overlap, and the companion
app fades one into the other across the overlap ([BRIDGE.md](BRIDGE.md)).

- Only between two SoundCloud tracks: the game cannot fade its own sounds,
  so a built-in song, before or after, keeps the pause.
- An overlap is never longer than half of either track (of the current one,
  the part heard: from its `offset` on), nor than `crossfade`.
- Through the overlap the programme still names the song fading out as the
  current one and the song fading in as the next, so that both stay on it.
  The next becomes the current one when the song fading out is over; for
  skipping, jumping and votes, the song fading in is the one that is on.
- A listener's copy hands both slots to the companion app through the
  overlap, the one fading out as the current one; the game itself and the
  window go over to the song fading in when it begins.
- A companion app older than 0.4 hears a cut instead of a fade,
  `crossfade` seconds early (it gave the slot that began last the air).

### Song numbers

A song is a number, and there are two kinds:

| Numbers | Song |
| --- | --- |
| 1 to 999,999 | A song shipped in the addon (its number in the song list) |
| 1,000,000,000,001 to 1,999,999,999,999 | A SoundCloud track: 1,000,000,000,000 plus SoundCloud's own number for it |

Anything in between is refused. A copy plays a shipped song from its own
files, and a SoundCloud track through the companion app
([BRIDGE.md](BRIDGE.md)), which streams it from the spot the programme has
reached. A SoundCloud track can therefore begin at any second (`offset` is
not limited to join points), and a late listener joins at once. A song may
be up to twelve hours long.

Copies of version 0.1.0 refuse a programme whose song is a SoundCloud track
(`bad_value`): they hear nothing until the next shipped song.

### TRACK: what a SoundCloud track is called

A listener's copy cannot look a SoundCloud number up, so the DJ says it:
`title` (1 to 80 bytes) and `artist` (0 to 40), text without control
characters, `;` or `|`. Only a station's host is believed, and only about
that station. A copy that has heard nothing shows "SoundCloud track".

### YouTube videos

From 0.8.0; the whole of it is in
[YOUTUBE.md](YOUTUBE.md). In short, for this protocol:

- A YouTube video is a song number from 1500000000000 up, worked out from
  its eleven-character id (YOUTUBE.md, section 2). SoundCloud tracks keep
  the numbers below that. The companion app plays both.
- The number cannot be turned back into the id, so the id travels with it:
  `video`, the last field of TRACK and of REQUEST, eleven characters or
  empty. A copy takes a `video` only when the number is that video's, and
  refuses the message otherwise.
- A host says TRACK for the song that is on (as for SoundCloud) and, when
  the next song is a video, for that one too: a listener's app cannot play
  a video whose id it was not told.
- A field that is empty and last, and that a reader can do without, is not
  sent: a TRACK or REQUEST without a video is byte for byte what 0.7.0
  sends, and a 0.7.0 copy reads the longer one (it ignores what follows the
  fields it knows). Such a copy shows a video's title and plays nothing.
- No crossfade into or out of a video.
- FIGHT and UPNEXT name songs by number only. So a host says TRACK (with
  the video) for every video of its fight music whenever it says FIGHT, and
  for every video of its queue whenever it says UPNEXT, the same videos at
  most every 20 s. A copy keeps the videos it was told for the session. In a
  fight a listener leaves out the fight videos it was never told of, and a
  co-DJ who takes the station over skips the queued ones it was never told
  of. A new host keeps the SoundCloud tracks and videos that the programme
  it takes over names (the song on and the song after), so that it can name
  them to whoever tunes in next.

### Timing

- Every client reports the same realm time, in whole seconds
  (`GetServerTime`). Each client works out where inside the second it is by
  watching for the instant that value changes (`Services/Clock.lua`), so it
  can start a song on the second to within a frame.
- A song the DJ picks starts **3 s** later, at a whole second, so the message
  arrives before the song begins. The DJ can set this wait from 0 to 5 s
  (`leadTime`). With a short one, a listener who hears of the song after its
  start simply starts it then (see "Joining late": up to 2 s counts as on
  time).
- The next song is announced ahead of time, starting **1 s** after the
  current one's turn ends. The DJ can set this pause from 0 to 10 s
  (`songGap`). Listeners change songs from their own clock; the DJ's
  confirmation afterwards changes nothing. Between two SoundCloud tracks the
  DJ can have a crossfade instead (see [Crossfade](#crossfade)).
- An announced next song is not changed in the last **4 s** before it starts.
  Before that, the DJ may announce a different next song or a different start
  for it (the queue, the playlist or the pause changed), but never a start
  less than 4 s away.
- Neither wait is sent anywhere: each shows only in the start times of the
  programme. Playlists are likewise the DJ's own business; the programme
  names songs, not playlists.
- The DJ repeats the programme every **30 s**. A DJ not heard for **75 s** has
  lost the air: what was announced still plays out, then the station is off.

### Beginning a song partway

The DJ can begin a song at one of its join points (see below), or jump to
another spot while it plays. Either way the programme is announced afresh
with a new `startAt` and the spot as `offset`:

- `startAt = begin - offset`, where `begin` is the moment the sound starts
  for everyone (now plus the DJ's wait). Every other time follows from
  `startAt` as always: the song is over at `startAt + duration`, and a
  listener's position in it is `now - startAt`.
- A listener who is in time for `begin` plays the piece that starts at
  `offset`, whatever they chose for joining late, and carries on piece after
  piece. Up to 2 s after `begin` still counts as in time.
- A listener who is later than that joins by their own setting, exactly as
  for any song. "From the top" then means from `offset`: the spot at which
  the song began for everyone.
- A copy with no piece starting at `offset` (none for the song, or cut at
  another length) joins at its own next join point, or waits for the next
  song.
- A copy that does not know the field ignores it and sees a song that
  started long ago, which it joins like a latecomer.
- A jump to the spot the song has reached anyway announces the same
  `startAt`. Listeners already playing the song are not interrupted.

### A queued song begun partway

From 0.9.0. A song in the DJ's queue may have a spot to begin at: a pasted
link with a time in it (`?t=754`, `#t=12:34`; the copy that pastes it reads
the time from the text), a request for one, or a song a co-DJ sent with one.
When its turn comes it begins there, as a song the DJ begins partway does.
While it is the **next** song, the programme has to say so ahead of time,
and cannot say it the way it says it for the current song: a `nextStartAt`
before the current song's end is a programme that older copies refuse
whole. So the next song is announced as it will be heard:

- `nextStartAt` is the moment it begins to sound (after the current song
  and the pause, or the crossfade before its end), exactly as for a song
  begun at its start;
- `nextDuration` is how long it sounds from there: the song's length less
  `nextOffset`;
- `nextOffset` is how far into the song that is.

A copy that reads `nextOffset` makes the whole song of it: its first second
would have been at `nextStartAt - nextOffset`, its length is
`nextDuration + nextOffset`, and it begins `nextOffset` in. That is the very
song the DJ's next STATE names as the current one (`startAt`, `duration` and
`offset`), so its key (`<track>:<startAt>`) does not change when its turn
comes: listeners already playing it are not interrupted, and a companion
app that was handed it ahead of time plays on.

- **A copy from before 0.9.0** does not read the field. It takes the
  programme (which is sane without it), starts the next song on time at the
  song's own beginning, and moves to the right spot a moment later, when the
  DJ's STATE names the song as the current one with its `offset`. It hears
  the song's opening for that moment, and nothing else is different.
- A crossfade into such a song is never longer than half of what is heard
  of it (`nextDuration`).
- A built-in song begins at the join point nearest to the time asked for,
  one without join pieces at its start; a stream at that second, or at its
  last second when the time is past its end.
- **REQUEST** carries the spot as `offset` (appended after `video`; left
  off for the song's start). It has to be inside the song (`offset` less
  than `duration`), or the message is refused. A host from before 0.9.0
  does not read it and queues the song from its start.
- **UPNEXT** carries the spots of the queued songs as `offsets` (appended;
  left off when every song begins at its start): `<place>:<seconds>`
  separated by `,`, the place counted from 1 in `tracks`, for the songs that
  do not begin at their start. A co-DJ who takes the station over queues
  them to begin there; the next song's spot it has from the STATE.
- All three fields are left off when they have nothing to say, so that a
  message about songs that begin at their start is byte for byte what it
  was before.

### Joining late

The client can only play a sound file from its beginning. A listener whose
song is at most 2 s in plays it as if on time. Later than that, their own
setting decides:

- **Jump in** (the default). Every song is also shipped in pieces
  (`Music/parts/NNN-KKKK.ogg`): piece K holds the song from K x 10 s on, for
  10 s plus a 0.1 s tail that fades out under the next piece's 0.1 s fade
  in. The listener waits for the next piece's moment (10 s at most), plays
  it, and starts each following piece at `song start + K x 10 s` on its own
  clock, so timer delays do not add up. A piece that began no more than
  0.15 s ago is still taken. The next song is played as one file again. A
  song with no piece left to wait for (its last seconds), or a copy of the
  addon without pieces for it, waits for the next song.
- **From the top.** The whole file from its beginning, running behind the
  others until the next song. A song with less than 20 s left is not
  started.
- **Wait** for the next song.

Nothing about this is on the wire: pieces are cut by `scripts/library.mjs`
and the song list says how many each song has.

## Who is listening

A LISTEN message says "I am listening to station `station`" (`on` = 1) or
"I have stopped" (`on` = 0). Every copy keeps what it has heard: the
listeners of a station are those who said so about it within the last
150 s. Their number is the station's listener count, which the window shows
for every station and which picks the busiest one (see
[Which station is heard](#which-station-is-heard)).

- A copy says it 1 to 6 s (at random) after it starts hearing a station
  while tuned in, so that a guild does not answer all at once when a DJ goes
  on air. It repeats it every 60 s. It says it in the room the station is
  played for, and nowhere else.
- It says it again 1 to 6 s after any QUERY, but not within 15 s of its last
  one. That is how a member who has just logged in gets the lists.
- It says goodbye at once on tuning out, on logging out, when the player
  chooses not to be listed, and on going over to another station (in either
  room). It does not when the station ends: every copy drops that list then
  anyway.
- A copy listens to one station at a time, so a new LISTEN from somebody
  replaces what they said before.
- The DJ never sends it and is never listed, whatever a message claims.
- A player may switch it off (setting "Show me in the list of listeners").
  Their copy then sends nothing and they hear the station unlisted (and do
  not count towards the busiest).
- The lists are what copies said about themselves. They are not checked,
  and a listener who cannot send (a dungeon or raid) drops off after 150 s
  while still hearing the songs already announced.

Cost: one short message per listener per minute.

## Who is on air

Each copy decides for itself whom to follow, from the same rules, so they
agree without talking about it.

A sender's **tier**, in the guild:

| Tier | Who |
| --- | --- |
| 2 | Guild master, a rank with officer rights, or a character in `Data/Owners.lua` |
| 1 | Any other guild member, while the decks are open |
| 0 | Any other guild member, while the decks are closed: ignored |

In a party or raid group nobody is tier 0: the group's leader is tier 2 and
everybody else in it is tier 1. A guild rank and an owner's pass mean
nothing there.

The decks count as open for every copy that ships with the testing switch
`EVERYONE_MAY_DJ` on (`Data/Owners.lua`), whatever the guild's own setting
says. Copies with the switch off keep to the setting, and do not follow a
member whom only the switch lets DJ.

**In the guild** every DJ has a station of their own, and nobody takes
another's air. A copy keeps every station of a sender of tier 1 or 2, up to
any number (the limit of 8 is kept by the DJs' copies, see below). A sender
has one station per room: a STATE with a higher number from the same
sender replaces their older station, one with a lower number is left over
and ignored.

**In a party** there is one station, as in protocol 1. Between two live
ones, the winner is, in order:

1. the higher tier;
2. the later `station` (a takeover is a newer station);
3. the name that sorts first.

A DJ whose copy sees a party station that beats its own steps down silently.
A DJ who sees one that does not, repeats its programme so the other copy
steps down.

Before going on air, a copy asks the room (QUERY) and waits 4 s. Every host
in the room answers within 2 s, at a random moment so that eight hosts do
not answer in the same instant (and at most once per 1.5 s however many
questions arrive), which with the send limit and the time on the wire stays
inside those 4 s. Then:

- in the guild, the copy is refused with `full` when 8 live guild stations
  are known, and otherwise starts a station numbered after every one it
  knows;
- in a party, members are refused while anyone is on air there; whoever is
  tier 2 there is asked to confirm a takeover.

A station in the other room is no obstacle.

A sender the roster does not know yet is held while the roster is fetched,
for up to 8 s, and then treated as an ordinary member.

### Stations and their numbers

A station's number (`station`) is chosen by its DJ as
`max(realm time, own previous station + 1, highest station number known in
the room + 1)` and never changes. A copy keeps it under the key
`room:number`.

Two guild stations with the same number (two DJs starting in the same second
without having heard each other): the one whose host's key sorts first
keeps it, and every copy follows that one under the number. The other host's
copy, on hearing it, picks a new number as above and announces its station
again under it (with the same programme); listeners see a new station.

That can only happen in a station's first seconds: a STATE from somebody
else under the number of a station more than 15 s old is ignored, unless it
is one of the station's line (see [Co-DJs](#co-djs)). A station's age is
the realm time less its number, or the time since this copy first heard it
when that is more (a number may lie a little ahead of the realm time).

### Which station is heard

Each copy hears one station: the player's own while they are on air,
otherwise the one the player picked (Tune in on the Stations page, or
`/glp tune`), kept until that station ends, or else one picked
automatically.

The automatic choice is the **busiest** live station; with as many
listeners, the oldest (lowest number). A station's listeners are the more of
what its host said in its latest STATE (`listeners`) and what this copy has
heard itself (see [Who is listening](#who-is-listening)): a copy that has
just logged in has heard few LISTEN messages, the host has heard them all,
and a host's count can be up to one heartbeat (30 s) behind. The Stations
page shows the same count. A party's station comes first when the player
prefers the party (setting "preferRoom", party by default), as in protocol
1; with the setting on "guild", the guild's stations come first.

It is made only at these moments, never while a station plays for the
player:

- 3 s after the copy asks what is on at login (the greeting goes at most
  8 s after login), after joining a guild, and after tuning in to silence:
  the hosts answer within 2 s, each with its listener count. When no
  station has answered by then (a restricted area, nobody on air), 10 s
  after asking. Joining a group does not wait (a party has one station);
- when the station heard ends (END, CLOSE, the DJ no longer allowed, or
  lost and forgotten), or its DJ went silent and nothing of it plays any
  more;
- when the player's own station ends;
- when a station appears while none is heard (after the wait above), or a
  station of the preferred room appears while one of the other room plays.

### Closing a station

An officer (tier 2 in the guild) may end somebody else's guild station with
CLOSE: `station` is its number, `host` the key of the player whose station
it is ("First-Surname"). It goes to the guild only; one on a party's channel
is refused.

- A copy believes a CLOSE only from a sender who is tier 2 by its own
  roster, and only about a station of that host.
- The host's copy goes off air and sends END with `reason` `closed`; its
  player is told who closed it.
- Every other copy drops the station at once, and does not take it back:
  STATE messages under that number are ignored from then on, so a host whose
  copy ignores the CLOSE is not followed. A new station of theirs has a new
  number and is heard as usual.

### Song requests

A listener may ask the DJ of the station they hear for a SoundCloud track,
while the station's STATE says it takes requests (`flags` bit 2).

- The listener's copy looks the pasted link up through its own companion
  app ([BRIDGE.md](BRIDGE.md), RESOLVE): only a track will do, not a
  playlist or a profile. It sends REQUEST to the station's room: `station`,
  `req` (the listener's own number for the request, 1 to 9,999,999),
  `track` (a SoundCloud track's number), `duration`, `title` (1 to 80
  bytes) and `artist` (0 to 40), text as in TRACK.
- One request per listener and station waits at a time: a new one replaces
  the one before, on both sides.
- The host takes a REQUEST from anybody heard in the station's room (the
  channel proves they are in it), about its own station, while it takes
  requests. At most 30 wait (the oldest go); the incoming flood limit holds
  back a listener who sends over and over. The DJ is told in chat of a new
  one at most every 10 s.
- The DJ answers with DECISION to the room: `station`, `req`, `requester`
  (the listener's key, "First-Surname") and `outcome`: `queued` (added to
  the end of the queue), `next` (to its head) or `declined`. A track that is
  queued is saved to the DJ's own SoundCloud song list, to be played like
  any other; one the DJ has saved already stays as the DJ saved it (title,
  artist, length). A DECISION is not merged with another one waiting to be
  sent.
- The listener's copy believes a DECISION only from the station's host, and
  only about its latest request (`req`); it tells its player in chat. An
  outcome it does not know is ignored.
- A request is dropped without an answer after 15 minutes, when the station
  ends, and when the DJ stops taking requests (both sides).
- A listener's REQUEST is for a SoundCloud track; one for a built-in song
  (only a co-DJ sends those, see below) is ignored by the host. `playNext`
  (`1` or `0`, appended; left off means `0`) matters only from a co-DJ.
- A request made from a link with a time in it carries that time as
  `offset` (see [A queued song begun partway](#a-queued-song-begun-partway)):
  the DJ sees it with the request, and the song is queued to begin there.
- Who asked for a song is kept by the DJ's copy, which shows it in the
  queue and in Up next; the other listeners are not told.

### Vote to skip

A DJ may let the listeners vote to skip the song that is on (the STATE's
`skip`: 1 more than half of the listeners, 2 at least two-thirds of them;
0 no votes).

- A listener votes once per song with VOTE: `station` and `slot`, the
  song's key `<track>:<startAt>` as the programme gives it (the song whose
  turn it is). Only a listener of that station (not its DJ), tuned in, can
  vote.
- The host counts the voters for the song that is on who are among the
  station's listeners of the moment (fresh LISTEN messages naming it, as in
  [Who is listening](#who-is-listening)): a vote from somebody who stopped
  listening no longer counts, and the listeners who are left are what the
  votes are measured against. A second vote by the same listener, a vote
  for another song or another station, and any vote while `skip` is 0 are
  ignored.
- It skips (as its Next song button does) when the votes are more than half
  of the listeners (`skip` 1), or at least two-thirds of them (`skip` 2),
  and at least 2; its DJ is told in chat. It checks again whenever a vote
  comes or a listener comes or goes.
- Every STATE carries the count for the song that is on (`votes`), and the
  host sends one half a second after the count changes, so that listeners
  show "Vote to skip (2 of 5)" (of the host's `listeners`). With a new song
  the count starts at 0.
- A listener who chose not to be on the list of listeners sends no LISTEN,
  so their vote does not count.

### Co-DJs

The host of a station may name up to 3 of its listeners co-DJs. A co-DJ
must be listening to the station (fresh LISTEN naming it) and be allowed to
DJ in its room (tier 1 or 2 there); in a party the leader's rules still
hold (the leader may take the air from a co-DJ as from anybody). Their
order is the order they were named in, and it is the order in which they
take the station over.

- **CREW** tells the room who they are: `station`, `rev` (counts changes
  to the crew; a lower one than seen is ignored), `codjs` (0 to 3 player
  keys, "First-Surname", separated by `,`, in takeover order; empty for
  none) and `ahead` (0 to 3, appended, left off means `0`: how many of the
  co-DJs listed first were ahead of the host in the line, after a
  takeover). A copy believes it only from the station's host. A co-DJ's
  copy tells its player they are one (chat, the Stations page, Now
  Playing).
- **UPNEXT** tells the co-DJs what is queued: `station`, `rev` and
  `tracks`, up to 8 songs that follow the announced next song, as
  `<track>:<duration>` separated by `,` (empty for none), and `offsets`
  for those of them that do not begin at their start
  ([A queued song begun partway](#a-queued-song-begun-partway)). Only from
  the station's host. A host with no co-DJs sends neither message.
- A co-DJ puts a song on the station with REQUEST (a SoundCloud track, or a
  built-in song the host's copy has too), `playNext` `1` to have it played
  next. The host takes it without asking, whether or not it takes requests,
  and answers with DECISION (`queued` or `next`). One it cannot play (a
  built-in song it lacks, or a full queue) gets no answer and is not saved,
  so that a co-DJ sending song after song does not fill the channel with
  refusals. A co-DJ's REQUEST messages are not merged with one another while
  they wait to be sent.
- A co-DJ's VOTE for the song that is on skips it at once, whatever the
  station's `skip`.
- A co-DJ's copy keeps the listeners' REQUEST messages for the station (it
  hears them in the room) and may answer one with DECISION, as the host
  would. The host carries out a co-DJ's DECISION about a request it holds
  (same requester and `req`) and sends its own DECISION, which is the one
  the listener believes. A co-DJ's copy drops a request once the host has
  answered it.
- A co-DJ cannot rename the station, change its settings or its crew.

**Taking over.** When the host goes off air with co-DJs, or logs out, it
sends END with `reason` `handover` (at logout at once, as any END then).
A host not heard for 75 s (lost) is gone too, but only to a copy that could
hear all that time: one that could not send or read addon messages at any
moment since it last heard the host (chat lockdown) asks what is on (QUERY)
once it can again, and counts the host gone only if it is still unheard
10 s after asking. Then:

- Listeners keep the station and what it announced. A station handed over
  that nobody has taken after 30 s has ended.
- Each co-DJ's copy that is tuned in to the station waits 2 s per place
  before it in the line, and 10 s more when somebody ahead of it was heard
  saying they listen to the station in the last 150 s; the first in line
  waits only a moment. If the station has been taken by then, it does
  nothing. A co-DJ who tuned out, or hears another station, does not take
  it over.
- The co-DJ who takes it over sends STATE under the same number and name,
  with `rev` above any it has seen and the programme as it stands (the same
  songs at the same times, so nothing is interrupted and a companion app
  plays on), then plays the songs of the last UPNEXT (saving SoundCloud ones
  to its own song list, named as heard or "SoundCloud track"), then its own
  playlist or autoplay. It sends CREW: the other co-DJs, order kept, with
  `ahead` counting those that were before it in the line.
- A copy takes a STATE for a station it knows from a sender other than its
  host when the sender is on the station's latest crew and the host is gone
  (END `handover` heard, or lost). Any other sender who is not in the
  station's line is ignored, whatever the names sort as. The line is the
  crew, the crew as it stood at the last takeover this copy saw, and the
  station's former hosts (each host a co-DJ took over from).
- **Two on air under one number** (a host back from a silence, still on air
  in its own copy; two of the crew who both claimed it; a former host of a
  former host) are settled the same way by each of them and by every
  listener, from what their STATE messages say:
  1. one whose `flags` say silent gives way to one whose do not (the room
     went on with the one it could hear);
  2. between two alike, the one first in the line keeps it: a former host
     before those who took over from it, an earlier co-DJ (by `ahead`, or
     the line at the takeover) before a later one.

  The one who gives way steps down without a word: it stops sending, its
  waiting programme is withdrawn, and its requests and votes are dropped.
  The other repeats its programme so that the first hears it. A host that
  has been sending normally therefore answers a claim by repeating its
  programme, and a claimer that hears it stands down; listeners who never
  lost the host never leave it.
- CLOSE works against the new host as against any.

### Fight music

During an encounter, and in dungeons and raids, the game lets no addon
messages through, so a DJ cannot start fight music for the listeners. The
station says beforehand what its fight music is, and each listener's own
game starts it when that listener's fight begins.

- **FIGHT**: `station`, `mode` (`0` off, `1` boss fights, `2` any combat)
  and `tracks`, up to 8 songs of the DJ's fight playlist (all of it, or 8
  drawn at random from a longer one: the same 8 for as long as the station is
  on air and the playlist does not change),
  as `<track>:<duration>` separated by `,` (empty for none; with no songs
  the mode counts as `0`). A copy believes it only from the station's host.
  A station that never had fight music sends none; one whose DJ switches it
  off sends mode `0`. Listeners keep a station's fight music across a
  takeover (see [Co-DJs](#co-djs)) until the new host sends its own; a new
  host sends one at once, mode `0` when it has none.
- **Where a fight song begins** (`offsets`, appended in 0.9.1): a fight is
  short, so a DJ can say of a song where it begins as fight music. The
  field holds `<place>:<seconds>` pairs separated by `,`, as UPNEXT's:
  `place` is the song's place in `tracks` (1 to 8) and `seconds` (1 to
  43200) how far into the song it begins. It is left off when every song
  begins at its start, and the message is then byte for byte what it was.
  A listener leaves out a pair whose place has no song or whose `seconds`
  is not less than that song's `duration`: the song begins at its start.
  A song with a spot takes its turn from there to its end: in the fight
  programme its slot begins `seconds` into the song (its `offset`, as a
  STATE's) and lasts `duration - seconds`, and the 1 s pause follows that.
  A built-in song's spot is one of its join points (the host's copy takes
  the nearest); a copy with no piece starting there comes in at the next
  one. A copy from before 0.9.1 ignores the field and plays every fight
  song from its start for its whole length, so its fight programme is not
  in step with that of newer copies in the same pull. Each listener hears
  their own fight music, so nothing else differs for them.
- **The trigger** is the listener's own game, while tuned in to a station
  whose fight music is on and with the player's setting "Play fight music"
  on: `ENCOUNTER_START` (both modes), or `PLAYER_REGEN_DISABLED` followed by
  5 s in combat (mode `2`). Only that an event fired is used, never what it
  carries (the values may be secret).
- **The fight programme** is the songs this copy can play (built-in songs it
  has; SoundCloud tracks only while its companion app is there), in the
  fight's order (below), each from where it begins to its end, with a 1 s
  pause between them, over and over, from
  the next whole realm second after the trigger: everyone in one pull hears
  the same song at the same moment. Built-in songs play through the game, SoundCloud tracks
  through the companion app, which is given the fight programme's slots
  instead of the station's ([BRIDGE.md](BRIDGE.md) does not change). With
  nothing playable the station plays on.
- **The fight's order** (from 0.7.0; before, the order of `tracks`) is a
  shuffle of `tracks` that every copy works out for itself, since nothing
  can be said during a fight. With `startAt` the fight programme's first
  second and `station` the station's number:
  `x = (station * 31 + floor(startAt / 30)) mod 67108859`; four times
  `x = (x * x + 2654435 + round) mod 67108859` (round 1 to 4);
  `state = x + 1`. Then, for `i` from the number of tracks down to 2:
  `state = (state * 48271) mod 2147483647`, and track `i` changes places
  with track `(state mod i) + 1`. The whole list is shuffled before the
  songs a copy cannot play are left out, so that copies with and without the
  companion app keep to the same order. Two listeners whose fights begin in
  different half minutes hear different orders (in one pull that happens
  only across a boundary; with "any combat" each listener's fight begins
  when their own does).
- **The end**: `ENCOUNTER_END` (mode `1`); 10 s after `PLAYER_REGEN_ENABLED`
  with no encounter running (mode `2`, and for an encounter in mode `2`, 10 s
  after it ended out of combat); a loading screen; tuning out; hearing
  another station; the station ending; the setting switched off. The
  station played on meanwhile and is rejoined where it has got to.
- The host's own programme is not affected by its fight: it keeps
  broadcasting the station (its messages wait during a lockdown, as any).

## Open decks

The setting is one record per guild, `{ on, at, by }`: open or closed, the
realm time it was chosen, and who chose it. Every copy keeps the newest one
it has heard. With equal stamps, closed wins.

- Only guild leadership may change it. A station owner's pass does not cover
  it. A member who states a change of their own, stamped within the last
  five minutes, must be leadership according to the receiver's roster, or it
  is refused.
- A record that is older, or passed on by somebody else, is history and is
  taken as it is: its author may have been demoted or have left since, and
  refusing it would leave the guild with two settings for good.
- A change is broadcast at once. Later, when somebody logs in and asks what
  is on, copies that hold a setting repeat it after a random 1 to 6 s, unless
  another copy said it first. A copy that hears an older setting corrects the
  sender the same way.
- A copy that hears a member DJ while it believes the decks are closed also
  repeats the setting, so whichever of the two is out of date finds out.

## Trust

- The game supplies the sender's name, and delivers `GUILD` messages only
  between members of one guild. A message cannot be made to look as if
  somebody else sent it.
- A sender's rank is looked up in **the receiver's own** guild roster. The
  `flags` field is believed only on a client that has no roster at all.
- The game delivers `PARTY` and `RAID` messages only between members of one
  group, so being heard there is proof of being in it. Who leads the group
  is read from **the receiver's own** group roster; the `flags` field is
  believed only when that roster does not name the sender.
- A fresh open decks change by somebody the roster knows is **not**
  leadership is refused.
- A DECISION is believed only from the station's host, about the
  receiver's own latest request. A host carries out one from its co-DJs.
- CREW, UPNEXT and FIGHT are believed only from the station's host. A station is
  taken over only by somebody its host named a co-DJ, and only once the
  host is gone (see [Co-DJs](#co-djs)).
- A CLOSE is believed only from somebody the receiver's roster shows as
  tier 2; it carries no flags to take a word for.
- This is **not tamper-proof.** A modified copy can pass on an open decks
  record that names anybody, with any past date, and so open the decks for
  itself. The worst that achieves is a station playing songs to people who
  can tune out or pick another, and any officer can close it. It is a guild
  radio, not an access control system.

## Rate limits

| Limit | Value |
| --- | --- |
| Outgoing | 5 messages at once, then one per 1.25 s (the client allows 10, then 1 per second) |
| Waiting messages | One per type and room; a newer programme replaces an older one. What waits for a room the player has left is dropped. The protocol-1 QUERY has a place of its own, and every DECISION and every co-DJ's REQUEST is kept, up to 20 (beyond that the oldest DECISION is dropped first). STATE and END go out before anything else that waits |
| DJ's answer to QUERY | At a random moment within 2 s, at most one per 1.5 s, and never later than 2 s |
| Open decks reminders | At most one per 20 s per copy |
| Incoming | More than 20 messages from one member in 10 s are dropped |

Eight guild stations each repeating their programme every 30 s is about one
message every 4 s on the guild channel; with the listeners' LISTEN once a
minute each, the channel stays far below what the game allows.

During chat lockdown (encounters, and dungeon and raid maps) the client
blocks addon messages. Waiting messages are kept and retried, at first after
5 s and then at doubling intervals up to a minute, and at once when the
restriction ends. A copy that was cut off (it could not send, or received a
payload it may not read) asks what is on when the restriction ends, and a
host repeats its programme as it is then; other restriction changes, such as
entering combat, send nothing. A listener whose station was lost meanwhile
picks one as at login (3 s after asking, the busiest), and the station the
player picked before, when it answers.

## Compatibility

The protocol number is the first field. A message with a different number is
ignored and counted in `/glp status` (`rejected: older_protocol` or
`newer_protocol`). Changes that only append fields keep the number; anything
else increments it. Fields this version does not use are still sent (with
`0`), so that later versions append nothing.

Protocol 2 (0.4.0) and protocol 1 (0.3 and older) do not hear each other's
stations. So that players on an old version find out:

- A protocol-2 copy also sends one QUERY in protocol 1, `1;Q;<version>`, to
  the guild and (when in one) to the party, at login and on joining a guild
  or a group. A 0.3 copy answers a QUERY by noting the version and shows its
  update notice ("A guild member runs version 0.4.0; you have 0.3.1. Update
  ..."). It also makes a 0.3 DJ repeat its programme, and a 0.3 listener say
  it listens, which protocol-2 copies ignore.
- A protocol-2 copy that receives a protocol-1 message notes the sender's
  version (the 10th field of STATE, the only field of QUERY, the 3rd of
  LISTEN; nothing else of the message is read). `/glp status` counts them
  and their versions ("on an old version"), and `/glp stations` names them,
  so a DJ can see who cannot hear them. Copies of 0.3 that are neither on
  air nor listening send nothing back, and are not seen.
