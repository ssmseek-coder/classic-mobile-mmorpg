import test from 'node:test';
import assert from 'node:assert/strict';
import { mobGolgeIzinListesi, mobGolgeIzinli } from '../src/mob-izin.js';

test('boş veya bozuk izin listesi hiçbir karakteri yetkilendirmez', () => {
  for (const raw of ['', null, undefined, 'abc, -, 12x']) {
    const izinliler = mobGolgeIzinListesi(raw);
    assert.equal(izinliler.size, 0);
    assert.equal(mobGolgeIzinli('123', izinliler), false);
  }
});

test('izin listesindeki sayısal karakter kimliklerini boşluklardan arındırır', () => {
  const izinliler = mobGolgeIzinListesi(' 123,456, 789 ,abc');
  assert.deepEqual([...izinliler], ['123', '456', '789']);
  assert.equal(mobGolgeIzinli(123, izinliler), true);
  assert.equal(mobGolgeIzinli('456', izinliler), true);
  assert.equal(mobGolgeIzinli('000123', izinliler), false);
  assert.equal(mobGolgeIzinli('abc', izinliler), false);
});

test('Set olmayan izin girdisi kabul edilmez', () => {
  assert.equal(mobGolgeIzinli('123', ['123']), false);
});
