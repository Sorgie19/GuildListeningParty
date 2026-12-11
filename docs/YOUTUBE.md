# YouTube videos

The contract for playing YouTube videos on a station, next to SoundCloud
tracks: how a video gets a song number, what the addon and the companion app
say to each other about it ([BRIDGE.md](BRIDGE.md) is the lane they speak
through), what stations say ([PROTOCOL.md](PROTOCOL.md)), and the rules the
app's player keeps. Released in 0.8.0.

Status: **released in 0.8.0** (2026-12-09). Single videos and playlists from a
pasted link, in fight music too, and through a co-DJ's takeover. There is no
search: it would need a Google project, which the project's owner decided
against (section 6).

## 1. Why it is shaped this way

- **Only YouTube's own embedded player** (the IFrame Player API), in a
  window the player can see. YouTube's rules for it (the API Services Terms
  and Developer Policies, "Required Minimum Functionality"): the player is
  at least 200 by 200 pixels; nothing is drawn over it; it is not hidden,
  and does not play while the app's window is closed or minimised; its
  sound is not split from its picture; ads are not blocked; no more than
  one player plays by itself at a time. The app keeps these (section 4),
  with one exception. A game in front of the window is the player's own
  arrangement of their screen, not the app hiding it.
- **The exception: a minimised window plays on.** The project's owner
  decided this on 2026-12-09, after trying both ways in the game: a listener
  who minimises the video window keeps hearing the video. It goes against
  YouTube's rule as written (its policy guide gives playing "when your API
  service window is closed or minimized" as an example of what is not
  allowed), and the owner took the decision knowing so. The risk is that
  YouTube refuses the app's embeds, which would stop videos for every
  listener at once. The app does nothing to make the player believe it can
  be seen: YouTube's player knows the state of its own window. If YouTube
  ever objects, the change back is small (pause while minimised).
- **An embed must say who embeds it.** Since July 2025 YouTube refuses an
  embed that sends no `Referer` (error 153). A page of the app's own scheme
  sends none, so the app sets `Referer: https://www.guildlisteningparty.com/`
  on what it asks of YouTube's hosts. Tried on 2026-12-09 (Electron 45.6):
  without it, error 153; with it, the video plays.
- **A video's id does not fit a song number.** It is 11 characters of 64
  (66 bits); a song number is one number (53 bits at most, 13 digits on the
  wire). So a video gets a song number worked out from its id, and the id
  travels beside the number wherever a copy could not know it (section 2).
- **No new protocol number.** Everything here is added to the end of
  messages that exist, or is a new bridge type: a 0.7.0 copy keeps hearing
  the station, and is silent for a YouTube song (it takes the number for a
  SoundCloud track that does not exist).

## 2. A video's song number

`video` is YouTube's id: exactly 11 characters of
`ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_`, each
worth its place in that line (`A` is 0, `_` is 63).

```
h = 0
for each character c of video, first to last:
    h = (h * 64 + value(c)) mod 499999999979
song number = 1500000000000 + h
```

499999999979 is the largest prime below 500000000000; `h * 64 + 63` stays
far inside what a number holds exactly (Lua and JavaScript alike).

- Song numbers from 1500000000000 up (`YOUTUBE_BASE`) are YouTube videos.
  SoundCloud tracks keep 1000000000001 to 1499999999999: SoundCloud's own
  numbers are around 2000000000 and count upwards one by one.
- On the bridge a track is its song number less 1000000000000 in 6 bytes,
  as for SoundCloud. A `track` of 500000000000 or more is a YouTube video.
- Two videos can share a number (one pair in about 500000000000). Then the
  one named last is the one played. Nothing guards against it.
- **A copy believes a video for a number only when the number is that
  video's.** Nobody can make a number mean another video.

Vectors (also in `tests/fixtures/bridge_vectors.txt`, as `youtube.track.*`, with
the messages of section 3; the addon's tests and the app's both rebuild them):

| video | song number |
| --- | --- |
| `dQw4w9WgXcQ` | 1965064667316 |
| `M7lc1UVf-VE` | 1951376167577 |
| `AAAAAAAAAAA` | 1500000000000 |
| `___________` | 1797937259455 |
| `-_-_-_-_-_-` | 1749569009248 |
| `jNQXAC9IVRw` | 1601437937837 |
| `9bZkp7q19f0` | 1629408463173 |
| `aaaaaaaaaab` | 1995974107062 |

## 3. The bridge (addon and app)

Added to [BRIDGE.md](BRIDGE.md), section 7. `LINK.PROTOCOL` stays 1.

### App to addon

- **HELLO** `flags` bit 3 (value 8): this app plays YouTube videos. Without
  it the addon treats a YouTube link as no link at all, and says the app is
  too old.
- **RESOLVED** `status` 7: the link is a YouTube video. `track`(6) is its
  number as in section 2 (less 1000000000000), `durationS`(3) its length,
  `title`(str) its title, `artist`(str) its channel's name, and then, added
  to the end, `video`(str) its id. The addon checks the number against the
  id and refuses the answer ("failed") when they disagree.
