ASGARD – Yeni Supabase bağlantı yaması

Bu yama, mevcut güvenlik yamalı WebKO paketinin üzerine uygulanır.

Hedef Supabase projesi: vjduauwcxpnlxztvjdin
API URL: https://vjduauwcxpnlxztvjdin.supabase.co

Yapılanlar:
- Eski, kaynak koda gömülü Supabase proje URL'si yeni proje URL'siyle değiştirildi.
- Tarayıcıda kullanılmak üzere yeni projenin publishable API anahtarı güncellendi. Bu anahtar gizli service_role anahtarı değildir.
- zones Storage URL'leri yeni projeye yönlendirildi.
- ko-manifest.json içinde değişen takipli dosyaların boyut/MD5 bilgileri güncellendi.

Uygulama:
1. Mevcut ASGARD_WebKO_final_security_patch.zip paketini ayrı bir klasöre çıkarın.
2. Bu yama ZIP'ini aynı klasöre çıkarıp dosyaların üzerine yazın.
3. Yayına almadan önce yeni Supabase Storage içindeki zones nesnelerinin aktarılmış olması gerekir. Şu an bu yama dosyaları yüklemez.
4. Sonra Cloudflare Pages'e deploy edin.

Not: Bu işlem Cloudflare'a otomatik deploy yapmaz.
