// Nation Transfer (KO WIZ_NATION_TRANSFER): çantadaki Nation Transfer kullanılınca onay sorulur → irk_degistir RPC: hesabın bu sunucudaki
// tüm karakterleri öbür ulusa geçer (hepsi klandan çıkmış olmalı; kral / senatör olamaz), Moradon'a ışınlanır, ulus görevleri yeni ulusun
// aynı görevlerine taşınır. Sonra karakter seçimine dönülür (yeni ulusun seçim ekranı); her karakterle ilk girişte ırk / yüz / saç seçilir.
export function initIrkDegistir({ sb, character, hud }) {
  let mesgul = false;
  addEventListener('ko-irk-degistir', (ev) => {
    if (mesgul) return;
    const slot = ev.detail?.slot;
    const hedef = Number(character.nation) === 2 ? 'Karus' : 'El Morad';
    const metin = `ALL characters of your account on this server will transfer to the ${hedef} nation and be teleported to Moradon.\nOn each character's first login you will choose a new race, face and hair. Do you want to continue?`;
    const evet = async () => {
      mesgul = true;
      try {
        const { data, error } = await sb.rpc('irk_degistir', { p_char: character.id, p_slot: slot });
        if (error) return hud.notice?.(error.message, 'hata');
        if (!data?.ok) return (hud.mesaj?.('Nation Transfer', data?.reason || 'The nation transfer failed.') || hud.notice?.(data?.reason || 'The nation transfer failed.', 'hata'));
        hud.info?.(`Nation transferred: ${data.sayi} characters are now ${data.ulus === 2 ? 'El Morad' : 'Karus'}. Returning to character selection…`, 'seviye');
        try { sessionStorage.setItem('ko-secime-don', '1'); } catch {}
        setTimeout(() => (hud.oyundanCik ? hud.oyundanCik('oyun.html') : location.replace('oyun.html')), 1600);
      } finally { setTimeout(() => (mesgul = false), 2000); }
    };
    if (!hud.soru?.('Nation Transfer', metin, evet)) { if (confirm(metin)) evet(); }
  });

  // (k292) Job Change: aynı ulus içinde sınıf değiştirme (kademe korunur). Sonra karakter seçimine dönülür; ilk girişte ırk / yüz / saç seçilir.
  const SINIF = { 1: 'Warrior', 2: 'Rogue', 3: 'Magician', 4: 'Priest' };
  const taban = (c) => ({ 5: 1, 6: 1, 7: 2, 8: 2, 9: 3, 10: 3, 11: 4, 12: 4, 14: 13, 15: 13 }[c] || c);
  addEventListener('ko-job-change', async (ev) => {
    if (mesgul) return;
    const slot = ev.detail?.slot, simdi = taban(Number(character.class));
    if (!SINIF[simdi]) return hud.notice?.('Kurian class cannot be changed.', 'hata');
    const sec = async (h) => {
      const metin = `Change your class to ${SINIF[h]}?\nLevel, items and Noah are kept; master status carries over. Stats and skills are reset for free.\nAll equipped items must be removed first. You will return to character selection to choose a race, face and hair.`;
      const evet = async () => {
        mesgul = true;
        try {
          const { data, error } = await sb.rpc('sinif_degistir', { p_char: character.id, p_slot: slot, p_hedef: h });
          if (error) return hud.notice?.(error.message, 'hata');
          if (!data?.ok) return (hud.mesaj?.('Job Change', data?.reason || 'Job change failed.') || hud.notice?.(data?.reason || 'Job change failed.', 'hata'));
          hud.info?.(`Your class is now ${SINIF[h]}. Returning to character selection…`, 'seviye');
          try { sessionStorage.setItem('ko-secime-don', '1'); } catch {}
          setTimeout(() => (hud.oyundanCik ? hud.oyundanCik('oyun.html') : location.replace('oyun.html')), 1600);
        } finally { setTimeout(() => (mesgul = false), 2000); }
      };
      if (!hud.soru?.('Job Change', metin, evet)) { if (confirm(metin)) evet(); }
    };
    const secenekler = [1, 2, 3, 4].filter((h) => h !== simdi).map((h) => ({ ad: SINIF[h], fn: () => sec(h) }));
    try { const { npcMenuAc } = await import('./npc-menu.js'); npcMenuAc({ ad: 'Job Change', metin: `Current class: ${SINIF[simdi]}\nChoose your new class:`, secenekler, portresiz: true, enAz: 3 }); }
    catch { const h = Number(prompt(secenekler.map((s, i) => `${i + 1}) ${s.ad}`).join('\n'))); if (secenekler[h - 1]) secenekler[h - 1].fn(); }
  });
}
