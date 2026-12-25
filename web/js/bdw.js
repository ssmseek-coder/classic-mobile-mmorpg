// (k263) Border Defence War penceresi (tüm haritalarda): kayıt (savaştan 10 dk önce – ilk 5 dk), savaşa giriş, puan / süre, sonuç.
//   Savaş 14:00, 18:00, 22:00 (İstanbul), 8'e 8; eksik yerleri botlar doldurur. Ödüller posta ile gelir.
export function initBDW({ sb, character, hud, state, zone }) {
  const el = document.createElement('div');
  el.className = 'ko-cr ko-bdw'; el.hidden = true;
  const kap = document.getElementById('ko-sol-panel') || Object.assign(document.body.appendChild(document.createElement('div')), { id: 'ko-sol-panel' });   // (k263) CR + BDW alt alta
  kap.prepend(el);
  let sonYenile = 0, d = null, kucuk = false, mesgul = false, yukleniyor = false, cikti = false;
  try { kucuk = localStorage.getItem('ko-bdw-kucuk') === '1'; } catch {}
  const icerde = zone === 'in_dungeon04';
  const kalan = (t) => { if (!t) return ''; const s = Math.max(0, Math.floor((new Date(t) - Date.now()) / 1000)); return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`; };
  const yenidenYukle = () => { try { state.net?.halt?.(); } catch {} const u = new URL(location.href); for (const k of ['x', 'z', 'bolge']) u.searchParams.delete(k); u.searchParams.set('karakter', character.id); setTimeout(() => location.replace(u.toString()), 400); };
  function ciz() {
    if (!d) { el.hidden = true; return; }
    const son = d.durum === 'yok' && d.son && (icerde || d.son.ben != null) ? d.son : null;
    if (d.durum === 'yok' && !son) { el.hidden = true; return; }
    el.hidden = false; el.classList.toggle('kucuk', kucuk);
    const kar = Number(character.nation) === 1;
    if (son) {
      const kaz = son.kazanan, ben = son.ben;
      el.innerHTML = `<div class="cr-bas"><b>Border Defence War</b></div><div class="cr-satir"><span>Karus</span><b>${son.k}</b></div><div class="cr-satir"><span>El Morad</span><b>${son.e}</b></div>
        <div class="cr-bitti">${kaz === 0 ? 'Berabere' : (kaz === 1 ? 'Karus' : 'El Morad') + ' kazandı'}${ben != null ? (kaz && kaz === ben ? ' — zafer ödülün postada' : ' — katılım ödülün postada') : ''}</div>`;
      return;
    }
    if (kucuk) { el.innerHTML = `<b>BDW</b> ${d.durum === 'kayit' ? 'kayıt' : `${d.puan_k}-${d.puan_e}`} <span class="cr-sure">${kalan(d.durum === 'kayit' ? d.baslangic : d.bitis)}</span>`; return; }
    let h = `<div class="cr-bas"><b>Border Defence War</b><span class="cr-sure">${kalan(d.durum === 'kayit' ? d.baslangic : d.bitis)}</span></div>`;
    if (d.durum === 'kayit') h += `<div class="cr-not" style="margin:0 0 3px">Savaş başlıyor · 8'e 8</div>`;
    h += `<div class="cr-satir${kar ? ' tamam' : ''}"><span>Karus</span><b>${d.durum === 'savas' ? d.puan_k : d.k + '/8'}</b></div><div class="cr-satir${!kar ? ' tamam' : ''}"><span>El Morad</span><b>${d.durum === 'savas' ? d.puan_e : d.e + '/8'}</b></div>`;
    const kayitAcik = Date.now() < new Date(d.kayit_bitis).getTime();
    if (!d.kayitli && kayitAcik) h += d.seviye_ok ? `<button class="cr-odul" data-b="katil">Katıl</button>` : `<div class="cr-not">En az 30. seviye gerekli</div>`;
    else if (d.kayitli && d.durum === 'kayit') h += `<div class="cr-bitti">Kayıtlısın — savaş başlayınca "Savaşa gir"</div>`;
    else if (d.kayitli && d.durum === 'savas' && !icerde) h += `<button class="cr-odul" data-b="gir">Savaşa gir</button>`;
    else if (icerde) h += `<div class="cr-not">Düşman ölümü = +1 puan · İlk 30 puana ulaşan kazanır · Ödül: kazanan 1.000 NP + EXP Scroll + Blue Chest</div><button class="cr-odul" data-b="cik" style="background:linear-gradient(#777,#444)">Ayrıl</button>`;
    if (d.durum === 'savas' && !d.kayitli && !kayitAcik) h += `<div class="cr-not">Kayıt kapandı</div>`;
    { const ko = Number(d.k) || 0, eo = Number(d.e) || 0, kb = Math.max(0, 8 - ko), eb = Math.max(0, 8 - eo);   // (k289) katılımcılar: oyuncu + bot
      h += `<div class="cr-not bdw-kat">Karus: ${ko} oyuncu + ${kb} bot · El Morad: ${eo} oyuncu + ${eb} bot</div>`; }
    el.innerHTML = h;
  }
  async function yukle() {
    if (yukleniyor) return; yukleniyor = true;
    try {
      const { data, error } = await sb.rpc('bdw_durum', { p_char: character.id });
      if (error || !data) return;
      const once = d; d = data;
      if (icerde && !cikti && d.durum === 'yok' && d.son && d.son.ben != null) {   // savaş bitti (bu savaşa katılan): Moradon'a — (k265) GM / savaş dışı girenler atılmaz
        cikti = true; hud.info?.('Border Defence War bitti. Moradon\'a dönülüyor…', 'seviye');
        await sb.rpc('bdw_cik', { p_char: character.id }).catch(() => {}); ciz(); setTimeout(yenidenYukle, 3500); return;
      }
      if (d.durum === 'savas' && d.kayitli && !icerde && !otoGirdi) { otoGirdi = true; hud.notice?.('Border Defence War başladı! Savaşa giriliyor…', 'seviye'); otoGir(); }   // (k289) otomatik giriş
      ciz();
    } catch {} finally { yukleniyor = false; }
  }
  let otoGirdi = false;
  async function otoGir() {
    if (mesgul) return; mesgul = true;
    try {
      const { data: r, error } = await sb.rpc('bdw_gir', { p_char: character.id });
      if (error || !r?.ok) { otoGirdi = false; hud.notice?.(r?.mesaj || 'Savaşa otomatik girilemedi, "Savaşa gir"e bas.', 'hata'); return; }
      if (r.zone && r.zone !== zone) { hud.info?.('Border Defence War\'a giriliyor…', 'beceri'); yenidenYukle(); }
    } finally { mesgul = false; }
  }
  el.addEventListener('pointerdown', (e) => e.stopPropagation());
  el.addEventListener('click', async (e) => {
    e.stopPropagation();
    const b = e.target.closest('[data-b]');
    if (!b) { kucuk = !kucuk; try { localStorage.setItem('ko-bdw-kucuk', kucuk ? '1' : '0'); } catch {} return ciz(); }
    if (mesgul) return; mesgul = true;
    try {
      const fn = { katil: 'bdw_katil', gir: 'bdw_gir', cik: 'bdw_cik' }[b.dataset.b];
      const { data: r, error } = await sb.rpc(fn, { p_char: character.id });
      if (error || !r?.ok) { hud.notice?.(r?.mesaj || error?.message || 'İşlem yapılamadı.', 'hata'); return; }
      if (b.dataset.b === 'katil') { hud.info?.('Border Defence War kaydın alındı.', 'seviye'); return yukle(); }
      if (r.zone && r.zone !== zone) { hud.info?.(b.dataset.b === 'gir' ? 'Border Defence War\'a giriliyor…' : 'Moradon\'a dönülüyor…', 'beceri'); yenidenYukle(); }
    } finally { mesgul = false; }
  });
  setInterval(yukle, icerde ? 8000 : 20000);
  setInterval(() => { if (d?.durum === 'kayit' && d.kayitli && !icerde && new Date(d.baslangic) - Date.now() <= 0 && !yukleniyor && Date.now() - (sonYenile || 0) > 3000) { sonYenile = Date.now(); yukle(); }   // (k289) 0:00 → giriş
    if (!d || el.hidden || kucuk && !el.querySelector('.cr-sure')) return; const t = el.querySelector('.cr-sure'); if (t) t.textContent = kalan(d.durum === 'kayit' ? d.baslangic : d.bitis); }, 1000);
  yukle();
  return { yukle };
}
