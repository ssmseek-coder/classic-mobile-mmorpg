// KO Web paneli — tek sayfa, adres çubuğundaki #bölüm ile gezinir. Veriler Supabase'den (RLS korumalı) gelir.
import { SUPABASE_URL, SUPABASE_KEY, dunyaSecenek, dunyaSar } from './js/config.js';

const sb = dunyaSar(window.supabase.createClient(SUPABASE_URL, SUPABASE_KEY, dunyaSecenek()));   // 1299 dünyası: ko98 şeması
// ana sayfa açılınca oyun dosyaları arka planda kontrol edilir / güncellenir (alt ortada küçük bir çubuk; güncel ise hiç görünmez)
setTimeout(() => import('./js/yama-arka.js').then((m) => m.yamaBaslat(sb)).catch(() => {}), 5000);   // ping ölçümü bitsin diye gecikmeli
const $ = (s, r = document) => r.querySelector(s);
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const fmt = (n) => Number(n || 0).toLocaleString('tr-TR');
const NATION = { 1: 'Karus', 2: 'El Morad' };
const CLASS = { 1: 'Savaşçı', 2: 'Okçu', 3: 'Büyücü', 4: 'Rahip', 13: 'Kurian' };
const SERVER = { 1: 'Ares' };
let session = null;

function flash(msg, tur = 'hata') {
  const f = $('#flash'); f.textContent = msg; f.className = 'flash ' + tur; f.hidden = false;
  clearTimeout(flash.t); flash.t = setTimeout(() => (f.hidden = true), 8000);
}
function trErr(err) {
  const m = err?.message || String(err);
  if (/Invalid login credentials/i.test(m)) return 'E-posta veya şifre hatalı.';
  if (/Email not confirmed/i.test(m)) return 'E-posta adresin henüz onaylanmadı. Gelen kutunu kontrol et.';
  if (/already registered/i.test(m)) return 'Bu e-posta ile zaten bir hesap var.';
  if (/Password should be/i.test(m)) return 'Şifre en az 6 karakter olmalı.';
  if (/rate limit|too many/i.test(m)) return 'Çok fazla deneme. Biraz sonra tekrar dene.';
  if (/same password|different from the old/i.test(m)) return 'Yeni şifre eskisinden farklı olmalı.';
  return 'Hata: ' + m;
}
const busy = (form, on) => form.querySelectorAll('button, input, textarea, select').forEach((el) => (el.disabled = on));

// ───────── sıralama yardımcıları
async function ranking({ nation, limit = 50 } = {}) {
  let q = sb.from('ranking').select('*').order('level', { ascending: false }).limit(limit);
  if (nation) q = q.eq('nation', nation);
  const { data, error } = await q;
  if (error) throw error;
  return data || [];
}
const rankTable = (rows, empty = 'Henüz karakter yok. İlk sen ol!') => `<table class="liste"><thead><tr><th class="no">#</th><th>Karakter</th><th>Ulus</th><th>Sınıf</th><th>Sunucu</th><th class="sag">Seviye</th></tr></thead><tbody>${
  rows.length ? rows.map((r, i) => `<tr class="${i < 3 ? 'ilk' : ''}"><td class="no">${i + 1}</td><td><b>${esc(r.name)}</b></td><td class="ulus-${r.nation}">${esc(NATION[r.nation])}</td><td>${esc(CLASS[r.class] || '')}</td><td>${esc(SERVER[r.server_id] || r.server_id || '')}</td><td class="sag">${r.level}</td></tr>`).join('')
  : `<tr><td colspan="6" class="bos">${empty}</td></tr>`}</tbody></table>`;
const loading = '<p class="soluk">Yükleniyor…</p>';

// ───────── ana sayfa içerikleri (yeni haber / not / etkinlik eklemek için bu listeleri düzenle)
const HIZLI = [
  ['oyun.html', 'Oyna', 'Tarayıcıdan oyuna gir'],
  ['#kayit', 'Hesap oluştur', 'Ücretsiz kayıt'],
  ['#siralama', 'Sıralamalar', 'Oyuncu ve clan listeleri'],
  ['#rehber', 'Rehber', 'Başlangıç ve ipuçları'],
  ['magaza.html', 'Mağaza', 'Knight Cash ve eşyalar'],
  ['#kurallar', 'Kurallar', 'Sunucu kuralları'],
  ['#iletisim', 'İletişim', 'Destek ve topluluk'],
];
const HABERLER = [
  { tarih: '29.09.2026', baslik: 'Ares sunucusu açıldı', metin: 'Knight Online artık tarayıcında! Hesabını oluştur, oyuna gir; sunucu listesinden Ares\'i seç, ulusunu ve karakterini oluştur.' },
  { tarih: '29.09.2026', baslik: 'Orijinal arayüz', metin: 'Giriş, karakter seçimi, oluşturma ve oyun içi arayüz v2038 istemcisinin kendi dosyalarıyla çiziliyor.' },
  { tarih: '29.09.2026', baslik: 'Tüm haritalar', metin: 'İstemcideki bütün haritalar (Luferson, El Morad, Eslant, Ronark Land, Ardream, Delos, zindanlar ve savaş alanları) sisteme eklendi.' },
];
const GUNCELLEMELER = [
  { tarih: '09.12.2026', metin: 'Web sitesi yenilendi: üst menü, hızlı erişim ve ana sayfada sıralamalar.' },
  { tarih: '09.12.2026', metin: 'Telefonlarda oyun sahnesi genişletildi, daha geniş görüş açısı ve kamera mesafesi.' },
  { tarih: '09.12.2026', metin: 'Dokunmatik Z ve R saldırı tuşları küçültüldü ve birbirine yaklaştırıldı.' },
  { tarih: '09.12.2026', metin: 'Oyun içi ve web adı EuroKo olarak güncellendi.' },
];
const SINIFLAR = [
  { ad: 'Savaşçı', kod: '04', renk: '#d0493b', set: 'Full Plate', def: 364, rol: 'Ön safın duvarı. En yüksek zırh, en ağır darbe.' },
  { ad: 'Rogue', kod: '44', renk: '#53b86f', set: 'Rogue Full Plate', def: 269, rol: 'Uzaktan ok yağmuru ya da gölgeden hançer.' },
  { ad: 'Büyücü', kod: '64', renk: '#5b94ec', set: 'Crystal', def: 240, rol: 'Ateş, buz, şimşek. Novalarla kalabalığı temizle.' },
  { ad: 'Rahip', kod: '84', renk: '#e2b950', set: 'Priest Full Plate', def: 301, rol: 'Partinin can damarı. Şifa, buff ve diriltme.' },
];
// (k196) sıradaki savaş: [ad, haftanın günü (0 = pazar, null = her gün), saat, dakika] — Türkiye saati
const SAVASLAR = [['Lunar War', 0, 20, 30], ['Delos War', 4, 21, 30], ['Bifrost', null, 19, 0]];
function siradakiSavas(simdi = new Date()) {
  const tr = new Date(simdi.getTime() + (simdi.getTimezoneOffset() + 180) * 60000);   // Türkiye saati (UTC+3)
  let en = null;
  for (const [ad, gun, sa, dk] of SAVASLAR) for (let g = 0; g < 8; g++) {
    const t = new Date(tr); t.setDate(tr.getDate() + g); t.setHours(sa, dk, 0, 0);
    if (t <= tr || (gun != null && t.getDay() !== gun)) continue;
    if (!en || t < en.t) en = { ad, t }; break;
  }
  if (!en) return null;
  const fark = Math.round((en.t - tr) / 60000), s = Math.floor(fark / 60), d = fark % 60;
  return { ad: en.ad, kalan: s >= 24 ? `${Math.floor(s / 24)} gün ${s % 24} sa` : s ? `${s} sa ${d} dk` : `${d} dk` };
}
function kahramanGuncelle() {
  const kh = document.getElementById('kahraman'); if (!kh || kh.hidden) return;
  const set = (id, v) => { const x = document.getElementById(id); if (x) x.textContent = v; };
  const k = ulusOnline(1), e = ulusOnline(2), t = k + e, kp = t ? Math.round(k * 100 / t) : 50;
  set('kh-online', fmt(toplamOnline())); set('kh-kp', t ? '%' + kp : '—'); set('kh-ep', t ? '%' + (100 - kp) : '—');
  const bk = document.getElementById('kh-bk'), be = document.getElementById('kh-be'); if (bk && be) { bk.style.width = kp + '%'; be.style.width = (100 - kp) + '%'; }
  const s = siradakiSavas(); if (s) { set('kh-savas-ad', s.ad); set('kh-savas', s.kalan); }
}
setInterval(kahramanGuncelle, 1000);
const ETKINLIKLER = [
  ['Lunar War', 'Pazar 20:30'],
  ['Delos War', 'Perşembe 21:30'],
  ['Bifrost', '19:00'],
];

