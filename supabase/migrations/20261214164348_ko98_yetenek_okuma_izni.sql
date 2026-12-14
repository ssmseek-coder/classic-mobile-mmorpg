-- ko98: istemci (yetenek penceresi, kısayol çubuğu) yetenek verisini okuyabilsin.
-- Canlıda apply_migration ile uygulandı (sürüm 20261214164348, ad: ko98_yetenek_okuma_izni).
--
-- RLS politikaları (client_read_public_game_data) ko98'e klonlanmıştı ama tabloların SELECT yetkisi yoktu;
-- bu yüzden istemci ko98 yeteneklerini okuyamayıp ana dünyanın eski numaralarına düşüyordu
-- (Sprint: ana dünyada 202002, 1299'da 202001 → sunucu "Bu yetenek tanımlı değil." diyordu).
-- Yalnızca ko98 şeması ve yalnızca giriş yapmış oyuncular (anon yok). public şemasına dokunulmaz.
-- İstemci sorgusu: yetenek 984 satır, magic 987 satır (PostgREST 1000 satır sınırının altında).
--
-- Geri alma: revoke select on table ko98.yetenek, ko98.magic from authenticated;
grant select on table ko98.yetenek to authenticated;
grant select on table ko98.magic to authenticated;
