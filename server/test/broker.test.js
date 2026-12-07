'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { Readable } = require('node:stream');
const { createHandler, TOKEN_URL, REDIRECT_URI } = require('../lib/broker');

const ENV = { SOUNDCLOUD_CLIENT_ID: 'id-1', SOUNDCLOUD_CLIENT_SECRET: 'secret-1' };

/** A request: a readable body, or one the platform already parsed. */
function request(method, body, parsed) {
  const req = Readable.from(body === undefined ? [] : [Buffer.from(typeof body === 'string' ? body : JSON.stringify(body))]);
  req.method = method;
  if (parsed !== undefined) {
    req.body = parsed;
  }
  return req;
}

function response() {
  const res = { statusCode: 0, headers: {}, body: null };
  res.setHeader = (name, value) => {
    res.headers[name.toLowerCase()] = value;
  };
  res.end = (text) => {
    res.body = text ? JSON.parse(text) : null;
  };
  return res;
}

function upstream(status, body) {
  const calls = [];
  const fetch = async (url, options) => {
    calls.push({ url, options, form: new URLSearchParams(options.body) });
    return { status, ok: status >= 200 && status < 300, json: async () => body };
  };
  return { fetch, calls };
}

test('trades a code for tokens, adding the secret, and passes back only the tokens', async () => {
  const soundcloud = upstream(200, { access_token: 'a1', refresh_token: 'r1', expires_in: 3599, scope: '', extra: 'x' });
  const handler = createHandler('token', { env: ENV, fetch: soundcloud.fetch });
  const res = response();
  await handler(request('POST', { code: 'c1', code_verifier: 'v1', redirect_uri: REDIRECT_URI }), res);
  assert.equal(res.statusCode, 200);
  assert.deepEqual(res.body, { access_token: 'a1', refresh_token: 'r1', expires_in: 3599, scope: '' });
  assert.equal(res.headers['cache-control'], 'no-store');
  assert.equal(soundcloud.calls[0].url, TOKEN_URL);
  assert.equal(soundcloud.calls[0].options.method, 'POST');
  const form = Object.fromEntries(soundcloud.calls[0].form);
  assert.deepEqual(form, {
    client_id: 'id-1',
    client_secret: 'secret-1',
    grant_type: 'authorization_code',
    code: 'c1',
    code_verifier: 'v1',
    redirect_uri: REDIRECT_URI,
  });
});

test('refreshes, from a body the platform already parsed', async () => {
  const soundcloud = upstream(200, { access_token: 'a2', refresh_token: 'r2', expires_in: 3599 });
  const handler = createHandler('refresh', { env: ENV, fetch: soundcloud.fetch });
  const res = response();
  await handler(request('POST', undefined, { refresh_token: 'r1' }), res);
  assert.equal(res.statusCode, 200);
  assert.equal(res.body.access_token, 'a2');
  const form = Object.fromEntries(soundcloud.calls[0].form);
  assert.equal(form.grant_type, 'refresh_token');
  assert.equal(form.refresh_token, 'r1');
  assert.equal(form.client_secret, 'secret-1');
});

test('refuses everything that is not a proper request, without asking SoundCloud', async () => {
  const soundcloud = upstream(200, { access_token: 'never' });
  const token = createHandler('token', { env: ENV, fetch: soundcloud.fetch });
  const refresh = createHandler('refresh', { env: ENV, fetch: soundcloud.fetch });
  const cases = [
    [token, request('GET'), 405],
    [token, request('POST', 'not json'), 400],
    [token, request('POST', '[1,2]'), 400],
    [token, request('POST', { code: 'c', code_verifier: 'v' }), 400],
    [token, request('POST', { code: 'c', code_verifier: 'v', redirect_uri: 'https://evil.example/cb' }), 400],
    [token, request('POST', { code: '', code_verifier: 'v', redirect_uri: REDIRECT_URI }), 400],
    [token, request('POST', { code: 'c'.repeat(5000), code_verifier: 'v', redirect_uri: REDIRECT_URI }), 400],
    [token, request('POST', 'x'.repeat(9000)), 400],
    [refresh, request('POST', {}), 400],
    [refresh, request('POST', { refresh_token: 42 }), 400],
  ];
  for (const [handler, req, status] of cases) {
    const res = response();
    await handler(req, res);
    assert.equal(res.statusCode, status);
  }
  assert.equal(soundcloud.calls.length, 0);
});

test('says when SoundCloud refused, could not be reached, or it is not set up', async () => {
  const refused = createHandler('refresh', { env: ENV, fetch: upstream(401, { error: 'invalid_grant' }).fetch });
  let res = response();
  await refused(request('POST', { refresh_token: 'used' }), res);
  assert.deepEqual([res.statusCode, res.body], [400, { error: 'refused' }]);

  const down = createHandler('refresh', {
    env: ENV,
    fetch: async () => {
      throw new Error('offline');
    },
  });
  res = response();
  await down(request('POST', { refresh_token: 'r' }), res);
  assert.equal(res.statusCode, 502);

  const broken = createHandler('refresh', { env: ENV, fetch: upstream(500, null).fetch });
  res = response();
  await broken(request('POST', { refresh_token: 'r' }), res);
  assert.equal(res.statusCode, 502);

  const unset = createHandler('token', { env: {}, fetch: upstream(200, {}).fetch });
  res = response();
  await unset(request('POST', { code: 'c', code_verifier: 'v', redirect_uri: REDIRECT_URI }), res);
  assert.deepEqual([res.statusCode, res.body], [500, { error: 'not_configured' }]);
});

test('never puts the secret in what it answers', async () => {
  const handler = createHandler('token', { env: ENV, fetch: upstream(200, { access_token: 'a', client_secret: 'secret-1' }).fetch });
  const res = response();
  await handler(request('POST', { code: 'c', code_verifier: 'v', redirect_uri: REDIRECT_URI }), res);
  assert.ok(!JSON.stringify(res.body).includes('secret-1'));
});
