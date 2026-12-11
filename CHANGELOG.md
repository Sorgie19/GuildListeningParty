# Changelog

All notable changes to Guild Listening Party are recorded here: the addon and
its companion app. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). From 0.3.0 on the addon
(`GuildListeningParty.toc`) and the companion app (`companion/package.json`)
share one version number.

The section for a version becomes the release notes on GitHub and CurseForge,
and the website's changelog page shows the GitHub releases, so write entries
for players: what changed for them, in plain words.

## [0.9.1] - 2026-12-11

### Added

- **Fight songs can begin where you want.** A boss fight is short, and the
  best part of a song may be minutes in. On My station, **Start times**
  (beside Fight music) opens your fight playlist on the Music page, where
  every song now has a small box. Type a time like `1:12` and press Enter,
  and when that song plays in a fight it begins there, for everyone in the
  pull at the same moment. A SoundCloud track or a YouTube video begins at
  that second, a built-in song at the nearest ten seconds; empty the box
  for the song's start. It changes fight music only: played from your list
  or the queue, the song begins at its start as before.
- **Your SoundCloud likes as your station's playlist.** Signed in to
  SoundCloud in the companion app, **Playlist** on My station now has
  **My SoundCloud likes** at the end of its list. Pick it and your station
  plays from what you liked on SoundCloud: up to 500 tracks, those
  SoundCloud lets play in full. With nothing playing, the first of them
  goes on at once. Your likes are looked up again every time
  you start your station, so what you liked since is in it. They are kept
  as the playlist "My Likes", which plays as it was kept when you are
  signed out. `/glp playlist likes` does the same.

### Notes

- Listeners need this version to hear a fight song begin at its time. On an
  older version the song plays from its start, as before, and that listener
  is then not on the same spot as the others in the same fight.

## [0.9.0] - 2026-12-11

### Added

- **A link can start at a time.** A link to one YouTube video or SoundCloud
  track can carry a time: YouTube's "Copy video URL at current time"
  (`...&t=2530`), or SoundCloud's share box with "at" ticked
  (`...#t=42:10`). Paste it on the Music page and the strip along the
  bottom says where it starts. **Play** begins it there for everyone, and
  **Queue** makes it begin there when its turn comes: My station and Up
  next show "starts at 42:10" beside it. Made for long sets. Saving a link
  keeps the track, not the time.
- **Requests from a time.** A listener who pastes such a link and clicks
  **Request** asks the DJ for the song from that time. The DJ sees "starts
  at 42:10" with the request, and **Queue** or **Next** puts it on to begin
  there. A co-DJ's link with a time works the same way, and a co-DJ who
  takes a station over keeps the times of the queued songs.
- **A box to jump to an exact time.** On Now Playing, the DJ of a station
  has a small box at the foot of the song: type a time like `42:10` or
  `1:02:30` and press Enter (or click **Jump**), and the song jumps there
  for everyone. A SoundCloud track or a YouTube video jumps to the second;
  a built-in song to the nearest ten seconds. Clicking the progress bar and
  `/glp seek 42:10` work as before: the box is for when a click on the bar
  of a two-hour set is not exact enough.

### Changed

- **Going back a song keeps the other one's spot.** When a DJ goes back to
  the song before, the song that was on waits at the head of the queue, as
  before. It now comes back where it was begun or last jumped to, not at
  its start: a long set does not start over.

### Notes

- A queued song begins at its time without a hitch when everybody is on
  this version. A listener still on an older one hears the song start at
  its beginning for a moment, and then it jumps to where everybody else is.
  A DJ still on an older version plays a request from its start.

## [0.8.1] - 2026-12-11

### Changed

- **Global stations: at most 50 on air at once.** The list shows 50, so a
  station beyond that could not be found by anybody. When all the places
  are taken, a new global station does not start, and the game says so:
  try again in a few minutes, or play for your guild or party. A station
  that is on air keeps its place. Guild and party stations are not counted.
- **Global stations ask the website's database far less often**, so that
  more of them fit. Two things you may notice: a global station's listener
  count catches up every half minute instead of at once, and a station
  that has just started or ended can take up to a minute to show on, or go
  from, the Stations page. The music itself is as quick as before.

