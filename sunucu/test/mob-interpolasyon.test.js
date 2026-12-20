import test from 'node:test';
import assert from 'node:assert/strict';
import { MobInterpolasyon, aciAra } from '../../web/js/mob-interpolasyon.mjs';

const packet = (q, x, yaw = 0, epoch = 1, zone = 'moradon') => ({
  t: 'mb', q, epoch, zone, at: q * 100,
  l: [[7, x, 0, yaw, 1, 0, 0, 0]],
});

test('iki snapshot arasındaki konumu doğrusal ara değerler', () => {
  const b = new MobInterpolasyon({ minDelayMs: 100, maxDelayMs: 100, baseDelayMs: 100 });
  b.push(packet(1, 0), 100);
  b.push(packet(2, 10), 200);
  const s = b.al(7, 250);
  assert.equal(s.x, 5);
  assert.equal(s.z, 0);
});

test('açı enterpolasyonu 180 derece çevresinden doğru geçer', () => {
  const orta = aciAra(3.1, -3.1, 0.5);
  assert.ok(Math.abs(Math.abs(orta) - Math.PI) < 0.05);
});

test('eski sıra numaralı snapshot reddedilir', () => {
  const b = new MobInterpolasyon();
  assert.equal(b.push(packet(3, 3), 100), true);
  assert.equal(b.push(packet(2, 2), 200), false);
  assert.equal(b.al(7, 200).x, 3);
  assert.equal(b.ozet().eskiPaket, 1);
});

test('sunucu epoch veya bölge değişince eski tampon temizlenir', () => {
  const b = new MobInterpolasyon();
  b.push(packet(1, 1, 0, 1, 'moradon'), 100);
  b.push(packet(1, 9, 0, 2, 'ronark'), 200);
  assert.equal(b.ozet().mob, 1);
  assert.equal(b.ozet().zone, 'ronark');
  assert.equal(b.al(7, 200).x, 9);
});

test('eski sample zaman aşımından sonra uygulanmaz', () => {
  const b = new MobInterpolasyon({ maxAgeMs: 200 });
  b.push(packet(1, 5), 100);
  assert.equal(b.al(7, 150).x, 5);
  assert.equal(b.al(7, 500), null);
});

test('Wi-Fi dalgalanmasında toplu gelen paketler sunucu zamanıyla düzgün ara değerlenir (sıçrama yok)', () => {
  const b = new MobInterpolasyon();
  // sunucu her 100 ms'de 1 m ilerletir; paketler 40 ms taban gecikme + ara sıra 250 ms takılmayla, takılmadan sonra topluca gelir
  const gelis = [];
  for (let q = 1; q <= 60; q++) { const at = 1000 + q * 100; const takil = q % 10 >= 7 ? (10 - (q % 10)) * 90 : 0; gelis.push([q, at, at + 40 + takil]); }
  gelis.sort((a, c) => a[2] - c[2]);
  let gi = 0, onceki = null, enBuyuk = 0;
  for (let now = 1500; now <= 6800; now += 16) {
    while (gi < gelis.length && gelis[gi][2] <= now) { const [q, at, r] = gelis[gi++]; b.push({ t: 'mb', q, epoch: 1, zone: 'z', at, l: [[7, q, 0, 0, 1, 0, 0, 0]] }, r); }
    const s = b.al(7, now); if (!s) continue;
    if (onceki != null && now > 2500) enBuyuk = Math.max(enBuyuk, Math.abs(s.x - onceki));
    onceki = s.x;
  }
  // 16 ms karede 1 m/100 ms hız = 0,16 m; sıçrama olursa kare başına çok daha büyük adım görülür
  assert.ok(enBuyuk < 0.3, `kare başına en büyük adım ${enBuyuk}`);
});
