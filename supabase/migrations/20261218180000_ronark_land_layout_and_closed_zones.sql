-- Ronark Land (freezone_b): kapali yan poligonlar, server guard ve normal mob spawn sadeleştirmesi.
-- Atross (1402), Riote (1311) ve boss=1 türleri aynen korunur.
-- Normal tür başına tek spawn noktası; nokta başına 5 mob.
-- Referans: kullanıcı tarafından verilen Ronark Land haritası; 2048x2048 oyun koordinatına ölçeklenmiştir.

CREATE OR REPLACE FUNCTION ko98._ronark_land_closed_point(p_x real, p_z real)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
SET search_path TO 'pg_catalog'
AS $function$
  SELECT
    point(p_x::double precision, p_z::double precision) <@ polygon
      '((2,2046),(998,2046),(998,1234),(864,1192),(754,1184),(683,1108),(579,1137),(463,1140),(369,1194),(180,1293),(2,1293))'
    OR
    point(p_x::double precision, p_z::double precision) <@ polygon
      '((998,728),(1132,768),(1240,810),(1375,888),(1457,892),(1522,857),(1606,891),(1732,833),(2046,772),(2046,0),(998,0))';
$function$;

CREATE OR REPLACE FUNCTION ko98._ronark_land_block_character()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'ko98', 'pg_catalog'
AS $function$
BEGIN
  IF NEW.zone = 'freezone_b'
     AND NEW.x IS NOT NULL
     AND NEW.z IS NOT NULL
     AND ko98._ronark_land_closed_point(NEW.x, NEW.z) THEN
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE = 'Ronark Land: kapalı yan bölgeye giriş yasak.';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS zz_ronark_land_closed ON ko98.characters;
CREATE TRIGGER zz_ronark_land_closed
BEFORE INSERT OR UPDATE OF zone, x, z ON ko98.characters
FOR EACH ROW
EXECUTE FUNCTION ko98._ronark_land_block_character();

-- Kalici geri-alma kopyalari: mevcut freezone_b spawn ve canli mob kayitlari.
DO $backup$
BEGIN
  IF to_regclass('ko98.spawners_yedek_ronark_layout_20261218') IS NOT NULL
     OR to_regclass('ko98.mob_instances_yedek_ronark_layout_20261218') IS NOT NULL THEN
    RAISE EXCEPTION 'Ronark Land yedek tabloları zaten var; ikinci kez çalıştırma durduruldu.';
  END IF;
  CREATE TABLE ko98.spawners_yedek_ronark_layout_20261218 AS
    SELECT * FROM ko98.spawners WHERE zone = 'freezone_b';
  CREATE TABLE ko98.mob_instances_yedek_ronark_layout_20261218 AS
    SELECT * FROM ko98.mob_instances WHERE zone = 'freezone_b';
  ALTER TABLE ko98.spawners_yedek_ronark_layout_20261218 ENABLE ROW LEVEL SECURITY;
  ALTER TABLE ko98.mob_instances_yedek_ronark_layout_20261218 ENABLE ROW LEVEL SECURITY;
END
$backup$;

CREATE TEMP TABLE _ronark_land_types ON COMMIT DROP AS
SELECT DISTINCT s.sid
FROM ko98.spawners s
JOIN ko98.monsters m ON m.sid = s.sid
WHERE s.zone = 'freezone_b'
  AND NOT s.egg
  AND COALESCE(m.boss, 0) = 0
  AND s.sid NOT IN (1402, 1311);

CREATE TEMP TABLE _ronark_land_pick (
  sid integer PRIMARY KEY,
  spawner_id integer UNIQUE,
  new_x real,
  new_z real
) ON COMMIT DROP;

