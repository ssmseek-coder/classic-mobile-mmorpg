# Oyun sunucusu tasarımı (500+ eşzamanlı oyuncu)

Durum: TASARIM (canlı oyuna dokunmaz). Hedef: Türkiye'deki oyuncular için düşük gecikme, 500+ eşzamanlı oyuncu.

## 1. Şu anki yapı ve darboğazlar (ölçülmüş / koddan okunmuş)

| Konu | Şimdi | 500 oyuncuda sorun |
|---|---|---|
| Konum yayını | `net.js`: her istemci 50 ms'de bir (20 Hz) `pos` mesajını Supabase Realtime `bolge:<zone>` kanalına yayınlar | Aynı haritada N oyuncu = N×20 mesaj/sn, her biri N kişiye iletilir. 500 kişide saniyede milyonlarca teslimat; Supabase Realtime kaldıramaz. |
| Alan filtresi | Yok, kanaldaki herkes herkesi alır | Yük N² büyür |
| Mob durumu | `mob_instances` tablosu + `postgres_changes`, ayrıca istemciler birbirine `mob` yayını yapar | Her mob güncellemesi veritabanı yazımı + tüm haritaya dağıtım |
| Vuruş / savaş | RPC: `_mob_hit`, `mob_strike`, `skill_use` (Supabase, Micro plan) | Ortalama 100–500 ms, tepe 5–8 sn |
| Konum kaydı | 5 sn'de bir `characters` UPDATE | 500 oyuncu = 100 yazma/sn; tek başına sorun değil |
| Hile denetimi | Sunucuda sınırlı (`ko98.hile_log`, `_hiz_izle`, `_mob_hit` konum kontrolü) | Merkezi değil |

Sonuç: darboğaz veritabanından çok **Realtime yayını (N² konum trafiği)** ve **her eylemin RPC olması**.

## 2. Hedef mimari

```
Oyuncu (tarayıcı) ──WebSocket──► Cloudflare ──► Oyun sunucusu (Türkiye VPS, Node.js)
                                                   │  harita başına bir döngü (zone loop)
                                                   │  bellekte: oyuncu konumu, mob, hız/menzil denetimi
                                                   ▼
                                             Supabase (Frankfurt): kalıcı veri
                                             (karakter, envanter, klan, pazar, premium)
```

- **Tek WebSocket**: istemci oyun sunucusuna tek bağlantı açar (Supabase JWT ile kimlik doğrulama; sunucu JWT'yi Supabase'in JWKS anahtarıyla doğrular).
- **Harita başına döngü** (`zone`): 10–20 Hz tick, bellekte oyuncu/mob durumu. Birden çok harita tek süreçte; yük artarsa harita başına süreç.
- **Alan filtresi (AOI)**: harita ızgaraya bölünür (ör. 64×64 birim hücre). Oyuncu yalnızca kendi hücresi ve komşu hücrelerdeki oyuncu/mobları alır. Yük N² yerine N×(yakındaki sayısı).
- **Mesaj sıklığı**: istemci konumu 10 Hz yerine hareket değiştiğinde en fazla 10 Hz gönderir; sunucu yakın oyunculara 10 Hz, uzaktakilere 2–3 Hz iletir. İstemci arada interpolasyon yapar.
- **Delta yayını**: değişmeyen alan gönderilmez; konumlar nicemlenmiş (0,1 birim) ve ikili/kısa JSON.
- **Hile denetimi sunucuda**: hız tavanı (5,25 birim/sn × buff çarpanı), ışınlanma ancak sunucu olayıyla, saldırı menzili ve saldırı hızı sunucu konumuyla; ihlal → `hile_log`.

## 3. Veri yazma kuralları

Bellekte tutulur, toplu yazılır:
- Konum, can/mana yenilenmesi, yön: 10–30 sn'de bir ve çıkışta (`characters`).
- **Anında yazılan olaylar** (çökmede kayıp istenmez): item düşme/alma, takas, pazar, satın alma (PUS/Premium), seviye atlama, altın değişimi, ölüm, görev tamamlama.
- Oyun sunucusu çökerse: son toplu yazmadan sonraki hareketler kaybolur; önemli olaylar zaten yazılmıştır.

