'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { RealmClock, WINDOW_MS } = require('../src/main/clock');

const REALM = 1796000000000;

test('nothing is known before the first PING', () => {
  const clock = new RealmClock();
  assert.equal(clock.known, false);
  assert.equal(clock.realmNow(5000), null);
});

test('the smallest d is the estimate: late arrivals do not push realm time back', () => {
  const clock = new RealmClock();
  // Local time 1000 is realm time REALM; each PING arrives a little late.
  clock.addPing({ stampMs: REALM, localMs: 1000 + 80, calibrated: true });
  clock.addPing({ stampMs: REALM + 10000, localMs: 11000 + 12, calibrated: true });
  clock.addPing({ stampMs: REALM + 20000, localMs: 21000 + 300, calibrated: true });
  assert.equal(clock.realmNow(30000), REALM + 29000 - 12);
  assert.equal(clock.known, true);
});

test('a whole-second PING is used only until a calibrated one has been seen', () => {
  const clock = new RealmClock();
  clock.addPing({ stampMs: REALM, localMs: 1000 + 700, calibrated: false });
  assert.equal(clock.calibrated, false);
  assert.equal(clock.realmNow(2000), REALM + 300);
  clock.addPing({ stampMs: REALM + 1000, localMs: 2000 + 20, calibrated: true });
  assert.equal(clock.calibrated, true);
  assert.equal(clock.realmNow(3000), REALM + 2000 - 20);
  // A later rough one, however small its d, does not replace it.
  clock.addPing({ stampMs: REALM + 5000, localMs: 5000, calibrated: false });
  assert.equal(clock.realmNow(6000), REALM + 5000 - 20);
});

test('readings older than ten minutes no longer count', () => {
  const clock = new RealmClock();
  clock.addPing({ stampMs: REALM, localMs: 1000 + 5, calibrated: true });
  clock.addPing({ stampMs: REALM + WINDOW_MS + 60000, localMs: 1000 + WINDOW_MS + 60000 + 40, calibrated: true });
  assert.equal(clock.realmNow(1000 + WINDOW_MS + 70000), REALM + WINDOW_MS + 70000 - 40);
});

test('five PINGs in a row more than a second off start the estimate over', () => {
  const clock = new RealmClock();
  clock.addPing({ stampMs: REALM, localMs: 1000 + 10, calibrated: true });
  // The realm clock (or the addon's reading of it) jumps back three seconds:
  // every stamp is 3000 smaller than before, so d is 3000 larger.
  for (let i = 1; i <= 4; i++) {
    clock.addPing({ stampMs: REALM + i * 10000 - 3000, localMs: 1000 + i * 10000 + 10, calibrated: true });
    assert.equal(clock.realmNow(1000 + i * 10000), REALM + i * 10000 - 10, `still the old estimate after ${i}`);
  }
  clock.addPing({ stampMs: REALM + 50000 - 3000, localMs: 51000 + 10, calibrated: true });
  assert.equal(clock.realmNow(51000), REALM + 50000 - 3000 - 10);
});

test('one stray reading does not start it over', () => {
  const clock = new RealmClock();
  clock.addPing({ stampMs: REALM, localMs: 1000 + 10, calibrated: true });
  for (let i = 1; i <= 4; i++) {
    clock.addPing({ stampMs: REALM + i * 1000 - 3000, localMs: 1000 + i * 1000 + 10, calibrated: true });
  }
  clock.addPing({ stampMs: REALM + 5000, localMs: 6000 + 10, calibrated: true }); // back in line
  for (let i = 6; i <= 9; i++) {
    clock.addPing({ stampMs: REALM + i * 1000 - 3000, localMs: 1000 + i * 1000 + 10, calibrated: true });
  }
  assert.equal(clock.realmNow(20000), REALM + 19000 - 10);
});

test('a realm clock that jumps forward is followed at once (its d is the smallest)', () => {
  const clock = new RealmClock();
  clock.addPing({ stampMs: REALM, localMs: 1000 + 10, calibrated: true });
  clock.addPing({ stampMs: REALM + 10000 + 2500, localMs: 11000 + 10, calibrated: true });
  assert.equal(clock.realmNow(11000), REALM + 12500 - 10);
});
