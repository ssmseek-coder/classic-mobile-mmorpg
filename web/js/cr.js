// (k242) CR (Collection Race) — Ronark Land: her saat başı yeni tur. Sol kenarda küçük pencere: istenen moblar, sayaç, kalan süre.
//   Dokununca küçülür / büyür. Ödül çanta doluyken bekler → "Ödülü al".
export function initCR({ sb, character, hud, ronark = true }) {   // (k248) tüm haritalarda görünür; mob sayacı yalnız Ronark Land'de işler
  const el = document.createElement('div');
  el.className = 'ko-cr'; el.hidden = true;
  const kap = document.getElementById('ko-sol-panel') || Object.assign(document.body.appendChild(document.createElement('div')), { id: 'ko-sol-panel' });   // (k263) CR + BDW alt alta
  kap.append(el);
  let d = null, kucuk = false, yukleniyor = false, sonMesaj = '';
  try { kucuk = localStorage.getItem('ko-cr-kucuk') === '1'; } catch {}
  const sure = () => { if (!d?.bitis) return ''; const s = Math.max(0, Math.floor((new Date(d.bitis) - Date.now()) / 1000)); return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`; };
  function ciz() {
    if (!d?.aktif) { el.hidden = true; return; }
    el.hidden = false; el.classList.toggle('kucuk', kucuk);
    const bitti = (d.liste || []).filter((x) => x.k >= x.n).length;
    if (kucuk) { el.innerHTML = `<b>CR</b> ${d.bitti ? '✓' : `${bitti}/${d.liste.length}`} <span class="cr-sure">${sure()}</span>`; return; }
    el.innerHTML = `<div class="cr-bas"><b>Collection Race</b><span class="cr-sure">${sure()}</span></div>` + (ronark ? '' : `<div class="cr-not" style="margin:0 0 3px">Ronark Land'de</div>`)
      + (d.liste || []).map((x) => `<div class="cr-satir${x.k >= x.n ? ' tamam' : ''}"><span>${x.ad}</span><b>${Math.min(x.k, x.n)}/${x.n}</b></div>`).join('')
      + (d.bitti ? `<div class="cr-bitti">2/2 tamamlandı · ${d.sira}. sıra</div>` : `<div class="cr-not">Ödül: 3 Blessed Upgrade, 1 Treasure Chest, 2 Fragment · ${Math.min(d.tamam || 0, 2)}/2 tamamlandı</div>`)
      + (d.odul_bekliyor ? `<button class="cr-odul">Ödülü al</button>` : '')
      + `<div class="cr-not">Bu turda bitiren: ${d.bitiren || 0}</div>`;
  }
  async function yukle() {
    if (yukleniyor) return; yukleniyor = true;
    try {
      const { data, error } = await sb.rpc('cr_durum', { p_char: character.id });
      if (!error && data) {
        const once = d; d = data;
        if (once?.aktif && !once.bitti && d.bitti) hud.info?.(`Collection Race tamamlandı! ${d.sira}. sıradasın.${d.odul_bekliyor ? ' Çantanda 4 boş yer açıp "Ödülü al"a bas.' : ' Ödüller çantana eklendi.'}`, 'seviye');
        if (once?.aktif && !once.bitti && d.bitti) dispatchEvent(new CustomEvent('ko-envanter-yenile'));
        if (once?.aktif && !d.bitti && (d.tamam || 0) > (once.tamam || 0)) { hud.info?.(`Collection Race ${d.tamam}/2 tamamlandı! ${d.odul_bekliyor ? 'Çantanda 4 boş yer açıp "Ödülü al"a bas.' : 'Ödüller çantana eklendi.'} Bu turda bir kez daha yapabilirsin.`, 'seviye'); dispatchEvent(new CustomEvent('ko-envanter-yenile')); }
        ciz();
      }
    } catch {} finally { yukleniyor = false; }
  }
  el.addEventListener('pointerdown', (e) => e.stopPropagation());
  el.addEventListener('click', async (e) => {
    e.stopPropagation();
    if (e.target.closest('.cr-odul')) {
      const { data, error } = await sb.rpc('cr_odul_al', { p_char: character.id });
      if (error || !data?.ok) hud.notice?.(data?.reason || error?.message || 'Ödül alınamadı.', 'hata');
      else { hud.info?.('CR ödülleri çantana eklendi.', 'seviye'); dispatchEvent(new CustomEvent('ko-envanter-yenile')); }
      return yukle();
    }
    kucuk = !kucuk; try { localStorage.setItem('ko-cr-kucuk', kucuk ? '1' : '0'); } catch {} ciz();
  });
  let zam = 0;
  addEventListener('ko-mob-oldu', () => { clearTimeout(zam); zam = setTimeout(yukle, 400); });
  setInterval(yukle, 15000);
  setInterval(() => { if (d?.aktif) { if (new Date(d.bitis) <= Date.now()) yukle(); else { const t = el.querySelector('.cr-sure'); if (t) t.textContent = sure(); } } }, 1000);
  yukle();
  return { yukle };
}
