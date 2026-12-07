'use strict';

// POST /api/refresh: a refresh token, traded for new tokens.
module.exports = require('../lib/broker').createHandler('refresh');
