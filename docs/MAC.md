# A Mac version: the brief

Not started. This branch (`mac`) was cut from the 0.8.0 release on 2026-12-09
to hold this note until the work begins. Whoever picks it up, a person or
Claude in a session on the Mac, starts here: nothing of the conversations
that led to it is available there.

## What was decided

- **The owner has a Mac with the game to test on**, and will not pay for an
  Apple developer account for now.
- **Do the work on that Mac.** A Mac app can only be built on macOS, and the
  risky part (the link between addon and app, through the game's own files)
  can only be seen working with the real game beside it.
- **Unsigned, to begin with.** An app built on your own Mac opens without
  Apple's warning. Anybody who downloads it gets the warning ("cannot be
  opened", then System Settings, Privacy & Security, Open Anyway), and an
  unsigned Mac app cannot update itself: Mac players would fetch each
  release by hand. Both are accepted for a first version, and the website
  has to say so plainly.
- **Windows must not change.** Everything Mac goes behind
  `process.platform === 'darwin'`. The Windows installer's name and its
  update files stay exactly what they are (see `CLAUDE.md`).

The addon itself (Lua, `GuildListeningParty/`) should need nothing: it is the
same game client API. That is an assumption until seen on the Mac.

## Look first, before writing code

1. **Is there a Mac client of WoW: Forever at all**, where is it installed,
   and what are its folders called? On Windows the game folder is
   `...\World of Warcraft\_forever_` and holds `Wow.exe`, `Interface\AddOns`
   and `WTF`.
2. **The addon in the game.** Copy `GuildListeningParty/` into the Mac
   client's `Interface/AddOns`, start the game, `/glp`. Built-in songs
   should play with no app at all.
3. **The link's files.** [BRIDGE.md](BRIDGE.md) describes how the addon and
   the app talk: through the game's addon list file (`AddOns.txt` under
   `WTF/Account/...`), which the addon makes the game save and the app
   rewrites, plus helper addons (`GuildListeningParty_Link001` and so on,
   `GuildListeningParty_Slot001` and so on, `GuildListeningParty_Inbox`).
   Check that the Mac client keeps that file in the same place, with the
   same lines, and saves it when the addon asks. `/glp status` shows the
   link's state. If the Mac client writes the file differently, stop and
   write down exactly how before changing anything.
4. **The app in development**: `cd companion && npm install && npm start`.
   See what breaks first.

## What is Windows-only today

| Where | What | For the Mac |
| --- | --- | --- |
| `companion/src/main/wow.js` | `isGameDir` looks for `Wow.exe`; `candidates()` lists `C:\Program Files...` and other drive paths with `path.win32` | The Mac places (`/Applications/World of Warcraft/_forever_` and the user's own Applications folder, once step 1 has confirmed them) and whatever marks the game folder there. The rule stays: a short list of usual places and the folder the player picks, never a search of the disk, never a look at running programs |
| `companion/src/main/main.js`, `second-instance` and `handleArgv` | The SoundCloud sign-in comes back as a `glparty://` link, which Windows hands to a second copy of the app as a command-line argument | macOS delivers it as an `open-url` event (listen for it before the app is ready). `package.json` already declares the `glparty` protocol for the build |
| `companion/src/main/main.js`, `createTray` | A 16 px tray icon from `assets/icon.png` | A menu-bar icon wants a template image (black with alpha, 16 and 32 px). Decide whether the app shows in the Dock; today's Windows app lives in the tray |
| `companion/package.json`, `build` | Only `win` and `nsis` | A `mac` target (`dmg` and `zip`; Apple silicon and Intel), unsigned (`identity: null`) |
| `companion/src/main/updates.js` | electron-updater downloads and installs (`quitAndInstall`) | Squirrel on macOS refuses an unsigned app. On the Mac the app should only say that a newer version exists and where to get it. Installing the addon it carries into the game folder works as on Windows |
| `.github/workflows/release.yml` | One job on `windows-latest` builds and publishes everything | A second job on a macOS runner (free for this public repository) that builds the Mac app and adds it to the same release, with a fixed file name for the website's button. It must not replace `latest.yml` or the Windows installer |
| The video window (`main.js`, `openVideoWindow`) | `showInactive()` and `minimize()` were measured on Windows | Check on the Mac that the window opens without taking the keyboard from the game, that a minimised window keeps playing, and what the page is told about being visible ([YOUTUBE.md](YOUTUBE.md), section 4) |
| `scripts/*.ps1`, `.tools/` | PowerShell scripts; `.tools` holds Windows programs (Lua 5.1, StyLua, luacheck) fetched by `scripts/setup-dev.ps1` | See "Running the checks on a Mac" |

Anything else that assumes Windows will show itself in step 4. Add it to
this table.

## Running the checks on a Mac

- **The app's tests** run anywhere: `cd companion && npm install && npm test`
  (343 tests at 0.8.0). One of them, `test/interop.test.js`, drives the real
  addon and needs Lua 5.1 at `.tools/lua/lua5.1`; without it that test is
  skipped and says so.
- **The addon's tests** need Lua 5.1 (not 5.4): `lua5.1 tests/run.lua` from
  the repository's root (963 tests at 0.8.0). Homebrew's `lua@5.1`, or
  LuaJIT if the suite passes on it, will do; put or link the binary at
  `.tools/lua/lua5.1` so that the interop test finds it too.
- **Lint and the full check** (`scripts/lint.ps1`, `scripts/check.ps1`) are
  PowerShell. PowerShell runs on macOS (`brew install powershell`), but
  `scripts/setup-dev.ps1` only knows where to get the Windows tools. Either
  teach it the Mac ones (StyLua and luacheck both have Mac builds) or run
  the pieces by hand and say which were not run.
- **Windows is still checked** by the repository's CI on every push.

## Done when

1. The app builds on the Mac and finds the game.
2. A SoundCloud track and a YouTube video played by a DJ on a Windows PC are
   heard in step on the Mac, and the other way round.
3. SoundCloud sign-in works on the Mac.
4. The release workflow attaches the Mac build to a release.
5. The website has a Mac download with the two caveats (Apple's warning on
   first open, updates by hand), and `/setup` and `/support` say what a Mac
   player does. The site is the sibling repository (see `CLAUDE.md`).
6. `CHANGELOG.md` has the entry, and this file says what turned out to be
   different from what it expected.
