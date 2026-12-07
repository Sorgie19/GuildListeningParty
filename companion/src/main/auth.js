'use strict';

// Signing in to SoundCloud: authorization code with PKCE.
//
// The app never holds the client secret. SoundCloud wants it for every
// token request, so the code and the refresh token are exchanged by a small
// broker (server/), which adds the secret. What is kept on this computer is
// the access token and the refresh token, through `storage` (the main
// process encrypts them with the operating system's key).
//
// Everything outside is passed in: storage { load(), save(tokens), clear() },
// fetch, openExternal(url), randomBytes(n), now() in ms.

const crypto = require('node:crypto');

const AUTHORIZE_URL = 'https://secure.soundcloud.com/authorize';
const DISCONNECT_URL = 'https://api.soundcloud.com/disconnect';
const PENDING_MAX_MS = 10 * 60 * 1000;
const EXPIRY_MARGIN_MS = 60 * 1000;

function base64url(bytes) {
  return Buffer.from(bytes).toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function challengeOf(verifier) {
  return base64url(crypto.createHash('sha256').update(verifier, 'ascii').digest());
}

function validBroker(url) {
  try {
    const parsed = new URL(url);
    return parsed.protocol === 'https:' || (parsed.protocol === 'http:' && ['localhost', '127.0.0.1'].includes(parsed.hostname));
  } catch {
    return false;
  }
}

function fail(code, message) {
  const error = new Error(message || code);
  error.code = code;
  return error;
}

class Auth {
  constructor(options) {
    const config = options.config || {};
    this.clientId = config.soundcloudClientId || '';
    this.brokerUrl = (config.brokerUrl || '').replace(/\/+$/, '');
    this.redirectUri = config.redirectUri || 'glparty://soundcloud/callback';
    this.storage = options.storage;
    this.fetch = options.fetch;
    this.openExternal = options.openExternal;
    this.randomBytes = options.randomBytes || ((size) => crypto.randomBytes(size));
    this.now = options.now || (() => Date.now());
    this.pending = null; // { state, verifier, at }
    this.refreshing = null;
    this.tokens = null;
    try {
      const saved = this.storage ? this.storage.load() : null;
      if (saved && typeof saved.accessToken === 'string' && typeof saved.refreshToken === 'string') {
        this.tokens = { accessToken: saved.accessToken, refreshToken: saved.refreshToken, expiresAt: Number(saved.expiresAt) || 0 };
      }
    } catch {
      this.tokens = null;
    }
  }

  /** True when the app was built with a client id and a broker address. */
  get configured() {
    return this.clientId !== '' && validBroker(this.brokerUrl);
  }

  get signedIn() {
    return this.tokens !== null;
  }

  /** The address of SoundCloud's sign-in page for a new attempt. */
  authorizeUrl() {
    if (!this.configured) {
      throw fail('notconfigured', 'sign-in is not set up in this build');
    }
    const verifier = base64url(this.randomBytes(32));
    const state = base64url(this.randomBytes(16));
    this.pending = { state, verifier, at: this.now() };
    const query = new URLSearchParams({
      client_id: this.clientId,
      redirect_uri: this.redirectUri,
      response_type: 'code',
      code_challenge: challengeOf(verifier),
      code_challenge_method: 'S256',
      state,
    });
    return `${AUTHORIZE_URL}?${query.toString()}`;
  }

  /** Opens SoundCloud's sign-in page in the player's browser. */
  begin() {
    const url = this.authorizeUrl();
    this.openExternal(url);
    return url;
  }

  async _broker(route, body) {
    let response;
    try {
      response = await this.fetch(`${this.brokerUrl}${route}`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify(body),
      });
    } catch {
      throw fail('network', 'the sign-in service could not be reached');
    }
    let data = null;
    try {
      data = await response.json();
    } catch {
      data = null;
    }
    if (!response.ok) {
      throw fail(response.status >= 400 && response.status < 500 ? 'refused' : 'network', 'the sign-in service refused');
    }
    if (!data || typeof data.access_token !== 'string' || data.access_token === '') {
      throw fail('refused', 'the sign-in service sent no token');
    }
    return data;
  }

  _keep(data, previousRefresh) {
    const lifetime = Number(data.expires_in) > 0 ? Number(data.expires_in) : 3600;
    this.tokens = {
      accessToken: data.access_token,
      // A refresh token is used once; a new one comes with every answer.
      refreshToken: typeof data.refresh_token === 'string' && data.refresh_token !== '' ? data.refresh_token : previousRefresh || '',
      expiresAt: this.now() + lifetime * 1000,
    };
    this.storage.save(this.tokens);
  }

  /**
   * The browser came back to `glparty://soundcloud/callback?code=...&state=...`.
   * Checks it belongs to the attempt this app started, then trades the code.
   */
  async handleRedirect(url) {
    const pending = this.pending;
    let parsed;
    let expected;
    try {
      parsed = new URL(url);
      expected = new URL(this.redirectUri);
    } catch {
      throw fail('badredirect', 'not a sign-in answer');
    }
    const samePlace =
      parsed.protocol === expected.protocol &&
      parsed.host === expected.host &&
      parsed.pathname.replace(/\/+$/, '') === expected.pathname.replace(/\/+$/, '');
    if (!samePlace) {
      throw fail('badredirect', 'not a sign-in answer');
    }
    if (!pending || this.now() - pending.at > PENDING_MAX_MS) {
      this.pending = null;
      throw fail('nopending', 'no sign-in is waiting for an answer');
    }
    const state = parsed.searchParams.get('state') || '';
    const given = Buffer.from(state);
    const wanted = Buffer.from(pending.state);
    if (given.length !== wanted.length || !crypto.timingSafeEqual(given, wanted)) {
      throw fail('badstate', 'the answer does not belong to this sign-in');
    }
    this.pending = null; // one answer per attempt
    if (parsed.searchParams.get('error')) {
      throw fail('denied', 'sign-in was cancelled');
    }
    const code = parsed.searchParams.get('code') || '';
    if (code === '' || code.length > 2048) {
      throw fail('badredirect', 'the answer carries no code');
    }
    const data = await this._broker('/api/token', {
      code,
      code_verifier: pending.verifier,
      redirect_uri: this.redirectUri,
    });
    this._keep(data, '');
    return { ok: true };
  }

  /**
   * A token that is good for at least a minute, refreshed when needed. Only
   * one refresh runs at a time: a refresh token works once.
   */
  async getAccessToken(options = {}) {
    if (!this.tokens) {
      throw fail('signedout', 'not signed in');
    }
    if (!options.force && this.now() < this.tokens.expiresAt - EXPIRY_MARGIN_MS) {
      return this.tokens.accessToken;
    }
    if (!this.refreshing) {
      const refreshToken = this.tokens.refreshToken;
      this.refreshing = (async () => {
        try {
          if (!refreshToken) {
            throw fail('refused', 'no refresh token');
          }
          const data = await this._broker('/api/refresh', { refresh_token: refreshToken });
          this._keep(data, refreshToken);
          return this.tokens.accessToken;
        } catch (error) {
          if (error.code === 'refused') {
            // The grant is gone (used, revoked or expired): signed out.
            this.tokens = null;
            this.storage.clear();
            throw fail('signedout', 'the sign-in has ended');
          }
          throw error;
        } finally {
          this.refreshing = null;
        }
      })();
    }
    return this.refreshing;
  }

  /** Tells SoundCloud to forget the grant, and forgets the tokens here whatever it answers. */
  async signOut() {
    const tokens = this.tokens;
    this.tokens = null;
    this.pending = null;
    this.storage.clear();
    if (tokens) {
      try {
        await this.fetch(DISCONNECT_URL, { method: 'POST', headers: { authorization: `OAuth ${tokens.accessToken}` } });
      } catch {
        // Offline: the tokens are gone from this computer all the same.
      }
    }
  }
}

module.exports = { Auth, challengeOf, base64url, AUTHORIZE_URL, DISCONNECT_URL };
