# Release Guide

How a version gets onto GitHub, CurseForge and the website. Modelled on the
Kissing Boys addon's release process, whose scripts this repository reuses.

Where things stood on 2026-12-07:

- 0.2.0 is the first public release (GitHub). 0.3.0 makes the companion app
  install the addon and update itself; from then on the app and the addon
  share one version number.
- The CurseForge project exists: <https://www.curseforge.com/wow/addons/guild-listening-party>,
  project id `1860004` (in the TOC as `## X-Curse-Project-ID`). Its first
  file, 0.2.0, was filled in for a hand upload on 2026-12-07 and submitted by
  the owner; check the Files tab for its moderation status.
  The release workflow uploads later tags once the `CF_API_TOKEN` secret is
  set (below).
- The website (`D:\Versa\Projects\GuildListeningPartySite`, GitHub
  `VersaLaunch/GuildListeningPartySite`) runs on Vercel at
  <https://www.guildlisteningparty.com> (the bare domain redirects there;
  DNS at Hostinger). The addon shows `https://guildlisteningparty.com`
  from 0.4.0 (`Constants.WEBSITE`); 0.3.x copies show
  `guildlisteningparty.vercel.app`, which keeps working.
- The companion app is not code-signed: Windows SmartScreen warns on first
  run ("More info", "Run anyway"). The website and the release notes say so.
- SoundCloud sign-in is set up (2026-12-08): the SoundCloud app "Guild
  Listening Party" (owner's Artist Pro account, redirect
  `glparty://soundcloud/callback`), its client ID in `companion/config.json`,
  and the sign-in server running on the website (`/api/token`,
  `/api/refresh`; the secret only in that Vercel project's environment).
  Tested end to end on 2026-12-08; it reaches players with the first release
  that carries the filled `config.json`.

## At a glance

| What | Where | Credentials |
| --- | --- | --- |
| Check everything | `.\scripts\check.ps1` | None |
| Addon zip | `.\scripts\build.ps1` (in `dist\`) | None |
| Companion installer | `cd companion; npm run dist` (in `companion\dist\`) | None |
| GitHub release | push a `v*` tag | The workflow's own token |
| CurseForge | first file by hand; then the workflow | `CF_API_TOKEN` secret |
| Website changelog | automatic, from the GitHub releases | None |
| Website pages | the site repository, by hand | None |

## Every release

1. Bump the version in **all three** places: `GuildListeningParty/GuildListeningParty.toc`
   (`## Version:`), `GuildListeningParty/Core/Namespace.lua` (`ns.VERSION`)
   and `companion/package.json` (`"version"`). The app carries the addon and
   updates itself by this number, so they must agree: a test and the
   installer build both stop otherwise. (Bump `Constants.LINK.PROTOCOL` only
   when the bridge itself changes: see `docs/BRIDGE.md`.)
2. Add `## [x.y.z] - YYYY-MM-DD` at the top of `CHANGELOG.md`, written for
   players. That section becomes the GitHub release notes, the CurseForge
   changelog and, through GitHub, the website's changelog page.
3. If a feature, a setup step or a requirement changed, update the website's
   `/features`, `/setup` and `/support` pages in the site repository to match
   (see `CLAUDE.md`).
4. `.\scripts\check.ps1`
5. Commit, then tag and push:

   ```powershell
   git switch main
   git commit -am "Release 0.2.1"
   git tag v0.2.1
   git push origin main v0.2.1
   ```

The tag must be `v` followed by exactly the TOC version, or the workflow
stops. A version containing `alpha`, `beta` or `rc` is a pre-release on
GitHub. Note that GitHub's "latest release" skips pre-releases, so the
website's download button keeps serving the last full release.

## What the release workflow does

`.github/workflows/release.yml`, on a `v*` tag (a manual run only builds):

1. Lint and the addon tests, then checks the tag against the TOC version.
2. Builds the addon zip (reproducibly) and validates it.
3. Runs the companion app's tests and builds its installer as
   `GuildListeningParty-Setup.exe`, carrying the zip from step 2. That name
   never changes: the website's download button links to
   `releases/latest/download/GuildListeningParty-Setup.exe`. Next to it come
   `latest.yml` and the installer's `.blockmap`: installed apps (0.3.0 and
   newer) read `latest.yml` of the newest full release to update themselves,
   so a release without them strands everyone on the version before.
4. Writes the release notes from the `CHANGELOG.md` section, plus a note
   about the unsigned installer.
5. Creates the GitHub release with the zip, the installer, their checksums,
   `latest.yml` and the blockmap.
6. Uploads the zip to CurseForge, only if the `CF_API_TOKEN` secret and the
   project id (TOC `## X-Curse-Project-ID`) are both there; otherwise it says
   so and skips.

`ci.yml` runs the same checks, the app's and the sign-in server's tests on
every push.

## CurseForge

Done on 2026-12-07: the project was created in the author console from
[CURSEFORGE_LISTING.md](CURSEFORGE_LISTING.md) (categories Audio & Video,
Guild, Chat & Communication; licence All Rights Reserved; third-party
distribution allowed; GitHub link), its id went into the TOC, and the
0.2.0 zip was filled in for a hand upload (WoW Forever 1.60.1, Release) and
submitted by the owner.

Still to do, by the owner only: create an API token (CurseForge account
settings, API tokens) and add it to the GitHub repository as the **secret**
`CF_API_TOKEN` (Settings, Secrets and variables, Actions). Never commit or
paste it anywhere else. Until then the workflow skips CurseForge and says
so; a version released meanwhile can be uploaded by hand (Files, Add File).
Once the project is approved, the website's CurseForge links can go live
(`curseForgeLive` in the site's `src/site.ts`).

Do not re-tag a version that was uploaded by hand: the workflow would upload
it a second time. Do not add CurseForge's own packager webhook to the GitHub
repository: it zips the repository root (the addon would be one folder too
deep, with the tests and scripts in it) and every release would appear
twice.

`scripts/publish-curseforge.ps1 -DryRun` shows what the workflow would send.

## The website

The site repository builds its changelog from this repository's GitHub
releases (refreshed every five minutes) and its download button from the
fixed installer name, so a release needs nothing there unless the pages
describe something that changed. It deploys from the site repository's
`main` on Vercel (team VersaLaunch, project `guildlisteningparty`); pages
for a coming version wait on a branch and are merged when it is released.
If the domain ever changes, change `Constants.WEBSITE` in the addon (and
the test that pins its form) before the next release, and keep the old
address redirecting.

## Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| "Tag does not match the TOC version" | Delete the tag (`git push origin :refs/tags/vX`, `git tag -d vX`), fix the version, tag again. |
| The release exists but CurseForge failed | Re-running fails at "Create GitHub release". Upload the zip by hand instead, then fix the cause. |
| The website's download gives a 404 | No full (non-pre-release) GitHub release has the installer yet. |
| Installed apps do not update | The newest full release lacks `latest.yml`, or its version is not higher than theirs. Pre-releases are never offered. |
| "bundle-addon: the app is X but the addon is Y" | Set `companion/package.json` to the TOC version. |
| The installer step fails | Run `npm ci; npm test; npm run dist` in `companion\` locally; electron-builder downloads its tools on first use. |
