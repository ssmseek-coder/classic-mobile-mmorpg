// Mip zinciri üretimini ana iş parçacığından alır (yükleme sırasında takılma olmasın).
import { joinDXT, buildMipChain, decodeDXT, kucultRGBA } from './dxt.js';
self.onmessage = (e) => {
  const { id, data, fmt, w, h, split, punch, cutoff, keep, tur, tavan } = e.data;
  if (tur === 'rgba') {   // (k167) DXT → RGBA çözme + küçültme (DXT desteklemeyen cihazlar: iPhone) ana iş parçacığı dışında
    const top = split ? joinDXT(new Uint8Array(data), fmt) : new Uint8Array(data);
    const kc = kucultRGBA(decodeDXT(top, fmt, w, h), w, h, tavan || (1 << 30));
    self.postMessage({ id, levels: kc }, [kc.rgba.buffer]); return;
  }
  const top = split ? joinDXT(new Uint8Array(data), fmt) : new Uint8Array(data);
  const lv = buildMipChain(top, fmt, w, h, { punch, cutoff });
  const out = lv.slice(0, keep || lv.length);
  self.postMessage({ id, levels: out }, out.map((l) => l.data.buffer).filter((b, i, a) => a.indexOf(b) === i));
};
