# Veritabanı geçişi: Supabase (Frankfurt) → VDS (İstanbul)

Durum (16 Aralık 2026): VDS'te self-host Supabase çalışıyor (api.euroko.pro), eski projenin tam kopyası yüklü ve doğrulandı
(satır / indeks / kural / yetki sayıları birebir). `oyun.html?yeni=1` ile denenebilir. Gerçek oyuncular hâlâ eski projede.
Yedek: her 6 saatte bir /var/backups/asgard (yerel). Harita/ses dosyaları (Storage "zones", 1,5 GB) ilk geçişte ESKİ projede kalır.

## Geçişten önce (hazırlık, canlıya dokunmaz)
1. db-ayar.sh çalıştırıldı mı (bellek, track_functions) — sonucu doğrula.
2. Yedeğin sunucu DIŞINA kopyası kararı (bulut depolama ya da düzenli indirme).
3. Yeni sistemde kayıt (signup) + giriş + şifre kuralları denemesi: hizli_kayit_onay tetikleyicisi, e-posta onayı, jeton süresi.
4. Realtime (mob_instances, loot_boxes, parti, takas…) yeni sistemde uçtan uca deneme (iki hesap).
5. Oyun sunucusu için yeni ortam değerleri: SUPABASE_URL=http://127.0.0.1:8000, yeni publishable anahtar, YENİ secret key
   (ortam dosyasına kullanıcı elle yazar; sohbete yapıştırılmaz). sv_* fonksiyonları kopyada var, service_role yetkisi aynı.
6. 500 oyunculu yük denemesi yeni veritabanına karşı.
7. pg_cron işi (pazar_cevrimdisi_kapat) çalışıyor mu kontrol.
8. asgard-bot-tick Edge Function: kullanılıyor mu (bot_registry=0) — kullanılmıyorsa taşıma yok.

## Geçiş günü (≈30 dk bakım)
1. Duyuru (oyun içi + site). Oyuncuların az olduğu saat.
2. Siteye bakım modu: yeni girişler kapalı; bağlı oyuncuların düşmesi için 3 dk bekle (game_sessions boşalır).
3. Eski projeden SON kopya: veri-kopyala.sh yeniden çalıştırılır (yeni taraf baştan yüklenir; hesaplar önce). Sayım + yapı raporu doğrulanır.
4. Oyun sunucusu ortamı yeni değerlere çevrilir, asgard servisi yeniden başlatılır.
5. web/js/config.js: varsayılan YENİ API; önbellek sürümü artırılır; push → Cloudflare Pages.
6. Bakım modu kapatılır. İlk giriş: GM karakteriyle uçtan uca deneme (giriş, mob, skill, pazar, parti).
7. İlk saat: sağlık sayaçları, hata günlüğü, yedek zamanlayıcı izlenir.

## Geri dönüş
config.js varsayılanı eski projeye çevrilir (push). DİKKAT: geçişten sonra yeni sistemde yapılan karakter ilerlemesi eski projede YOKTUR;
geri dönüş yalnızca ilk saatlerde ve oyuncuya ilerleme kaybı uyarısıyla yapılır. Eski proje geçişten sonra en az 14 gün SİLİNMEZ.

## Sonrası
- Oyuncular bir kez yeniden giriş yapar (jeton gizli anahtarı değişti); şifre özetleri kopyalandığı için şifreler aynıdır.
- Aşama 2: Storage "zones" dosyalarının VDS'e taşınması (ayrı iş).
- Oyun sunucusu ↔ veritabanı arası ağ gecikmesi ≈ 0; sv_* yolları localhost'tan çalışır.
