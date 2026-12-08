# Sign-in server

> **Where it runs now:** the same logic is part of the website, at
> `https://www.guildlisteningparty.com/api/token` and `/api/refresh`
> (`src/soundcloud-broker.ts` in the `VersaLaunch/GuildListeningPartySite`
> repository), with `SOUNDCLOUD_CLIENT_ID` and `SOUNDCLOUD_CLIENT_SECRET`
> set on that Vercel project. The companion app's `config.json` points
> there. This folder stays as the reference and for running it locally
> (`node dev.js`); keep the two in step.

SoundCloud asks for the app's **client secret** on every token request. A
secret cannot be kept inside a program that players download, so the
companion app sends the sign-in code here; these two functions add the
secret, ask SoundCloud, and pass back only the tokens. Nothing is stored and
nothing is logged.

| Route | Body | Does |
| --- | --- | --- |
| `POST /api/token` | `{ code, code_verifier, redirect_uri }` | Trades a sign-in code for tokens. `redirect_uri` must be `glparty://soundcloud/callback`. |
| `POST /api/refresh` | `{ refresh_token }` | Trades a refresh token for new tokens. |

## Try it on your own computer first

1. Register the SoundCloud app (step 1 below).
2. Create `server/.env.local` (it is never committed) with two lines:

   ```
   SOUNDCLOUD_CLIENT_ID=<client id>
   SOUNDCLOUD_CLIENT_SECRET=<client secret>
   ```

3. Run `node dev.js` in this folder and leave it running.
4. In `companion/config.json` put the client ID and
   `"brokerUrl": "http://127.0.0.1:8787"`, then restart the companion app.

This only works on the computer it runs on. For other players, deploy it.

## Deploy (Vercel, free plan)

1. In SoundCloud, at <https://soundcloud.com/you/apps> (needs Artist Pro),
   register an app. Set its redirect URI to `glparty://soundcloud/callback`.
   Note the **Client ID** and **Client Secret**.
2. Import this `server` folder as a Vercel project (root directory: `server`).
3. In the project's settings, add two environment variables:
   `SOUNDCLOUD_CLIENT_ID` and `SOUNDCLOUD_CLIENT_SECRET`. Never commit them.
4. Deploy, and put the address and the client ID in `companion/config.json`:

   ```json
   {
     "soundcloudClientId": "<your client id>",
     "brokerUrl": "https://<your-project>.vercel.app",
     "redirectUri": "glparty://soundcloud/callback"
   }
   ```

The client ID is not a secret: it is visible in the sign-in page's address
anyway. The client secret lives only in the server's environment.

## Test

```
npm test
```