// ───────── bölümler
const PAGES = {
  async anasayfa(el) {
    const kart = (h) => `<a class="hizli-kart" href="${h[0]}"><b>${h[1]}</b><span>${h[2]}</span></a>`;
    el.innerHTML = `
      <section class="ana-bolum" aria-label="Sınıflar">
        <h2 class="sn-baslik">Dört sınıf, hepsi +5 setle başlar</h2>
        <p class="sn-alt">Ulusunu seç, sınıfını seç. Her yeni karakter sınıfının +5 zırh setiyle, 500 HP ve 500 MP iksiriyle oyuna girer.</p>
        <div class="sn-izgara">${SINIFLAR.map((c) => `<article class="sn-kart" style="--sn-renk:${c.renk}"><h3>${c.ad}</h3><p class="sn-rol">${c.rol}</p>
          <div class="sn-set">${[1, 2, 3, 4, 5].map((i) => `<img src="k2d/sinif/2_${c.kod}00_${i}0_0.webp" alt="" width="46" height="46" loading="lazy">`).join('')}</div>
          <div class="sn-alt-satir"><span>${c.set} +5</span><b>${c.def} def</b></div></article>`).join('')}</div>
      </section>
      <section class="ana-bolum" aria-label="Neden EUROKO">
        <h2 class="sn-baslik">Neden EUROKO?</h2>
        <div class="nd-izgara">
          <div><h3>Cebinde <span lang="en">Knight Online</span></h3><p>Safari ya da Chrome'da aç, Ana Ekrana ekle. Dokunmatik ekran için tasarlanmış arayüzle tam ekran oyna.</p></div>
          <div><h3>Her akşam ulus savaşı</h3><p>Bifrost her gün 19:00'da, Delos War perşembe 21:30'da, Lunar War pazar 20:30'da.</p></div>
          <div><h3>Ronark Land'de açık PK</h3><p>Karşı ulusla karşılaştığın an savaş başlar. Ulus puanı topla, sıralamada yüksel.</p></div>
          <div><h3>Beta hediyesi: 5.000 KC</h3><p>Beta süresince her yeni hesaba 5.000 Knight Cash. KC hesaba bağlı, tüm karakterlerinde ortak.</p></div>
        </div>
      </section>
      <p class="sifre-satir"><a href="#sifre">Şifremi unuttum</a></p>
      <a class="tg-kart" href="https://t.me/eurokopro" target="_blank" rel="noopener">
        <svg viewBox="0 0 24 24" width="44" height="44" aria-hidden="true"><circle cx="12" cy="12" r="12" fill="#2aabee"/><path d="M5.4 11.8l11.2-4.3c.5-.2 1 .1.8.9l-1.9 9c-.1.6-.5.8-1 .5l-2.9-2.1-1.4 1.4c-.2.2-.3.3-.6.3l.2-3 5.4-4.9c.2-.2 0-.3-.4-.1l-6.7 4.2-2.9-.9c-.6-.2-.6-.6.1-.9z" fill="#fff"/></svg>
        <span class="tg-metin"><small>Telegram grubu</small><b>Gruba katıl</b><em>Clan bul · Parti kur · Duyurular</em></span>
      </a>
      <a class="tg-kart ig-kart" href="https://www.instagram.com/eurokoweb" target="_blank" rel="noopener">
        <svg viewBox="0 0 24 24" width="44" height="44" aria-hidden="true"><defs><linearGradient id="igr" x1="0" y1="1" x2="1" y2="0"><stop offset="0" stop-color="#feda75"/><stop offset=".35" stop-color="#fa7e1e"/><stop offset=".6" stop-color="#d62976"/><stop offset="1" stop-color="#4f5bd5"/></linearGradient></defs><rect width="24" height="24" rx="6" fill="url(#igr)"/><rect x="5.5" y="5.5" width="13" height="13" rx="4" fill="none" stroke="#fff" stroke-width="1.6"/><circle cx="12" cy="12" r="3.1" fill="none" stroke="#fff" stroke-width="1.6"/><circle cx="15.8" cy="8.2" r=".95" fill="#fff"/></svg>
        <span class="tg-metin"><small>Instagram</small><b>Takip et</b><em>@eurokoweb · Haberler · Görseller</em></span>
      </a>

      <div class="ikili">
        <section><div class="baslik-yazi">Güncelleme notları</div>
          <ul class="not-liste">${GUNCELLEMELER.map((g) => `<li><time>${g.tarih}</time><span>${g.metin}</span></li>`).join('')}</ul></section>
        <section><div class="baslik-yazi">Etkinlik takvimi</div>
          <table class="liste takvim"><thead><tr><th>Etkinlik</th><th>Zaman</th></tr></thead><tbody>${ETKINLIKLER.map((t) => `<tr><td><b>${t[0]}</b></td><td>${t[1]}</td></tr>`).join('')}</tbody></table></section>
      </div>

      <div class="baslik-yazi">Bu ayın sıralaması</div>
      <div id="ay-top3" class="podyum">${loading}</div>

      <div class="ikili">
        <section><div class="baslik-yazi">En iyi 10 oyuncu</div><div id="top10-oyuncu">${loading}</div></section>
        <section><div class="baslik-yazi">En iyi 10 clan</div><div id="top10-clan">${loading}</div></section>
      </div>

      <div class="baslik-yazi">Rehber ve araçlar</div>
      <div class="hizli-izgara">${HIZLI.map(kart).join('')}<a class="hizli-kart" href="#drop"><b>Drop Tablosu</b><span>Canavar ve düşen eşyalar</span></a></div>

      <div class="baslik-yazi">Haberler</div>
      <div class="haber-izgara">${HABERLER.map((h) => `<article class="icerik-kutu"><span class="tarih">${h.tarih}</span><h3>${h.baslik}</h3><p>${h.metin}</p></article>`).join('')}</div>`;
    const sync = () => {
      const set = (id, v) => { const x = $(id, el); if (x) x.textContent = v; };
      const k = ulusOnline(1), e = ulusOnline(2), t = k + e;
      set('#st-online', fmt(toplamOnline())); set('#st-k', fmt(k)); set('#st-e', fmt(e));
      const kp = t ? Math.round(k * 100 / t) : 50; set('#st-kp', t ? '%' + kp : '—'); set('#st-ep', t ? '%' + (100 - kp) : '—');
      const bk = $('#st-bk', el), be = $('#st-be', el); if (bk && be) { bk.style.width = kp + '%'; be.style.width = (100 - kp) + '%'; }
    };
    sync(); const syncT = setInterval(() => { if (!$('#st-online')) return clearInterval(syncT); sync(); }, 1000);
    { const t0 = performance.now(); sb.from('servers').select('is_open').eq('id', 1).maybeSingle().then(({ data }) => { const ms = Math.round(performance.now() - t0); const d = $('#st-durum', el), pg = $('#st-ping', el); if (!d) return; d.textContent = data?.is_open ? 'Sunucu açık' : 'Sunucu kapalı'; d.className = data?.is_open ? 'acik' : 'kapali'; if (pg) pg.textContent = 'Ping ' + ms + ' ms';
      // ilk istek TLS/DNS kurulumunu da içerir: bağlantı hazırken 3 kez ölçüp en düşüğü gösterilir
      (async () => { let en = ms; for (let i = 0; i < 3; i++) { const t1 = performance.now(); try { await sb.from('servers').select('is_open').eq('id', 1).maybeSingle(); } catch { break; } en = Math.min(en, Math.round(performance.now() - t1)); const p2 = $('#st-ping', el); if (p2) p2.textContent = 'Ping ' + en + ' ms'; } })(); }, () => {}); }
    const sira = async (p) => { const { data, error } = await sb.rpc('web_siralama', { p_ulus: null, p_sinif: null, p_ara: null, ...p }); if (error) throw error; return data || []; };
    const hata = '<p class="soluk">Sıralama yüklenemedi.</p>';
    sira({ p_tur: 'oyuncu', p_olcut: 'np_ay', p_limit: 3 }).then((rows) => {
      $('#ay-top3', el).innerHTML = rows.length
        ? rows.map((r, i) => `<div class="podyum-kart p${i + 1}"><i>${i + 1}</i><b><a href="#" class="ek-ac" data-ekipman="${esc(r.ad)}">${esc(r.ad)}</a></b><span class="ulus-${r.ulus}">${esc(NATION[r.ulus] || '')} · ${esc(r.klan || 'Clan yok')}</span><em>${fmt(r.np_ay)} NP</em></div>`).join('')
        : '<p class="soluk">Bu ay henüz Ulus Puanı kazanan yok.</p>';
    }, () => { $('#ay-top3', el).innerHTML = hata; });
    sira({ p_tur: 'oyuncu', p_olcut: 'seviye', p_limit: 10 }).then((rows) => {
      $('#top10-oyuncu', el).innerHTML = `<table class="liste"><thead><tr><th class="no">#</th><th>Karakter</th><th class="sag">Sv</th><th class="sag">NP</th></tr></thead><tbody>${
        rows.length ? rows.map((r) => `<tr class="${r.sira <= 3 ? 'ilk' : ''}"><td class="no">${r.sira}</td><td><b class="ulus-${r.ulus}"><a href="#" class="ek-ac" data-ekipman="${esc(r.ad)}">${esc(r.ad)}</a></b></td><td class="sag">${r.seviye}</td><td class="sag">${fmt(r.np)}</td></tr>`).join('') : '<tr><td colspan="4" class="bos">Henüz karakter yok. İlk sen ol!</td></tr>'}</tbody></table>`;
    }, () => { $('#top10-oyuncu', el).innerHTML = hata; });
    sira({ p_tur: 'klan', p_olcut: 'seviye', p_limit: 10 }).then((rows) => {
      $('#top10-clan', el).innerHTML = `<table class="liste"><thead><tr><th class="no">#</th><th>Clan</th><th class="sag">Üye</th><th class="sag">Puan</th></tr></thead><tbody>${
        rows.length ? rows.map((r) => `<tr class="${r.sira <= 3 ? 'ilk' : ''}"><td class="no">${r.sira}</td><td><b class="ulus-${r.ulus}">${esc(r.ad)}</b></td><td class="sag">${r.uye}</td><td class="sag">${fmt(r.puan)}</td></tr>`).join('') : '<tr><td colspan="4" class="bos">Henüz clan yok.</td></tr>'}</tbody></table>`;
    }, () => { $('#top10-clan', el).innerHTML = hata; });
  },
  async siralama(el) { await siralamaSayfa(el); },
  drop(el) {
    el.innerHTML = `<div class="baslik-yazi">Drop tablosu</div>
      <div class="icerik-kutu"><p>Canavarın adını yaz, düşürdüğü eşyaları ve şanslarını gör.</p>
        <input id="drop-ara" class="drop-ara" type="search" placeholder="Canavar adı (örn. Wolf)" autocomplete="off" aria-label="Canavar adı">
        <div id="drop-sonuc" class="drop-sonuc"><p class="soluk">En az 2 harf yaz.</p></div></div>`;
    let zaman = 0, sira = 0;
    const goster = async (m) => {
      const k = $('#drop-detay', el); k.innerHTML = loading;
      const { data: dr, error } = await sb.from('monster_drops').select('item_num,chance').eq('sid', m.sid).order('chance', { ascending: false });
      if (error) { k.innerHTML = '<p class="soluk">Drop listesi yüklenemedi.</p>'; return; }
      const nums = [...new Set((dr || []).map((d) => d.item_num))];
      const adlar = new Map();
      if (nums.length) { const { data: it } = await sb.from('items').select('num,name').in('num', nums); for (const i of it || []) adlar.set(i.num, i.name); }
      const yuzde = (c) => (Number(c) >= 10 ? Number(c).toFixed(0) : Number(c).toFixed(2).replace(/\.?0+$/, '')) + '%';
      k.innerHTML = `<h3>${esc(m.name)} <span class="soluk">Sv ${m.level} · ${fmt(m.hp)} HP · ${fmt(m.exp)} EXP${m.money ? ' · ' + fmt(m.money) + ' Noah' : ''}</span></h3>` +
        (dr?.length ? `<table class="liste"><thead><tr><th>Eşya</th><th class="sag">Şans</th></tr></thead><tbody>${dr.map((d) => `<tr><td>${esc(adlar.get(d.item_num) || '#' + d.item_num)}</td><td class="sag">${yuzde(d.chance)}</td></tr>`).join('')}</tbody></table>` : '<p class="soluk">Bu canavarın eşya düşürmesi tanımlı değil.</p>');
    };
    $('#drop-ara', el).addEventListener('input', (e) => {
      clearTimeout(zaman); const q = e.target.value.trim(); const my = ++sira;
      if (q.length < 2) { $('#drop-sonuc', el).innerHTML = '<p class="soluk">En az 2 harf yaz.</p>'; return; }
      zaman = setTimeout(async () => {
        const { data, error } = await sb.from('monsters').select('sid,name,level,hp,exp,money').ilike('name', `%${q.replace(/[%_]/g, '')}%`).order('level').limit(30);
        if (my !== sira) return;
        const r = $('#drop-sonuc', el);
        if (error) { r.innerHTML = '<p class="soluk">Arama yapılamadı.</p>'; return; }
        if (!data?.length) { r.innerHTML = '<p class="soluk">Canavar bulunamadı.</p>'; return; }
        r.innerHTML = `<div class="drop-liste">${data.map((m) => `<button type="button" class="drop-mob" data-sid="${m.sid}"><b>${esc(m.name)}</b><span>Sv ${m.level}</span></button>`).join('')}</div><div id="drop-detay" class="drop-detay"></div>`;
        r.querySelectorAll('.drop-mob').forEach((b) => b.addEventListener('click', () => { r.querySelectorAll('.drop-mob').forEach((x) => x.classList.toggle('secili', x === b)); goster(data.find((m) => String(m.sid) === b.dataset.sid)); }));
      }, 250);
    });
  },
  rehber(el) {
    el.innerHTML = `<div class="baslik-yazi">Rehber</div>
      <div class="rehber-izgara">
        <article class="icerik-kutu"><h3>Hızlı başlangıç</h3><ol class="rehber-liste"><li>Hesap oluştur ve giriş yap.</li><li>Oyna'ya bas, Ares sunucusunu seç.</li><li>Ulusunu (Karus ya da El Morad) ve sınıfını seçip karakterini oluştur.</li><li>Yeni karakterler başlangıç klanına otomatik katılır; 60. seviyede klan kendiliğinden biter.</li></ol></article>
        <article class="icerik-kutu"><h3>Telefonda oynarken</h3><ul class="rehber-liste"><li>Safari'de siteyi Ana Ekrana ekle, tam ekran açılır.</li><li>Güncelleme sonrası sekmeyi kapatıp yeniden aç.</li><li>Arka planda çok sekme açıkken oyun yavaşlayabilir; diğerlerini kapat.</li><li>Pil tasarrufu modunu kapat.</li></ul></article>
        <article class="icerik-kutu"><h3>Bilgisayarda performans</h3><ul class="rehber-liste"><li>Chrome'da donanım hızlandırmayı aç.</li><li>Bellek ve enerji tasarrufu özelliklerini kapat.</li><li>Oyun sırasında gereksiz sekmeleri kapat.</li></ul></article>
        <article class="icerik-kutu rehber-genis"><h3>Eşya güçlendirme (upgrade) oranları</h3>
          <p>Büyülü Örs Moradon'dadır ve ücretsizdir. Parşömen sınıfı eşya sınıfıyla uyumlu olmalıdır (Low, Middle, High). Başarısız olursa eşya yok olur.</p>
          <table class="liste"><thead><tr><th>Basılan artı</th><th class="sag">Şans</th><th class="sag">Trina ile</th></tr></thead><tbody>
            <tr><td>+0 → +3</td><td class="sag">%100</td><td class="sag">%100</td></tr><tr><td>+3 → +4</td><td class="sag">%90</td><td class="sag">%100</td></tr><tr><td>+4 → +5</td><td class="sag">%70</td><td class="sag">%80</td></tr><tr><td>+5 → +6</td><td class="sag">%45</td><td class="sag">%50</td></tr>
            <tr><td>+6 → +7</td><td class="sag">%10</td><td class="sag">%15</td></tr><tr><td>+7 → +8</td><td class="sag">%2</td><td class="sag">%5</td></tr><tr><td>+8 → +9</td><td class="sag">%0</td><td class="sag">%0</td></tr><tr><td>+9 → +10</td><td class="sag">%0</td><td class="sag">%0</td></tr></tbody></table>
          <ul class="rehber-liste"><li><b>Trina:</b> tablodaki yüksek şansı verir. Reb güçlendirmesinde kullanılmaz.</li><li>+7 ve üzeri eşyalar bonusuna göre parlama efekti alır.</li>
            <li><b>Elemental Scroll:</b> efektsiz eşyayı zehir hasarlı sürümüne çevirir, her artıda sabit %97.</li>
            <li><b>Enchant Scroll:</b> en az +1 zırhlara STR, HP, DEX, INT ya da MAGIC efekti verir, sabit %100 ve eşya yanmaz. Eşyada başka efekt olmamalı.</li>
            <li><b>Rebirth Scroll:</b> +7 ve üstü High Class efektli silah ve zırhı reb eşyasına çevirir (+7 → reb +1, +8 → +5, +9 → +11, +10 → +21), %100.</li>
            <li><b>Reverse Item Strengthen Scroll:</b> reb eşyasını bir üst reb seviyesine çıkarır. Düz reb kağıdı %20; Tears of Karivdis ile %50.</li>
            <li>Kiralık, nadir, büyülü ve beta eşyalara + basılamaz.</li></ul></article>
        <article class="icerik-kutu"><h3>Knight Cash ve Premium</h3><ul class="rehber-liste"><li>Knight Cash hesabına bağlıdır, hesaptaki tüm karakterlerde ortaktır.</li><li>Premium (Bronz, Gold, Platinum) da hesaba bağlıdır.</li><li>Power Up Store'dan eşya ve premium alabilirsin; PUS eşyaları NPC'ye satılamaz, pazarda satılabilir ya da takas edilebilir.</li></ul></article>
      </div>
      <p class="soluk">Hata bulursan <a href="#iletisim">İletişim</a> sayfasından bildir.</p>`;
  },
  // eski bağlantılar (menüden kaldırıldı) → tek sıralama sayfası, ilgili filtreyle
  karus() { go('siralama?ulus=1'); }, elmorad() { go('siralama?ulus=2'); }, klan() { go('siralama?tur=klan'); },
  kayit(el) {
    if (session) return go('hesap');
    el.innerHTML = `<div class="baslik-yazi">Ücretsiz Kayıt Ol</div>
      <form class="form" id="f-kayit">
        <label>Hesap adı<input name="account" required minlength="3" maxlength="20" pattern="[A-Za-z0-9]+" autocomplete="username"></label>
        <p class="ipucu">3-20 karakter, yalnızca harf ve rakam.</p>
        <label>E-posta<input type="email" name="email" required autocomplete="email"></label>
        <label>Şifre<input type="password" name="password" required minlength="6" autocomplete="new-password"></label>
        <label>Şifre (tekrar)<input type="password" name="password2" required minlength="6" autocomplete="new-password"></label>
        <button class="dugme">Hesap Oluştur</button>
      </form>`;
    $('#f-kayit', el).addEventListener('submit', async (e) => {
      e.preventDefault(); const f = e.target, d = Object.fromEntries(new FormData(f));
      if (d.password !== d.password2) return flash('Şifreler eşleşmiyor.');
      busy(f, true);
      try {
        const { data: ok, error: e1 } = await sb.rpc('account_available', { p_account: d.account });
        if (e1) throw e1;
        if (!ok) return flash('Bu hesap adı alınmış ya da geçersiz.');
        const { data, error } = await sb.auth.signUp({ email: d.email, password: d.password, options: { data: { account: d.account }, emailRedirectTo: location.origin + location.pathname } });
        if (error) throw error;
        // (5.11) hızlı kayıt: sunucu e-postayı kayıtta onaylı sayar (auth.users hizli_kayit_onay) → oturum yoksa hemen giriş yapılır
        let ses = data.session;
        if (!ses) { const { data: g, error: e2 } = await sb.auth.signInWithPassword({ email: d.email, password: d.password }); if (e2) throw e2; ses = g.session; }
        if (!ses) flash('Hesabın oluşturuldu. Giriş yapabilirsin.', 'tamam');
        else { applySession(ses); flash('Hoş geldin! Oyuna girip karakterini oluşturabilirsin.', 'tamam'); go('hesap'); }
        f.reset();
      } catch (err) { flash(trErr(err)); } finally { busy(f, false); }
    });
  },
  giris(el) {
    if (session) return go('hesap');
    el.innerHTML = `<div class="baslik-yazi">Kullanıcı Girişi</div>
      <form class="form" id="f-giris">
        <label>ID / E-posta<input type="text" name="email" required autocomplete="username"></label>
        <label>Şifre<input type="password" name="password" required minlength="6" autocomplete="current-password"></label>
        <button class="dugme">Giriş</button>
        <p class="ipucu"><a href="#sifre">Şifremi unuttum</a> · <a href="#kayit">Kayıt ol</a></p>
      </form>`;
    $('#f-giris', el).addEventListener('submit', login);
  },
  sifre(el) {
    el.innerHTML = `<div class="baslik-yazi">Şifremi Unuttum</div>
      <form class="form" id="f-sifre"><label>Kayıtlı e-posta<input type="email" name="email" required autocomplete="email"></label>
      <p class="ipucu">Şifre yenileme bağlantısı e-postana gönderilir.</p><button class="dugme">Bağlantı Gönder</button></form>`;
    $('#f-sifre', el).addEventListener('submit', async (e) => {
      e.preventDefault(); const f = e.target; busy(f, true);
      const { error } = await sb.auth.resetPasswordForEmail(new FormData(f).get('email'), { redirectTo: location.origin + location.pathname + '#yeni-sifre' });
      busy(f, false);
      if (error) flash(trErr(error)); else { flash('Bağlantı gönderildi. E-postanı kontrol et.', 'tamam'); f.reset(); }
    });
  },
  'sifre-degis'(el) { passwordForm(el, 'Şifre Değiştir'); },
  'yeni-sifre'(el) { passwordForm(el, 'Yeni Şifre Belirle'); },
  async hesap(el) {
    if (!session) return go('giris');
    el.innerHTML = `<div class="baslik-yazi">Hesabım</div>
      <div class="icerik-kutu"><p>Hesap: <b id="h-ad">…</b><br>E-posta: ${esc(session.user.email)}</p></div>
      <div class="baslik-yazi">Karakterlerim</div><div id="h-kar">${loading}</div>`;
    const [{ data: prof }, { data: chars, error }] = await Promise.all([
      sb.from('profiles').select('account').eq('id', session.user.id).maybeSingle(),
      sb.from('characters').select('name,nation,class,level,server_id,zone').eq('owner', session.user.id).order('level', { ascending: false }),
    ]);
    $('#h-ad', el).textContent = prof?.account || '—';
    $('#h-kar', el).innerHTML = error ? '<p class="soluk">Karakterler yüklenemedi.</p>' : `<table class="liste"><thead><tr><th>Karakter</th><th>Ulus</th><th>Sınıf</th><th>Sunucu</th><th class="sag">Seviye</th></tr></thead><tbody>${
      chars.length ? chars.map((c) => `<tr><td><b>${esc(c.name)}</b></td><td class="ulus-${c.nation}">${esc(NATION[c.nation])}</td><td>${esc(CLASS[c.class] || '')}</td><td>${esc(SERVER[c.server_id] || c.server_id)}</td><td class="sag">${c.level}</td></tr>`).join('')
      : '<tr><td colspan="5" class="bos">Henüz karakterin yok — oyuna girip karakterini oluştur.</td></tr>'}</tbody></table>`;
  },
  kurallar(el) {
    el.innerHTML = `<div class="baslik-yazi">Kurallar</div><div class="icerik-kutu"><ul>
      <li>Hile, bot ve oyun açıklarını kullanmak yasaktır.</li><li>Küfür, hakaret ve reklam yapmak yasaktır.</li>
      <li>GM ve yetkili taklidi yapmak yasaktır.</li><li>Hesap paylaşımı ve hesap satışı kullanıcının sorumluluğundadır.</li>
      <li>Kurallara uymayan hesaplar uyarılmadan cezalandırılabilir.</li></ul></div>`;
  },
  indir(el) {
    el.innerHTML = `<div class="baslik-yazi">İndir</div><div class="icerik-kutu"><p>İndirmen gereken bir şey yok. Oyun tarayıcında çalışır; güncel Chrome, Edge ya da Firefox yeterli.</p>
      <a class="oyna-buyuk" href="oyun.html">OYNA</a></div>`;
  },
  async yonetici(el) { await yoneticiSayfa(el); },
  iletisim(el) {
    // (k212) mesaj formu: oyun sunucusuna (ws.euroko.pro/iletisim) gider, oradan e-posta olarak yöneticiye iletilir
    const u = session?.user;
    el.innerHTML = `<div class="baslik-yazi">İletişim</div><div class="icerik-kutu">
      <p>Soru, öneri, hata bildirimi ya da ödeme sorunu için aşağıdaki formu doldur. Mesajın doğrudan yönetime ulaşır, cevabı yazdığın e-posta adresine gönderilir.</p>
      <form class="form iletisim-form" id="f-iletisim">
        <label>Adın / karakter adın<input name="ad" required minlength="2" maxlength="60" autocomplete="nickname"></label>
        <label>E-posta adresin<input type="email" name="eposta" required maxlength="120" autocomplete="email" value="${(u?.email || '').replace(/"/g, '')}"></label>
        <label>Konu<select name="konu"><option>Genel soru</option><option>Hata bildirimi</option><option>Ödeme / Knight Cash</option><option>Hesap sorunu</option><option>Öneri</option><option>Şikâyet</option></select></label>
        <label>Mesajın<textarea name="mesaj" required minlength="10" maxlength="4000" rows="6"></textarea></label>
        <input name="web" tabindex="-1" autocomplete="off" aria-hidden="true" style="position:absolute;left:-9999px;width:1px;height:1px;opacity:0">
        <button class="dugme">Mesajı gönder</button>
      </form>
      <p class="soluk"><a href="https://t.me/eurokopro" target="_blank" rel="noopener">Telegram grubumuza katıl</a>: clan bul, parti kur, duyuruları kaçırma. · <a href="https://www.instagram.com/eurokoweb" target="_blank" rel="noopener">Instagram'da takip et (@eurokoweb)</a></p></div>`;
    $('#f-iletisim', el).addEventListener('submit', async (e) => {
      e.preventDefault(); const f = e.target, d = Object.fromEntries(new FormData(f));
      if (d.web) return;   // bot tuzağı
      if (String(d.mesaj || '').trim().length < 10) return flash('Mesajın en az 10 karakter olmalı.');
      busy(f, true);
      // (k217) e-posta FormSubmit ile gider (sunucu firması SMTP'yi kapatıyor); oyun sunucusuna da yedek kayıt düşülür
      fetch('https://ws.euroko.pro/iletisim', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(d) }).catch(() => {});
      try {
        const r = await fetch('https://formsubmit.co/ajax/ssmseek@gmail.com', { method: 'POST', headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
          body: JSON.stringify({ Ad: d.ad, 'E-posta': d.eposta, Konu: d.konu, Mesaj: d.mesaj, email: d.eposta, _replyto: d.eposta, _subject: `[EUROKO İletişim] ${d.konu} — ${d.ad}`, _template: 'table', _captcha: 'false' }) });
        const j = await r.json().catch(() => ({}));
        if (r.ok && String(j.success) === 'true') { flash('Mesajın gönderildi. En kısa sürede e-posta ile dönüş yapacağız.', 'tamam'); f.reset(); }
        else if (/activat/i.test(j.message || '')) flash('Mesaj sistemi ilk kez kuruluyor; yönetici onayladıktan sonra mesajlar iletilecek. Lütfen biraz sonra tekrar dene.');
        else flash('Mesaj gönderilemedi, lütfen daha sonra tekrar dene.');
      } catch { flash('Bağlantı kurulamadı, lütfen daha sonra tekrar dene.'); }
      busy(f, false);
    });
  },
};

