# Global stations

From 0.6.0 a DJ can play a station for everybody who has the addon and the
companion app, whatever their guild, faction or realm. The guild and the
party stay as they are; the global room is a third room next to them
(docs/PROTOCOL.md, "Rooms").

The game cannot carry it: addon messages reach only a guild or a group. So
the companion app carries the global room, and the website keeps the list of
what is on:

```
DJ's addon --bridge--> DJ's app --HTTPS--> website --HTTPS--> listener's app --bridge--> listener's addon
```

- **No audio is sent anywhere**, as in the guild: every listener's own app
  plays each SoundCloud track from SoundCloud. What travels is the same
  programme a guild station sends (which track, and the realm time it
  started), as the same station-protocol text (docs/PROTOCOL.md).
- **No character names leave the game.** A global DJ is known by their
  SoundCloud account: they must be signed in to SoundCloud to go on air
  globally, and the station shows their SoundCloud name. Listeners are
  counted, not named: each app sends a random number of its own.
- **Only the tuned station travels to the game.** The list of global
  stations comes to the addon when the player looks at it; the programme of
  the one station the player tunes in to comes every few seconds.
- What a global station does not have (yet): song requests, vote to skip,
  co-DJs, and officers closing it. Fight music works. Built-in songs work
  (every copy has them); SoundCloud tracks need the app, as always.

## 1. The website

Base address: the app's sign-in server (`brokerUrl` in
`companion/config.json`, `https://www.guildlisteningparty.com`), then
`/api/global`. Implemented in the site repository
(`D:\Versa\Projects\GuildListeningPartySite`, `src/global/`).

Every answer is JSON. A refusal is `{ "error": "<code>" }` with the HTTP
status given. Without its storage configured every route answers
503 `unavailable`.

### Storage

Upstash Redis (the Vercel Marketplace integration), spoken to through its
REST interface with `fetch` (no client library). Address and token come from
the environment: `KV_REST_API_URL` and `KV_REST_API_TOKEN` (what the Vercel
integration sets), or else `UPSTASH_REDIS_REST_URL` and
`UPSTASH_REDIS_REST_TOKEN`.

