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

## [Unreleased]

### Changed

- **Global stations are on the Stations page.** The separate Global page is
  gone: the Stations page lists every station you can hear, your party's,
  your guild's and the global ones, each marked with its room. The buttons
  at the top (**All**, **Guild**, **Party**, **Global**) show one room at a
  time. `/glp global` still lists the global ones in chat.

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