## [0.8.0] - 2026-12-09

### Added

- **YouTube videos, in step, next to SoundCloud tracks.** Paste a YouTube
  link in the box on the Music page and **Play**, **Queue** or **Save** it,
  as a SoundCloud link; a listener can **Request** one. The video plays for
  everyone tuned in at the same moment, in a small video window of the
  companion app (YouTube's own player). The window opens without taking the
  keyboard, can sit behind the game, and keeps playing when you minimise
  it. If you close it the video stops, and it opens again for the next one.
  Saved videos are marked **YT** among your songs, and Now Playing has a
  **YouTube** button that opens the video's page. There is no YouTube
  search in the game: links are pasted.
- **YouTube playlists.** Paste a playlist's link and its videos (the first
  100) are saved as a playlist, to play through or queue. Each video has to
  be looked up, so a long one takes a while: the Music page counts how many
  it has found.
- **Videos in fight music, and with co-DJs.** A fight playlist can hold
  videos, a co-DJ can send one to the host, and a co-DJ who takes a station
  over keeps the videos that were queued.
- **Global stations play videos too.**

### Changed

- **"From SoundCloud" on the Music page is "Saved tracks"**, since it holds
  saved YouTube videos too.
- **"SoundCloud volume" is "App volume"**: the slider and Mute on Now
  Playing (and `/glp volume`) set how loud SoundCloud tracks and YouTube
  videos are for you.
- **Players on an older version stay on your station during a video and
  hear nothing** until their companion app has updated itself, which it
  does by itself. The addon and the app need to be on this version to play
  videos.

### Good to know

- A video does not crossfade into or out of another song: YouTube plays one
  at a time.
- Some videos cannot be played outside YouTube (their owner switched that
  off, or they are age-restricted or private). The game says so.
- Ads are YouTube's. When one plays first, the video starts late and then
  jumps to where the station is.
