'use strict';

// The sign-in broker. SoundCloud requires the app's client secret for every
// token request, and a secret cannot be kept inside a program that players
// download. So the companion app sends the code (or the refresh token) here,
// this adds the secret, asks SoundCloud, and passes back only the tokens.
//
// It keeps nothing: no database, no logs of codes or tokens. It refuses any
// redirect address other than the companion app's own.

const TOKEN_URL = 'https://secure.soundcloud.com/oauth/token';
const REDIRECT_URI = 'glparty://soundcloud/callback';
const MAX_BODY_BYTES = 8192;
const MAX_FIELD = 4096;

function json(res, status, body) {
  res.statusCode = status;
  res.setHeader('content-type', 'application/json; charset=utf-8');
  res.setHeader('cache-control', 'no-store');
  res.end(JSON.stringify(body));
}

/** The request body as an object: already parsed by the platform, or read here. */
async function readBody(req) {
  if (req.body && typeof req.body === 'object' && !Buffer.isBuffer(req.body)) {
    return req.body;
  }
  let text = '';
  if (typeof req.body === 'string') {
    text = req.body;
  } else if (Buffer.isBuffer(req.body)) {
    text = req.body.toString('utf8');
  } else {
    const chunks = [];
    let size = 0;
    for await (const chunk of req) {
      size += chunk.length;
      if (size > MAX_BODY_BYTES) {
        return null;
      }
      chunks.push(chunk);
    }
    text = Buffer.concat(chunks).toString('utf8');
  }
  if (text.length > MAX_BODY_BYTES) {
    return null;
  }
  try {
    const value = JSON.parse(text);
    return value && typeof value === 'object' && !Array.isArray(value) ? value : null;
  } catch {
    return null;
  }
}

function field(body, name) {
  const value = body[name];
  return typeof value === 'string' && value.length > 0 && value.length <= MAX_FIELD ? value : null;
}

/**
 * A handler for one route. `kind` is 'token' (a code from the sign-in page)
 * or 'refresh'. options: env (SOUNDCLOUD_CLIENT_ID, SOUNDCLOUD_CLIENT_SECRET),
 * fetch.
 */
function createHandler(kind, options = {}) {
  const env = options.env || process.env;
  const fetchFn = options.fetch || ((...args) => fetch(...args));
  return async function handler(req, res) {
    if (req.method !== 'POST') {
      res.setHeader('allow', 'POST');
      json(res, 405, { error: 'method' });
      return;
    }
    const clientId = env.SOUNDCLOUD_CLIENT_ID;
    const clientSecret = env.SOUNDCLOUD_CLIENT_SECRET;
    if (!clientId || !clientSecret) {
      json(res, 500, { error: 'not_configured' });
      return;
    }
    const body = await readBody(req);
    if (!body) {
      json(res, 400, { error: 'bad_request' });
      return;
    }
    const form = new URLSearchParams({ client_id: clientId, client_secret: clientSecret });
    if (kind === 'token') {
      const code = field(body, 'code');
      const verifier = field(body, 'code_verifier');
      if (!code || !verifier || body.redirect_uri !== REDIRECT_URI) {
        json(res, 400, { error: 'bad_request' });
        return;
      }
      form.set('grant_type', 'authorization_code');
      form.set('code', code);
      form.set('code_verifier', verifier);
      form.set('redirect_uri', REDIRECT_URI);
    } else {
      const refreshToken = field(body, 'refresh_token');
      if (!refreshToken) {
        json(res, 400, { error: 'bad_request' });
        return;
      }
      form.set('grant_type', 'refresh_token');
      form.set('refresh_token', refreshToken);
    }

    let response;
    try {
      response = await fetchFn(TOKEN_URL, {
        method: 'POST',
        headers: { 'content-type': 'application/x-www-form-urlencoded', accept: 'application/json; charset=utf-8' },
        body: form.toString(),
      });
    } catch {
      json(res, 502, { error: 'unreachable' });
      return;
    }
    let data = null;
    try {
      data = await response.json();
    } catch {
      data = null;
    }
    if (response.status >= 400 && response.status < 500) {
      // The code or refresh token was not accepted: used, expired or revoked.
      json(res, 400, { error: 'refused' });
      return;
    }
    if (!response.ok || !data || typeof data.access_token !== 'string') {
      json(res, 502, { error: 'upstream' });
      return;
    }
    json(res, 200, {
      access_token: data.access_token,
      refresh_token: typeof data.refresh_token === 'string' ? data.refresh_token : undefined,
      expires_in: Number.isFinite(Number(data.expires_in)) ? Number(data.expires_in) : undefined,
      scope: typeof data.scope === 'string' ? data.scope : undefined,
    });
  };
}

module.exports = { createHandler, TOKEN_URL, REDIRECT_URI, MAX_BODY_BYTES };
