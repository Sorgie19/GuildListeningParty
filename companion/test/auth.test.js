'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { Auth, challengeOf } = require('../src/main/auth');

const CONFIG = { soundcloudClientId: 'client-123', brokerUrl: 'https://broker.example/', redirectUri: 'glparty://soundcloud/callback' };

function rig(options = {}) {
  let now = 1000000;
  const saved = { value: options.saved || null, saves: 0, clears: 0 };
  const storage = {
    load: () => saved.value,
    save: (tokens) => {
      saved.value = { ...tokens };
      saved.saves += 1;
    },
    clear: () => {
      saved.value = null;
      saved.clears += 1;
    },
  };
  const calls = [];
  const answers = options.answers || [];
  const fetchFn = async (url, init) => {
    calls.push({ url, init, body: init && init.body ? JSON.parse(init.body) : null });
    const answer = answers.shift();
    if (!answer) {
      throw new Error('offline');
    }
    if (answer instanceof Error) {
      throw answer;
    }
    return { ok: answer.status >= 200 && answer.status < 300, status: answer.status, json: async () => answer.body };
  };
  const opened = [];
  let counter = 0;
  const auth = new Auth({
    config: options.config || CONFIG,
    storage,
    fetch: fetchFn,
    openExternal: (url) => opened.push(url),
    randomBytes: (size) => Buffer.alloc(size, ++counter),
    now: () => now,
  });
  return { auth, saved, calls, opened, answers, advance: (ms) => (now += ms) };
}

const tokenAnswer = (extra = {}) => ({ status: 200, body: { access_token: 'access-1', refresh_token: 'refresh-1', expires_in: 3600, scope: '', ...extra } });

test('sign-in is offered only when the build names a client id and a broker', () => {
  assert.equal(rig().auth.configured, true);
  assert.equal(rig({ config: { ...CONFIG, soundcloudClientId: '' } }).auth.configured, false);
  assert.equal(rig({ config: { ...CONFIG, brokerUrl: '' } }).auth.configured, false);
  assert.equal(rig({ config: { ...CONFIG, brokerUrl: 'http://broker.example' } }).auth.configured, false, 'no plain http');
  assert.equal(rig({ config: { ...CONFIG, brokerUrl: 'http://localhost:3000' } }).auth.configured, true, 'except on this computer');
  assert.throws(() => rig({ config: { ...CONFIG, brokerUrl: '' } }).auth.begin(), { code: 'notconfigured' });
});

test('the sign-in page is asked for with a PKCE challenge and a state, and holds no secret', () => {
  const { auth, opened } = rig();
  auth.begin();
  const url = new URL(opened[0]);
  assert.equal(url.origin + url.pathname, 'https://secure.soundcloud.com/authorize');
  assert.equal(url.searchParams.get('client_id'), 'client-123');
  assert.equal(url.searchParams.get('redirect_uri'), 'glparty://soundcloud/callback');
  assert.equal(url.searchParams.get('response_type'), 'code');
  assert.equal(url.searchParams.get('code_challenge_method'), 'S256');
  assert.equal(url.searchParams.get('code_challenge'), challengeOf(auth.pending.verifier));
  assert.equal(url.searchParams.get('state'), auth.pending.state);
  assert.ok(auth.pending.verifier.length >= 43);
  assert.ok(![...url.searchParams.keys()].includes('client_secret'));
});