function passwordForm(el, title) {
  if (!session) return go('giris');
  el.innerHTML = `<div class="baslik-yazi">${title}</div><form class="form" id="f-yeni">
    <label>Yeni şifre<input type="password" name="p1" required minlength="6" autocomplete="new-password"></label>
    <label>Yeni şifre (tekrar)<input type="password" name="p2" required minlength="6" autocomplete="new-password"></label>
    <button class="dugme">Kaydet</button></form>`;
  $('#f-yeni', el).addEventListener('submit', async (e) => {
    e.preventDefault(); const f = e.target, d = Object.fromEntries(new FormData(f));
    if (d.p1 !== d.p2) return flash('Şifreler eşleşmiyor.');
    busy(f, true); const { error } = await sb.auth.updateUser({ password: d.p1 }); busy(f, false);
    if (error) flash(trErr(error)); else { flash('Şifren güncellendi.', 'tamam'); f.reset(); }
  });
}

async function login(e) {
  e.preventDefault(); const f = e.target, d = Object.fromEntries(new FormData(f));
  busy(f, true);
  // kullanıcı adı (ID) ya da e-posta: ID ise sunucu (giris_eposta) şifre doğruysa hesabın e-postasını verir
  const em = String(d.email || '').trim(); let email = em.includes('@') ? em : null;
  if (!email) { const r = await sb.rpc('giris_eposta', { p_id: em, p_sifre: d.password }); if (r.error) { busy(f, false); return flash(r.error.message); } email = r.data || `${em.toLowerCase()}@koweb.local`; }
  const { error } = await sb.auth.signInWithPassword({ email, password: d.password });
  busy(f, false);
  if (error) flash(trErr(error)); else { f.reset(); flash('Giriş yapıldı.', 'tamam'); if (['giris', 'kayit'].includes(current())) go('hesap'); }
}

