import test from 'node:test';
import assert from 'node:assert/strict';
import { MobKarsilastirma } from '../../web/js/mob-karsilastir.mjs';

const local = (x, z, yaw = 0, extra = {}) => ({
  pos: { x, z }, yaw, aggro: false, returning: false, dead: false, ...extra,
});
const packet = (rows, q = 1, zone = 'moradon', epoch = 1) => ({
  t: 'mb', q, zone, epoch, at: q * 100, l: rows,
});

test('VDS ve istemci mob konum farkı ile açı farkını hesaplar', () => {
  const c = new MobKarsilastirma();
  const mobs = new Map([[7, local(13, 24, Math.PI - 0.1)]]);
  const result = c.ekle(packet([[7, 10, 20, -Math.PI + 0.1, 1, 0, 0, 0]]), mobs, 500);
  assert.equal(result.eslesen, 1);
  assert.equal(result.ortHataM, 5);
  assert.ok(result.ortYawHataDerece < 12);
  assert.equal(result.durumFarki, 0);
});

test('yerel karşılığı olmayan VDS mob kaydını eksik sayar', () => {
  const c = new MobKarsilastirma();
  const result = c.ekle(packet([[88, 1, 2, 0, 0, 0, 0, 0]]), new Map(), 500);
  assert.equal(result.eksik, 1);
  assert.equal(result.ornek, 0);
  assert.equal(result.ortHataM, null);
});

test('aggro, eve dönüş veya ölüm durumu ayrışmasını sayar', () => {
  const c = new MobKarsilastirma();
  const mobs = new Map([[7, local(1, 2, 0, { aggro: true })]]);
  const result = c.ekle(packet([[7, 1, 2, 0, 1, 0, 1, 0]]), mobs, 500);
  assert.equal(result.durumFarki, 1);
});

test('ölçüm penceresi ve örnek üst sınırı bellek büyümesini sınırlar', () => {
  const c = new MobKarsilastirma({ windowMs: 1000, maxSamples: 20 });
  const mobs = new Map([[7, local(1, 2)]]);
  for (let i = 1; i <= 30; i++) c.ekle(packet([[7, 1, 2, 0, 0, 0, 0, 0]], i), mobs, i * 100);
  assert.equal(c.ozet().ornek, 11);
  c.ekle(packet([[7, 1, 2, 0, 0, 0, 0, 0]], 31), mobs, 3100);
  assert.equal(c.ozet().ornek, 11);
});

test('bölge veya sunucu epoch değişince eski örnekleri temizler', () => {
  const c = new MobKarsilastirma();
  const mobs = new Map([[7, local(1, 2)]]);
  c.ekle(packet([[7, 1, 2, 0, 0, 0, 0, 0]], 1, 'moradon', 1), mobs, 100);
  const next = c.ekle(packet([[7, 3, 4, 0, 0, 0, 0, 0]], 1, 'ronark', 2), new Map([[7, local(3, 4)]]), 200);
  assert.equal(next.bolge, 'ronark');
  assert.equal(next.epoch, 2);
  assert.equal(next.ornek, 1);
  assert.equal(next.ortHataM, 0);
});
