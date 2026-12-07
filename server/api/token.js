'use strict';

// POST /api/token: a code from SoundCloud's sign-in page, traded for tokens.
module.exports = require('../lib/broker').createHandler('token');