import { siralamaSayfa, yoneticiSayfa, panelBagla } from './js/web-panel.js';
panelBagla({ sb, $, esc, fmt, flash, go: (p) => go(p), hashParam: () => hashParam(), oturum: () => session, loading });

// ───────── yönlendirme
const current = () => decodeURIComponent(location.hash.slice(1)).split('?')[0] || 'anasayfa';
const hashParam = () => new URLSearchParams(decodeURIComponent(location.hash.slice(1)).split('?')[1] || '');
const go = (p) => { if (decodeURIComponent(location.hash.slice(1)) === p) render(); else location.hash = p; };
function render() {
  const p = PAGES[current()] ? current() : 'anasayfa';
  document.querySelectorAll('#menu a').forEach((a) => a.classList.toggle('aktif', a.getAttribute('href') === '#' + p));
  const kh = $('#kahraman'); if (kh) kh.hidden = p !== 'anasayfa'; document.body.classList.toggle('ana', p === 'anasayfa');   // (k196) sinematik giriş yalnız ana sayfada
  const el = $('#icerik'); el.innerHTML = '';
  Promise.resolve(PAGES[p](el)).catch((err) => { el.innerHTML = '<p class="soluk">Bu bölüm yüklenemedi.</p>'; console.warn(err); });
  if (innerWidth <= 1000 && p !== 'anasayfa') $('#orta').scrollIntoView({ behavior: 'smooth' });
}
addEventListener('hashchange', render);

