# Stations (0.4.0): design

The plan for the release that turns "one DJ per guild" into stations, with
song requests, co-DJs, vote to skip, crossfade and fight music. It is built
in phases on the `stations` branch; each phase keeps every test passing and
adds its own. `docs/PROTOCOL.md` is updated with each phase that changes a
message.

## Decisions (the user's, 2026-12-07)

- Anyone may start a **station**. Its name defaults to "<Name>'s Station";
  the DJ may rename it.
- At most **8 guild stations** at once.
- **A party keeps one DJ**, as today: no several stations in a party.
- A player joins the **busiest station** automatically.
- **Co-DJs**: when the station's DJ leaves, a co-DJ takes over.
- **Vote to skip**: each DJ sets it for their station (off, more than half,
  two-thirds; at least 2 votes).
- **Fight music**: a DJ setting, off / boss fights / any combat.
- Song requests with DJ approval; crossfade.

My defaults, reported to the user: requests need the requester's companion
app (it looks the link up); the DJ answers Add to queue, Play next or
Decline; one pending request per listener; the DJ can close requests;
crossfade 0 to 12 s, off by default, SoundCloud songs only; up to 3 co-DJs;
officers (tier 2) may end any guild station.

## What the game allows, and what follows from it

- **Chat lockdown.** The client blocks addon messages during encounters and
  on dungeon and raid maps (PROTOCOL.md, Rate limits). A DJ cannot tell
  listeners anything during a boss fight. So **fight music is switched by
  each listener's own game** when that listener enters a fight, from a fight
  playlist the station shared beforehand; listeners who are not fighting keep
  hearing the station. Players in one raid see the same pull, so they switch
  together: the fight programme starts at the next whole realm second after
  the event, which lines them up.
- **Rate limits.** 5 messages at once, then one per 1.25 s per copy;
  incoming more than 20 per 10 s from one sender are dropped. Eight stations
  each sending a heartbeat every 30 s is about one message every 4 s on the
  guild channel: fine. Answers to QUERY are spread over 0 to 2 s by each host
  so eight hosts do not answer in the same instant.
- **255 bytes per message.** A station name is at most 32 characters, with
  no `;` (the field separator) and no control characters.

## Protocol 2

`PROTOCOL_VERSION` becomes 2. Copies of different protocols ignore each
other's messages (they are counted in `/glp status`), so a 0.3 copy and a 0.4
copy never hear each other's stations. To tell old copies to update:

- A 0.4 copy also sends one **legacy QUERY** `1;Q;<version>` to the guild
  (and to the party when in one) at login and on joining a guild or group. A
  0.3 copy answers a QUERY by noting the version and shows its existing
  notice, "A guild member runs version 0.4.0; you have 0.3.1. Update...".
  (It also makes a 0.3 DJ repeat its state, which 0.4 copies ignore.)
- A 0.4 copy that receives a protocol-1 message notes the sender's version
  (it is the last field of S, Q and L) and lists them in `/glp status` as
  "on an old version", so a DJ can see who cannot hear them.

### Messages

| Type | Fields (protocol 2) | Change from protocol 1 |
| --- | --- | --- |
| `S` STATE | station, rev, track, startAt, duration, next, nextStartAt, nextDuration, flags, version, offset, **name**, **crossfade**, **skip**, **votes** | `session` is now `station`; the last four are new (phases A, D, C, C) |
| `T` TRACK | station, track, title, artist | renamed field |
| `E` END | station, rev, **reason** | reason: `off`, `closed` (by an officer), `handover` (a co-DJ takes over) |
| `Q` QUERY | version | every host in the room answers, after 0 to 2 s |
| `L` LISTEN | station, on, version | unchanged |
| `O` POLICY | on, at, by | unchanged |
| `K` CLOSE | station, host | new (A): an officer ends a guild station |
| `C` CREW | station, rev, codjs, ahead | new (E): the station's co-DJs, in takeover order |
| `R` REQUEST | station, req, track, duration, title, artist, playNext | new (B); `playNext` (E) for a co-DJ |
| `D` DECISION | station, req, requester, outcome | new (B): `queued`, `next`, `declined` |
| `V` VOTE | station, slotKey | new (C): a vote to skip the song now playing |
| `F` FIGHT | station, mode, tracks | new (F): the fight playlist (up to 8 `track:duration`) |
| `U` UPNEXT | station, rev, tracks | new (E): the next up to 8 queued song numbers, for co-DJs |