Everything about a station expires by itself: a station not published for
**90 s** is gone (the DJ's copy repeats its programme every 30 s), a listener
not heard for **150 s** is no longer counted (listeners speak every 60 s).

**What it costs.** Upstash bills every command (the free plan has 500,000 a
month), so the site sends as few as it can. A station is one record: its
DJ, its STATE, the names of its 8 newest tracks, its UPNEXT and FIGHT, and
how many listened when its DJ last sent a STATE.

| What happens | Commands |
| --- | --- |
| A listener's app reads its station (every 5 s, shared by the CDN for 4 s) | 1 |
| The list is read (shared by the CDN for 30 s) | 2, however many stations |
| A DJ's STATE that changes nothing (every 30 s) | 3 |
| A TRACK, UPNEXT or FIGHT | 2 |
| A listener says it listens (every 60 s) | 2 |
| A new station | about 10, once |

Three things follow from that:

- **Listeners are counted when the DJ's next STATE arrives.** The number in
  the list, in a station's answer and in the STATE it serves is the one of
  that moment: at most 30 s old. The answer to a publish carries the count
  of that moment (a STATE's) or of the last STATE (the others').
- **A running copy of the site remembers a little** (`src/global/memory.ts`
  in the site repository): who a token belongs to, the stored words of the
  name check (for a minute), which stations it saw on air (for a minute),
  and the requests it counted for the limits. Each copy starts empty and
  reads again what it does not have, so nothing depends on it; but a limit
  is a limit per copy, and a word added by the admin route reaches the
  other copies within a minute.
- **Whether a DJ is banned, a number was ended, or the room is full is
  asked when a station starts**, not at every message: the admin route ends
  the station of a DJ it bans, and a station that is on air has passed all
  three.

Until 2026-12-10 a station's track names, UPNEXT and FIGHT were kept beside
its record. A station on air across that change has them read into its
record at its DJ's next message.

### Who the DJ is

Publishing carries the DJ's SoundCloud access token
(`Authorization: OAuth <token>`). The site asks SoundCloud who that is
(`GET https://api.soundcloud.com/me`) and keeps the answer for 10 minutes
under a SHA-256 of the token (a running copy of the site may go on using it
for a minute longer); the token itself is never stored or logged.
The DJ is then:

- `sender`: `sc` and their SoundCloud user number, e.g. `sc123456`: the key
  their station is kept and banned under.
- `dj`: their SoundCloud username, without control characters, cut to 40
  bytes on a character boundary.

### Messages the site accepts

The text of one station-protocol message (docs/PROTOCOL.md): at most 255
bytes, printable, fields separated by `;`, protocol `2`. The site reads the
fields it needs and checks them as the addon does; anything else is
`invalid`.

| Type | What the site does |
| --- | --- |
| `S` STATE | Lists or updates the DJ's station (below) |
| `T` TRACK | Keeps what a track of the DJ's live station is called (at most 8 per station, the newest) |
| `U` UPNEXT, `F` FIGHT | Keeps the newest one of the DJ's live station |
| `E` END | Ends the DJ's station with that number |

Every other type (`Q`, `L`, `R`, `D`, `V`, `C`, `O`, `K`) is refused
(`invalid`): listening has its own route, and the rest does not exist in the
global room.

A STATE:

- `station` (its number: the realm time it began, epoch seconds) must not be
  more than 300 s ahead of the site's clock.
- One station per DJ: a STATE with a new number from the same DJ ends their
  older station. A number another DJ's live station has is `taken` (409):
  the DJ's copy takes a new one.
- **At most 50 stations at once** (the website's rule, since 2026-12-11;
  the list shows 50, so more could not be found by anybody). A STATE that
  would start another is refused with 404 `full`. A station on air keeps its place, also when its
  DJ starts again under a new number; a place opens when a station ends or
  is not heard from for 90 s. The environment variable
  `GLOBAL_MAX_STATIONS` on the website's Vercel project sets another number
  (0 lets no new station start; redeploy after changing it). The count is
  not exact to the station: two that start in the same moment may both get
  in. The status is 404 because a companion app up to 0.8.0 knows no `full`:
  on a 404 it takes its station off air once, where on another status it
  would ask again every 5 s.
- `rev` lower than the one kept is ignored (answered `ok`).
- A number the admin route ended (or the station of a DJ it banned) is
  refused for 24 h with 404 `ended`, so that the DJ's next heartbeat does
  not list it again; the same for its TRACK, UPNEXT and FIGHT.
- `name` must pass the name check (below), or it is refused with `name`
  (422). An empty name is kept as `<dj>'s Station`.
- `flags` bits 1 (guild leadership) and 2 (takes requests) are cleared;
  `skip` and `votes` are kept as 0.
- The site keeps the fields, not the text. What it serves is the STATE
  written again from them, with `listeners` replaced by its own count.

TRACK: `title` and `artist` must pass the name check too, or the TRACK is
dropped (answered `ok`: the listeners then see "SoundCloud track").

**The name check**: no control characters, `;` or `|`; then, compared
without case, accents, spaces and punctuation, no word from a short list of
slurs (`src/global/words.ts`, kept base64-encoded) or from the stored list
`glp:words` (added by the admin route).

### Routes

| Route | Answer |
| --- | --- |
| `GET /api/global/stations` | `{ "stations": [ { "id", "sender", "dj", "name", "listeners", "track", "title", "artist", "startAt", "duration" } ] }`: the live stations, at most 50, most listeners first, then the oldest. `track` is the song on now as the programme numbers it (0 for none), with its `title` and `artist` when known (else empty); `startAt` and `duration` as in the STATE. `listeners` as counted at the DJ's last STATE. Cached by Vercel's CDN: `cache-control: public, max-age=0, s-maxage=30, stale-while-revalidate=30`, so a station shows up, or goes, up to a minute late |
| `GET /api/global/stations/<id>` | `{ "id", "sender", "dj", "listeners", "messages": [ "<text>", ... ] }`: what a listener's copy needs, as station-protocol texts in this order: the STATE, the TRACKs of its current and next song (when known), the UPNEXT, the FIGHT (when any). 404 `ended` when it is not live. `cache-control: public, max-age=0, s-maxage=4`: at most 4 s old, and never served stale, so a change of programme reaches a listener's app within 9 s (4 s here, 5 s between its questions) |
| `POST /api/global/publish` | Header `Authorization: OAuth <SoundCloud token>`, body `{ "text": "<message>" }`. 200 `{ "ok": true, "station", "listeners" }`. Refusals: 401 `signin` (no token, or SoundCloud does not know it), 403 `banned`, 409 `taken`, 422 `name` or `invalid`, 404 `ended` (a TRACK, UPNEXT, FIGHT or END for a station that is not the DJ's live one), 404 `full` (a STATE that would start a station when 50 are on air), 429 `rate` |
| `POST /api/global/listen` | Body `{ "station", "listener", "on" }`: `listener` is the app's own random id, 16 to 64 of `A-Z a-z 0-9 _ -`; `on` true or false. 200 `{ "ok": true }` (until 2026-12-10 also `"listeners"`, which no app read), 404 `ended`, 429 `rate`. A listener is counted until 150 s after it was last heard, or until its app says `on` false: the addon says that for the station before when the player goes to another, so nobody is counted twice for long |
| `POST /api/global/report` | Body `{ "station", "listener", "reason" }`, `reason` one of `name`, `music`, `spam`, `other`. Kept with what the station was (its sender, DJ name, station name, current title) and the time. 200 `{ "ok": true }`, 404 `ended`, 429 `rate` |
| `POST /api/global/admin` | Header `Authorization: Bearer <GLOBAL_ADMIN_TOKEN>` (an environment variable; without it the route is 404). Body `{ "action": ... }`: `reports` (the newest 100), `stations` (all live, with their sender), `ban` / `unban` with `sender` (a banned DJ's station ends at once), `bans`, `end` with `station`, `word` / `unword` with `word` (the stored list of the name check) |

Limits (per minute): publish 60 per DJ and listen 30 per address, each
counted by a running copy of the site in its own memory; report 5 per
address, counted in Redis. Station ids in routes are digits only, at most 10
digits.

Bodies are at most 2,048 bytes. Nothing is logged but counts.

## 2. The bridge

The bridge's protocol stays 1 (docs/BRIDGE.md): these are new message
types, which an older peer ignores.

The app's HELLO `flags` gains **bit 2: global stations** (this app can carry
the global room: it has a server address). An addon that has not seen it
offers no global room.

### Addon to app

| Type | Name | Fields |
| --- | --- | --- |
| `0x14` | GSEND | `text`(rest): one station-protocol message for the global room, 1 to 255 bytes |
| `0x15` | GFOLLOW | `station`(4): the global station the player tunes in to; 0 for none |
| `0x16` | GLIST | `req`(1): the list of global stations, answered with ITEMS (same `req`) of `G` lines |
| `0x17` | GREPORT | `station`(4), `reason`(1): 1 name, 2 music, 3 spam, 4 other |

GSEND, by type:

- `S`, `T`, `U`, `F`, `E`: the player's own global station. The app
  publishes it (signed in to SoundCloud), newest of each type first, one at
  a time, and answers with GSTATUS.
- `L`: the player listens to (`on` 1) or left (`on` 0) a global station: the
  app tells the site, with its own random listener id.
- `Q`: the app sends again what it last had of the followed station.
- Anything else is ignored.

### App to addon

| Type | Name | Fields |
| --- | --- | --- |
| `0x87` | GRECV | `sender`(str), `dj`(str), `text`(rest): one station-protocol message (`S`, `T`, `U`, `F` or `E`) of the followed station, from the DJ `sender` (`sc123456`) called `dj` |
| `0x88` | GSTATUS | `station`(4), `result`(1), `listeners`(2): how publishing the player's own global station goes. Sent when either changes |

GSTATUS `result`: 0 on the list, 1 not signed in to SoundCloud, 2 the site
refused the station's name, 3 the number is taken (take a new one), 4 the
player may not DJ global stations (banned), 5 the site cannot be reached
(the app keeps trying), 6 the site ended the station, 7 too many changes
(the app keeps trying), 8 as many global stations are on air as the site
lets be (from 0.8.1; the app does not try again, and tells an addon up to
0.8.0, which does not know 8, result 6 instead).

ITEMS `G` line, one per station, most listeners first:

```
G <tab> station <tab> listeners <tab> track <tab> startAt <tab> duration <tab> sender <tab> dj <tab> name <tab> title <tab> artist
```

### Following

While the player follows a station (GFOLLOW not 0), the app asks the site
for it every **5 s** and hands the addon, as GRECV:

- the STATE whenever it differs from the last one handed on, and at least
  every 25 s (so the addon does not take the DJ for gone: 75 s);
- each TRACK, UPNEXT and FIGHT whenever it differs from the last one;
- when the site says `ended`: an END it writes itself,
  `2;E;<station>;<rev + 1>;off`, and the following stops.

When the site cannot be reached the app keeps asking and hands on nothing:
after 75 s the addon takes the DJ for gone, as it would in the guild.

## 3. The addon

- `Modules/Global.lua` keeps the global room: whether the app carries it,
  the list (asked for when the Stations page opens, every 60 s while it is
  open, when its All or Global button is clicked, by `/glp global`, and
  for a player who hears nothing: see "Picked for the player" below), the station followed, the DJ names of the
  senders (`@sc123456` is the key of `sc123456`), and how publishing goes.
  It tells the app what to follow whenever what is heard changes, and again
  after every app HELLO (a new app session follows nothing).
- `Services/Comm.lua`: a message for the room `global` goes to the app
  (GSEND) instead of to a chat channel, at once and outside the game's rate
  limit. A GRECV is read like an addon message from the global room; only
  `S`, `E`, `T`, `U` and `F` are taken.
- `Modules/Station.lua`: a global station is kept like any other, under
  `global:<number>`. Its DJ may DJ (tier 1: the site checked). It is heard
  when the player picks it (as soon as its programme arrives, or given up
  after 20 s), or when it is picked for them (next point). A global station
  that is neither followed nor on its way is not kept.
- **Picked for the player** (0.7.0; before, a global station was only ever
  heard when the player picked it). The rule of the guild and the party
  holds for the global room too: a player who is tuned in hears the busiest
  station. Their own rooms come first. When a choice is due
  (`Station:Choose`) and no station of their party or guild is on air,
  `Global:Auto` asks for the list (unless it is younger than 15 s) and
  follows its first station: the site lists the busiest first, then the
  oldest. Nothing tells a copy that a global station has begun, so the list
  is asked for again every 60 s for as long as the player hears nothing.
  Not while they hear a station, are on air, are tuned out, or have the
  setting `autoGlobal` off ("Pick the busiest global station for me",
  Settings, Listening; `/glp global auto on|off`; on by default). A
  station picked this way is not the player's pick: a station of their party
  or guild takes over the moment it starts (also one that starts while the
  global one is still on its way), and nothing is said when it does not
  answer (it is passed over for 5 minutes). Like any station it is not left
  for a busier one while it plays. Switching the setting off leaves a
  station that was picked for the player, not one they picked. The Stations page
  (`UI/Stations.lua`) lists global stations with the guild's and the
  party's, each marked with its room; its buttons (All, Guild, Party,
  Global) show one room at a time. Under Global an empty list says why,
  with a button: Start a station (it opens the My station page with
  "Who can listen" set to Everyone (global)), Get the app (no companion
  app) or Try again (the website did not answer). The sidebar's count is
  the guild's and the party's stations only.
- A DJ whose number turned out taken (GSTATUS 3) goes on under a new one;
  the site ends the old one, so its listeners hear it end and have to tune
  in again. Two DJs starting in the same second is the only way to get
  there.
- `Modules/Booth.lua`: "Who can listen: Everyone (global)" on the My
  station page (setting `djRoom`), where all the DJ's controls are; the
  button is Start my station, as for any station. Possible when the app
  carries the global room and is signed in to SoundCloud; it starts at once
  (there is no air to check). Requests, vote to skip and co-DJs are off.
  GSTATUS 3 renumbers the station; 1, 4, 6 and 8 take it off air (8 with
  "as many global stations are on air as there is room for"); 2 puts the
  default name back (and takes it off air when it was the default name
  already). The app gone, or the player signed out, takes it off air too.
- A player who picked the global room but is not signed in gets no Start my
  station button: the My station page says why, beside a Sign in to
  SoundCloud button. The same button is at the foot of the Stations page
  under Global. Without the app, the My station page has Get the app
  instead.
- The station's default name is "<SoundCloud name>'s Station". The site
  does not judge the DJ's own SoundCloud name inside a station name, only
  what is written around it.

## 4. Running it

What the project's owner sets up once, on the website's Vercel project:

1. **Storage**: Vercel Marketplace, Upstash, Redis (the free plan), linked to
   the project. That sets `KV_REST_API_URL` and `KV_REST_API_TOKEN`.
   Redeploy. Until then every global route answers 503 and the addon says
   "The website did not answer".
2. **Admin token** (optional): an environment variable
   `GLOBAL_ADMIN_TOKEN`, a long random text, kept like a password. Without
   it the admin route does not exist.

The admin route, from a terminal (the token is the one set above):

```
curl -X POST https://www.guildlisteningparty.com/api/global/admin   -H "authorization: Bearer <token>" -H "content-type: application/json"   -d "{\"action\":\"reports\"}"
```

Other actions: `{"action":"ban","sender":"sc123456"}` (ends their station
and refuses them from then on), `unban`, `bans`, `stations`,
`{"action":"end","station":1796000000}`, and `word` / `unword` with
`"word"` to add to or take from the name check (a word starting with `=`
counts only as a whole word).

Answers the site gives besides those of section 1: 502 `unreachable` or
`upstream` when SoundCloud could not say who the DJ is, 400
`bad_request` for a body or a station number it cannot read, and on the
admin route 401 `unauthorized` (no token) and 403 `forbidden` (a wrong
one).
