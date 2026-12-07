'use strict';

// Runs the sign-in server on this computer, for testing: the same two
// routes as the deployed one, at http://127.0.0.1:8787. Nothing outside this
// computer can reach it.
//
// The SoundCloud app's ID and secret come from the environment, or from a
// file `.env.local` beside this one (never committed), with two lines:
//
//   SOUNDCLOUD_CLIENT_ID=...
//   SOUNDCLOUD_CLIENT_SECRET=...
//
// Then put "brokerUrl": "http://127.0.0.1:8787" in companion/config.json.

const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { createHandler } = require('./lib/broker');

const PORT = Number(process.env.PORT) || 8787;

function readEnvFile(file) {
  const values = {};
  if (!fs.existsSync(file)) {
    return values;
  }
  for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
    const match = /^\s*([A-Z_]+)\s*=\s*(.*?)\s*$/.exec(line);
    if (match) {
      values[match[1]] = match[2].replace(/^["']|["']$/g, '');
    }
  }
  return values;
}

const env = { ...readEnvFile(path.join(__dirname, '.env.local')), ...process.env };
if (!env.SOUNDCLOUD_CLIENT_ID || !env.SOUNDCLOUD_CLIENT_SECRET) {
  console.error('Set SOUNDCLOUD_CLIENT_ID and SOUNDCLOUD_CLIENT_SECRET in server/.env.local first (see server/README.md).');
  process.exit(1);
}

const routes = {
  '/api/token': createHandler('token', { env }),
  '/api/refresh': createHandler('refresh', { env }),
};

http
  .createServer((req, res) => {
    const handler = routes[new URL(req.url, 'http://localhost').pathname];
    if (!handler) {
      res.statusCode = 404;
      res.end();
      return;
    }
    handler(req, res).catch(() => {
      res.statusCode = 500;
      res.end();
    });
  })
  .listen(PORT, '127.0.0.1', () => {
    console.log(`Sign-in server for testing: http://127.0.0.1:${PORT}`);
  });
