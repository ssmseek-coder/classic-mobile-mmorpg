// (k266) Görev penceresi: "Active" (alınmış görevler, ilerleme çubuğu, ödül, takip / bırak) ve "Quest Board"
// (seviyene ve ulusuna göre tüm görevler; NPC'ye gitmeden buradan alınır). Her av görevi 20 mob; ödül otomatik çantaya gelir.
// Saf çizici: veriyi ve eylemleri gorev.js verir (ön izleme sayfası da aynı modülü sahte veriyle kullanır).
const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const fmt = (n) => Number(n || 0).toLocaleString('en-US');
const ULUS = ['', 'Karus', 'El Morad'];
const ARALIK = 10;   // pano: 10'ar seviyelik sayfalar

/**
 * @param {object} o
 *  o.liste()         → tüm görevler (gorevler.json kayıtları)
 *  o.durum(id)       → { durum: 0|1|2, sayac: [] } | null
 *  o.seviye()        → oyuncu seviyesi;  o.ulus → 1/2
 *  o.odul(q)         → { exp, noah, esya: [[num, adet]] }
 *  o.ikon(num, px)   → eşya ikonu html ('' olabilir)
 *  o.esyaSay(num)    → çantadaki adet
 *  o.takipte(id)     → Quest tips'te gösteriliyor mu
 *  o.al(q) / o.birak(q) / o.takipDegis(q) / o.ayrinti(q) → eylemler (Promise olabilir)
 */
