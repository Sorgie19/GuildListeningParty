# Guild Listening Party: notes for Claude

A World of Warcraft: Forever addon (`GuildListeningParty/`), its Windows
companion app (`companion/`, Electron) and a small sign-in server
(`server/`). Start with `README.md`; the bridge between addon and app is
`docs/BRIDGE.md`, releases are `docs/RELEASE.md`, and the stations design
(0.4.0: several stations, requests, votes, crossfade, co-DJs, fight music;
protocol 2) is `docs/STATIONS.md` with the wire format in `docs/PROTOCOL.md`.
Global stations (0.6.0: a third room, carried by the companion app and the
website for everybody with the addon and the app) are `docs/GLOBAL.md`; their
routes live in the website repository (`src/global/`, `/api/global/*`).

## Every change goes into the changelog, and the website follows

- Every change a player or DJ would notice (addon or companion app) gets an
  entry in `CHANGELOG.md` in the same session: under `## [Unreleased]` at the
  top until a version is released, then renamed `## [x.y.z] - YYYY-MM-DD`.
  Write it for players, in plain words. That section becomes the GitHub
  release notes, the CurseForge changelog and the website's changelog.
- The website lives in the sibling repository
  `D:\Versa\Projects\GuildListeningPartySite` (GitHub
  `VersaLaunch/GuildListeningPartySite`). Its changelog page reads this
  repository's GitHub releases by itself, so release notes are written here,
  never there. But when a feature, a setup step, a requirement, a command or
  the download changes, update the site's `/features`, `/setup` and
  `/support` pages in the same session, and tell the user that both
  repositories changed.
- The site's download button links to
  `https://github.com/Sorgie19/GuildListeningParty/releases/latest/download/GuildListeningParty-Setup.exe`.
  Keep the installer's name (`companion/package.json`, `build.nsis.artifactName`)
  and the release workflow's asset name exactly that.
- The addon shows the site's address (`Constants.WEBSITE` in
  `GuildListeningParty/Core/Constants.lua`; it cannot open it). If the site
  moves, change it there and in the site's `src/site.ts`.

## A Mac version (branch `mac`)

Not started. Before any work on it, read `docs/MAC.md`: what was decided, what to
look at first on the Mac, and what in the app is Windows-only today.

## Rules

- This repository is public. Only the six generated demo songs (001-006) may
  be committed; `.gitignore` keeps every other song local. The songs that
  were 7-13 are kept outside the project in
  `D:\Versa\Projects\GuildListeningParty-personal-songs` and must not come
  back into the repository.
- No secrets in the repository: the SoundCloud client secret lives only in
  the sign-in server's environment (`server/.env.local` locally), the
  CurseForge token only as the GitHub secret `CF_API_TOKEN`, entered by the
  user. Never ask for them in chat.
- The companion app must never touch the game's process, memory or input. It
  only reads and writes the addon list file (`AddOns.txt`), the addon's own
  folder (it installs and updates the addon it carries) and its helper
  addons.
- The app and the addon share one version number (TOC, `Namespace.lua`,
  `companion/package.json`): the app carries the addon and updates itself by
  that number. Every release must attach `latest.yml` and the installer's
  `.blockmap` (the release workflow does), or installed apps stop updating.
- The CurseForge project is id `1860004`
  (<https://www.curseforge.com/wow/addons/guild-listening-party>); its
  description is pasted by hand from `docs/CURSEFORGE_LISTING.md`.
- `ns.EVERYONE_MAY_DJ` stays `true` for now (the user's choice for release).
- Check with `.\scripts\check.ps1` (lint, 700+ addon tests, the app's and
  server's tests, build, package validation) before saying something works.
  The game copy is installed with `.\scripts\install-dev.ps1`; edits here are
  not live in the game until it is run again and the game restarted.
- Releases: bump the three versions, changelog, check, commit, push a
  `v<version>` tag (see `docs/RELEASE.md`). Ask the user before pushing a
  tag: it publishes a release that installed apps download by themselves.