- **RESOLVED** `status` 8: a YouTube video that cannot be played outside
  YouTube (its owner switched embedding off, it is age-restricted, private
  or removed). No other fields are read.
- **RESOLVED** `status` 9: the link is a YouTube playlist
  (`/playlist?list=<id>` on YouTube's hosts; a `/watch` link with a
  `list` stays the one video). `track`(6) and `durationS`(3) are 0,
  `title`(str) is the playlist's title (empty when YouTube does not say),
  `artist`(str) its owner's name, and then, added to the end, `list`(str):
  the playlist's id, 2 to 64 characters of a video id's alphabet. Its videos
  follow in ITEMS messages with the same `req`, as a SoundCloud playlist's
  tracks do, as `Y` lines:

  `Y <tab> video <tab> durationS <tab> access <tab> title <tab> artist`

  `video` is the id (the addon works the number out), `access` 0 for a
  video that can be played and 2 for one that cannot be played outside
  YouTube or is gone (listed so that the addon can say how many were left
  out; `durationS` is then 1 and `title` may be empty). The first 100
  videos of the playlist, in its order. An empty or unknown playlist is
  `status` 2.
- **A playlist takes time**: the app has to ask about every video (its
  title from oEmbed, its length from the lookup player), a few a second. It
  sends what it has as it goes, in ITEMS messages with `status` 3 (more
  follows), at least every 5 s, and the last with `status` 0. Every
  message about a `req` gives the addon another RESOLVE_TIMEOUT (15 s) to
  wait for the next. When it fails partway the app ends the list with what
  it has (`status` 0), or with `status` 2 (failed) when it has nothing.
- A YouTube link the app cannot read as a video or a playlist (a channel, a
  search) is `status` 5, as for SoundCloud. `status` 2, 3 and 4 mean what
  they mean for SoundCloud.
- **STATUS** is as for SoundCloud: `track` is the video's number, `reason`
  1 for a video that is gone, 2 for one its owner does not let play here
  (YouTube's errors 101 and 150, and age or region limits), 5 when the
  player could not start (the window was closed, section 4).

Which links are a video: `https://` (or `http://`, or no scheme) on
`youtube.com`, `www.youtube.com`, `m.youtube.com`, `music.youtube.com` with
the path `/watch` and a `v` of 11 valid characters, or the paths
`/shorts/<id>`, `/live/<id>`, `/embed/<id>`; and `youtu.be/<id>`.
(`/embed/videoseries` and `/embed/live_stream` are YouTube's own words, not
videos: status 5.) Any other host, `youtube-nocookie.com` too, is no
YouTube link (status 3). Other
parameters (`t`, `list`, `si`, ...) are ignored by the app: a link into a
playlist is that one video. Nothing but the id leaves the app's own check:
the app never fetches a pasted address as given.

**A time in the link** (`?t=754`, `&t=12m34s`, `start=754`; from 0.9.0) is
read by the addon, from the text the player pasted, not by the app: the
video then begins there for everyone, whether it is played, queued or asked
for ([PROTOCOL.md](PROTOCOL.md), "A queued song begun partway"). A time that
is not inside the video is left out. Nothing about it is on the bridge: a
slot of a STATE says where it begins (`offsetS`) as it always has.

What the app asks to answer RESOLVE: YouTube's oEmbed service
(`https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/watch?v=<id>`)
for the title and the channel's name (200: both; 401 or 403: status 8; 404
or 400: status 2; anything else: status 4), and its own player for the
length (section 4). Titles and names are cleaned as SoundCloud's are (no
tabs, line ends or control characters; a title cut to 80 bytes, a name to
40, on a character boundary).

### Addon to app

- **VIDEO** (`0x07`): `track`(6), `video`(str). "This number is that
  video." The addon sends it before the first STATE or OPEN of an app
  session that names the track (a new app session, after its HELLO, knows
  none). The app keeps the newest 256, and ignores one whose number is not
  the video's. A VIDEO may come twice, which changes nothing. It may also
  come after the STATE that names its track (on the lane a waiting STATE is
  replaced where it stands, ahead of a VIDEO queued since): whenever a
  VIDEO arrives the app goes by the newest STATE again, so that a slot it
  passed over starts, in step, the moment its video is known.
- **STATE** is unchanged. A slot whose `track` is 500000000000 or more is a
  YouTube video. The addon leaves a YouTube slot out of STATE for as long
  as it does not know the video (a listener who has not been told yet,
  section 5); the app ignores a YouTube slot it has no VIDEO for.
- **RESOLVE**: the pasted text may be a YouTube link when the app's HELLO
  says it plays them.
- **OPEN**: for a YouTube `track`, the app opens
  `https://www.youtube.com/watch?v=<video>` in the player's browser.

## 4. The app's player

- **A window of its own**, "Guild Listening Party: video", 480 by 300 or
  more, holding YouTube's player at 200 by 200 at the very least (it fills
  the window), with YouTube's own controls and nothing else drawn in it.