INSERT INTO _ronark_land_pick(sid, spawner_id, new_x, new_z) VALUES
  (504, 769, NULL, NULL),       -- Dark Eyes Lv31
  (1004, 765, NULL, NULL),      -- Undying Lv33
  (912, 963, NULL, NULL),       -- Stinger Lv40
  (407, 1098, NULL, NULL),      -- Stegodon Lv41
  (1111, 849, NULL, NULL),      -- Death Knight Lv42
  (408, 1093, 820, 850),        -- Mastodon Lv44: kapalı kuzeybatıdan açık batı koridoruna
  (1104, 883, NULL, NULL),      -- Death Knight Lv45
  (512, 1153, NULL, NULL),      -- Blood Seeker Lv50
  (2804, 707, NULL, NULL),      -- Orc Bandit Archer Lv50
  (2807, 695, NULL, NULL),      -- Orc Bandit Sorcerer Lv50
  (2801, 702, NULL, NULL),      -- Orc Bandit Warrior Lv50
  (1203, 773, NULL, NULL),      -- Baron Lv52
  (1210, 1145, NULL, NULL),     -- Baron Lv52
  (612, 1099, NULL, NULL),      -- Beast Lv52
  (613, 873, NULL, NULL),       -- Bloodon Lv52
  (1204, 887, NULL, NULL),      -- Cardinal Lv54
  (1211, 1150, NULL, NULL),     -- Cardinal Lv55
  (1304, 768, NULL, NULL),      -- Harunga Lv55
  (2121, 710, NULL, NULL),      -- Deruvish Lv60
  (1310, 690, NULL, NULL),      -- Haunga Lv60
  (2021, 966, NULL, NULL),      -- Lamia Lv60
  (2805, 694, NULL, NULL),      -- Orc Bandit Archer Lv60
  (2808, 704, NULL, NULL),      -- Orc Bandit Sorcerer Lv60
  (2802, 700, NULL, NULL),      -- Orc Bandit Warrior Lv60
  (2122, 1141, NULL, NULL),     -- Apostle Lv70
  (2221, 582, 1480, 1290),      -- Harpy Lv70: kapalı güneydoğudan açık Karus tarafına
  (2022, 969, NULL, NULL),      -- Lamiros Lv70
  (1741, 848, NULL, NULL),      -- Troll Lv70
  (914, 1075, NULL, NULL),      -- Shaula Lv75
  (2222, 583, 1710, 1290),      -- Raven Harpy Lv80: açık kuzeydoğu farm bölgesi
  (1742, 1092, NULL, NULL),     -- Troll Warrior Lv80
  (1315, 1076, NULL, NULL),     -- Samma Lv90
  (2813, 1084, NULL, NULL),     -- Orc Bandit Officer Lv100
  (2814, 1081, NULL, NULL),     -- Orc Bandit Officer Lv100
  (2815, 1082, NULL, NULL),     -- Orc Bandit Officer Lv100
  (2421, 712, NULL, NULL),      -- Stone Golem Lv100
  (2422, 1155, 1800, 1360),     -- Giant Golem Lv110: açık kuzeydoğu farm bölgesi
  (2817, 573, NULL, NULL),      -- Orc Bandit Leader Lv120
  (3021, 556, 450, 500);        -- Darkmare Lv145: kapalı güneydoğudan açık güneybatı farm bölgesine

DO $validate$
DECLARE
  n_types integer;
  n_picks integer;
  n_valid integer;
BEGIN
  SELECT count(*) INTO n_types FROM _ronark_land_types;
  SELECT count(*) INTO n_picks FROM _ronark_land_pick;
  SELECT count(*) INTO n_valid
  FROM _ronark_land_pick p
  JOIN ko98.spawners s ON s.id = p.spawner_id
  JOIN ko98.monsters m ON m.sid = s.sid
  WHERE s.zone = 'freezone_b'
    AND s.sid = p.sid
    -- (18.12) seçilen nokta kapalı olabilir (mob-spawn-azalt.sh Ronark normal doğurucularını kapattı); aşağıda yeniden açılır
    AND NOT s.egg
    AND COALESCE(m.boss, 0) = 0
    AND s.sid NOT IN (1402, 1311)
    AND NOT ko98._ronark_land_closed_point(COALESCE(p.new_x, s.x), COALESCE(p.new_z, s.z));

  IF n_types <> 39 OR n_picks <> n_types OR n_valid <> n_picks THEN
    RAISE EXCEPTION 'Ronark spawn doğrulaması başarısız: tür %, seçim %, geçerli seçim % (beklenen 39). Hiçbir spawn değiştirilmedi.', n_types, n_picks, n_valid;
  END IF;

  IF EXISTS (
    SELECT sid FROM _ronark_land_types
    EXCEPT SELECT sid FROM _ronark_land_pick
  ) OR EXISTS (
    SELECT sid FROM _ronark_land_pick
    EXCEPT SELECT sid FROM _ronark_land_types
  ) THEN
    RAISE EXCEPTION 'Spawn seçimleri normal tür kümesiyle eşleşmiyor.';
  END IF;
END
$validate$;

-- Her normal mob türünde tek etkin nokta ve 5 mob.
UPDATE ko98.spawners s
SET enabled = false, updated_at = now()
WHERE s.zone = 'freezone_b'
  AND s.sid IN (SELECT sid FROM _ronark_land_types)
  AND NOT s.egg
  AND COALESCE(s.source, '') <> 'klan_gorev'
  AND s.id NOT IN (SELECT spawner_id FROM _ronark_land_pick);

UPDATE ko98.spawners s
SET x = COALESCE(p.new_x, s.x),
    z = COALESCE(p.new_z, s.z),
    radius = CASE WHEN p.new_x IS NOT NULL THEN 18 ELSE s.radius END,
    max_count = 5,
    enabled = true,
    updated_at = now()