`flags` keeps bit 1 (sender leads the party) and adds bit 2: requests are
open (B).

### Stations and their numbers

A station's number (`station`) is chosen by its first DJ as
`max(ServerTime, highest station number known in the room + 1)` and never
changes, also when a co-DJ takes it over. Its key is `room:number`. Two
stations with the same number (two DJs starting in the same second without
having heard each other): the one whose host's key sorts first keeps it; the
other host picks a new number and starts again (listeners see a new
station). The host is whoever sends the station's STATE; for a station
taken over, a listener accepts a STATE from a different sender only if that
sender is on the station's crew (C) and the previous host is gone (END
`handover`, or not heard for 75 s).

## Phase A: several stations

**Status: done** (2026-12-07, branch `stations`; tests in
`tests/test_stations.lua`, protocol in `docs/PROTOCOL.md`). Where the build
differs from the plan below, or settles what it left open:

- **The settle time** is 3 s after the copy *asks* what is on (the login
  greeting, at most 8 s after login; joining a guild; tuning in to
  silence), not 10 s after login. Listeners answer a QUERY 1 to 6 s later,
  too late for a quick pick, so every STATE carries a new appended field,
  `listeners`: the host's own count of fresh LISTEN messages naming its
  station. The choice takes, per station, the more of the host's count and
  the copy's own. 10 s after asking remains as a fallback when no station
  has answered within 3 s (a restricted area). Joining a group does not
  wait (a party has one station). Before the greeting, stations that are
  heard (heartbeats) are kept but not picked. The companion app's "no
  silence after a reload" grace stays at 15 s: the first pick comes at most
  11 s after login (greeting at 8 s, then 3 s).
- **A lost station** (DJ silent for 75 s) is not hopped away from while its
  announced songs play; once they are over, or when a new station appears,
  another live one is picked (as a new set used to replace a lost one).
- **Station names** also refuse `|` (it starts a UI escape), and are cut to
  32 characters *and* 96 bytes, so that the longest STATE still fits 255
  bytes.
- **The later STATE fields** `crossfade`, `skip` and `votes` are sent now,
  as 0, so later phases append nothing; `listeners` follows them (see the
  settle time). END's `reason` is decoded as a
  lower-case word; one this version does not know counts as `off`.
- **The 0.3 copies "on an old version"**: `/glp status` shows how many and
  their versions only (the report keeps other players' names out, as
  before); `/glp stations` names them.
- **Closing**: listeners remember a closed station's number, so a host that
  ignores CLOSE is not taken back by its next heartbeat. Station owners
  (tier 2) may close stations too, like officers.
- **A host answers a QUERY** at a random moment within 2 s, at most once per
  1.5 s, and never later than 2 s (the air check still waits 4 s).

**Listener side** (`Station.lua`):

- `stations[key]`: every station heard in the player's rooms: number, room,
  host key and name, station name, rev, slots, tier, lastHeard, lost.
  Expiry as today: not heard for 75 s is `lost`; 120 s after its last slot
  ended it is removed.
- The station listened to: `self.session` becomes "the tuned station", one
  of those entries (or the player's own).
- **Choosing.** `choice` is the key the player picked (kept until that
  station ends) or nil for automatic. Automatic picks the **busiest**: most
  listeners (fresh L messages naming it), then the oldest (lowest number).
  It picks only at these moments, never while a station is playing for the
  player: 10 s after login or after tuning in (time to hear the stations
  and the listeners), when the tuned station ends, and when the player
  stops their own station.
- **Rooms.** A party station is offered first, and preferred as today
  (`preferRoom`, default party). In a party there is at most one station
  (the existing one-DJ rules, leader takeover included).
- Tier rules as today: a guild station's host must be allowed to DJ
  (`TierOf` > 0). Tier 0 stations are ignored.

**DJ side** (`Booth.lua`):

- In the guild, going on air starts a new station; it is refused with
  `full` when 8 live guild stations are known (after the air check). There
  is no takeover in the guild any more: `taken` and `confirm` remain for the
  party only.
- The station's name: the setting `stationName` (empty means
  "<Name>'s Station"), at most 32 characters, sent in every STATE. Renaming
  while on air sends a new STATE.
