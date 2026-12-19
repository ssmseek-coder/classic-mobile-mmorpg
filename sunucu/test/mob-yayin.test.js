import test from 'node:test';
import assert from 'node:assert/strict';
import { mobSnapshotUret, MOB_GORUS_MESAFESI } from '../src/mob-yayin.js';

const sampleMob = (id, x, z, extra = {}) => ({
  id, x, z, dead_until: null,
  sim: { x, z, yaw: 1.25, moving: true, aggro: false, returning: false },
  ...extra,
});

test('yalnız görüş alanındaki mobları, sabit formatta döndürür', () => {
  const map = new Map([
    [1, sampleMob(1, 10, 10)],
    [2, sampleMob(2, MOB_GORUS_MESAFESI + 5, 0)],
  ]);
  const packet = mobSnapshotUret(map, { id: 'p1', x: 0, z: 0 }, { zone: 'moradon', seq: 7, now: 1000, epoch: 9 });
  assert.equal(packet.t, 'mb');
  assert.equal(packet.q, 7);
  assert.equal(packet.epoch, 9);
  assert.equal(packet.l.length, 1);
  assert.deepEqual(packet.l[0], [1, 10, 10, 1.25, 1, 0, 0, 0]);
});

test('ölü mob bayrağını gönderir; DB kaydını değiştirmez', () => {
  const deadUntil = new Date(5000).toISOString();
  const mob = sampleMob(4, 3, 4, { dead_until: deadUntil, hp: 0 });
  const before = { x: mob.x, z: mob.z, hp: mob.hp, dead_until: mob.dead_until };
  const packet = mobSnapshotUret(new Map([[4, mob]]), { x: 0, z: 0 }, { now: 1000 });
  assert.equal(packet.l[0][7], 1);
  assert.deepEqual({ x: mob.x, z: mob.z, hp: mob.hp, dead_until: mob.dead_until }, before);
});

test('geçersiz oyuncu konumu paket üretmez', () => {
  assert.equal(mobSnapshotUret(new Map(), { x: NaN, z: 0 }), null);
});

test('boş görüş alanı boş snapshot olarak iletilebilir', () => {
  const packet = mobSnapshotUret(new Map([[1, sampleMob(1, 1000, 1000)]]), { x: 0, z: 0 }, { seq: 1 });
  assert.deepEqual(packet.l, []);
});