- Videos play in YouTube's own player, so YouTube sees your internet
  address as it does for a video on any website. Nothing about your
  character, guild or realm is sent to it. Playing videos means agreeing to
  YouTube's Terms of Service (<https://www.youtube.com/t/terms>); Google's
  Privacy Policy (<https://policies.google.com/privacy>) covers what its
  player collects.

## [0.7.1] - 2026-12-09

### Added

- **The mini player says how many are listening.** Beside the station's
  name: "3 listening", for the DJ and for everybody tuned in. A DJ sees at
  a glance whether anybody is there, without opening the window.

## [0.7.0] - 2026-12-09

### Added

- **My station: one page for DJing.** Everything a DJ sets now has its own
  page in the sidebar: who can listen (your guild, your party, or everyone),
  the station's name, **Start my station**, **Next song** and **Stop
  music**, the playlist, votes to skip, fight music, the song requests and
  the queue. Before you start, it shows how to DJ in four steps. While your
  station is on air, the sidebar says "on air" beside it.
- **Invite your guild or your party.** **Invite guild** and **Invite party**
  on My station (or `/glp invite`) post one line in chat, as you, asking
  people to come and listen: the station's name and where to get the addon.
  Hover the button to read the line before you post it. It is posted only
  when you click, at most once a minute per chat, and never in a public
  channel or a whisper. It is the only thing the addon ever says in chat.
- **Why is it quiet?** One line under the progress bar on Now Playing says
  why you hear nothing, beside the button that puts it right: **Unmute**,
  **Turn it up**, **Get the app**, **Find a station** or **Start a
  station**. When you are tuned out, **Tune in** lights up.
- **Buttons where there were directions.** An empty Stations list offers
  **Start a station** (or **Get the app**, or **Try again**). A global
  station that needs your SoundCloud sign-in has the **Sign in** button
  right there. The Music page has **Start my station** while you are off
  air.
- **More tooltips.** The sidebar's links, Tune in and Tune out, Start and
  End my station, Clear queue, every button of the Music page, and more of
  the Settings now say what they do when you hover them.
- **Line songs up before you go on air.** Off air, click songs on the Music
  page (or type `/glp queue`): they wait in your queue, and My station
  lists them under "Lined up". **Start my station** then plays the first
  and the rest follow. **Play** on a song while you are off air asks
  whether to start your station with it.
- **Play all, Queue all and Save all** in the heading of every list on the
  Music page. Play all on a playlist makes it the one your station plays
  from and puts its first song on, so you no longer pick it on My station
  first. On any other list the first song goes on and the rest is queued.
- **Request a song with one click.** Listening to a station that takes
  requests, click a SoundCloud track in any list on the Music page (your
  likes, a search, your saved songs) to ask the DJ for it. Pasting a link
  still works.

### Changed

- **The Music page is rebuilt around one box.** The box along the top does
  what three things did before. Type words and the list below narrows as
  you type; press Enter (or **Search SoundCloud**) and SoundCloud is
  searched for them; paste a SoundCloud link and the buttons beside the box
  become **Play**, **Queue** and **Save** (or **Request**, for a listener).
  The small filter box and the "Search SoundCloud" entry in the list on the
  left are gone, and search results get a place there to come back to.
- **Every song has its buttons, with words**: **Queue** and **Play** for a
  DJ, **Request** for a listener, **Save** on a SoundCloud track you do not
  have yet. They replace the small arrow and +. Rows say when a song is "on
  now", "queued" or "requested".
- **A click on a song queues it** instead of playing it at once, so a stray
  click no longer cuts off the song everyone is hearing. With nothing
  playing, the song you click starts right away, as before. **Play** puts a
  song on now.
- **What a click did is shown on the page.** A strip along the foot of the
  Music page says where your station stands (what is on, what is next, how
  many are queued), shows "Queued", "Saved" and what went wrong with a
  link, which used to appear only in chat, and has the one button that
  leads on: **Start my station**, **My station** or **Get the app**.
- **The busiest global station is picked for you.** The rule of your guild
  and party now holds for global stations too: when you are tuned in and
  nobody in your party or guild is on air, you hear the busiest global
  station (it needs the companion app, as before). A station of your party
  or guild takes over as soon as one starts, and a station you picked
  yourself stays. To hear a global station only when you pick it, untick
  **Pick the busiest global station for me** under Settings, Listening, or
  type `/glp global auto off`. Before, a global station was never picked
  for you.
- **Fight music plays in a random order.** It used to begin every fight
  with the playlist's first song. Now every fight begins with another of
  its songs, and everyone in one pull still hears the same one at the same
  moment. A fight playlist of more than eight songs is no longer cut off at
  its first eight: eight are in play at a time, and another eight each time
  your station starts.
- **Shorter names on the Music page**: "Saved from SoundCloud" is **From
  SoundCloud** and "New from people you follow" is **Following**, so that
  they fit.
- **Global stations are on the Stations page.** The separate Global page is
  gone: the Stations page lists every station you can hear, your party's,
  your guild's and the global ones, each marked with its room. The buttons
  at the top (**All**, **Guild**, **Party**, **Global**) show one room at a
  time. `/glp global` still lists the global ones in chat.
- **Now Playing is for listening.** The DJ's controls moved to My station.
  In their place: what is up next, and who else listens to the station you
  hear (the list that was at the foot of the Stations page; a host makes a
  listener a co-DJ there).
- **Fight music is on My station**, with the station's other music choices,
  instead of in Settings. It tells you when fight music is on but has no
  playlist to play.
- **Settings no longer scrolls.** It has five sections, picked along the
  top: Listening, DJ, SoundCloud, Tools and Built-in songs. DJ has the
  timing choices (crossfade and the two waits) and Open decks. Each tool
  says beside it what it does.
- **"Advanced" is now "Built-in songs"**, and says what it is: the choices
  there (the game volume slider a song follows, playing in the background,
  joining mid-song) only affect the songs that come with the addon.
  SoundCloud tracks play through the companion app and have their own
  volume slider on Now Playing. "Switch the game's own music off while a
  song plays" moved to Listening, because it is for SoundCloud tracks too.
- **The Stations page shows more stations** at once (seven, not four), and
  says at its foot how the station you hear is picked.
- **One name for one button.** Going on air is **Start my station** and
  **End my station** whoever the station is for, and "Play for" is now
  **Who can listen**, with **Everyone (global)** for a global station.

### Fixed

- **A SoundCloud track that only plays as a preview could be saved and
  played by clicking its row.** It has no buttons, and a click now says
  why.
- **Typing in the Music page's filter did nothing on your SoundCloud
  lists.** The box narrows your likes, uploads and playlists too.
- **Drop-down menus showed one choice fewer than they had.** A menu of two
  choices showed one and had to be scrolled to reach the other. Every menu
  and list now shows all the rows it has room for.
- **Your name over a line of text.** Listening to a global station, your
  own name was drawn on top of the line that says a global station's
  listeners are counted, not named.

## [0.6.0] - 2026-12-08

### Added

- **Global stations.** A station can now be played for everybody who has
  Guild Listening Party and the companion app, whatever their guild,
  faction or realm. The new **Global** page lists the global stations on
  air, with their DJ, song and listeners: click **Tune in** to hear one
  (or type `/glp global`, then `/glp global 2`). To play your own, pick
  **Play for: Global** in the booth on Now Playing (or `/glp dj global`).
  You need the companion app and to be signed in to SoundCloud: a global
  DJ is shown by their SoundCloud name, and no character names leave the
  game. Global stations play SoundCloud tracks and the built-in songs, with
  fight music and crossfade; song requests, vote to skip and co-DJs stay
  with guild and party stations for now. **Report** tells the website's
  keepers about a station that is offensive or spam.

### Changed

- **Going on air tunes you in.** A DJ who had tuned out heard nothing of
  their own station; starting a station now tunes you in.

## [0.5.0] - 2026-12-08

### Changed

- **A new look.** The window is a modern, dark player: flat square panels
  and buttons, one teal accent for what is on air or chosen, and the Inter
  typeface instead of the game's fonts. The pages are in a sidebar on the
  left, with the number of stations on air next to Stations. Exit the game
  completely and start it again after updating, so the game finds the new
  font; until then the window uses the game's own fonts.

### Added

- **Back and forward in the mini player, for the DJ.** The back arrow
  starts the song again for everyone; click it twice quickly to go back to
  the song before, and the one you left plays next. The forward arrow skips
  to the next song. Listeners see their vote to skip there, as an arrow
  with the count.

## [0.4.4] - 2026-12-08

### Changed

- **The companion app looks for updates every 5 minutes** instead of every
  15, so a new version reaches everyone within minutes of coming out.

### Fixed

- **A pasted SoundCloud playlist keeps its real name.** It was saved as
  "SoundCloud track", and each playlist you pasted replaced the one before.
  Now it gets the name it has on SoundCloud, and two different playlists
  never replace each other, even with the same name: the second gets a
  number, like "Chill (2)". Pasting the same playlist again still brings it
  up to date. A playlist already saved as "SoundCloud track" stays as it
  was: paste its link again to get it under its own name, and delete the
  old one from the booth.
- **Pasting someone's profile works when you are not signed in to
  SoundCloud.** It always answered "not found"; now it saves what they
  liked, as it did for players who were signed in.

## [0.4.3] - 2026-12-08

### Changed

- **The companion app installs an update the moment it has downloaded it**,
  restarting by itself, instead of waiting until the game had been closed
  for ten minutes. Nothing to click. SoundCloud music it is playing stops
  for the few seconds the restart takes and then carries on where everyone
  else is. If the addon was updated too, it says so in chat: restart the
  game to load it.

## [0.4.2] - 2026-12-08

### Added

- **SoundCloud sign-in works.** Click **Sign in** (in the companion app, or
  `/glp`, Music tab) and log in on SoundCloud's own page; then your likes,
  playlists, uploads, new tracks from people you follow and SoundCloud
  search are on the Music tab. Your password never goes through the game or
  the app.

## [0.4.1] - 2026-12-08

### Fixed

- **A station name typed in the booth is kept** when you click **Start my
  station** (or anywhere else) without pressing Enter first. Before, the
  station started under your default name and the box emptied itself.
  Escape still puts the saved name back.

## [0.4.0] - 2026-12-07

Stations: anyone can DJ, and the guild picks what to listen to.

### Added

- **Several stations at once.** Anyone who may DJ now starts a station of
  their own, and up to eight can be on air in a guild at the same time.
  Nobody takes over anybody's station any more. A party still has one
  station, and its leader can still take it over.
- **Stations have names.** Type one in the booth's "Station name" box (or
  `/glp station name <text>`); until you do, it is "<your name>'s Station".
  You can rename it while on air, and everybody sees the new name at once.