- An officer (tier 2) may close another guild station: `K` to the guild.
  The host ends it with END `closed`; listeners also drop it on seeing a K
  from a tier 2 sender, so a host that ignores it is not followed.
- While on air the DJ listens to their own station.

**Audience**: L already names the station. Listener counts per station
come from the same `heard` table. The Listeners view shows the listeners of
the tuned station.

**UI**:

- The **Listeners** tab becomes **Stations**: a row per station (name, DJ,
  song, listener count; **Tune in**; for officers **End**), the tuned one
  marked. Who listens to the tuned station was listed below it; that list
  is on Now Playing now.
- **Start my station**, with the name box, instead of Go on air (party: as
  today). Both are on the My station page now, and the button reads Start
  my station for a party too.
- Now Playing, the mini player and the minimap tooltip show the station's
  name.

**Commands**: `/glp stations` lists them; `/glp tune <number or name>`;
`/glp station name <text>`.

## Phase B: song requests

**Status: done** (2026-12-07; `Modules/Requests.lua`, tests in
`tests/test_requests.lua`). Settled or different from the plan below:

- **"Requested by"** is kept by the DJ's copy only: its queue rows and Up
  next show it, and the listener who asked is told in chat. Other listeners
  are not told (the DECISION does not carry the track, and nothing else
  would need it); a later phase can add it.
- **Who may ask**: the host takes a request from anybody heard in the
  station's room (the channel proves it), not only from fresh listeners;
  the requester's own copy only asks while tuned in to that station. At most
  30 requests wait at the host (the oldest go); the DJ's chat notice comes
  at most every 10 s.
- **A queued request is saved** to the DJ's SoundCloud song list (the queue
  only plays songs the list has), as playing a pasted link does.
- **Buttons**: the Music tab shows **Request** in place of Play and Queue
  while the player is not on air. The DJ's answers are labelled **Queue**,
  **Next** and **Decline** (tooltips: Add to queue, Play next). "Take
  requests" is a tick beside the Requests list on the My station page;
  `/glp requests on|off` sets it too, and `/glp requests` lists what waits.
- **DECISIONs are never merged** in the send queue (several answers in a row
  must all go out); everything else keeps one waiting message per type.
- There are no co-DJs yet (phase E): only the host answers.

- A listener of a station whose requests are open pastes a SoundCloud link
  on the Music tab and clicks **Request** (or `/glp request <link>`). Their
  companion app looks it up; the copy sends `R` to the room. One pending
  request per listener per station; a new one replaces it.
- The host (and co-DJs) list pending requests on the My station page with
  **Add to queue**, **Play next**, **Decline**. The host answers with `D`; the
  requester is told in chat. Up next shows "requested by Name".
- Requests are dropped after 15 minutes, when the station ends, or when the
  DJ closes requests (a DJ setting, open by default).

## Phase C: vote to skip

**Status: done** (2026-12-07; `Booth.lua` counts, `Station.lua` votes,
tests in `tests/test_votes.lua`). Settled or different from the plan below:

- **Thresholds**: "half" means *more than* half of the listeners, "two-thirds"
  *at least* two-thirds; always at least 2 votes. The listeners are those of
  the moment (fresh L), checked again whenever one comes or goes, so a
  listener leaving can tip a vote, and a voter who leaves takes their vote
  along. A player who chose not to be listed sends no L, so their vote does
  not count (the tooltip says so).
