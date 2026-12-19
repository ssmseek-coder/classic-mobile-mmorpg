import test from 'node:test';
import assert from 'node:assert/strict';
import { MobMotoru, gezinmeNoktasi } from '../src/mob-motoru.js';

const idleMob = () => ({
  id: 71, x: 10, z: 20, dead_until: null,
  home: { x: 10, z: 20, radius: 12 }, spawn: { x: 10, z: 20 },
  monsters: { sid: 100, damage: 0, atk: 0, speed1: 1, speed2: 3, search_range: 0 },
});

test('boşta dolaşma aynı kimlik ve ortak zamanda deterministiktir', () => {
  const mob = idleMob();
  assert.deepEqual(gezinmeNoktasi(mob, 1234.5), gezinmeNoktasi(mob, 1234.5));
});

test('pasif mob gölge motorunda aggro başlatmaz', () => {
  const motor = new MobMotoru();
  const mob = idleMob();
  const players = [{ id: '1', x: 10, z: 20, t: 100000 }];
  motor.adim('moradon', new Map([[mob.id, mob]]), players, 100000);
  motor.adim('moradon', new Map([[mob.id, mob]]), players, 104000);
  assert.equal(mob.sim.aggro, false);
});

test('saldırgan mob üç saniyelik tetikten sonra hedefe yönelir', () => {
  const motor = new MobMotoru();
  const mob = idleMob();
  mob.monsters = { sid: 200, damage: 10, atk: 10, speed1: 1, speed2: 3, search_range: 8, attack_range: 20 };
  mob.home.radius = 30;
  const players = [{ id: '1', x: 11, z: 20, t: 100000 }];
  motor.adim('moradon', new Map([[mob.id, mob]]), players, 100000);
  motor.adim('moradon', new Map([[mob.id, mob]]), players, 102000);
  assert.equal(mob.sim.aggro, false);
  motor.adim('moradon', new Map([[mob.id, mob]]), players, 103100);
  assert.equal(mob.sim.aggro, true);
  assert.equal(mob.sim.targetId, '1');
});

test('motor raporu sayıları döndürür ve DB alanlarını değiştirmez', () => {
  const motor = new MobMotoru();
  const mob = idleMob();
  const before = { x: mob.x, z: mob.z, hp: mob.hp };
  const players = [{ id: '1', x: 10, z: 20, t: 200000 }];
  const report = motor.adim('moradon', new Map([[mob.id, mob]]), players, 200000);
  assert.equal(report.mob, 1);
  assert.deepEqual({ x: mob.x, z: mob.z, hp: mob.hp }, before);
  assert.equal(motor.ozet().bolgeler.moradon.mob, 1);
});

test('simülasyon zaman adımı gerçek geçen süreyi izler ve gecikmede 250 ms ile sınırlar', () => {
  const motor = new MobMotoru();
  const mob = idleMob();
  mob.monsters = { sid: 200, damage: 10, atk: 10, speed1: 1, speed2: 3, search_range: 8, attack_range: 20 };
  mob.home.radius = 100;
  mob.sim = { x: 10, z: 20, yaw: 0, moving: true, aggro: true, returning: false, triggerAt: 0, aggroAt: 100000, targetId: '1' };
  const players = [{ id: '1', x: 50, z: 20, t: 101000 }];
  const map = new Map([[mob.id, mob]]);
  motor.adim('moradon', map, players, 100000);
  const before = mob.sim.x;
  motor.adim('moradon', map, players, 101000);
  const moved = mob.sim.x - before;
  const maxStep = (3.4 + Math.min(3, 3 * 0.3)) * 0.25;
  assert.ok(moved > 0.5, '1 sn geçen zaman sabit 100 ms gibi hesaplanmamalı');
  assert.ok(moved <= maxStep + 1e-6, 'uzun gecikme büyük sıçramaya dönüşmemeli');
});


test('70 metre dışındaki boşta moblar gereksiz yere simüle edilmez', () => {
  const motor = new MobMotoru();
  const mob = idleMob();
  const players = [{ id: '1', x: 100, z: 100, t: 200000 }];
  const report = motor.adim('moradon', new Map([[mob.id, mob]]), players, 200000);
  assert.equal(report.mob, 0);
  assert.equal(mob.sim, undefined);
});

test('70 metre dışındaki takip hâlindeki mobun aggro simülasyonu sürer', () => {
  const motor = new MobMotoru();
  const mob = idleMob();
  mob.home.radius = 200;
  mob.monsters = { sid: 200, damage: 10, atk: 10, speed1: 1, speed2: 3, search_range: 8, attack_range: 20 };
  mob.sim = { x: 10, z: 20, yaw: 0, moving: false, aggro: true, returning: false, triggerAt: 0, aggroAt: 200000, targetId: '1' };
  const players = [{ id: '1', x: 200, z: 20, t: 200000 }];
  const report = motor.adim('moradon', new Map([[mob.id, mob]]), players, 200000);
  assert.equal(report.mob, 1);
  assert.equal(mob.sim.aggro, true);
  assert.ok(mob.sim.x > 10);
});


test('uzaktaki ölü mobun simülasyon konumu doğma noktasına alınır', () => {
  const motor = new MobMotoru();
  const mob = idleMob();
  mob.spawn = { x: 10, z: 20 };
  mob.dead_until = new Date(210000).toISOString();
  mob.sim = { x: 44, z: 55, yaw: 1, moving: true, aggro: false, returning: false };
  const players = [{ id: '1', x: 200, z: 200, t: 200000 }];
  const report = motor.adim('moradon', new Map([[mob.id, mob]]), players, 200000);
  assert.equal(report.mob, 1);
  assert.equal(mob.sim.x, 10);
  assert.equal(mob.sim.z, 20);
  assert.equal(mob.sim.moving, false);
});


test('pasif mob saldırgan olmasa da ortak gezinme yolunu kullanır', () => {
  const mob = idleMob();
  mob.home.radius = 20;
  const p = gezinmeNoktasi(mob, 1234.5);
  assert.ok(Number.isFinite(p.x) && Number.isFinite(p.z));
  assert.ok(p.moving || Math.hypot(p.x - mob.spawn.x, p.z - mob.spawn.z) > 0.01);
});

test('VDS motoru menzile giren mob için 1.5 saniyede bir saldırı üretir', () => {
  const motor = new MobMotoru();
  const mob = idleMob();
  mob.monsters = { sid: 200, damage: 10, atk: 10, speed1: 1, speed2: 3, search_range: 8, attack_range: 20 };
  mob.home.radius = 80;
  mob.sim = { x: 10, z: 20, yaw: 0, moving: false, aggro: true, returning: false, triggerAt: 0, aggroAt: 100000, targetId: '1' };
  const players = [{ id: '1', x: 11, z: 20, t: 100000 }];
  const first = motor.adim('moradon', new Map([[mob.id, mob]]), players, 100000);
  const second = motor.adim('moradon', new Map([[mob.id, mob]]), players, 100100);
  assert.equal(first.ataklar.length, 1);
  assert.equal(first.ataklar[0].char, '1');
  assert.equal(second.ataklar.length, 0);
});

test('oyuncu pasif mobu hedeflese bile mob saldırısı üretilmez', () => {
  const motor = new MobMotoru();
  const mob = idleMob();
  const map = new Map([[mob.id, mob]]);
  assert.equal(motor.hedefle('moradon', map, mob.id, '1', 100000), false);
  const report = motor.adim('moradon', map, [{ id: '1', x: 10, z: 20, t: 100000 }], 100000);
  assert.equal(report.ataklar.length, 0);
});
