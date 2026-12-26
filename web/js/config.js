// Supabase bağlantısı (yayınlanabilir anahtar — tarayıcıda görünmesi normaldir; yetkiler RLS ile korunur)
// Yerel kurulum (KO-YEREL paketi): site localhost'tan açılınca bilgisayardaki Supabase'e (supabase start, 127.0.0.1:54321) bağlanır.
//   Anahtar: Supabase CLI'nin herkese açık yerel "anon" anahtarı; farklıysa tarayıcı konsolunda localStorage.setItem('ko-yerel-key', '<anahtar>').
const YEREL = /^(localhost|127\.0\.0\.1)$/.test(location.hostname);
const YEREL_ANON = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6ImFub24iLCJleHAiOjE5ODM4MTI5OTZ9.CRXP1A7WOeoJeXxjNni43kdQwgnWNReilDMblYTn_I0';
const yerelAyar = (k) => { try { return localStorage.getItem(k); } catch { return null; } };
// GEÇİŞ TAMAM (16.12.2026): varsayılan VDS'teki yeni Supabase (api.euroko.pro). Acil geri dönüş: oyun.html?yeni=0 (sekmeye özel) → eski proje.
const YENI = (() => { try { const q = new URLSearchParams(location.search).get('yeni'); if (q === '0') sessionStorage.setItem('ko-yeni-api', '0'); else if (q === '1') sessionStorage.removeItem('ko-yeni-api'); return sessionStorage.getItem('ko-yeni-api') !== '0'; } catch { return true; } })();
export const YENI_API = YENI;
// Harita/ses/tablo dosyaları (Storage 'zones' kovası) şimdilik eski Supabase'te kalır; yeni API denemesinde de oradan okunur
// (k312) *.supabase.co bazı ülkelerde internet sağlayıcısınca engelleniyor (Hindistan, BAE …): doğrudan erişilemezse dosyalar kendi alan
//   adımızdaki yedek yoldan (Cloudflare, functions/storage/…) alınır. Karar tarayıcıda saklanır; ilk açılışta arka planda sınanır.
const DEPO_ASIL = 'https://vjduauwcxpnlxztvjdin.supabase.co';
const DEPO_VEKIL = !YEREL && yerelAyar('ko-depo-vekil') === '1';
export const DEPO_URL = DEPO_VEKIL ? location.origin : DEPO_ASIL;
export const ZONES_URL = YEREL ? './zones' : DEPO_URL + '/storage/v1/object/public/zones';
export function depoVekileGec() { try { if (DEPO_VEKIL || YEREL || sessionStorage.getItem('ko-depo-gecti')) return false; localStorage.setItem('ko-depo-vekil', '1'); sessionStorage.setItem('ko-depo-gecti', '1'); } catch { return false; } location.reload(); return true; }
if (!YEREL && !DEPO_VEKIL && typeof window !== 'undefined') setTimeout(() => {   // arka plan sınaması: ağ hatası (DNS engeli) → yedek yola geç
  const c = new AbortController(), t = setTimeout(() => c.abort(), 8000);
  fetch(DEPO_ASIL + '/storage/v1/object/public/zones/esya/zirh.tsv', { method: 'HEAD', mode: 'cors', cache: 'no-store', signal: c.signal })
    .then(() => clearTimeout(t)).catch(() => { clearTimeout(t); fetch(location.origin + '/storage/v1/object/public/zones/esya/zirh.tsv', { method: 'HEAD', cache: 'no-store' }).then((r) => { if (r.ok) depoVekileGec(); }).catch(() => {}); });
}, 1500);
export const SUPABASE_URL = YEREL ? (yerelAyar('ko-yerel-url') || 'http://127.0.0.1:54321') : YENI ? 'https://api.euroko.pro' : 'https://vjduauwcxpnlxztvjdin.supabase.co';
export const SUPABASE_KEY = YEREL ? (yerelAyar('ko-yerel-key') || YEREL_ANON) : YENI ? 'sb_publishable_PGEQl8iUWDBiqNTqitvz01_GW24t5tW' : 'sb_publishable_KJe03ql9wFwzRnewEGlIoA_HRvUZDJl';
export const YEREL_KURULUM = YEREL;

// Dünya seçimi: oyun.html?sunucu=98 → 1299 test dünyası (Supabase "ko98" şeması + ayrı gerçek zamanlı kanallar); ?sunucu=0 → ana dünya.
// Seçim sekmeye özeldir (sessionStorage): sayfalar arası geçişte (bölge değişimi, yeniden yükleme) korunur; diğer sekmeleri ve ana siteyi etkilemez.
// (14.12) Ana sunucu artık 1299 (ko98): her sayfa 1299 dünyasını açar, eski ana dünyaya (public şeması) giriş kapalı.
function dunyaSec() {
  try { sessionStorage.setItem('ko-dunya', 'ko98'); } catch {}
  return true;
}
function dunyaSecEski() {   // eski seçim mantığı (?sunucu=98 / 0) — kullanılmıyor
  let q = null; try { q = new URLSearchParams(location.search).get('sunucu'); } catch {}
  try {
    if (q === '98') sessionStorage.setItem('ko-dunya', 'ko98');
    else if (q === '0' || q === 'ana') sessionStorage.removeItem('ko-dunya');
    return sessionStorage.getItem('ko-dunya') === 'ko98';
  } catch { return q === '98'; }
}
export const DUNYA_98 = dunyaSec();
export const DUNYA_SEMA = DUNYA_98 ? 'ko98' : 'public';
// 1299 dünyasında karakter kimlikleri ana dünyayla çakışır: karaktere bağlı yerel ayarlar (ko-…-<id>, ör. kısayol sayfaları) ayrı anahtarda tutulur
if (DUNYA_98) {
  try {
    const S = Storage.prototype, RX = /^ko-.+-\d+$/, cevir = (k) => (typeof k === 'string' && RX.test(k) ? 'k98:' + k : k);
    for (const ad of ['getItem', 'setItem', 'removeItem']) {
      const asil = S[ad];
      S[ad] = function (k, ...r) { return asil.call(this, this === globalThis.localStorage ? cevir(k) : k, ...r); };
    }
  } catch {}
}
/** createClient seçeneklerine veritabanı şemasını ekler (ana dünyada seçenekler aynen döner) */
export const dunyaSecenek = (o = {}) => (DUNYA_98 ? { ...o, db: { ...(o.db || {}), schema: DUNYA_SEMA } } : o);
/** 1299 dünyasında gerçek zamanlı kanalları ayırır ("k98:" öneki) ve postgres_changes aboneliklerini ko98 şemasına çevirir; ana dünyada istemciye dokunmaz */
export function dunyaSar(sb) {
  if (!DUNYA_98 || !sb || sb.dunyaSema) return sb;
  sb.dunyaSema = DUNYA_SEMA;
  const kanal0 = sb.channel.bind(sb);
  sb.channel = (ad, ...a) => {
    const c = kanal0(`k98:${ad}`, ...a), on0 = c.on.bind(c);
    c.on = (tip, f, ...r) => on0(tip, tip === 'postgres_changes' && f && f.schema === 'public' ? { ...f, schema: DUNYA_SEMA } : f, ...r);
    return c;
  };
  return sb;
}