- **You hear the busiest station.** After you log in, the addon listens for
  a few seconds to find out what is on and how many listen to each, then
  tunes you in to the one with the most listeners. It never switches you
  while a station plays.
- **The Stations tab** (it was Listeners) lists every station on air with
  its DJ, the song and how many listen. **Tune in** to hear another one: it
  stays your pick until it ends. Below the list, who listens to yours.
  `/glp stations` lists them in chat, and `/glp tune 2` or
  `/glp tune <name>` picks one.
- **Officers can end a station** with **End** on the Stations tab. Its DJ
  goes off air, and everybody else stops hearing it.
- Now Playing, the mini player and the minimap button's tooltip say which
  station you hear.
- **Song requests.** Listeners with the companion app can ask the DJ for a
  SoundCloud track: paste the link on the Music tab and click **Request**,
  or type `/glp request <link>`. The DJ sees the requests on Now Playing and
  answers **Queue**, **Next** or **Decline**, and you are told in chat. The
  DJ's queue shows who asked for each song. A DJ who would rather not take
  requests unticks **Take requests**.
- **Crossfade.** A DJ can have one SoundCloud track fade into the next over
  up to twelve seconds, instead of a pause (Settings, "When you DJ", or
  `/glp crossfade 6`). The companion app does the fading, so it happens
  between two SoundCloud tracks only; built-in songs keep the pause. Update
  the companion app too: an older one cuts instead of fading.
