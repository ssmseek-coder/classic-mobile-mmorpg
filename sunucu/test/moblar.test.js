import test from 'node:test';
import assert from 'node:assert/strict';
import { MobOnbellek } from '../src/moblar.js';

test('mob önbelleği yenilenirken DB alanlarını günceller ve simülasyon referansını korur', async (t) => {
  const originalFetch = globalThis.fetch;
  const originalNow = Date.now;
  let now = 100000;
  let deadUntil = null;
  let hp = 100;
  Date.now = () => now;
  globalThis.fetch = async (input) => {
    const url = new URL(String(input));
    if (url.pathname.endsWith('/mob_instances')) {
      return { ok: true, json: async () => [{
        id: 1, sid: 200, spawner_id: 5, hp, dead_until: deadUntil, last_hit_at: null,
        x: 11, z: 12, zone: 'moradon',
        monsters: { sid: 200, damage: 10, atk: 10, search_range: 8 },
      }] };
    }
    if (url.pathname.endsWith('/spawners')) {
      return { ok: true, json: async () => [{ id: 5, x: 10, z: 10, radius: 12, regen_sec: 30, enabled: true }] };
    }
    throw new Error('Beklenmeyen Supabase yolu: ' + url.pathname);
  };
  t.after(() => { globalThis.fetch = originalFetch; Date.now = originalNow; });

  const cache = new MobOnbellek({ url: 'https://example.supabase.co', anon: 'anon' });
  assert.equal(await cache.yukle('moradon', 'user-token'), true);
  const oldMob = cache.bolgeler.get('moradon').mob.get(1);
  const sim = { x: 14, z: 15, aggro: true };
  oldMob.sim = sim;

  now += 31000;
  hp = 0;
  deadUntil = new Date(now + 10000).toISOString();
  assert.equal(cache.eskiMi('moradon'), true);
  assert.equal(await cache.yukle('moradon', 'user-token'), true);

  const updated = cache.bolgeler.get('moradon').mob.get(1);
  assert.equal(updated.hp, 0);
  assert.equal(updated.dead_until, deadUntil);
  assert.equal(updated.sim, sim);
  assert.equal(cache.eskiMi('moradon'), false);
});

test('Supabase yükleme hatasında yeniden deneme en az beş saniye aralıklıdır', async (t) => {
  const originalFetch = globalThis.fetch;
  const originalNow = Date.now;
  let now = 200000;
  let calls = 0;
  let ok = false;
  Date.now = () => now;
  globalThis.fetch = async () => {
    calls++;
    return { ok, json: async () => [] };
  };
  t.after(() => { globalThis.fetch = originalFetch; Date.now = originalNow; });

  const cache = new MobOnbellek({ url: 'https://example.supabase.co', anon: 'anon' });
  assert.equal(await cache.yukle('moradon', 'user-token'), false);
  const firstCalls = calls;
  assert.equal(await cache.yukle('moradon', 'user-token'), false);
  assert.equal(calls, firstCalls, 'bekleme süresi dolmadan yeni istek çıkmamalı');

  now += 5000;
  ok = true;
  assert.equal(await cache.yukle('moradon', 'user-token'), true);
});
