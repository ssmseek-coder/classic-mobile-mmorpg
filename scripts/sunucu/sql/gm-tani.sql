-- (k222) GM listesi hatası ("column g.created_at does not exist") + GM sandık tanısı
alter table ko98.gms add column if not exists created_at timestamptz not null default now();
alter table ko98.gms add column if not exists ekleyen bigint;

select 'GM: ' || c.name || ' zone=' || coalesce(c.zone, '-') || ' gm_damage=' || coalesce(c.gm_damage::text, '-')
  || ' | son 30 dk GM sandığı=' || (select count(*) from ko98.loot_boxes b where b.owner = c.id and b.created_at > now() - interval '30 minutes')
  || ' (Ronark=' || (select count(*) from ko98.loot_boxes b where b.owner = c.id and b.zone = 'freezone_b' and b.created_at > now() - interval '30 minutes') || ')'
  || ' | son 30 dk tüm sandık=' || (select count(*) from ko98.loot_boxes b where b.created_at > now() - interval '30 minutes')
  || ' | mob_drop_liste=' || (select count(*) from pg_proc where proname = 'mob_drop_liste')
from ko98.characters c where c.id in (select char_id from ko98.gms);