FROM _ronark_land_pick p
WHERE s.id = p.spawner_id
  AND s.zone = 'freezone_b'
  AND s.sid = p.sid;

-- Yeni koordinata taşınan beş türün eski canlıları silinir; yeni konumda yeniden doğarlar.
DELETE FROM ko98.mob_instances mi
USING _ronark_land_pick p
WHERE p.new_x IS NOT NULL
  AND mi.spawner_id = p.spawner_id
  AND mi.zone = 'freezone_b';

-- Tüm normal türlerin eski, kapatılmış noktalarını temizle; seçilen tek noktayı 5'e tamamla.
DO $sync$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT s.id
    FROM ko98.spawners s
    JOIN _ronark_land_types t ON t.sid = s.sid
    WHERE s.zone = 'freezone_b'
      AND NOT s.egg
      AND COALESCE(s.source, '') <> 'klan_gorev'
    ORDER BY s.id
  LOOP
    PERFORM ko98._sync_spawner(r.id);
  END LOOP;
END
$sync$;

-- Son kontroller: her normal tür tek nokta / 5 adet; Atross, Riote ve gerçek boss kayıtları aynen kalmış olmalı.
DO $check$
DECLARE
  n_types integer;
  n_points integer;
  n_capacity integer;
  n_boss_changed integer;
BEGIN
  SELECT count(*) INTO n_types FROM _ronark_land_types;
  SELECT count(*) INTO n_points
  FROM ko98.spawners s
  JOIN _ronark_land_types t ON t.sid = s.sid
  WHERE s.zone = 'freezone_b' AND s.enabled AND NOT s.egg
    AND COALESCE(s.source, '') <> 'klan_gorev';
  SELECT COALESCE(sum(s.max_count), 0) INTO n_capacity
  FROM ko98.spawners s
  JOIN _ronark_land_types t ON t.sid = s.sid
  WHERE s.zone = 'freezone_b' AND s.enabled AND NOT s.egg
    AND COALESCE(s.source, '') <> 'klan_gorev';

  IF n_types <> 39 OR n_points <> 39 OR n_capacity <> 195 THEN
    RAISE EXCEPTION 'Son spawn kontrolü başarısız: tür %, nokta %, kapasite % (beklenen 39/39/195).', n_types, n_points, n_capacity;
  END IF;

  IF EXISTS (
    SELECT s.sid
    FROM ko98.spawners s
    JOIN _ronark_land_types t ON t.sid = s.sid
    WHERE s.zone = 'freezone_b'
    GROUP BY s.sid
    HAVING count(*) FILTER (WHERE s.enabled AND NOT s.egg AND COALESCE(s.source, '') <> 'klan_gorev') <> 1
       OR COALESCE(sum(s.max_count) FILTER (WHERE s.enabled AND NOT s.egg AND COALESCE(s.source, '') <> 'klan_gorev'), 0) <> 5
  ) THEN
    RAISE EXCEPTION 'Bir veya daha fazla normal mob türünde tek nokta / 5 adet kuralı sağlanmadı.';
  END IF;

  SELECT count(*) INTO n_boss_changed
  FROM (
    (SELECT id, sid, x, z, radius, max_count, regen_sec, enabled
     FROM ko98.spawners
     WHERE zone = 'freezone_b' AND (sid IN (1402,1311) OR sid IN (
       SELECT m.sid FROM ko98.monsters m WHERE COALESCE(m.boss,0) > 0
     ))
     EXCEPT
     SELECT id, sid, x, z, radius, max_count, regen_sec, enabled
     FROM ko98.spawners_yedek_ronark_layout_20261218
     WHERE sid IN (1402,1311) OR sid IN (
       SELECT m.sid FROM ko98.monsters m WHERE COALESCE(m.boss,0) > 0
     ))
    UNION ALL
    (SELECT id, sid, x, z, radius, max_count, regen_sec, enabled
     FROM ko98.spawners_yedek_ronark_layout_20261218
     WHERE sid IN (1402,1311) OR sid IN (
       SELECT m.sid FROM ko98.monsters m WHERE COALESCE(m.boss,0) > 0
     )
     EXCEPT
     SELECT id, sid, x, z, radius, max_count, regen_sec, enabled
     FROM ko98.spawners
     WHERE zone = 'freezone_b' AND (sid IN (1402,1311) OR sid IN (
       SELECT m.sid FROM ko98.monsters m WHERE COALESCE(m.boss,0) > 0
     )))
  ) d;

  IF n_boss_changed <> 0 THEN
    RAISE EXCEPTION 'Boss / Atross / Riote spawn kayıtlarında beklenmeyen değişiklik var.';
  END IF;
END
$check$;