// (k197) oyuncu adına tıklayınca ekipmanı (kuşanılan eşyalar) oyundaki envanter penceresiyle açılır — herkese açık
document.addEventListener('click', (e) => { const a = e.target.closest?.('[data-ekipman]'); if (!a) return; e.preventDefault(); ekipmanAc(a.dataset.ekipman); });
// (k198) "Telefona yükle": oyunu uygulama gibi ana ekrana ekler (tam ekran). Android / bilgisayar Chrome: yükleme penceresi;
//   iPhone (Safari'de kod ile yüklenemez): adım adım yönerge
let kurIstek = null;
addEventListener('beforeinstallprompt', (e) => { e.preventDefault(); kurIstek = e; });
const yuklu = () => matchMedia('(display-mode: fullscreen), (display-mode: standalone)').matches || navigator.standalone === true;
addEventListener('appinstalled', () => { kurIstek = null; document.getElementById('kh-yukle')?.setAttribute('hidden', ''); flash('EUROKO ana ekranına eklendi. Simgesinden açınca tam ekran açılır.', 'tamam'); });
document.addEventListener('click', async (e) => {
  if (!e.target.closest?.('#kh-yukle')) return;
  if (kurIstek) { const k = kurIstek; kurIstek = null; k.prompt(); try { await k.userChoice; } catch {} return; }
  const ua = navigator.userAgent, ios = /iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1), android = /Android/.test(ua);
  const adim = ios
    ? ['Safari\'de ekranın altındaki <b>Paylaş</b> düğmesine dokun (yukarı oklu kare). Chrome\'daysan adres çubuğundaki paylaş simgesine dokun.', 'Listeyi aşağı kaydır, <b>Ana Ekrana Ekle</b>\'yi seç.', 'Sağ üstteki <b>Ekle</b>\'ye dokun.', 'Ana ekrandaki <b>EUROKO</b> simgesinden aç: oyun tam ekran, uygulama gibi açılır.']
    : android
      ? ['Chrome\'da sağ üstteki <b>⋮</b> menüsüne dokun.', '<b>Uygulamayı yükle</b> ya da <b>Ana ekrana ekle</b>\'yi seç.', 'Ana ekrandaki <b>EUROKO</b> simgesinden aç: oyun tam ekran açılır.']
      : ['Chrome ya da Edge\'de adres çubuğunun sağındaki <b>yükle</b> simgesine tıkla (ya da menü → <b>EUROKO\'yu yükle</b>).', 'Masaüstündeki <b>EUROKO</b> kısayolundan aç: oyun kendi penceresinde açılır.'];
  const M = document.createElement('div'); M.className = 'ek-modal';
  M.innerHTML = `<div class="ek-kutu yk-kutu" role="dialog" aria-modal="true" aria-label="Ana ekrana ekle"><div class="ek-bas"><b>Ana ekrana ekle</b><button type="button" class="ek-kapat" aria-label="Kapat">✕</button></div>
    <ol class="yk-adim">${adim.map((a) => `<li>${a}</li>`).join('')}</ol><p class="ek-not">İndirme yok: yalnız bir kısayol eklenir, oyun her açılışta en güncel hâliyle gelir.</p></div>`;
  M.addEventListener('click', (ev) => { if (ev.target === M || ev.target.closest('.ek-kapat')) M.remove(); });
  document.body.append(M); M.querySelector('.ek-kapat').focus();
});
function yukleGorunum() { const b = document.getElementById('kh-yukle'); if (b) b.hidden = yuklu(); }
yukleGorunum();

