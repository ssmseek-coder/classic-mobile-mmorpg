# ASGARD geliştirme akışı

- Tek kanonik geliştirme dalı `main` dalıdır.
- Kullanıcı açıkça istemedikçe özellik dalı, kopya dal veya Pull Request açılmaz; sonraki geliştirmeler doğrudan `main` üzerinde yapılır.
- Her mantıksal değişiklik küçük ve açıklayıcı bir commit ile kaydedilir.
- Supabase migration'ları önce kaynak koduna eklenir ve test ortamında doğrulanır. Kullanıcının açık onayı olmadan üretim veritabanında migration çalıştırılmaz.
- Cloudflare Pages canlı deploy'u kullanıcı açıkça onaylamadan yapılmaz.
- Test edilmemiş özellikler tamamlanmış gibi raporlanmaz; kaynak entegrasyonu, DB doğrulaması ve cihaz testi ayrı ayrı belirtilir.