- **The count** goes out half a second after it changes (a STATE without a
  new rev; listeners take `skip`, `votes` and `listeners` from every STATE)
  and with every heartbeat; the "of" in "2 of 5" is the host's `listeners`
  (or the copy's own count, when that is higher).
- **Where**: **Vote to skip (n of m)** next to Tune out on Now Playing, and a
  short "Skip? n/m" in the mini player (the volume moves along for it);
  `/glp vote` does the same. The DJ's setting is a "Vote to skip:" drop-down
  on the My station page, and the line beside that page's buttons shows the
  count to the DJ.
- On skipping, only the DJ is told in chat; listeners simply hear the next
  song.

- The DJ's setting `skipVotes`: off (default), half, two-thirds. It is sent
  in STATE (`skip`: 0, 1, 2).
- A listener clicks **Vote to skip** (once per song): `V` with the slot's
  key. The host counts votes from the station's current listeners (fresh L)
  and skips when votes reach more than half, or two-thirds, of them, and at
  least 2. STATE carries the count (`votes`) so everyone sees "3 of 5".

## Phase D: crossfade

**Status: done** (2026-12-07; `Booth.lua` schedules, `Station.lua` hands
both slots to the app, `companion/src/main/programme.js` fades; tests in
`tests/test_crossfade.lua` and `companion/test/programme.test.js`).
Settled or different from the plan below:

- **Length**: at most the setting, half of the next track, and half of the
  part of the current track that is heard (from its offset). The STATE's
  `crossfade` is the setting, or the overlap already announced when that is
  more (the setting was lowered after the next song was locked in), so that
  listeners never refuse the programme; they accept a next song that starts
  at most `crossfade` seconds before the current one ends, and never before
  it has begun.
- **During the overlap** the programme keeps the song fading out as the
  current one and the song fading in as the next one; the host makes the
  next one current when the song fading out is over (not when the next one
  starts), and plans what follows from then, at least 4 s ahead. Skip, a
  jump in the song (seek) and votes apply to the song fading in.
- **Listeners**: the game and the window go over to the song fading in when
  it begins; the companion app gets both slots (the one fading out as the
  current one) until the first is over.
- **The app's fade** is equal-power: the outgoing deck at cos and the
  incoming at sin of how far through the overlap (both at about 71 % at the
  middle), times the player's volume (and mute) and the app's own, updated
  every 250 ms tick. A deck that has to seek into place stays silent until
  it is there, as before. With no overlap nothing changes: the slot that
  began last has the air.
- **Where**: Settings, DJ, "Crossfade SoundCloud tracks" (None, 1 to 12 s),
  and `/glp crossfade <0-12>`. The Timing button on the My station page
  opens that section.

- The DJ's setting `crossfade`: 0 (default) to 12 s, in STATE.
- The host schedules the next song to start `crossfade` seconds before the
  current one ends, only when both are SoundCloud songs (the game cannot
  fade its own sounds).
- The companion app sees the overlap of the current and next slots and
  fades one deck out and the other in across it. The bridge does not change:
  the overlap is in the slots already.

## Phase E: co-DJs

**Status: done** (2026-12-07; `Modules/Crew.lua`, with the host's side in
`Booth.lua` and `Requests.lua` and the listener's in `Station.lua`; tests
in `tests/test_crew.lua`; PROTOCOL.md, Co-DJs). The companion app did not
change: a takeover keeps the same slots, so it plays on. Settled or
different from the plan below:

- **Who**: a listener of the station (fresh L) who may DJ in its room. The
  host names them in the list of listeners on Now Playing (a Co-DJ / Remove
  button on each listener's row) or with `/glp codj <name>`,
  `/glp codj remove <name>`; `/glp codj` lists them.
- **Play next**: REQUEST gets an appended field, `playNext`. The host takes
  a co-DJ's REQUEST without approval (also while it takes no requests, and
  for a built-in song it has) and answers with DECISION as for any request,
  so the co-DJ hears "queued" or "next" the usual way. A listener's request
  for a built-in song is refused by the host, no longer on the wire.
- **Answering requests**: the co-DJ's copy keeps the listeners' R messages
  it hears; its DECISION is carried out by the host, whose own DECISION is
  the one the listener believes.
- **A handover that nobody takes** ends the station after 30 s. The first
  co-DJ in line takes over at once, the next ones 2 s per place later, plus
  10 s when somebody ahead of them was heard listening in the last 150 s. A
  co-DJ who is not tuned in to the station does not take it over.
- **Two on air under one number** (after review, 2026-12-07): STATE `flags`
  gained bit 4, "silent" (the host's messages were blocked while on air in
  the last 75 s, or the game stood still). Every copy settles a contest the
  same way: the silent one gives way; between two alike, the one first in
  the line (former hosts first, then the crew by `ahead`, an appended CREW
  field) keeps it. A co-DJ whose own copy was in chat lockdown since it last
  heard the host never claims: it asks (QUERY) once it can hear again, and
  claims only if the host is still unheard 10 s later.
- **Hijacking**: the Phase A rule for two stations with one number (the
  name that sorts first keeps it) now applies only while a station is 15 s
  old or less (`COLLISION_WINDOW`, by its number, the realm time it began);
  later, only the station's line may send a STATE under its number.
- **The new host** keeps the old station's name until they rename it, and
  saves the SoundCloud songs from the last U to their own song list (titles
  as heard, else "SoundCloud track").

- The host adds up to 3 co-DJs from the station's listeners (the list of
  listeners on Now Playing, or `/glp codj <name>`); `C` lists them in
  takeover order and is sent on change and with every 4th heartbeat.