function ekipmanAc(ad) {
  document.querySelector('.ek-modal')?.remove();
  const M = document.createElement('div'); M.className = 'ek-modal';
  M.innerHTML = `<div class="ek-kutu" role="dialog" aria-modal="true" aria-label="${esc(ad)} ekipmanı">
    <div class="ek-bas"><b>${esc(ad)}</b><button type="button" class="ek-kapat" aria-label="Kapat">✕</button></div>
    <iframe src="envanter.html?ad=${encodeURIComponent(ad)}" title="${esc(ad)} ekipmanı"></iframe>
    <p class="ek-not">Kuşanılan eşyalar görünür. Eşyanın üstüne gel ya da dokun, bilgisi açılır.</p></div>`;
  const kapat = () => { M.remove(); removeEventListener('keydown', tus); removeEventListener('message', boy); };
  const tus = (e) => { if (e.key === 'Escape') kapat(); };
  const fr = M.querySelector('iframe');
  const boy = (e) => { if (e.source === fr.contentWindow && e.data?.tur === 'envanter-boy') fr.style.height = Math.min(e.data.h, innerHeight - 120) + 'px'; };
  M.addEventListener('click', (e) => { if (e.target === M || e.target.closest('.ek-kapat')) kapat(); });
  addEventListener('keydown', tus); addEventListener('message', boy);
  document.body.append(M); M.querySelector('.ek-kapat').focus();
}

