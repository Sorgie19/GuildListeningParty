# Release Guide

How a version gets onto GitHub, CurseForge and the website. Modelled on the
Kissing Boys addon's release process, whose scripts this repository reuses.

Where things stood on 2026-12-07:

- 0.2.0 is the first public release. Pushing the tag `v0.2.0` creates the
  GitHub release with the addon zip and the companion app's installer.
- The CurseForge project does not exist yet. Its first file is uploaded by
  hand (below); after that the release workflow uploads every tag.
- The website (`D:\Versa\Projects\GuildListeningPartySite`, GitHub
  `VersaLaunch/GuildListeningPartySite`) is meant for Vercel at
  <https://guildlisteningparty.vercel.app>, the address the addon shows
  (`Constants.WEBSITE`). Not deployed yet.
- The companion app is not code-signed: Windows SmartScreen warns on first
  run ("More info", "Run anyway"). The website and the release notes say so.
- SoundCloud sign-in in the released app needs `companion/config.json`
  (`clientId`, `brokerUrl`) filled and the sign-in server deployed
  (`server/README.md`). Until then the app says sign-in is not set up, and
  pasted links still work.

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

1. Bump the version in **both** `GuildListeningParty/GuildListeningParty.toc`
   (`## Version:`) and `GuildListeningParty/Core/Namespace.lua`
   (`ns.VERSION`). If the companion app changed, bump
   `companion/package.json` too (and `Constants.LINK` / the bridge version if
   the bridge changed: see `docs/BRIDGE.md`).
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
   `GuildListeningParty-Setup.exe`. That name never changes: the website's
   download button links to
   `releases/latest/download/GuildListeningParty-Setup.exe`.
4. Writes the release notes from the `CHANGELOG.md` section, plus a note
   about the unsigned installer.
5. Creates the GitHub release with the zip, the installer and their
   checksums.
6. Uploads the zip to CurseForge, only if the `CF_API_TOKEN` secret and the
   project id (TOC `## X-Curse-Project-ID`) are both there; otherwise it says
   so and skips.

`ci.yml` runs the same checks, the app's and the sign-in server's tests on
every push.

## CurseForge, the first time

1. Sign in at <https://www.curseforge.com/> and open the author console,
   <https://authors.curseforge.com/>. "Create Project", World of Warcraft,
   Addons.
2. Fill it from [CURSEFORGE_LISTING.md](CURSEFORGE_LISTING.md): name,
   summary, description, categories, logo (`assets/logo.png`), licence,
   source and issues links.
3. "Files", "Upload File": the zip from the GitHub release
   (`GuildListeningParty-0.2.0.zip`, or `dist\` after `.\scripts\build.ps1`).
   Game version: under WoW Forever, the current one (`1.60.1` when Kissing
   Boys was released). Changelog: the 0.2.0 section of `CHANGELOG.md`,
   Markdown. Submit; moderators review it.
4. Once the project exists, add its id to the TOC as
   `## X-Curse-Project-ID: <id>` and commit it. Set `curseForge` in the
   site's `src/site.ts` to the project's real address.
5. Create an API token (CurseForge account settings, API tokens) and add it
   to the GitHub repository as the **secret** `CF_API_TOKEN` (Settings,
   Secrets and variables, Actions). Never commit or paste it anywhere else.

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
describe something that changed. Deploy on Vercel: import
`VersaLaunch/GuildListeningPartySite`, framework Next.js, no environment
variables, and name the project `guildlisteningparty` so that it gets
`guildlisteningparty.vercel.app`. If it gets any other address, change
`Constants.WEBSITE` in the addon (and the test that pins its form) before
the next release.

## Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| "Tag does not match the TOC version" | Delete the tag (`git push origin :refs/tags/vX`, `git tag -d vX`), fix the version, tag again. |
| The release exists but CurseForge failed | Re-running fails at "Create GitHub release". Upload the zip by hand instead, then fix the cause. |
| The website's download gives a 404 | No full (non-pre-release) GitHub release has the installer yet. |
| The installer step fails | Run `npm ci; npm test; npm run dist` in `companion\` locally; electron-builder downloads its tools on first use. |