- Co-DJs see the queue (`U`, the next 8) and the requests, and can queue,
  play next, skip and answer requests: they send their action to the room
  as the matching message (`R` from a co-DJ is queued without approval; skip
  is a `V` the host counts as decisive).
- **Takeover.** When the host goes off air with a co-DJ on the crew, or logs
  out, it sends END `handover`; when it is not heard for 75 s, the same
  holds. The first crew member still in the room becomes the host: it sends
  STATE with the same station number and name and a higher rev, continuing
  with the shared queue (`U`) and then its own playlist. The crew moves up.

## Phase F: fight music

**Status: done** (2026-12-07; `Modules/Fight.lua`, which also gives the
station module the fight programme in place of the station's while a fight
is on; tests in `tests/test_fight.lua`; PROTOCOL.md, Fight music). The
companion app did not change: it is handed the fight programme's slots as
if they were the station's. Settled or different from the plan below:

- **Settings**: on the My station page, under Fight music, "Plays during"
  (Off, Boss fights, Any combat) and "Fight playlist" (any of the DJ's
  playlists, shipped or saved from SoundCloud; up to 8 of its songs, in a
  random order);
  `/glp fight off|boss|combat`, `/glp fight playlist <name or number>`. The
  page says when fight music is on but has no playlist. For the listener:
  Settings, Listening, "Play the station's fight music when I fight" (on by
  default).
- **FIGHT** has no `rev`: it comes from the host only and is the whole list
  each time.
- **Looping**: the fight songs with a 1 s pause between them, over and over.
- **Random order** (0.7.0): a fight no longer always begins with the
  playlist's first song. Each copy shuffles the songs the same way from the
  station's number and the half minute the fight began in (PROTOCOL.md,
  Fight music), so one pull hears one song and the next pull another. A
  playlist of more than 8 songs is no longer cut off at its first 8: the host
  draws 8 from all of it, anew for every station.
- **The end** also comes with a loading screen, and in combat mode an
  encounter's end out of combat waits the same 10 s.
- **The DJ** hears their own fight music in their own fight; their station
  goes on for everyone else.
- **Start times** (0.9.1): the DJ says of a song where it begins as fight
  music, in a box on the fight playlist's rows on the Music page (My
  station's **Start times** button leads there). It is kept per song
  (`fightStarts` in the saved data; `Library:FightStart`), sent with FIGHT
  (`offsets`), and counts for fight music only.

**Needs a live test** (docs/TESTING.md, 2h): whether `ENCOUNTER_START` and
`ENCOUNTER_END` fire for Forever's dungeon and raid bosses (and
`PLAYER_REGEN_*` as expected), and whether the companion app's bridge (the
addon list it reads) keeps working during an encounter. Without the bridge,
SoundCloud fight songs wait until the fight is over; built-in fight songs
still play.

- The DJ's settings: `fightMode` (off, boss fights, any combat) and
  `fightPlaylist` (a saved playlist). The host shares up to 8 of its songs
  with `F`, on change and in answer to QUERY.
- Each listener's copy, on **ENCOUNTER_START** (boss fights) or
  **PLAYER_REGEN_DISABLED** lasting 5 s (any combat): plays the fight songs
  from the next whole realm second, built-in songs through the game and
  SoundCloud songs through the companion app. On ENCOUNTER_END, or 10 s
  after PLAYER_REGEN_ENABLED, it goes back to the station, which kept
  playing: the listener rejoins the current song at its live position.
- Payloads of these events may be secret; only the event itself is used.
- Unverified until a live test: that the companion app's bridge (addon list
  saves) works during an encounter. Without it, SoundCloud fight songs wait
  until the fight ends; built-in fight songs still play.

## Testing

Each phase adds tests in the mocked client, and multi-client scenarios with
`H.Network` (several hosts and listeners). `docs/TESTING.md` gets the live
checks for each phase.
