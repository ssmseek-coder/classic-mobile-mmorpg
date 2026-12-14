// Haritanın kendi nesnelerinden örs ve ulus kapısı yerlerini bulur (yerleşimi elle girilmemiş haritalar: 1299 dünyasının eski Moradon'u).
// Örs: obj_co_itemup dokulu nesne · Kapılar: bindpoint dokulu nesneler, doku önekine göre El Morad (el) / Karus (ka).
const merkez = (l) => ({ x: l.reduce((a, p) => a + p.x, 0) / l.length, y: l.reduce((a, p) => a + p.y, 0) / l.length, z: l.reduce((a, p) => a + p.z, 0) / l.length });
// en kalabalık küme (R m içindekiler) — aynı dokunun uzaktaki başka bir kopyası merkezi kaydırmasın
function kume(l, R = 14) {
  let en = [];
  for (const p of l) { const k = l.filter((q) => Math.hypot(q.x - p.x, q.z - p.z) <= R); if (k.length > en.length) en = k; }
  return en.length ? merkez(en) : null;
}
export function haritaNoktalari(objs) {
  const f = objs?.userData?.noktalar; if (!f) return null;
  const ors = kume(f(/^obj_co_itemup/i), 6);
  const kapi = f(/bindpoint/i);   // eski Moradon: kapılar el_bindpoint01 / ka_bindpoint01 (el_transgate haritanın köşesindeki süs)
  const el = kume(kapi.filter((p) => /^(obj_)?el[_-]/i.test(p.ad))), ka = kume(kapi.filter((p) => /^(obj_)?ka[_-]/i.test(p.ad)));
  return { ors, kapilar: [el && { ulus: 2, ...el }, ka && { ulus: 1, ...ka }].filter(Boolean) };
}
