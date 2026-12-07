'use strict';

// One end of a link: sessions and reliable delivery (docs/BRIDGE.md,
// section 3). Pure: it is told about frames read from the peer's lane and
// says what its own frame should be; who reads and writes the file is the
// caller's business.

const { encodeFrame, nextSeq } = require('./frame');

const MAX_MESSAGE_BYTES = 4096;
const STALL_MS = 5000;

class Endpoint {
  /**
   * options:
   *   sendLane, recvLane  frame.UP / frame.DOWN
   *   now                 () => monotonic milliseconds
   *   random              () => [0, 1), for session numbers
   *   avoidSids           session numbers never to pick (see the app's start-up rule)
   *   hello               () => Buffer, this side's HELLO; sent first in every session
   *   sid                 a fixed first session number (tests)
   */
  constructor(options) {
    this.sendLane = options.sendLane;
    this.recvLane = options.recvLane;
    this.now = options.now || (() => Date.now());
    this.random = options.random || Math.random;
    this.avoid = new Set(options.avoidSids || []);
    this.hello = options.hello || null;

    this.sid = options.sid || this._pickSid(0);
    this.peerSid = 0;
    this.sendSeq = 0;
    this.recvSeq = 0;
    this.queue = []; // { bytes | () => bytes, key, hello }
    this.inflight = null; // { item, fragments, index }: a message not fully acknowledged
    this.published = null; // { payload, first, last }: the fragment in our frame
    this.assembly = null; // { parts, size, overflow }
    this.addressed = false; // the peer has named this session since the last start
    this.peerAck = null;
    this.fragmentSince = null;
    this.lastPeerChangeAt = null;
    this.lastRotateAt = null;
    this.stats = { sent: 0, received: 0, restarts: 0, rotations: 0, dropped: 0 };
    this._queueHello();
  }

  _pickSid(previous) {
    for (let tries = 0; tries < 1000; tries++) {
      const candidate = 1 + Math.floor(this.random() * 255);
      if (candidate >= 1 && candidate <= 255 && candidate !== previous && !this.avoid.has(candidate)) {
        return candidate;
      }
    }
    // Nearly everything is excluded: take the first number that is allowed.
    for (let candidate = 1; candidate <= 255; candidate++) {
      if (candidate !== previous && !this.avoid.has(candidate)) {
        return candidate;
      }
    }
    return previous === 1 ? 2 : 1;
  }

  /** Forbids a session number from now on; a new one is picked when it is ours and nothing was said yet. */
  avoidSid(number) {
    this.avoid.add(number);
    if (this.sid === number && this.peerSid === 0 && this.sendSeq === 0) {
      this.sid = this._pickSid(number);
    }
  }

  _queueHello() {
    this.queue = this.queue.filter((item) => !item.hello);
    if (this.hello) {
      this.queue.unshift({ bytes: this.hello, key: null, hello: true });
    }
  }

  /** Back to the beginning of a session: nothing sent, nothing taken. */
  _startOver() {
    this.sendSeq = 0;
    this.recvSeq = 0;
    this.assembly = null;
    this.published = null;
    this.addressed = false;
    this.peerAck = null;
    this.fragmentSince = null;
    const flying = this.inflight;
    this.inflight = null;
    if (flying && !flying.item.hello) {
      this.queue.unshift(flying.item);
    }
    this._queueHello();
  }

  /** True when the fragment in our frame (if any) has reached the peer. */
  _arrived() {
    return this.addressed && (this.sendSeq === 0 || this.peerAck === this.sendSeq);
  }

  /** Puts the next fragment in our frame when the last one has arrived and there is one. */
  _pump() {
    if (this.peerSid === 0 || !this._arrived()) {
      return false;
    }
    if (this.inflight && this.sendSeq !== 0 && this.inflight.index >= this.inflight.fragments.length - 1) {
      this.inflight = null; // its last fragment was acknowledged: delivered
    }
    if (this.inflight) {
      this.inflight.index += 1;
    } else {
      const item = this.queue.shift();
      if (!item) {
        return false;
      }
      const bytes = Buffer.from(typeof item.bytes === 'function' ? item.bytes() : item.bytes);
      const fragments = [];
      for (let at = 0; at < bytes.length || at === 0; at += this.sendLane.capacity) {
        fragments.push(bytes.subarray(at, at + this.sendLane.capacity));
        if (bytes.length === 0) {
          break;
        }
      }
      this.inflight = { item, fragments, index: 0 };
    }
    const { fragments, index } = this.inflight;
    this.published = { payload: fragments[index], first: index === 0, last: index === fragments.length - 1 };
    this.sendSeq = nextSeq(this.sendSeq);
    this.fragmentSince = this.now();
    this.stats.sent += 1;
    return true;
  }