test('the PKCE challenge is the one of RFC 7636', () => {
  assert.equal(challengeOf('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'), 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM');
});

test('the answer is traded for tokens through the broker, with the verifier', async () => {
  const { auth, calls, saved } = rig({ answers: [tokenAnswer()] });
  auth.begin();
  const { state, verifier } = auth.pending;
  const result = await auth.handleRedirect(`glparty://soundcloud/callback?code=the-code&state=${state}`);
  assert.deepEqual(result, { ok: true });
  assert.equal(calls[0].url, 'https://broker.example/api/token');
  assert.deepEqual(calls[0].body, { code: 'the-code', code_verifier: verifier, redirect_uri: 'glparty://soundcloud/callback' });
  assert.equal(auth.signedIn, true);
  assert.equal(saved.value.accessToken, 'access-1');
  assert.equal(saved.value.refreshToken, 'refresh-1');
  assert.equal(await auth.getAccessToken(), 'access-1');
  assert.equal(calls.length, 1, 'a fresh token is used as it is');
});

test('an answer that does not belong to this sign-in is refused', async () => {
  const { auth, calls } = rig({ answers: [tokenAnswer()] });
  await assert.rejects(auth.handleRedirect('glparty://soundcloud/callback?code=x&state=y'), { code: 'nopending' });
  auth.begin();
  const { state } = auth.pending;
  await assert.rejects(auth.handleRedirect('glparty://soundcloud/callback?code=x&state=wrong'), { code: 'badstate' });
  await assert.rejects(auth.handleRedirect(`glparty://elsewhere/callback?code=x&state=${state}`), { code: 'badredirect' });
  await assert.rejects(auth.handleRedirect(`https://soundcloud/callback?code=x&state=${state}`), { code: 'badredirect' });
  await assert.rejects(auth.handleRedirect('not a url'), { code: 'badredirect' });
  assert.equal(calls.length, 0);
  // The right one still works, once.
  await auth.handleRedirect(`glparty://soundcloud/callback?code=x&state=${state}`);
  await assert.rejects(auth.handleRedirect(`glparty://soundcloud/callback?code=x&state=${state}`), { code: 'nopending' });
});

test('a cancelled sign-in, and an answer that comes too late, are refused', async () => {
  const cancelled = rig();
  cancelled.auth.begin();
  await assert.rejects(
    cancelled.auth.handleRedirect(`glparty://soundcloud/callback?error=access_denied&state=${cancelled.auth.pending.state}`),
    { code: 'denied' },
  );
  const late = rig();
  late.auth.begin();
  const { state } = late.auth.pending;
  late.advance(11 * 60 * 1000);
  await assert.rejects(late.auth.handleRedirect(`glparty://soundcloud/callback?code=x&state=${state}`), { code: 'nopending' });
});

test('a token near its end is refreshed once, however many ask, and the new refresh token is kept', async () => {
  const { auth, calls, saved, advance, answers } = rig({ saved: { accessToken: 'old', refreshToken: 'refresh-0', expiresAt: 1000000 + 3600000 } });
  assert.equal(auth.signedIn, true, 'tokens kept from last time');
  assert.equal(await auth.getAccessToken(), 'old');
  advance(3600000 - 30000); // half a minute left
  answers.push(tokenAnswer({ access_token: 'new', refresh_token: 'refresh-2' }));
  const [a, b, c] = await Promise.all([auth.getAccessToken(), auth.getAccessToken(), auth.getAccessToken()]);
  assert.deepEqual([a, b, c], ['new', 'new', 'new']);
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, 'https://broker.example/api/refresh');
  assert.deepEqual(calls[0].body, { refresh_token: 'refresh-0' });
  assert.equal(saved.value.refreshToken, 'refresh-2');
});

test('a refresh the broker refuses ends the sign-in; a network failure does not', async () => {
  const start = { accessToken: 'old', refreshToken: 'refresh-0', expiresAt: 0 };
  const refused = rig({ saved: start, answers: [{ status: 400, body: { error: 'invalid_grant' } }] });
  await assert.rejects(refused.auth.getAccessToken(), { code: 'signedout' });
  assert.equal(refused.auth.signedIn, false);
  assert.equal(refused.saved.value, null);
  const offline = rig({ saved: start, answers: [new Error('offline')] });
  await assert.rejects(offline.auth.getAccessToken(), { code: 'network' });
  assert.equal(offline.auth.signedIn, true);
  const down = rig({ saved: start, answers: [{ status: 502, body: {} }] });
  await assert.rejects(down.auth.getAccessToken(), { code: 'network' });
  assert.equal(down.auth.signedIn, true);
});

test('asking for a token while signed out fails plainly', async () => {
  await assert.rejects(rig().auth.getAccessToken(), { code: 'signedout' });
});

test('signing out tells SoundCloud and forgets the tokens even when it cannot be reached', async () => {
  const { auth, calls, saved } = rig({ saved: { accessToken: 'access', refreshToken: 'refresh', expiresAt: 9e15 }, answers: [{ status: 204, body: null }] });
  await auth.signOut();
  assert.equal(calls[0].url, 'https://api.soundcloud.com/disconnect');
  assert.equal(calls[0].init.method, 'POST');
  assert.equal(calls[0].init.headers.authorization, 'OAuth access');
  assert.equal(auth.signedIn, false);
  assert.equal(saved.value, null);
  const offline = rig({ saved: { accessToken: 'access', refreshToken: 'refresh', expiresAt: 9e15 } });
  await offline.auth.signOut();
  assert.equal(offline.auth.signedIn, false);
});

test('saved data that is not tokens is ignored', () => {
  assert.equal(rig({ saved: { accessToken: 5 } }).auth.signedIn, false);
  assert.equal(rig({ saved: 'nonsense' }).auth.signedIn, false);
});