- **Vote to skip.** A DJ can let listeners vote against the song that is
  on ("Vote to skip" in the booth: more than half, or two-thirds, of the
  listeners, and at least two). Listeners click **Vote to skip** on Now
  Playing or in the mini player, or type `/glp vote`, and see how many have
  voted. Off unless the DJ turns it on.
- **Co-DJs.** A DJ can make up to three listeners co-DJs (the **Co-DJ**
  button on the Stations tab, or `/glp codj <name>`). Co-DJs queue songs,
  skip, answer requests and see the queue. When the DJ ends the station,
  logs out or drops out, the first co-DJ takes it over: same name, the
  song plays on, then the queue.
- **Fight music.** A DJ can pick a fight playlist for boss fights or any
  combat (Settings, "When you DJ", or `/glp fight boss`). A listener who
  gets into a fight hears it, and goes back to the station afterwards;
  everyone in one pull hears the same song. Listeners can switch it off
  under Settings, "Listening".

### Changed

- **Everybody needs version 0.4.0 to hear the stations.** Older versions
  and 0.4.0 do not hear each other. A player on an older version is told to
  update as soon as somebody on 0.4.0 logs in, and `/glp stations` lists who
  is still on an old version.
- The DJ booth's button reads **Start my station** and **End my station**
  for the guild (still **Go on air** for a party).
- After logging in or a `/reload`, and after leaving a dungeon or raid, the
  station is heard about three seconds after the addon asks what is on, once
  the stations have answered and said how many listen to each. A station you
  picked yourself before going in is picked again.
- **The website moved to <https://guildlisteningparty.com>**, the address
  `/glp app` now shows (the old one keeps working).
- **The companion app looks for updates every 15 minutes** instead of every
  six hours, so a new version reaches everyone within the hour. It still
  installs only once the game has been closed for a while (or when you click
  "Restart to update").

## [0.3.1] - 2026-12-07

### Changed

- **The SoundCloud volume is a slider** from 0 to 100 on Now Playing and the
  mini player: drag it, click anywhere on it, or turn the mouse wheel over it
  (five a notch), instead of the - and + buttons that moved ten at a time.
  The companion app's own volume slider now moves one at a time too.

### Fixed