// ───────── yan kutular
async function sideStats() {
  const cnt = async (nation) => { let q = sb.from('ranking').select('*', { count: 'exact', head: true }); if (nation) q = q.eq('nation', nation); const { count } = await q; return count; };
  const [srv, all, k, e, top] = await Promise.all([
    sb.from('servers').select('is_open').eq('id', 1).maybeSingle(), cnt(), cnt(1), cnt(2),
    sb.from('kral').select('ulus,ad').then(({ data }) => [data?.filter((r) => r.ulus === 1) || [], data?.filter((r) => r.ulus === 2) || []], () => [[], []]),
  ]).catch(() => [null, null, null, null, [[], []]]);
  const open = srv?.data?.is_open;
  $('#b-sunucu').innerHTML = open == null ? '?' : open ? '<span class="acik">Açık</span>' : '<span class="kapali">Kapalı</span>';
  { const kk = k || 0, ee = e || 0, t = kk + ee; if (t) { const kp = Math.round(kk * 100 / t); $('#uo-k').style.width = kp + '%'; $('#uo-e').style.width = (100 - kp) + '%'; $('#uo-kp').textContent = '%' + kp; $('#uo-ep').textContent = '%' + (100 - kp); } }
  $('#b-toplam').textContent = all ?? '—'; $('#b-karus').textContent = k ?? '—'; $('#b-elmo').textContent = e ?? '—';
  $('#kral-1').textContent = top[0].map((r) => r.ad).filter(Boolean).join(', ') || '—'; $('#kral-2').textContent = top[1].map((r) => r.ad).filter(Boolean).join(', ') || '—';
  $('#anket').innerHTML = '<p class="soluk">Şu anda aktif anket yok.</p>';
}