- **Open while a video plays or is about to.** The app shows the window,
  without taking the keyboard from the game, when a YouTube slot is the
  current one, starts within 10 s, or a pasted link is being looked up. It
  closes it again only when no video is loaded. It never hides it, moves it
  off the screen, makes it see-through or puts anything over it.
- **Minimised by the player: the video plays on** (the exception of
  section 1), in step as always. The app never brings a minimised window
  back by itself, and remembers for as long as it runs that the listener
  had it minimised: the next time it makes the window (it closes it when no
  video is loaded), it makes it minimised again. Restored by the listener,
  that is remembered too.
- **Closed by the player: the video stops**, and the app says STATUS
  failed, reason 5, for that slot. The window opens again, shown, for the
  next YouTube slot: closed is not minimised.
- **Paused by the player, on YouTube's own controls: it stays paused**
  (STATUS buffering), and goes on in step when they press play. A jump by
  hand is put back within 2 s.
- **One player.** There is no crossfade into or out of a video, and a
  video is never loaded while another plays. When the slot before it is
  over (or is not a video), the app cues the next video up to 10 s ahead.
- **In step.** A slot's position is `realm now - startAtMs`. The app
  starts the video there (`offsetS` in), and every 2 s compares the
  player's time with where it should be: more than 0.75 s apart, it jumps.
  The same after an ad or a stall. A video that reports an
  error is STATUS failed with the reason of section 3.
- **Volume**: the player's 0 to 100 is the STATE's volume times the app's
  own; muted is muted.
- **The length of a pasted video** comes from the player: the app cues it
  (which plays nothing) and reads its length once the player knows it,
  giving up after 10 s (status 4; a live stream has no length). A link is
  always looked up in a player of its own in the same window, which is only
  ever cued, never played, and is gone once it has answered: a lookup never
  disturbs the video that is on. A player error there is status 8 for
  YouTube's 100, 101 and 150, and status 4 for anything else.
- **No limit on how long a start may take**, beyond 15 s to load: an ad
  before a video must not count as a failure. STATUS says loading until the
  video plays.
- **Who it is**: what the app's own page asks of `*.youtube.com`,
  `*.youtube-nocookie.com`, `*.ytimg.com` and `*.googlevideo.com` carries
  `Referer: https://www.guildlisteningparty.com/` (a page of the app's own
  scheme sends none that YouTube takes). What YouTube's player asks of
  YouTube carries YouTube's own, which the app leaves as it is: a request
  that already has an `https://` Referer is not touched. The window has a
  session of its own, so nothing else the app asks is changed. Tried on
  2026-12-09: 3 requests of a start had none and got the app's, 24 kept
  YouTube's, and the video played.
- Ads are YouTube's to show. The app does nothing to them; it only puts
  the video back in step when one has delayed it.

## 5. Stations (addon to addon)

Still protocol 2 ([PROTOCOL.md](PROTOCOL.md)).

- **TRACK** gets a fifth field, `video`: the 11 characters, or empty. A
  host sends TRACK for the song that is on, as before, and when the next
  song is a YouTube video for that one too, so that the listeners' apps
  are told in time. A copy that reads a TRACK with a video keeps it for the
  session (with the title), and tells its app.
- **REQUEST** gets an eighth field, `video`, after `playNext`: a listener
  (or a co-DJ) asking for a YouTube video.
- A 0.7.0 copy ignores the added field: it shows the title and plays
  nothing for a video.
- **No crossfade** into or out of a video: the host plans the pause
  between songs, whatever its crossfade setting.
- **Fight music and the queue**: FIGHT and UPNEXT carry numbers only, so a
  host says TRACK (with `video`) for every YouTube video of its fight music
  whenever it says FIGHT, and for every video of its queue whenever it says
  UPNEXT; the same videos not more often than every 20 s. A copy keeps the
  videos it was told for the session (the newest 2000), apart from the
  titles, which it forgets sooner.
- In a fight, a listener's copy leaves out the fight videos it was never
  told the id of, and all of them when its app does not play videos. A
  co-DJ who takes a station over skips the queued videos it was never told
  of (one who was a co-DJ while they were queued has been).

## 6. Later

- **Global stations**: the website checks the texts it passes on, and
  0.7.x's site reads a TRACK as four fields and writes it again as four, so
  a video's id is lost on the way to the listeners. Written on the site's
  branch `youtube` (2026-12-09, not deployed): `src/global/protocol.ts`
  reads the fifth field, refuses a TRACK whose video is not its number's,
  keeps the id with the name and serves it again. It has to be live before
  a release that plays videos on global stations.
- **Search and "my YouTube"**: these need YouTube's Data API (a Google
  Cloud project, 100 searches a day for all players together unless Google
  grants more, and Google's review to read a player's own playlists). The
  project's owner decided against it on 2026-12-09: links are pasted.
- **Stored titles**: YouTube asks that what an app keeps of its data be
  renewed or dropped after 30 days. Saved videos keep their title; to be
  settled before search is added.