- **Changing guilds no longer needs a reload.** Right after joining a new
  guild, the game can be slow to name it, or still name the old one; the
  addon could then stay with the old guild until /reload, so guild sets
  were not heard. It now asks again for a while, and also checks the guild
  whenever the game sends the guild's member list.

## [0.3.0] - 2026-12-07

One download sets up everything, and keeps it up to date.

### Added

- **The companion app installs the addon.** The installer now carries the
  addon. The app puts it in the game's AddOns folder, and updates it when it
  is older than the one the app carries. A newer copy (from CurseForge, for
  example) is left alone.
- **The app updates itself**, and the addon with it. It checks a few seconds
  after starting and every six hours, downloads a new version in the
  background, and installs it when you click "Restart to update", when the
  app quits, or by itself once the game has been closed for ten minutes, so
  music never stops in the middle of a set. This is the last time you need
  to download the app by hand.
- **A setup wizard** the first time the app opens: welcome, game and addon,
  SoundCloud (optional), ready. After that, the app's window is an overview
  that checks everything: the game folder, the addon, the helper addons,
  the game connection, SoundCloud and the app's own updates, each with the
  button that fixes it.
- **Start with Windows**: the app starts in the system tray when you sign in
  to Windows (on by default; untick it in the app).
- In the game, the addon says when a newer version is installed and the game
  needs a restart to load it, and when your companion app is too old to
  update itself.

### Changed

- The app and the addon now share one version number.

## [0.2.0] - 2026-12-07

The first public release, with SoundCloud.

### Added

- **SoundCloud.** Paste a SoundCloud link in the game (a track, a playlist,
  or somebody's profile) and everyone listening hears it, streamed from
  SoundCloud, in step. A profile saves everything that person liked as a
  playlist called "<Name>'s Likes"; pasting it again brings it up to date.
- **The companion app** (Windows, version 0.1.0). The game cannot stream
  music, so this small tray app plays SoundCloud for the addon through
  SoundCloud's own player. It finds the game folder and installs the addon's
  helper addons by itself. Download it from the website.
- **Optional SoundCloud sign-in**, through SoundCloud's own page in your
  browser, to play from your likes, playlists, uploads and new tracks from
  people you follow, and to search SoundCloud, all inside the game.
- **A new window**: Now Playing (the song, your volume, the DJ booth and a
  queue you can reorder), Music (every song, playlist and SoundCloud list in
  one place, with a filter box), Listeners and Settings (the technical
  choices folded away under Advanced).
- **A mini player** that shows the song while somebody is on air. Drag it
  anywhere; its x hides it until the next set.
- **A first-run guide**, and `/glp setup` to see it again. `/glp app` shows
  where to get the companion app, ready to copy into a browser.
- **Volume and mute for SoundCloud**, for you only (`/glp volume 50`).
- SoundCloud tracks can be started anywhere, to the second, and somebody who
  tunes in late hears the exact spot at once.

### Changed

- Every guild member may DJ in this version, whatever their rank.
- Songs may be up to twelve hours long.
- The addon ships only its six generated demo songs.

### Note

- Version 0.1.0 cannot play a set with SoundCloud tracks: everyone should
  update.

## [0.1.0] - 2026-12-04

### Added

- The first version: a guild radio station. A DJ goes on air and everyone in
  the guild (or the DJ's party or raid) with the addon hears the same song at
  the same moment, from songs shipped with the addon. Joining mid-song, the
  DJ's queue and playlists, open decks for officers, and a list of who is
  listening.

[0.8.1]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.8.1
[0.8.0]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.8.0
[0.7.1]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.7.1
[0.7.0]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.7.0
[0.6.0]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.6.0
[0.5.0]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.5.0
[0.4.4]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.4.4
[0.4.3]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.4.3
[0.4.2]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.4.2
[0.4.1]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.4.1
[0.4.0]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.4.0
[0.3.1]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.3.1
[0.3.0]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.3.0
[0.2.0]: https://github.com/Sorgie19/GuildListeningParty/releases/tag/v0.2.0
[0.1.0]: https://github.com/Sorgie19/GuildListeningParty/commits/main