Supabase'e erişim: servis anahtarı yalnızca oyun sunucusunda (ortam değişkeni), istemciye asla verilmez. İstemci doğrudan sadece okuma/giriş/envanter RPC'lerini kullanmaya devam eder.

## 4. Aşamalar

1. **Ölçüm** (başladı): `track_functions` açıldı; yavaş fonksiyonlar `pg_stat_user_functions` ile izlenir.
2. **Konum + görünürlük**: oyun sunucusu iskeleti, WebSocket protokolü, harita döngüsü, AOI, konum yayını. İstemcide `net.js` yerine yeni bir taşıma katmanı (özellik bayrağı ile; test haritasında açılır).
3. **Mob + savaş**: mob doğma/AI/hasar/EXP/drop mantığının sunucuya taşınması; `_mob_hit` ve `skill_use` hesaplarının birebir karşılığı; eski RPC yolu geri dönüş olarak kalır.
4. **Yük testi**: 500 sahte istemci (bot) ile ölçüm; hedef: tick süresi < 50 ms, p95 gecikme < 80 ms.

Her aşama bayrakla açılıp kapanır; sorun çıkarsa eski yola (Supabase Realtime) dönülür.

## 5. Sunucu kiralama (özet)

Türkiye (İstanbul) VPS/dedicated: 4–8 adanmış yüksek saat hızlı vCPU, 16 GB RAM, 100–200 GB NVMe, 1 Gbps sınırsız trafik, DDoS koruması, saatlik yedek. Önüne Cloudflare (gerçek IP gizlenir). Yük testi sonucuna göre büyütme.

## 6. Açık riskler

- Supabase Realtime'ın mevcut kullanımı (klan, duello, kral duyurusu vb.) bu aşamada kalır; yalnızca bölge konum/mob trafiği taşınır.
- Oyun mantığının (hasar formülleri, drop, EXP, parti paylaşımı) iki yerde (SQL ve Node) olması geçiş sürecinde tutarsızlık riski doğurur; aşama 3'te tek kaynağa (oyun sunucusu) indirilir ve testle doğrulanır.
- Tarayıcıdaki mobil bağlantı kopmaları: yeniden bağlanma ve durum eşitleme (snapshot) gerekir.

## Savaş taşıma analizi (18:00, 16 Aralık)

Okunan canlı fonksiyonlar: `_mob_hit` (10 KB), `mob_strike` (3,5 KB), `skill_use`+`_skill_use_ic` (40 KB), `regen` (4 KB).

`_mob_hit` tek vuruşta şunları yapıyor: isabet/hasar zarı, element hasarı, Disarm, mob HP; ÖLÜMDE ayrıca EXP çarpanları
(kostüm, premium, klan, kral, etkinlik, logos), parti EXP, görev sayacı, pet EXP, seviye atlama, drop tablosu + item grupları,
loot sandığı, Chaos Stone duyurusu, yumurta mob silme; her vuruşta silah aşınması ve karakter satırı yazımı.

Sonuç: "hepsini Node'a yeniden yazmak" yüksek hata riski taşır (kurallar SQL'de yaşıyor, cihazda test edilemiyor).

### Önerilen melez model
- Sunucu belleği: mob HP / ölüm / yeniden doğma, vuruş zarı ve hasar (sık olan kısım), oyuncu can/mana yenilenmesi.
- SQL'de kalan: ÖLÜM olayı (EXP, drop, görev, parti, pet, seviye) — vuruş başına değil, öldürme başına 1 çağrı.
- Karakter satırı yazımı toplu (örn. 10 sn) + kritik olaylarda anında.
- Aşama sırası: (1) mob durumu bellekte + client'a sunucudan yayın, (2) hasar zarı sunucuda, (3) can/mana yetkisi, (4) skill_use.
- Her aşama bayrak arkasında, önce tek test haritasında.
