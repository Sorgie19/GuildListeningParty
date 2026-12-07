'use strict';

// Realm time, learned from the addon's PING messages (docs/BRIDGE.md,
// section 4). Pure.
//
// Every PING carries the addon's realm time at the moment its frame was
// written. d = local - stamp is a little too large each time (the file took
// a while to arrive), so the smallest d of the last ten minutes is the
// estimate, and realm now = local now - smallest d.

const WINDOW_MS = 10 * 60 * 1000;
const FAR_MS = 1000;
const FAR_IN_A_ROW = 5;

class RealmClock {
  constructor() {
    this.samples = []; // { d, at, calibrated }
    this.far = 0;
  }

  _best(now) {
    let best = null;
    let rough = null;
    for (const sample of this.samples) {
      if (now - sample.at > WINDOW_MS) {
        continue;
      }
      if (sample.calibrated) {
        best = best === null ? sample.d : Math.min(best, sample.d);
      } else {
        rough = rough === null ? sample.d : Math.min(rough, sample.d);
      }
    }
    if (best !== null) {
      return best;
    }
    if (rough !== null) {
      return rough;
    }
    // Nothing recent: the newest reading there is beats none at all.
    const newest = this.samples[this.samples.length - 1];
    return newest ? newest.d : null;
  }

  /**
   * Notes a PING. `stampMs` is the realm time it carries, `localMs` this
   * side's monotonic clock when the frame carrying it was first seen.
   */
  addPing({ stampMs, localMs, calibrated }) {
    const d = localMs - stampMs;
    const estimate = this._best(localMs);
    const haveCalibrated = this.samples.some((sample) => sample.calibrated);
    // Like is compared with like: a calibrated reading against calibrated
    // ones, a whole-second guess only against other guesses.
    if (calibrated === true ? haveCalibrated : !haveCalibrated) {
      if (estimate !== null && Math.abs(d - estimate) > FAR_MS) {
        this.far += 1;
      } else {
        this.far = 0;
      }
    } else if (calibrated === true) {
      this.far = 0; // the first calibrated reading replaces the guesses
    }
    if (this.far >= FAR_IN_A_ROW) {
      // The realm clock, or the addon's reading of it, jumped: start over.
      this.samples = [];
      this.far = 0;
    }
    this.samples.push({ d, at: localMs, calibrated: calibrated === true });
    // Keep the list short: drop what is too old, but never the newest one.
    while (this.samples.length > 1 && localMs - this.samples[0].at > WINDOW_MS) {
      this.samples.shift();
    }
    if (this.samples.length > 600) {
      this.samples.splice(0, this.samples.length - 600);
    }
  }

  get known() {
    return this.samples.length > 0;
  }

  /** True once a calibrated PING has been seen. */
  get calibrated() {
    return this.samples.some((sample) => sample.calibrated);
  }

  /** Realm time in milliseconds at local time `localMs`, or null when not known yet. */
  realmNow(localMs) {
    const d = this._best(localMs);
    return d === null ? null : localMs - d;
  }

  reset() {
    this.samples = [];
    this.far = 0;
  }
}

module.exports = { RealmClock, WINDOW_MS };