export function gorevPano(o) {
  let el = null, sekme = 'aktif', aralik = null, ara = '';
  const benimMi = (q) => !q.ulus || q.ulus === o.ulus;
  const tekrar = (q) => /repeat|daily|tekrar/i.test(q.ad || '');
  const tamam = (q, s) => !!s && q.gruplar.every((g, i) => (s.sayac?.[i] || 0) >= g.n) && (q.ister?.esya || []).every(([n, c]) => o.esyaSay(n) >= c);

  function kur() {
    if (el?.isConnected) return el;
    el = document.createElement('div'); el.className = 'ko-gp'; el.hidden = true;
    el.innerHTML = `<div class="gp-bas"><span class="gp-baslik">Quests</span><button class="gp-x" title="Close">✕</button></div>
      <div class="gp-sekmeler"><button data-s="aktif"></button><button data-s="pano">Quest Board</button></div>
      <div class="gp-filtre"><button class="gp-ok" data-y="-1" title="Lower levels">◀</button><span class="gp-aralik"></span><button class="gp-ok" data-y="1" title="Higher levels">▶</button>
        <input class="gp-ara" type="search" placeholder="Search quest or monster" enterkeyhint="search"></div>
      <div class="gp-liste"></div>`;
    for (const t of ['pointerdown', 'wheel', 'touchstart']) el.addEventListener(t, (e) => e.stopPropagation(), { passive: true });
    el.querySelector('.gp-x').onclick = () => kapat();
    el.querySelectorAll('.gp-sekmeler button').forEach((b) => (b.onclick = () => { sekme = b.dataset.s; ciz(); }));
    el.querySelectorAll('.gp-ok').forEach((b) => (b.onclick = () => { aralik = Math.max(0, Math.min(8, aralikNe() + Number(b.dataset.y))); ciz(); }));
    const gi = el.querySelector('.gp-ara');
    gi.addEventListener('input', () => { ara = gi.value.trim().toLowerCase(); ciz(); });
    gi.addEventListener('keydown', (e) => e.stopPropagation());
    el.addEventListener('click', async (e) => {
      const b = e.target.closest('[data-e]'); if (!b || b.disabled) return;
      const q = o.liste().find((x) => String(x.id) === b.dataset.q); if (!q) return;
      e.stopPropagation(); b.disabled = true;
      try { await o[b.dataset.e]?.(q, Number(b.dataset.i)); } finally { b.disabled = false; ciz(); }
    });
    (document.getElementById('kohud') || document.body).append(el);
    return el;
  }
  const aralikNe = () => aralik ?? Math.min(8, Math.floor((Math.max(1, o.seviye()) - 1) / ARALIK));

  function ilerleme(q, s) {
    const sat = q.gruplar.map((g, i) => {
      const n = Math.min(g.n, s?.sayac?.[i] || 0), y = Math.round((n / g.n) * 100);
      return `<div class="gp-hedef${n >= g.n ? ' ok' : ''}"><span class="gp-hedef-ad">${esc(g.ad)}</span><span class="gp-cubuk"><i style="width:${s ? y : 0}%"></i></span><b>${s ? n : 0}/${g.n}</b></div>`;
    });
    for (const [num, c] of q.ister?.esya || []) {
      const n = Math.min(c, o.esyaSay(num)), ad = (q.ister.esyaAd?.[q.ister.esya.findIndex(([x]) => x === num)] || `#${num}`).replace(/ x\d+$/i, '');
      sat.push(`<div class="gp-hedef${n >= c ? ' ok' : ''}"><span class="gp-hedef-ad">${esc(ad)}</span><span class="gp-cubuk"><i style="width:${Math.round((n / c) * 100)}%"></i></span><b>${n}/${c}</b></div>`);
    }
    return sat.join('');
  }
  function odul(q, sec = false) {
    const d = o.odul(q) || {}, p = [], si = o.secimNe?.(q) ?? 0;
    if (d.exp) p.push(`<span class="gp-od gp-exp">${fmt(d.exp)} EXP</span>`);
    if (d.noah) p.push(`<span class="gp-od gp-noah">${fmt(d.noah)} Noah</span>`);
    for (const [i, [num, c]] of (d.esya || []).slice(0, 6).entries()) {
      if (num === 900002000) { p.push(`<span class="gp-od gp-np">${fmt(c)} NP</span>`); continue; }
      const ik = o.ikon(num, 28); if (ik === null) continue;
      const ad = (d.esyaAd?.[i] || '').replace(/<selfname>/gi, 'Hero');
      p.push(`<span class="gp-ikon${sec ? ' gp-sec' + (i === si ? ' secili' : '') : ''}"${sec ? ` data-e="sec" data-q="${q.id}" data-i="${i}"` : ''} data-num="${num}" data-adet="${c}" title="${esc(ad)}">${ik}${c > 1 ? `<b>${c}</b>` : ''}</span>`);
    }
    return p.length ? `<div class="gp-odul"><span class="gp-od-et">${sec ? 'Choose 1' : o.secmeli?.(q) ? 'Reward (choose 1)' : 'Reward'}</span>${p.join('')}</div>` : '';
  }
  function kart(q, kip) {
    const s = o.durum(q.id), lv = o.seviye(), kilit = q.seviye > lv;
    const al = s?.durum === 1, bitti = s?.durum === 2 && !tekrar(q), hazir = al && tamam(q, s);
    let durum = '', dugme = '';
    if (al) {
      durum = hazir ? '<span class="gp-et gp-et-hazir">Reward pending</span>' : '<span class="gp-et gp-et-devam">In progress</span>';
      dugme = `<button class="gp-d gp-d-ikinci${o.takipte(q.id) ? ' secili' : ''}" data-e="takipDegis" data-q="${q.id}" title="Show in Quest tips">${o.takipte(q.id) ? 'Tracking' : 'Track'}</button>`
        + (!hazir && q.gruplar.length && o.isinla ? `<button class="gp-d gp-d-isin" data-e="isinla" data-q="${q.id}" title="Görev moblarının yanına ışınlan">Teleport</button>` : '')
        + (hazir ? `<button class="gp-d" data-e="teslim" data-q="${q.id}">Get reward</button>` : `<button class="gp-d gp-d-sil" data-e="birak" data-q="${q.id}">Abandon</button>`);
    } else if (bitti) durum = '<span class="gp-et gp-et-bitti">Completed</span>';
    else if (kilit) durum = `<span class="gp-et gp-et-kilit">Requires Lv ${q.seviye}</span>`;
    else dugme = `<button class="gp-d" data-e="al" data-q="${q.id}">Accept</button>`;
    const yer = [q.npcAd && !q.pano ? q.npcAd : '', q.yer || ''].filter(Boolean).join(' · ');
    return `<div class="gp-kart${bitti ? ' soluk' : ''}${kilit && !al ? ' kilitli' : ''}${hazir ? ' hazir' : ''}">
      <div class="gp-k-bas"><span class="gp-lv">${q.seviye}</span><span class="gp-ad" data-e="ayrinti" data-q="${q.id}">${esc(q.ad)}</span>${q.ulus ? `<span class="gp-ulus u${q.ulus}">${ULUS[q.ulus]}</span>` : ''}${durum}</div>
      ${yer && kip === 'pano' ? `<div class="gp-yer">${esc(yer)}</div>` : ''}
      ${ilerleme(q, al ? s : null)}
      ${odul(q, hazir && !!o.secmeli?.(q))}
      ${dugme ? `<div class="gp-dugmeler">${dugme}</div>` : ''}</div>`;
  }

  function ciz() {
    if (!el || el.hidden) return;
    const tum = o.liste().filter((q) => benimMi(q) && q.canli !== false);
    const aktif = tum.filter((q) => o.durum(q.id)?.durum === 1);
    el.querySelector('[data-s="aktif"]').textContent = `Active ${aktif.length}/5`;
    el.querySelectorAll('.gp-sekmeler button').forEach((b) => b.classList.toggle('secili', b.dataset.s === sekme));
    el.querySelector('.gp-filtre').hidden = sekme !== 'pano';
    const kutu = el.querySelector('.gp-liste'), ust = kutu.scrollTop;
    if (sekme === 'aktif') {
      kutu.innerHTML = aktif.length ? aktif.sort((a, b) => tamam(b, o.durum(b.id)) - tamam(a, o.durum(a.id)) || a.seviye - b.seviye).map((q) => kart(q, 'aktif')).join('')
        : '<div class="gp-bos">No active quests.<br>Open the <b>Quest Board</b> tab to take one. Kill 20 monsters and the reward goes straight to your bag.</div>';
    } else {
      const a = aralikNe(), lo = a * ARALIK + 1, hi = a === 8 ? 83 : lo + ARALIK - 1;
      el.querySelector('.gp-aralik').textContent = `Lv ${lo}–${hi}`;
      const lv = o.seviye();
      const sira = (q) => { const s = o.durum(q.id); return s?.durum === 1 ? 1 : (s?.durum === 2 && !tekrar(q)) ? 3 : q.seviye > lv ? 2 : 0; };
      const l = tum.filter((q) => (ara ? (q.ad + ' ' + q.gruplar.map((g) => g.ad).join(' ')).toLowerCase().includes(ara) : q.seviye >= lo && q.seviye <= hi))
        .sort((x, y) => sira(x) - sira(y) || x.seviye - y.seviye || String(x.ad).localeCompare(String(y.ad))).slice(0, 80);
      kutu.innerHTML = l.length ? l.map((q) => kart(q, 'pano')).join('') : '<div class="gp-bos">No quests in this level range.</div>';
    }
    kutu.scrollTop = ust;
  }
  function ac(s = null) { kur(); if (s) sekme = s; el.hidden = false; ciz(); }
  function kapat() { if (el) el.hidden = true; document.querySelectorAll('[data-id="btn_question"]').forEach((b) => b.classList.remove('secili')); }
  return { ac, kapat, ciz, get acik() { return !!el && !el.hidden; }, toggle: () => (el && !el.hidden ? kapat() : ac()) };
}