  /**
   * Queues a message. With `key`, a message of the same key that is still
   * waiting (not started) is replaced by this one. `bytes` may be a function
   * that returns the bytes when the message is first put in a frame.
   */
  send(bytes, options = {}) {
    if (typeof bytes !== 'function' && Buffer.from(bytes).length > MAX_MESSAGE_BYTES) {
      throw new RangeError('a message is at most 4096 bytes');
    }
    const key = options.key || null;
    const waiting = key ? this.queue.find((item) => item.key === key) : null;
    if (waiting) {
      waiting.bytes = bytes;
    } else {
      this.queue.push({ bytes, key, hello: false });
    }
    this._pump();
  }

  _take(frame) {
    const delivered = [];
    this.recvSeq = frame.seq;
    this.stats.received += 1;
    if (frame.first) {
      this.assembly = { parts: [], size: 0, overflow: false };
    }
    const assembly = this.assembly;
    if (!assembly) {
      this.stats.dropped += 1; // not first, and no message started
      return delivered;
    }
    assembly.size += frame.payload.length;
    if (assembly.size > MAX_MESSAGE_BYTES) {
      assembly.overflow = true;
      assembly.parts = [];
    } else {
      assembly.parts.push(frame.payload);
    }
    if (frame.last) {
      this.assembly = null;
      if (assembly.overflow) {
        this.stats.dropped += 1;
      } else {
        delivered.push(Buffer.concat(assembly.parts));
      }
    }
    return delivered;
  }

  /**
   * Handles a valid frame read from the peer's lane. `changed` says whether
   * its bytes differ from the frame read before. Returns
   * { messages: Buffer[], restarted: boolean }.
   */
  receive(frame, changed = true) {
    const result = { messages: [], restarted: false };
    if (changed) {
      this.lastPeerChangeAt = this.now();
    }
    if (frame.closing) {
      return result; // the caller deals with a peer that is leaving
    }
    if (frame.sid !== this.peerSid) {
      this.peerSid = frame.sid;
      this._startOver();
      this.stats.restarts += 1;
      result.restarted = true;
    }
    if (frame.toSid !== this.sid) {
      return result; // the peer does not know this session yet
    }
    this.addressed = true;
    this.peerAck = frame.ack;
    if (
      this.inflight &&
      this.sendSeq !== 0 &&
      this.peerAck === this.sendSeq &&
      this.inflight.index >= this.inflight.fragments.length - 1
    ) {
      this.inflight = null;
    }
    if (frame.seq !== 0 && frame.seq === nextSeq(this.recvSeq)) {
      result.messages = this._take(frame);
    }
    this._pump();
    return result;
  }

  /**
   * Stalled: our fragment has gone unacknowledged for five seconds although
   * the peer's frame changed within them. Start a new session. Returns true
   * when it did.
   */
  tick() {
    const now = this.now();
    if (this.sendSeq === 0 || this.fragmentSince === null || this._arrived()) {
      return false;
    }
    if (now - this.fragmentSince < STALL_MS) {
      return false;
    }
    // The peer has to have written after our fragment went out, and lately:
    // one whose frame does not change is gone, not confused.
    if (
      this.lastPeerChangeAt === null ||
      this.lastPeerChangeAt <= this.fragmentSince ||
      now - this.lastPeerChangeAt > STALL_MS
    ) {
      return false;
    }
    if (this.lastRotateAt !== null && now - this.lastRotateAt < STALL_MS) {
      return false;
    }
    this.lastRotateAt = now;
    this.sid = this._pickSid(this.sid);
    this._startOver();
    this.stats.rotations += 1;
    return true;
  }

  /** True while something of ours has not reached the peer. */
  get busy() {
    return this.queue.length > 0 || this.inflight !== null;
  }

  /** Our frame as it should stand in the file right now. */
  frame() {
    const fragment = this.sendSeq !== 0 ? this.published : null;
    return encodeFrame(this.sendLane, {
      sid: this.sid,
      toSid: this.peerSid,
      seq: this.sendSeq,
      ack: this.recvSeq,
      first: fragment ? fragment.first : false,
      last: fragment ? fragment.last : false,
      payload: fragment ? fragment.payload : [],
    });
  }
}

module.exports = { Endpoint, MAX_MESSAGE_BYTES, STALL_MS };
