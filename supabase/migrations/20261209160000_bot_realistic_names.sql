-- Bot adları gerçek oyuncu adlarına çevrildi (karar: botlar oyuncu gibi görünecek; ilerleyen süreçte kaldırılacak).
update public.bot_registry b set name = n.name, state = b.state - 'announced' - 'meta_at'
from (values
  ('bot:moradon:01','KaraKartal'), ('bot:moradon:02','MaviEjder'), ('bot:moradon:03','Demirhan'), ('bot:moradon:04','Zeynox'),
  ('bot:moradon:05','Tufan'), ('bot:moradon:06','Ayaz'), ('bot:moradon:07','Yigithan'), ('bot:moradon:08','Barkin'),
  ('bot:moradon:09','Volkan'), ('bot:moradon:10','OrkunKO')) as n(id, name)
where b.id = n.id;
