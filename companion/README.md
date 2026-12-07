# Guild Listening Party: companion app

A small Windows tray program that plays SoundCloud for the addon. The addon
stays where everything is controlled; this app streams the tracks, in step
with everyone else listening, through SoundCloud's own embedded player.

- It finds the game folder (`World of Warcraft\_forever_`) and installs the
  addon's **helper addons** there: 448 empty `GuildListeningParty_LinkNNN`
  folders, 128 `GuildListeningParty_SlotNNN` folders and
  `GuildListeningParty_Inbox\Inbox.lua`. They hold no code.
- It talks to the addon through the character's `AddOns.txt`
  ([docs/BRIDGE.md](../docs/BRIDGE.md)). It never touches the game's
  process, memory or input.
- It plays in a hidden window holding SoundCloud's widget, and learns the
  realm time from the addon, so every listener hears the same second.
- It signs in to SoundCloud (optional) so the addon can list the player's
  playlists, likes, uploads and new tracks from people they follow.

## Develop

```
npm install           # Electron and electron-builder
npm test              # every module, an end-to-end test, and the real addon against the app
npm start             # runs the app (installs the helper addons into the game folder it finds)
```

`GLP_SELF_TEST=1` with `npx electron .` looks up one public SoundCloud
track, loads it, starts it (muted) and jumps a minute in, prints what
happened and quits: a quick way to see that SoundCloud's player works on a
machine. It writes nothing in the game folder.

## Sign-in

Sign-in needs three things, none of which ship in this repository:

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
npm run dist          # dist\Guild Listening Party Setup <version>.exe
```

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
| `src/main/programme.js` | What the two decks do, from the newest programme and the clock |
| `src/main/player-host.js` | Commands to, and checked reports from, the player window |
| `src/main/controller.js` | What the app does about each message from the addon |
| `src/main/auth.js`, `soundcloud-api.js` | Sign-in (PKCE, through the server) and the player's lists |
| `src/main/soundcloud-url.js` | What a pasted link may be, and the only addresses the app builds |
| `src/main/helpers.js`, `wow.js`, `config.js` | Helper addons, the game folder, settings |
| `src/player/` | The hidden window with SoundCloud's widget |
| `src/ui/` | The status window |
