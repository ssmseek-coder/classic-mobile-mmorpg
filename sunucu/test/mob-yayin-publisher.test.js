import test from 'node:test';
import assert from 'node:assert/strict';
import { mobSnapshotYayin } from '../src/mob-yayin.js';

const mobMap = new Map([[1, {
  id: 1, x: 5, z: 5, dead_until: null,
  sim: { x: 5, z: 5, yaw: 0, moving: true, aggro: false, returning: false },
}]]);
const socket = (overrides = {}) => ({
  readyState: 1, bufferedAmount: 0,
  sent: [],
  send(raw) { this.sent.push(JSON.parse(raw)); },
  ...overrides,
});
const player = (id, ws, overrides = {}) => ({
  id, zone: 'moradon', mobws: true, x: 0, z: 0, t: 1000, ws, ...overrides,
});

test('yalnız aynı bölgedeki açıkça izin vermiş istemci snapshot alır', () => {
  const ok = socket(), noOptIn = player('2', socket(), { mobws: false });
  const otherZone = player('3', socket(), { zone: 'ronark' });
  const result = mobSnapshotYayin({
    mobMap, players: [player('1', ok), noOptIn, otherZone],
    zone: 'moradon', seq: 9, now: 1000, epoch: 2,
  });
  assert.deepEqual(result, { paket: 1, mobKaydi: 1, atlanan: 0 });
  assert.equal(ok.sent.length, 1);
  assert.equal(ok.sent[0].q, 9);
  assert.equal(noOptIn.ws.sent.length, 0);
  assert.equal(otherZone.ws.sent.length, 0);
});

test('yavaş veya kapalı bağlantıya paket göndermez', () => {
  const slow = socket({ bufferedAmount: 200000 });
  const closed = socket({ readyState: 3 });
  const stale = player('3', socket(), { t: -10000 });
  const result = mobSnapshotYayin({
    mobMap,
    players: [player('1', slow), player('2', closed), stale],
    zone: 'moradon', seq: 10, now: 2000, epoch: 2,
  });
  assert.deepEqual(result, { paket: 0, mobKaydi: 0, atlanan: 3 });
  assert.equal(slow.sent.length, 0);
  assert.equal(closed.sent.length, 0);
});

test('socket send hatası diğer istemcileri durdurmaz', () => {
  const broken = socket({ send() { throw new Error('socket closed'); } });
  const healthy = socket();
  const result = mobSnapshotYayin({
    mobMap,
    players: [player('1', broken), player('2', healthy)],
    zone: 'moradon', seq: 11, now: 1000, epoch: 2,
  });
  assert.deepEqual(result, { paket: 1, mobKaydi: 1, atlanan: 1 });
  assert.equal(healthy.sent.length, 1);
});
