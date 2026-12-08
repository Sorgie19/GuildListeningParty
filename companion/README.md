# Guild Listening Party: companion app

A small Windows tray program that plays SoundCloud for the addon. The addon
stays where everything is controlled; this app streams the tracks, in step
with everyone else listening, through SoundCloud's own embedded player.

- It carries the addon and installs it in the game folder
  (`World of Warcraft\_forever_\Interface\AddOns`), updating it when the
  copy there is older. A newer copy (from CurseForge) and a development copy
  (a link, or one made by `scripts/install-dev.ps1`) are left alone.
- It installs the addon's **helper addons** there too: 448 empty `GuildListeningParty_LinkNNN`
  folders, 128 `GuildListeningParty_SlotNNN` folders and
  `GuildListeningParty_Inbox\Inbox.lua`. They hold no code.
- It talks to the addon through the character's `AddOns.txt`
  ([docs/BRIDGE.md](../docs/BRIDGE.md)). It never touches the game's
  process, memory or input.
- It plays in a hidden window holding SoundCloud's widget, and learns the
  realm time from the addon, so every listener hears the same second.
- It signs in to SoundCloud (optional) so the addon can list the player's
  playlists, likes, uploads and new tracks from people they follow.
- It updates itself from the project's GitHub releases (electron-updater
  reads each release's `latest.yml`), and with it the addon it carries.
  The app and the addon share one version number.

The first time it opens, a four-step setup (welcome, game and addon,
SoundCloud, ready); after that, its window is an overview that checks each
part and offers the button that fixes it.

## Develop

```
npm install           # Electron and electron-builder
npm test              # every module, an end-to-end test, and the real addon against the app
npm start             # runs the app; installs the addon (from ../GuildListeningParty) and the helpers into the game folder it finds
```

A development copy never updates itself. To look at the window without a
game, point `GLP_USER_DATA` at a settings folder whose `settings.json` names
a fake game folder (one holding an empty `Wow.exe`); `GLP_SNAPSHOT=out.png`
draws the window into a file and quits (`GLP_SNAPSHOT_NEXT=3` clicks "Next"
three times first). With a built app (`dist\win-unpacked`),
`GLP_UPDATE_FEED=http://127.0.0.1:8799/` checks a local folder holding a
`latest.yml` and an installer instead of GitHub.

`GLP_SELF_TEST=1` with `npx electron .` looks up one public SoundCloud
track, loads it, starts it (muted) and jumps a minute in, prints what
happened and quits: a quick way to see that SoundCloud's player works on a
machine. It writes nothing in the game folder.

## Sign-in

Set up for this project (2026-12-08): `config.json` holds the client ID of
the SoundCloud app "Guild Listening Party" and `brokerUrl`
`https://www.guildlisteningparty.com`, where the website runs the sign-in
server. For a copy of your own, sign-in needs three things, none of which
ship in this repository:

1. A SoundCloud app, registered at <https://soundcloud.com/you/apps> (needs
   Artist Pro), with the redirect URI `glparty://soundcloud/callback`.
2. The sign-in server in [`../server`](../server/README.md), deployed with
   the app's client ID and **secret** in its environment.
3. `config.json` here, with the client ID and the server's address:

   ```json
   {
     "soundcloudClientId": "<client id>",
     "brokerUrl": "https://<your server>",
     "redirectUri": "glparty://soundcloud/callback"
   }
   ```

Without them, pasted links still play; the addon's SoundCloud page just has
no account lists. The tokens are kept in `%APPDATA%\Guild Listening Party`,
encrypted with Windows' key for the user.

## Build an installer

```
..\scripts\build.ps1   # first: the addon zip the installer carries
npm run dist          # dist\GuildListeningParty-Setup.exe, its .blockmap and latest.yml
```

`npm run dist` unpacks `..\dist\GuildListeningParty-<version>.zip` into
`build\addon` (`scripts/bundle-addon.mjs`) and stops if the app's version is
not the addon's. The release workflow does all of this for every tag and
attaches the three files to the GitHub release.

The installer is not signed, so Windows SmartScreen warns about it until it
is (a code-signing certificate).

## Files

| File | What it does |
| --- | --- |
| `src/main/main.js` | Electron entry: windows, tray, sign-in redirect, wiring |
| `src/main/bridge.js` | Finds, watches and rewrites `AddOns.txt`; one link per character |
| `src/main/arq.js`, `frame.js`, `addons-file.js` | The bridge's frames, sessions and lanes |
| `src/main/messages.js` | Every message of the bridge |
| `src/main/bulk.js` | Long messages through `Inbox.lua` |
| `src/main/clock.js` | The realm clock, learned from the addon |
| `src/main/programme.js` | What the two decks do, from the newest programme and the clock; when the next slot overlaps the current one, both play and it crossfades (equal-power) |
| `src/main/player-host.js` | Commands to, and checked reports from, the player window |
| `src/main/controller.js` | What the app does about each message from the addon |
| `src/main/auth.js`, `soundcloud-api.js` | Sign-in (PKCE, through the server) and the player's lists |
| `src/main/soundcloud-url.js` | What a pasted link may be, and the only addresses the app builds |
| `src/main/addon.js` | Installs and updates the addon itself from the copy the app carries |
| `src/main/updates.js` | The app updating itself |
| `src/main/overview.js` | The window's headline and checks |
| `src/main/helpers.js`, `wow.js`, `config.js` | Helper addons, the game folder, settings |
| `scripts/bundle-addon.mjs` | Puts the addon zip into the installer |
| `src/player/` | The hidden window with SoundCloud's widget |
| `src/ui/` | The app's window: the first-run setup and the overview |