// oyundaki kullanıcılar: oyunun genel kanalına izleyici olarak katıl (kendimizi göstermeden)
const online = new Map(); const onlineUlus = {};
// (k181) oyun sunucusu botları da oyundakiler sayısına eklenir (https://ws.euroko.pro/sayi)
const botSay = { 1: 0, 2: 0 };
const toplamOnline = () => online.size + botSay[1] + botSay[2], ulusOnline = (u) => (onlineUlus[u] || 0) + botSay[u];
function botSayGetir() { fetch('https://ws.euroko.pro/sayi').then((r) => r.json()).then((j) => { botSay[1] = Number(j.karus) || 0; botSay[2] = Number(j.elmo) || 0; const x = $('#b-online'); if (x) x.textContent = fmt(toplamOnline()); }).catch(() => {}); }
botSayGetir(); setInterval(botSayGetir, 30000);
const gmIdleri = new Set(); sb.from('gms').select('char_id').then(({ data }) => data?.forEach((r) => gmIdleri.add(Number(r.char_id))), () => {});
function watchOnline() {
  const ch = sb.channel('oyun:genel', { config: { presence: { key: 'panel-' + Math.random().toString(36).slice(2) } } });
  ch.on('presence', { event: 'sync' }, () => {
    online.clear();
    for (const [key, metas] of Object.entries(ch.presenceState())) if (metas[0]?.name && !metas[0]?.gm && !gmIdleri.has(Number(key))) online.set(key, metas[0]);   // GM'ler listelenmez
    onlineUlus[1] = onlineUlus[2] = 0; for (const m of online.values()) if (onlineUlus[m.nation] != null) onlineUlus[m.nation]++;
    $('#b-online').textContent = fmt(toplamOnline());
  }).subscribe();
}

// ───────── oturum
function applySession(s) {
  session = s;
  document.querySelectorAll('[data-only="uye"]').forEach((el) => (el.hidden = !s));
  document.querySelectorAll('[data-only="misafir"]').forEach((el) => (el.hidden = !!s));
  $('#gm-menu').hidden = true;
  if (s) sb.rpc('web_gm_mi').then(({ data }) => { $('#gm-menu').hidden = !data; if (!data && current() === 'yonetici') go('anasayfa'); }, () => {});
  if (s) sb.from('profiles').select('account').eq('id', s.user.id).maybeSingle().then(({ data }) => { $('#hesap-adi').textContent = data?.account || s.user.email; });
}
sb.auth.onAuthStateChange((ev, s) => {
  const was = !!session; applySession(s);
  if (ev === 'PASSWORD_RECOVERY') go('yeni-sifre');
  else if (was !== !!s && ['hesap', 'giris', 'kayit', 'sifre-degis'].includes(current())) render();
});
$('#f-giris-kisa').addEventListener('submit', login);
$('#cikis').addEventListener('click', async (e) => { e.preventDefault(); await sb.auth.signOut(); go('anasayfa'); });

// Arayüzü önce çiz: Supabase oturum kontrolü ağ/yerel depolama nedeniyle
// gecikse bile giriş ekranı boş kalmasın.
applySession(null);
render();
sideStats().catch((err) => console.warn('Yan panel verileri yüklenemedi:', err));
try { watchOnline(); } catch (err) { console.warn('Çevrimiçi kullanıcı bağlantısı kurulamadı:', err); }
try { bannerFx(); } catch (err) { console.warn('Üst banner efektleri başlatılamadı:', err); }

// Oturum kontrolü arka planda yapılır; hata giriş formunu engellemez.
sb.auth.getSession()
  .then(({ data, error }) => {
    if (error) throw error;
    applySession(data?.session || null);
  })
  .catch((err) => {
    console.warn('Supabase oturum kontrolü başarısız:', err);
    flash('Oturum bilgisi alınamadı. Giriş ekranını kullanarak tekrar deneyebilirsin.');
  });

// üst banner kıvılcımları: solda altın (savaşçının mızrağı), sağda mavi (orkun baltası) ışıltılar ve küçük şimşekler
function bannerFx() {
  const c = document.querySelector('.bn-fx'); if (!c || matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  const ctx = c.getContext('2d'); let w = 0, h = 0, P = [], son = 0, gorunur = true;
  const R = (a, b) => a + Math.random() * (b - a);
  const boyut = () => { const r = c.getBoundingClientRect(), d = Math.min(devicePixelRatio || 1, 2); w = r.width; h = r.height; c.width = Math.round(w * d); c.height = Math.round(h * d); ctx.setTransform(d, 0, 0, d, 0, 0); };
  boyut(); addEventListener('resize', boyut);
  new IntersectionObserver((e) => { gorunur = e[0]?.isIntersecting; }).observe(c);
  const dogur = (t) => { const mavi = t === 'mavi', altin = t === 'altin';
    return { x: (mavi ? R(.72, .95) : altin ? R(.06, .4) : R(0, 1)) * w, y: (mavi ? R(.38, .82) : altin ? R(.3, .8) : R(.4, 1)) * h, vx: R(-.35, .35), vy: R(-1, -.25),
      om: R(30, 100), max: 100, r: R(.5, 2.2), renk: mavi ? '80,195,255' : altin ? '255,203,101' : '255,160,90', kor: t === 'kor', f: R(0, 6.28) }; };
  const simsek = (x, y, mavi) => { ctx.save(); ctx.beginPath(); let px = x, py = y; ctx.moveTo(px, py); for (let i = 0; i < 5; i++) { px += R(-10, 10); py += R(-9, 9); ctx.lineTo(px, py); }
    ctx.strokeStyle = mavi ? 'rgba(105,210,255,.7)' : 'rgba(255,222,130,.55)'; ctx.shadowColor = mavi ? '#59caff' : '#ffd06b'; ctx.shadowBlur = 12; ctx.lineWidth = R(.6, 1.5); ctx.stroke(); ctx.restore(); };
  const kare = (now) => {
    requestAnimationFrame(kare);
    if (!gorunur || document.hidden || now - son < 30) return;
    const dt = Math.min((now - son) / 16.67 || 1, 2.5); son = now;
    ctx.clearRect(0, 0, w, h); ctx.globalCompositeOperation = 'lighter';
    if (Math.random() < .55) P.push(dogur('mavi')); if (Math.random() < .4) P.push(dogur('altin')); if (Math.random() < .18) P.push(dogur('kor'));
    if (P.length > 140) P.splice(0, P.length - 140);
    for (const p of P) { p.om -= dt; p.x += p.vx * dt + Math.sin(now / 800 + p.f) * .15; p.y += p.vy * dt;
      const a = Math.max(0, Math.min(1, p.om / p.max)) * .8; ctx.fillStyle = `rgba(${p.renk},${a})`; ctx.shadowBlur = p.kor ? 5 : 12; ctx.shadowColor = `rgba(${p.renk},.8)`;
      ctx.beginPath(); ctx.arc(p.x, p.y, p.r, 0, Math.PI * 2); ctx.fill(); }
    P = P.filter((p) => p.om > 0); ctx.shadowBlur = 0;
    if (Math.random() < .1) simsek(R(.78, .93) * w, R(.45, .72) * h, true);
    if (Math.random() < .05) simsek(R(.12, .35) * w, R(.42, .68) * h, false);
    ctx.globalCompositeOperation = 'source-over';
  };
  requestAnimationFrame(kare);
}
