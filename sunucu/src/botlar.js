// ASGARD — oyun sunucusu botları (k179). 500 bot bellekte, 5 Hz simüle edilir; konumları oyuncu konumlarıyla aynı ızgara yayınından
// (yalnız yakındaki oyunculara) gider, bilgileri (ad, ulus, donanım) girişte WS ile gönderilir.
//   Moradon 150 · El Morad Castle 100 (El Morad) · Luferson Castle 100 (Karus) · Ronark Land 150 (yarı yarıya)
//   Her bot ulusunun başlangıç noktasından doğar, doğurucular (spawner) arasında rastgele dolaşır (sabit rota yok), yakındaki moba vurur, öldürür.
//   Moradon ve kalelerde botların bir kısmı 2-4 kişilik parti: üyeler lideri izler, onun mobuna vurur.
//   Ronark Land: karşı ulus oyuncusu / botu 30 m içindeyse saldırır (oyuncuya hasar gerçek). Oyuncu bu botlara bot_pvp_attack ile vurabilir (NP verir).
//   Veritabanına saniyede tek çağrı: ko98.bot_vds_tick (mob ölümleri, oyuncuya / bota vuruşlar, dirilme) — yalnız service_role.
// Kapatmak: ortam değişkeni BOTLAR=0.
import { postJson, getJson } from './db.js';
import { BOT_YET } from './bot-yetenek.js';

const SIR = process.env.SUPABASE_SECRET || '';
export const BOTLAR_ACIK = process.env.BOTLAR !== '0';
const DAGILIM = [
  { zone: 'moradon', n: 10, ulus: 0, sev: [12, 45], parti: true },   // (k206) %60 azaltıldı: 450 → 180
  // (k207) El Morad ve Lüferson kalelerinde her mob noktasında (birbirine 100 m.den yakın doğurucular bir bölge) tek okçu; noktasından ayrılmaz
  { zone: 'elmo2004', n: 0, ulus: 2, sev: [35, 70], parti: false, spot: true },
  { zone: 'karus2004', n: 0, ulus: 1, sev: [35, 70], parti: false, spot: true },
  { zone: 'freezone_b', n: 0, ulus: 0, sev: [60, 70], parti: false, pk: true },   // (k336) Ronark Land kapalı (eskiden 30)   // (k205) seviye sınırı 70
  { zone: 'freezone_a', n: 30, ulus: 0, sev: [50, 70], parti: false, pk: true, ek: 'ard' },   // (k336) Ardream açık: 15 Karus + 15 El Morad, Lv 50-70
  { zone: 'moradon', n: 0, ulus: 0, sev: [40, 70], parti: false, pazar: true, ek: 'pz' },   // (k330) pazar botları kaldırıldı (eskiden 50)   // (k309) 50 tezgâh (376, 393) çevresinde 25 m içinde   // (k193) 50 pazarcı, Moradon örsünün çevresinde
  // (k193) yük testi ek grupları kaldırıldı: savaşan bot sayısı yarıya indi
  { zone: 'moradon', n: 0, ulus: 0, sev: [30, 70], parti: false, alici: true, ek: 'al' },   // (k330) pazar alıcı botları kaldırıldı (eskiden 12)
  { zone: 'freezone_b', n: 0, ulus: 0, sev: [60, 70], parti: false, pk: true, bowl: true, ek: 'bowl' },   // (k336) Ronark Land kapalı (eskiden 20)
  { zone: 'in_dungeon04', n: 16, ulus: 0, sev: [60, 70], parti: false, pk: true, bdw: true, ek: 'bdw' },
  { zone: 'freezone_b', n: 0, ulus: 0, sev: [60, 70], parti: false, pk: true, rota: true, ek: 'rota' },   // (k336) Ronark Land kapalı (eskiden 40)   // (k281) 20 Karus + 20 El Morad: kasabadan Bowl'a yürür, son noktanın 100 m çevresinde dolaşır; ölünce kasabadan yeniden   // (k263) BDW: savaş saatinde eksik oyuncuların yerine (takım başına 8)   // (k256) Bowl ve çevresi: 10 Karus + 10 El Morad, birbirleriyle PK   // (k239) pazarda dolaşan, oyuncu pazarlarından alışveriş yapan botlar
];
// pazar botlarının sattığı eşyalar: [eşya, en düşük fiyat, en yüksek fiyat, en çok adet (1 = tek)]
// (k192) pazarcılar orta sınıf eşya + upgrade scroll satar: [eşya, NPC fiyatı, en çok adet (1 = tek)]. Fiyat NPC fiyatının %80-130'u.
// (k308) Moradon pazarı yenilendi: +6 / +7 / +8 60 seviye silah ve zırhlar, Trina's Piece, Tears of Karivdis, Magic Hammer, Blessed Elemental. [eşya, taban fiyat (Noah), en çok adet]
const PZ_SILAH = [[156210, 9.5], [126310, 10], [136210, 9], [111210, 9.5], [111110, 7], [181010, 8.5], [141010, 7.5], [191010, 7], [151110, 8.5], [146110, 8], [131110, 8.5], [168410, 5.5]];   // taban: +5 fiyatı (milyon)
const PZ_ZIRH = [[206, 1], [246, 0.95], [266, 0.92], [286, 0.88]];   // sınıf takımı, parça: 1 omuz 2 pantolon 3 kask 4 eldiven 5 bot
const PZ_PARCA = [0, 6, 4.5, 3.4, 2.4, 2.4];
const PZ_KAT = { 6: 1.6, 7: 2.7, 8: 4.6 };
const PZ_ESYA = [
  [379016000, 650000, 40], [379021000, 3800000, 12], [379152000, 950000, 20], [379205000, 320000, 30], [379214000, 480000, 15],   // upgrade scroll'lar
  [700002000, 9000000, 3], [379258000, 2500000, 10], [379099000, 1500000, 10], [379025000, 1200000, 20],   // Trina's Piece, Tears of Karivdis, Magic Hammer, Blessed Elemental
  ...PZ_SILAH.flatMap(([k, f]) => [6, 7, 7, 8].filter((a, x, l) => l.indexOf(a) === x).map((a) => [k * 1000 + a, Math.round(f * PZ_KAT[a] * 1e6), 1])),
  ...PZ_ZIRH.flatMap(([t, f]) => [1, 2, 3, 4, 5].flatMap((p) => [6, 7].map((a) => [t * 1e6 + p * 1000 + a, Math.round(PZ_PARCA[p] * f * PZ_KAT[a] * 1e6), 1]))),
  ...PZ_ZIRH.map(([t, f]) => [t * 1e6 + 1008, Math.round(PZ_PARCA[1] * f * PZ_KAT[8] * 1e6), 1])];
// (k288) unique eşyalar: tezgâhların ~%45'inde 1-2 tane; pahalı
const PZ_UNIQUE = [
  [330110255, 60000000], [330150257, 56000000], [330150256, 56000000], [330310014, 45000000],   // Ring of Courage / Life / Magic, Kekuri Ring
  [320610119, 53000000], [320510120, 53000000], [320310121, 53000000], [320510123, 53000000],   // Amulet of Strength / Dexterity / Intelligence / Health
  [320410011, 40000000], [320410012, 43000000], [320410013, 47000000],   // Lobo / Lupus / Lycaon Pendant
  [320310129, 49000000], [320610128, 49000000], [320510131, 49000000], [320310130, 50000000], [320510132, 50000000],   // ejder kolyeleri
  [340510110, 49000000], [340610111, 49000000], [340510112, 49000000], [340610116, 46000000],   // Belt of Strength / Dexterity / Intelligence, Helt of Harpy
  [310310005, 44000000], [310310006, 44000000], [310310004, 44000000], [310310007, 44000000], [310310009, 47000000],   // Warrior / Rogue / Mage / Cleric / Elemental Earring
  [119101101, 71000000], [129101102, 71000000], [149101103, 75000000], [169101104, 75000000], [199101105, 68000000],   // Dark Vane, Hanguk Sword, Hell Breaker, Enion Bow, Smite Hammer
  [189101106, 71000000], [189201107, 71000000], [189301108, 71000000], [179101110, 56000000], [189401109, 68000000],   // Ron's Staff
  // (k311) gerçek KO unique silahları (high class değil): Sherion, Avedon, Lugias, Helenid, Syphioric, Holy Animor, çöl asaları, Hell Blood / Garp / Elysium …
  [119102294, 65000000], [119201111, 68000000], [119301131, 105000000], [129201112, 82000000], [139301133, 105000000], [149205171, 80000000], [159201113, 68000000], [159301132, 105000000], [159302311, 78000000], [169202153, 70000000], [169301134, 100000000], [169302260, 82000000], [179102191, 58000000], [179201116, 58000000], [179202154, 62000000], [179301139, 95000000], [189102256, 85000000], [189202257, 85000000], [189302255, 85000000], [189501114, 72000000], [189601135, 88000000], [189602136, 88000000], [189603137, 88000000], [199102254, 76000000], [199201115, 70000000], [199301138, 100000000]];   // Totamic Spear, Harpoon, Philum, Glave, Elixir / Salamander Staff, Priest Impact / Bone crasher, Iron Bow   // Wreath / Glacier / Lightning Erenion, Defender of the Lord
const PZ_BASLIK = ['Sherion satilik', 'Unique silahlar', 'Lugias / Avedon', 'Holy Animor', 'Helenid Cross Bow', '+7 Chitin Shell', '+8 Raptor', 'Trina satilik', '+7 Complete set', 'Tears of Karivdis', 'Blessed scroll var', 'Unique satilik', 'Ring of Courage', 'Unique aksesuar', '+6 silahlar', 'Complete set', 'Erenion satilik', 'Kaliteli esya', 'Scroll toptan', 'Unique + scroll', 'Lycaon Pendant'];
const ORS = { x: 305, z: 353 };
const BOWL = { x: 1014, z: 946 };
// (k257) bot yetenekleri (KO Skill_Magic_Main): [seviye, döküm efekti, vuruş efekti, bekleme (0,1 sn), alan]
const YET = {
  savasci: [[1, 2601, 10002, 5], [10, 2601, 10002, 31], [15, 2601, 10002, 5], [30, 2601, 10002, 31], [40, 2601, 10002, 31], [45, 2601, 10002, 5], [50, 2601, 10002, 31],
    [53, 2601, 10002, 31], [55, 2601, 10002, 5], [57, 2601, 10002, 5], [58, 2601, 10002, 5], [60, 2601, 10002, 5], [60, 2601, 10002, 5], [70, 2601, 10002, 8]],   // Hash, Shear, Pierce, Sever, Multiple shock, Cleave, Mangling, Hate, Thrust, Sword aura, Killer, Echo, Sword dancing, Howling Sword
  okcu: [[3, 500, 551, 0], [25, 500, 551, 0], [30, 10109, 101, 42], [35, 10115, 801, 42], [40, 500, 551, 0], [45, 146, 148, 42], [50, 155, 157, 42], [55, 500, 551, 5],
    [57, 500, 550, 0], [60, 500, 550, 0], [62, 143, 145, 60], [63, 0, 32042, 100], [66, 152, 154, 60], [70, 500, 550, 0]],   // Archery, Perfect, Fire/Poison shot, Arc, Explosive, Viper, Arrow shower, Shadow shot/hunter, Ice shot, Throwing Knife, Lightning shot, Dark pursuer
  suikast: [[1, 2601, 10002, 52], [10, 2202, 801, 600], [15, 2601, 10002, 102], [20, 2601, 10002, 52], [35, 2601, 10002, 102], [40, 2601, 10002, 52], [50, 2202, 801, 600],
    [55, 2601, 10002, 112], [70, 2601, 10002, 52]],   // Jab, Blood drain, Pierce, Shock, Thrust, Cut, Vampiric touch, Spike, Bloody Beast
  buyucu: [[27, 2102, 102, 43], [27, 2202, 202, 43], [27, 2302, 302, 43], [35, 2102, 102, 43], [35, 2202, 202, 43], [35, 2302, 313, 43], [39, 2302, 331, 43], [39, 2202, 231, 43],
    [39, 2102, 131, 43], [51, 2203, 213, 53], [51, 2103, 111, 53], [51, 2303, 313, 53], [54, 2103, 111, 60], [54, 2303, 313, 60], [56, 2202, 32079, 30], [56, 2102, 32078, 30],
    [56, 2302, 32087, 30], [57, 2103, 111, 203], [57, 2203, 213, 203], [57, 2303, 313, 203], [70, 2103, 131, 213], [70, 2203, 213, 213], [70, 2303, 302, 213],
    [45, 2202, 2912, 153, 1], [45, 2102, 2911, 153, 1], [45, 2302, 2913, 153, 1], [60, 2203, 2902, 153, 1], [60, 2303, 2903, 153, 1], [60, 2103, 2901, 153, 1],
    [70, 2303, 2903, 183, 1], [70, 2203, 2902, 183, 1], [70, 2103, 2901, 183, 1]],   // tek hedef (Fire spear … Incineration / Prismatic / Stun Cloud) + alan (Inferno, Blizzard, novalar, Meteor Fall…)
  rahip: [[2, 3101, 1101, 54], [18, 3101, 1101, 52], [33, 3101, 1101, 37], [39, 2601, 32058, 20], [42, 2601, 32057, 20], [51, 2601, 32056, 30]],   // Light strike, Light magic attack, Critical Light, Raving edge, Ruin, Hellish
};
   // (k256) Ronark Land Bowl (Chaos Stone; hazirla'da towers'tan güncellenir)
const PAZAR_MERKEZ = { x: 376, z: 393 };   // (k309) kullanıcı: 376,393 çevresinde 25 m
const PAZAR_HALKA = [[6, 6], [11.5, 12], [17, 16], [22.5, 16]];   // [yarıçap, tezgâh] = 50   // (k209) Moradon meydanı   // Moradon örsü (Blacksmith Hepa)
// (k281) Ronark Land kasaba → Bowl yolu (ulus: 1 Karus, 2 El Morad); son nokta: 100 m çevresinde dolaşma merkezi
const ROTA = {
  1: [[1372, 1094], [1256, 1022], [1215, 910], [1185, 934], [1175, 978], [1056, 967]],
  2: [[636, 909], [765, 964], [840, 1094], [893, 1040], [992, 1041]],   // (k283) El Morad kasabası (636, 909) → Bowl
};
const KANAL = 1, TICK = 200, KOSU = 6.5, YURU = 2.6, MELEE = 2.3, UZAK = 15, VURUS = 1200, PK_MESAFE = 30, MOB_ARA = 45;

// tohumlu rastgele (sunucu yeniden başlasa da aynı botlar, aynı adlar)
function rng(seed) { let a = seed >>> 0; return () => { a |= 0; a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
const sec = (r, a) => a[Math.floor(r() * a.length)];

const ON = ['Kara', 'Ak', 'Demir', 'Kurt', 'Ejder', 'Gece', 'Buz', 'Ates', 'Kan', 'Golge', 'Yildiz', 'Firtina', 'Dark', 'Shadow', 'Blood', 'Iron', 'Storm', 'Night', 'Death', 'Fire', 'Silent', 'Mad', 'Lord', 'Kral', 'Asi', 'Deli', 'Sessiz', 'Kizil', 'Mavi', 'Gri'];
const SON = ['Kartal', 'Kurt', 'Han', 'Bey', 'Pasa', 'Slayer', 'Hunter', 'Blade', 'Knight', 'Fang', 'Wolf', 'Hawk', 'Lion', 'Reaper', 'Killer', 'Arrow', 'Soul', 'Heart', 'Ruzgar', 'Yumruk', 'Kilic', 'Ok', 'Ejder', 'Aslan', 'Pars', 'Bora'];
const AD = ['Emre', 'Mert', 'Burak', 'Can', 'Kaan', 'Arda', 'Efe', 'Baris', 'Onur', 'Serkan', 'Tolga', 'Volkan', 'Cem', 'Deniz', 'Ece', 'Selin', 'Elif', 'Zeynep', 'Melis', 'Asli', 'Kerem', 'Umut', 'Batu', 'Alp', 'Eren', 'Yigit', 'Oguz', 'Tuna', 'Ilkay', 'Sinan', 'Hakan', 'Murat', 'Furkan', 'Berk', 'Ozan'];
const EK = ['KO', 'tr', 'TR', 'x', 'Pro', '1299', '35', '06', '34', '_', 'Bey', 'Han'];
function adUret(r, kullanilan) {
  for (let i = 0; i < 50; i++) {
    const t = r(); let a;
    if (t < 0.35) a = sec(r, ON) + sec(r, SON);
    else if (t < 0.7) a = sec(r, AD) + sec(r, EK);
    else if (t < 0.85) a = sec(r, AD) + sec(r, SON);
    else a = sec(r, SON) + Math.floor(10 + r() * 89);
    a = a.replace(/_$/, '').slice(0, 20);
    if (a.length >= 3 && !kullanilan.has(a.toLowerCase())) { kullanilan.add(a.toLowerCase()); return a; }
  }
  const a = 'Oyuncu' + Math.floor(r() * 99999); kullanilan.add(a.toLowerCase()); return a;
}

// sınıf: 1 savaşçı (usta 6), 2 rogue (8), 3 büyücü (10), 4 priest (12)
const IRK = { 1: { 1: [1], 2: [2], 3: [3], 4: [2, 4] }, 2: { 1: [11, 12], 2: [12, 13], 3: [12, 13], 4: [12, 13] } };
const ZIRH = { 1: [204, 205, 206], 2: [244, 245, 246], 3: [264, 265, 266], 4: [284, 285, 286] };   // Full Plate / Chitin / (k275) 60+: Chitin Shell (büyücü: Crystal / Crimson / Complete)
const SILAH = {
  // (k204) en çok +6: eşsiz silahların parıltısı (+7 ve üstü) yok. Rogue: çift Shard (suikastçı) ya da Iron Bow (okçu) — eskiden savaşçı kılıcı Deep Scar taşıyordu
  1: [[[6, 15621000, 0, 0, 156210000, 0, 0]], [[6, 14621000, 0, 0, 146210000, 0, 0]]],
  2: [[[6, 11121000, 0, 0, 111210000, 0, 0], [8, 11121000, 0, 0, 111210000, 0, 0]], [[8, 16841000, 0, 0, 168410000, 0, 0]]],
  3: [[[6, 18111000, 0, 0, 181110000, 0, 0]]],
  4: [[[6, 14111000, 0, 0, 141110000, 0, 0], [8, 17910200, 0, 0, 179102000, 0, 0]]],   // (k275) Impact (Lv 63; eski 111335100 modelsizdi)
};
function donanim(r, sinif, seviye) {
  const k = ZIRH[sinif][seviye >= 60 ? 2 : r() < 0.3 ? 1 : 0], g = [];
  for (const [yuva, parca] of [[1, 3], [4, 1], [10, 2], [12, 4], [13, 5]]) { const org = k * 1e6 + parca * 1e3; g.push([yuva, org / 10, 0, 0, org, 0, 0]); }
  return g.concat(sec(r, SILAH[sinif]));
}

export function botlariUret() {
  const r = rng(1299), kul = new Set(), botlar = [];
  for (const d of DAGILIM) {
    if (d.spot) continue;   // nokta okçuları doğurucular yüklenince (BotMotoru.hazirla)
    let parti = null, partiKalan = 0;
    for (let i = 0; i < d.n; i++) {
      const ulus = d.ulus || (i % 2 ? 2 : 1), sinif0 = 1 + Math.floor(r() * 4), sinif = sinif0 === 3 && !d.pazar && !d.alici ? [1, 2, 4][i % 3] : sinif0, seviye = Math.round(d.sev[0] + r() * (d.sev[1] - d.sev[0]));   // (k260) savaşan botlarda büyücü yok
      const id = `bot:vds:${d.zone}${d.ek ? '_' + d.ek : ''}:${String(i + 1).padStart(3, '0')}`;
      const b = {
        id, zone: d.zone, anahtar: `${d.zone}|${KANAL}`, pk: !!d.pk, ulus, sinif, cls: sinif * 2 + 4, seviye, irk: sec(r, IRK[ulus][sinif]),
        yuz: Math.floor(r() * 8), sac: Math.floor(r() * 7), ad: adUret(r, kul), gear: null, yay: false,
        x: 0, z: 0, yaw: r() * Math.PI * 2, vx: 0, vz: 0, clip: 'breath', s: 0, sonGonder: 0, hazir: false,
        hedef: null, wp: null, bekle: 0, atk: 0, vurus: 0, gerek: 0, olu: false, oluBitis: 0, diriltIstendi: 0, lider: null, ofs: null, r: rng(i * 7919 + d.zone.length * 104729),
      };
      b.gear = donanim(r, sinif, seviye);
      if (d.alici) b.alici = true;
      if (d.bowl) b.bowl = true;
      if (d.bdw) b.bdw = true;
      if (d.rota) { b.rota = true; b.rotaI = 0; }
      if (d.pazar) {   // (k209) Moradon meydanı (343, 365) çevresinde 10 × 5 tezgâh, 7 m × 8 m aralık; satıcı meydanın ortasına bakar
        let hy = 22.5, ha = 0; { let k = i % 50; for (const [yr, say] of PAZAR_HALKA) { if (k < say) { hy = yr; ha = (k + (yr % 2 ? 0.5 : 0)) / say * Math.PI * 2; break; } k -= say; } }   // (k309) halkalar
        const dx = PAZAR_MERKEZ.x - ORS.x + Math.sin(ha) * hy + (r() - 0.5) * 0.8, dz = PAZAR_MERKEZ.z - ORS.z + Math.cos(ha) * hy + (r() - 0.5) * 0.8;
        const mx = PAZAR_MERKEZ.x - ORS.x - dx, mz = PAZAR_MERKEZ.z - ORS.z - dz;
        b.pz = { k: -(1001 + i), dx, dz, yaw: Math.hypot(mx, mz) > 1 ? Math.atan2(mx, mz) : r() * Math.PI * 2, b: sec(r, PZ_BASLIK), l: [] };
        const n = 3 + Math.floor(r() * 5), kul = new Set();
        const pr = rng(99017 + i * 137);   // (k308) yeni tohum: tezgâhlar yeni mallarla   // (k288) tezgâh malı ayrı sayı üreteciyle: diğer botların adı / görünüşü değişmez
        for (let q = 0; q < n; q++) { const e = sec(pr, PZ_ESYA); if (kul.has(e[0])) continue; kul.add(e[0]);
          const fiyat = Math.max(1000, Math.round(e[1] * (0.85 + pr() * 0.45) / 10000) * 10000), adet = e[2] > 1 ? Math.max(1, Math.round(e[2] * (0.2 + pr() * 0.8))) : 1;
          b.pz.l.push([e[0], fiyat, adet]); }
        if (pr() < 0.55) for (let q = 0, u = 1 + (pr() < 0.4 ? 1 : 0); q < u; q++) {   // (k310) unique silahlarla havuz büyüdü: tezgâhların ~%55'i   // unique
          const e = sec(pr, PZ_UNIQUE); if (kul.has(e[0])) continue; kul.add(e[0]);
          b.pz.l.push([e[0], Math.max(40000000, Math.round(e[1] * (0.95 + pr() * 0.35) / 100000) * 100000), 1]);   // (k290) unique en az 40M
        }
      }
      b.yay = sinif === 3 || (sinif === 2 && b.gear.some((g) => g[1] === 16841000));
      if (d.parti) {   // %40 parti: lider + 1-3 üye (aynı ulus)
        if (partiKalan > 0 && parti && parti.ulus === ulus) { b.lider = parti; b.ofs = { x: (r() - 0.5) * 6, z: (r() - 0.5) * 6 }; partiKalan--; }
        else if (r() < 0.15) { parti = b; partiKalan = 1 + Math.floor(r() * 3); }
      }
      botlar.push(b);
    }
  }
  return botlar;
}

// (k207) nokta okçuları: doğurucular 100 m içinde kümelenir (mob bölgesi), her kümeye bir rogue okçu (Iron Bow, rogue zırhı)
export function noktaOkculari(d, sp) {
  const kume = [];
  for (const p of sp) { const k = kume.find((c) => Math.hypot(c.x - p.x, c.z - p.z) < 100); if (k) { k.n++; k.x += (p.x - k.x) / k.n; k.z += (p.z - k.z) / k.n; } else kume.push({ x: p.x, z: p.z, n: 1 }); }
  const r = rng(7001 + d.zone.length * 31), kul = new Set();
  return kume.filter((_, j) => j % 2 === 0).map((c, i) => {   // (k217) yarısı: her iki kümeden birinde okçu
    const seviye = Math.round(d.sev[0] + r() * (d.sev[1] - d.sev[0])), irk = sec(r, IRK[d.ulus][2]);
    const b = {
      id: `bot:vds:${d.zone}_ok:${String(i + 1).padStart(3, '0')}`, zone: d.zone, anahtar: `${d.zone}|${KANAL}`, pk: false, ulus: d.ulus, sinif: 2, cls: 8, seviye, irk,
      yuz: Math.floor(r() * 8), sac: Math.floor(r() * 7), ad: adUret(r, kul), gear: null, yay: true,
      x: c.x, z: c.z, yaw: r() * Math.PI * 2, vx: 0, vz: 0, clip: 'breath', s: 0, sonGonder: 0, hazir: true,
      hedef: null, wp: null, bekle: Date.now() + r() * 15000, atk: 0, vurus: 0, gerek: 0, olu: false, oluBitis: 0, diriltIstendi: 0, lider: null, ofs: null, r: rng(i * 6151 + 977),
      spot: { x: c.x, z: c.z },
    };
    b.gear = donanim(r, 2, seviye).filter((g) => ![6, 8].includes(g[0])).concat([[8, 16841000, 0, 0, 168410000, 0, 0]]);
    return b;
  });
}

// Ronark Land kapalı bölgeleri (index.js ile aynı)
let kapaliMi = () => false;
export function kapaliAyarla(f) { kapaliMi = f; }

export function botMeta(b) {
  const m = { name: b.ad, nation: b.ulus, race: b.irk, face: b.yuz, hair: b.sac, sr: 0, cls: b.cls, level: b.seviye, gear: b.gear, bot: 1 };
  if (b.pz) m.pz = { k: b.pz.k, x: +b.x.toFixed(2), z: +b.z.toFixed(2), yaw: b.pz.yaw, b: b.pz.b, l: b.pz.l };
  return m;
}

export class BotMotoru {
  constructor({ url, harita, ist }) {
    this.url = url; this.harita = harita; this.ist = ist;
    this.botlar = BOTLAR_ACIK ? botlariUret() : [];
    this.bolge = new Map();    // zone → { mob: Map(id → {id,x,z,olu,boss}), sp: [{x,z}], bas: {1:{x,z},2:{x,z}}, mobT, spT }
    this.bekleyen = { mob: [], oyuncu: [], bot: [], dirilt: [] }; this.partiVur = []; this.partiNp = []; this.olumAnim = [];
    this.kayitli = false; this.dbMesgul = false; this.zones = null;
    this.ist.bot = this.botlar.length; this.ist.bot_db_hata = 0; this.ist.bot_mob_olum = 0; this.ist.bot_pk = 0;
    if (!this.botlar.length) return;
    setInterval(() => this.tick(), TICK).unref?.();
    setInterval(() => this.dbTick(), 1000).unref?.();
    this.hazirla();
  }
  durum() {   // (k190) /saglik: bölge başına canlı mob ve botların ne yaptığı
    const z = {};
    for (const [zone, g] of this.bolge) z[zone] = { mob: g.mob.size, canli: [...g.mob.values()].filter((m) => !m.olu).length, sp: g.sp.length, bot: 0, mobda: 0, yolda: 0, bekliyor: 0, olu: 0, pazar: 0 };
    const simdi = Date.now();
    { const bw = this.botlar.filter((b) => b.bowl); z.bowl = { n: bw.length, hazir: bw.filter((b) => b.hazir).length, olu: bw.filter((b) => b.olu).length, merkez: [Math.round(BOWL.x), Math.round(BOWL.z)], kapali: bw.filter((b) => kapaliMi(b.x, b.z)).length, ornek: bw.slice(0, 4).map((b) => [Math.round(b.x), Math.round(b.z), b.ulus, b.olu ? 'olu' : b.hedef ? 'pk' : 'gez']) }; }   // (k259) tanı
    for (const b of this.botlar) { const d = z[b.zone]; if (!d) continue; d.bot++; if (b.pz) d.pazar++; else if (b.olu) d.olu++; else if (b.hedef) d.mobda++; else if (simdi < b.bekle) d.bekliyor++; else d.yolda++; }
    return z;
  }
  meta(anahtar) { return this.botlar.filter((b) => b.anahtar === anahtar).map((b) => ({ id: b.id, m: botMeta(b) })); }
  bas(b) {
    const z = this.zones?.get(b.zone); if (!z) return null;
    const x = b.ulus === 1 ? (z.karus_x ?? z.start_x) : (z.elmo_x ?? z.start_x), zz = b.ulus === 1 ? (z.karus_z ?? z.start_z) : (z.elmo_z ?? z.start_z);
    return Number.isFinite(x) && Number.isFinite(zz) ? { x, z: zz } : null;
  }
  async hazirla() {
    if (!SIR) { console.warn('botlar: SUPABASE_SECRET yok, botlar kapalı'); return; }
    try {
      const zl = DAGILIM.map((d) => d.zone).join(',');
      const r = await getJson(`${this.url}/rest/v1/zones?id=in.(${zl})&select=id,start_x,start_z,karus_x,karus_z,elmo_x,elmo_z`, { apikey: SIR, 'Accept-Profile': 'ko98' });
      if (r.durum !== 200 || !Array.isArray(r.json)) throw new Error('zones ' + r.durum);
      this.zones = new Map(r.json.map((z) => [z.id, z]));
      try { const t = await getJson(`${this.url}/rest/v1/towers?zone=eq.freezone_b&ad=eq.Chaos%20Stone&select=x,z&limit=1`, { apikey: SIR, 'Accept-Profile': 'ko98' }); if (t.durum === 200 && t.json?.[0]) { BOWL.x = Number(t.json[0].x); BOWL.z = Number(t.json[0].z); } } catch {}
      for (const d of DAGILIM) await this.spYukle(d.zone);
      // (k274) tanı: canlı veritabanında gereken RPC'ler var mı, Ronark bot kayıtları (sağlık çıktısında 'rpc_tani')
      setTimeout(async () => {
        try {
          const o = await getJson(`${this.url}/rest/v1/`, { apikey: SIR, Authorization: `Bearer ${SIR}`, 'Accept-Profile': 'ko98' }, 15000);
          const yol = Object.keys(o.json?.paths || {});
          const t = { durum: o.durum, yol: yol.length };
          { const z = this.zones?.get('freezone_b'); t.ronark_us = z ? { karus: [z.karus_x, z.karus_z], elmo: [z.elmo_x, z.elmo_z] } : null; t.rota_yol = this.botlar.filter((b) => b.rota).slice(0, 2).map((b) => b.yol?.length); }
          for (const f of ['bot_pvp_skill', 'bot_pvp_attack', 'pvp_skill', 'sv_mob_strike', 'gorev_isinla', 'cr_durum', 'bot_vds_tick', 'bot_sifa']) t[f] = yol.includes('/rpc/' + f);
          const br = await getJson(`${this.url}/rest/v1/bot_registry?zone=in.(freezone_b,in_dungeon04)&role=eq.vds&enabled=eq.true&select=id`, { apikey: SIR, Authorization: `Bearer ${SIR}`, 'Accept-Profile': 'ko98' }, 10000);
          t.bot_acik = Array.isArray(br.json) ? br.json.length : br.json;   // (k278) açık (saldırılabilir) VDS bot sayısı: Ronark + BDW
          this.ist.rpc_tani = t;
        } catch (e) { this.ist.rpc_tani = { hata: String(e).slice(0, 200) }; }
      }, 60000).unref?.();
      for (const d of DAGILIM) if (d.spot) { const l = noktaOkculari(d, this.bolge.get(d.zone)?.sp || []); this.botlar.push(...l); console.log('botlar: nokta okçusu', d.zone, l.length); }
      this.ist.bot = this.botlar.length;
      for (const b of this.botlar) {
        const p = this.bas(b) || this.bolge.get(b.zone)?.sp[0]; if (!p) continue;
        if (b.spot) continue;   // nokta okçusu: noktasında doğar
        if (b.bdw) { b.x = p.x; b.z = p.z; b.hazir = false; continue; }   // (k263) BDW botu: savaş başlayınca bdwTik açar
        if (b.rota) { this.rotaBasla(b); b.hazir = true; b.bekle = Date.now() + b.r() * 20000; continue; }
        if (b.bowl) { const a = b.r() * Math.PI * 2, rr = 8 + b.r() * 32; b.x = BOWL.x + Math.sin(a) * rr; b.z = BOWL.z + Math.cos(a) * rr; b.hazir = true; b.bekle = Date.now() + b.r() * 5000; continue; }
        if (b.alici) { b.x = PAZAR_MERKEZ.x + (b.r() - 0.5) * 60; b.z = PAZAR_MERKEZ.z + (b.r() - 0.5) * 36; b.hazir = true; b.bekle = Date.now() + b.r() * 8000; continue; }
        if (b.pz) { const o = ORS; b.x = o.x + b.pz.dx; b.z = o.z + b.pz.dz; b.yaw = b.pz.yaw; b.hazir = true; continue; }
        b.x = p.x + (b.r() - 0.5) * 16; b.z = p.z + (b.r() - 0.5) * 16; b.hazir = true; b.bekle = Date.now() + b.r() * 20000;   // girişte hepsi birden yürümesin
      }
      await this.kaydet();
    } catch (e) { console.warn('botlar hazırlanamadı', e?.message || e); setTimeout(() => this.hazirla(), 30000).unref?.(); }
  }
  async kaydet() {
    const rl = this.botlar.filter((b) => b.pk && !b.bdw).map((b) => { const p = this.bas(b) || { x: b.x, z: b.z }; return { id: b.id, name: b.ad, zone: b.zone, nation: b.ulus, race: b.irk, cls: b.cls, level: b.seviye, face: b.yuz, hair: b.sac, gear: b.gear, x: p.x, z: p.z }; });
    this.pazarKaydet(); setInterval(() => this.pazarKaydet(), 2 * 3600 * 1000).unref?.();
    setInterval(() => this.aliciTik(), 45000).unref?.();
    setInterval(() => this.bdwTik(), 10000).unref?.();
    this.esyaAdlari().catch(() => {}); setInterval(() => this.reklamTik(), 1000).unref?.();
    if (!rl.length) { this.kayitli = true; return; }
    const r = await postJson(`${this.url}/rest/v1/rpc/bot_vds_kayit`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p: rl }, 15000).catch((e) => ({ durum: 0, json: String(e) }));
    this.bdwKaydet();
    if (r.durum >= 200 && r.durum < 300) { this.kayitli = true; console.log('botlar: Ronark kaydı', r.json); }
    else { this.ist.bot_db_hata++; console.warn('botlar: kayıt hatası', r.durum, JSON.stringify(r.json).slice(0, 200)); setTimeout(() => this.kaydet(), 30000).unref?.(); }
  }
  // (k263) BDW botlarının veritabanı kaydı ayrı: bot_registry'nin harita kısıtı in_dungeon04'e izin verene kadar (bdw.sql) Ronark kaydını bozmasın
  async bdwKaydet() {
    // (k278) bot_vds_kayit listede olmayan tüm VDS botlarını kapatır: yalnız BDW listesi gönderilince Ronark botları kapanıyordu
    //   (yetenek / vuruş işlemiyor, 'The target is already dead'; botlar da hasar vermiyordu) → Ronark + BDW birlikte gönderilir
    if (!this.botlar.some((b) => b.bdw) || !SIR) return;
    const L = this.botlar.filter((b) => b.pk);
    const rl = L.map((b) => { const p = this.bas(b) || { x: b.x, z: b.z }; return { id: b.id, name: b.ad, zone: b.zone, nation: b.ulus, race: b.irk, cls: b.cls, level: b.seviye, face: b.yuz, hair: b.sac, gear: b.gear, x: p.x, z: p.z }; });
    const r = await postJson(`${this.url}/rest/v1/rpc/bot_vds_kayit`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p: rl }, 15000).catch(() => null);
    if (r?.durum >= 200 && r.durum < 300) { this.bdwKayitli = true; console.log('botlar: BDW kaydı', r.json); }
    else setTimeout(() => this.bdwKaydet(), 300000).unref?.();
  }
  // (k210) 10 pazarcı bot 5 dakikada bir tezgâhlarındaki eşyaları sohbete yazar
  async esyaAdlari() {
    const nums = [...new Set(this.botlar.filter((b) => b.pz).flatMap((b) => b.pz.l.map((x) => x[0])))];
    if (!nums.length || !SIR) return;
    const r = await getJson(`${this.url}/rest/v1/items?num=in.(${nums.join(',')})&select=num,name`, { apikey: SIR, 'Accept-Profile': 'ko98' }).catch(() => null);
    if (r?.durum === 200 && Array.isArray(r.json)) this.esyaAd = new Map(r.json.map((x) => [Number(x.num), String(x.name || '').trim()]));
  }
  reklamTik() {
    if (!this.esyaAd) return;
    const simdi = Date.now(), noah = (v) => v >= 1e6 ? (Math.round(v / 1e5) / 10 + 'M').replace('.0M', 'M') : v >= 1e3 ? Math.round(v / 1e3) + 'K' : String(v);
    // (k210) yalnız 10 pazarcı reklam yapar (her beşinci tezgâh), her biri 5 dakikada bir; aralarına 30 sn'lik sıra konur
    for (const b of this.botlar) {
      if (!b.pz || !b.pz.l.length) continue;
      const sira = -1001 - b.pz.k; if (sira % 5 || sira >= 50) continue;   // (k309)
      if (simdi < (b.reklamT ||= simdi + 10000 + (sira / 5) * 30000)) continue;
      b.reklamT = simdi + 300000;
      const l = b.pz.l.slice(0, 4).map(([n, f]) => `${this.esyaAd.get(n) || n} ${noah(f)}`), text = `[Pazar] ${l.join(', ')}${b.pz.l.length > 4 ? ' ...' : ''}`.slice(0, 200);
      const p = JSON.stringify({ t: 'c', id: b.id, name: b.ad, nation: b.ulus, text, x: +b.x.toFixed(1), z: +b.z.toFixed(1) });
      for (const o of this.harita(b.anahtar).oyuncular.values()) if (o.ws?.readyState === 1) try { o.ws.send(p); } catch {}
    }
  }
  async pazarKaydet() {   // (k191) bot pazarlarının stoğu: oyuncu bot_pazar_al ile satın alır; 2 saatte bir stok tazelenir
    const l = []; for (const b of this.botlar) if (b.pz) b.pz.l.forEach(([item, price, count], idx) => l.push({ k: b.pz.k, idx, item, price, count, ad: b.ad, x: +b.x.toFixed(2), z: +b.z.toFixed(2) }));
    if (!l.length || !SIR) return;
    const r = await postJson(`${this.url}/rest/v1/rpc/bot_pazar_kayit`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p: l }, 15000).catch((e) => ({ durum: 0, json: String(e) }));
    if (r.durum < 200 || r.durum >= 300) { this.ist.bot_db_hata++; console.warn('bot pazar kayıt', r.durum, JSON.stringify(r.json).slice(0, 160)); setTimeout(() => this.pazarKaydet(), 60000).unref?.(); }
  }
  async spYukle(zone) {
    const r = await getJson(`${this.url}/rest/v1/spawners?zone=eq.${zone}&enabled=eq.true&select=id,x,z,egg`, { apikey: SIR, 'Accept-Profile': 'ko98' });
    if (r.durum !== 200 || !Array.isArray(r.json)) throw new Error('spawners ' + zone + ' ' + r.durum);
    const sp = r.json.filter((s) => !s.egg && Number.isFinite(s.x) && Number.isFinite(s.z) && !(zone === 'freezone_b' && kapaliMi(s.x, s.z))).map((s) => ({ x: s.x, z: s.z }));
    const g = this.bolge.get(zone) || { mob: new Map(), sp: [], mobT: 0 }; g.sp = sp; this.bolge.set(zone, g);
    await this.mobYukle(zone);
  }
  async mobYukle(zone) {
    const g = this.bolge.get(zone); if (!g) return; g.mobT = Date.now();
    const r = await getJson(`${this.url}/rest/v1/mob_instances?zone=eq.${zone}&select=id,x,z,dead_until,monsters(boss)`, { apikey: SIR, 'Accept-Profile': 'ko98' }, 10000).catch(() => null);
    if (!r || r.durum !== 200 || !Array.isArray(r.json)) return;
    const simdi = Date.now(), yeni = new Map();
    for (const m of r.json) {
      if (!Number.isFinite(m.x) || !Number.isFinite(m.z) || Number(m.monsters?.boss) > 0) continue;
      const eski = g.mob.get(m.id), olu = m.dead_until ? Date.parse(m.dead_until) > simdi : false;
      yeni.set(m.id, { id: m.id, x: m.x, z: m.z, olu: olu || (eski?.yerelOlu > simdi), yerelOlu: eski?.yerelOlu || 0, vuran: 0 });
    }
    g.mob = yeni;
  }

  hedefSec(b, g) {   // yakındaki canlı mob (aynı moba en çok 2 parti dışı bot)
    let en = null, ed = MOB_ARA * MOB_ARA;
    for (const m of g.mob.values()) {
      if (m.olu || m.vuran >= 2) continue;
      if (b.spot && Math.hypot(m.x - b.spot.x, m.z - b.spot.z) > 70) continue;   // (k207) nokta okçusu yalnız kendi noktasındaki moblara
      const d = (m.x - b.x) ** 2 + (m.z - b.z) ** 2; if (d < ed) { ed = d; en = m; }
    }
    return en;
  }
  wpSec(b, g) {   // sabit rota yok: 40-260 m içindeki rastgele bir doğurucu (Ronark'ta kapalı bölgeden geçmeyen)
    const aday = g.sp.filter((p) => { const d = Math.hypot(p.x - b.x, p.z - b.z); return d > 40 && d < 260; });
    for (let i = 0; i < 8 && aday.length; i++) {
      const p = aday[Math.floor(b.r() * aday.length)];
      if (b.zone === 'freezone_b') { let kotu = false; for (let k = 1; k < 10; k++) if (kapaliMi(b.x + (p.x - b.x) * k / 10, b.z + (p.z - b.z) * k / 10)) { kotu = true; break; } if (kotu) continue; }
      return { x: p.x + (b.r() - 0.5) * 10, z: p.z + (b.r() - 0.5) * 10 };
    }
    return g.sp.length ? { ...g.sp[Math.floor(b.r() * g.sp.length)] } : null;
  }
  yuru(b, tx, tz, dt, dur, hiz = KOSU) {   // hedefe 'dur' kadar yaklaşana dek koş; vardıysa true
    const dx = tx - b.x, dz = tz - b.z, d = Math.hypot(dx, dz);
    if (d <= dur + 0.05) { b.vx = 0; b.vz = 0; if (d > 0.01) b.yaw = Math.atan2(dx, dz); return true; }   // (k190) pay: kayan nokta yüzünden hedefe hiç 'varamayan' (sonsuza dek milim milim yürüyen) botlar mob kesemiyordu
    const adim = Math.min(d - dur, hiz * dt);
    if (b.zone === 'freezone_b' && kapaliMi(b.x + dx / d * adim, b.z + dz / d * adim)) { b.vx = 0; b.vz = 0; b.wp = null; b.hedef = null; return true; }
    b.x += dx / d * adim; b.z += dz / d * adim; b.yaw = Math.atan2(dx, dz);
    b.vx = Math.sin(b.yaw) * hiz; b.vz = Math.cos(b.yaw) * hiz; b.clip = hiz > 3.6 ? 'run' : 'walk';
    return false;
  }
  dusmanSec(b) {   // Ronark: 30 m içindeki karşı ulus oyuncusu, yoksa botu
    const h = this.harita(b.anahtar), simdi = Date.now();
    // (k273) Ronark: mob noktasındaki botlar da 50 m'ye kadar karşı ulus oyuncusuna saldırır; vurulan bot 80 m'ye kadar karşılık verir
    const vuruldu = b.vurulduT && simdi - b.vurulduT < 15000;
    let en = null, ed = (vuruldu ? 80 : b.bowl ? 50 : b.bdw ? 70 : 50) ** 2;
    for (const o of h.oyuncular.values()) {
      if (!o.nation || o.olu || o.nation === b.ulus || simdi - o.t > 8000 || ((this.saldiran.get(o.id) || 0) >= 3 && b.hedef?.id !== o.id)) continue;
      if (b.bowl && (o.x - BOWL.x) ** 2 + (o.z - BOWL.z) ** 2 > 115 * 115) continue;   // (k259)
      const d = (o.x - b.x) ** 2 + (o.z - b.z) ** 2; if (d < ed) { ed = d; en = { tur: 'oyuncu', id: o.id, o }; }
    }
    if (en) return en;
    // (k287) bot → bot: kavga dağılsın, hepsi tek noktada toplanmasın
    //   · mevcut hedef geçerliyse bırakılmaz (her saniye en yakına geçip kümeye koşmaz)
    //   · bir bota en çok 2 bot saldırır; az saldırılan hedef yeğlenir (her saldıran ≈ 25 m daha uzak sayılır)
    //   · bot hedefi 35 m içinden seçilir (vurulduysa 80 m)
    const eski = b.hedef?.tur === 'bot' ? b.hedef.k : null;
    if (eski && !eski.olu && eski.hazir && (eski.x - b.x) ** 2 + (eski.z - b.z) ** 2 < 60 * 60) return b.hedef;
    let es = (vuruldu ? 80 : 35) ** 2;
    for (const k of this.botlar) {
      const n = this.saldiran.get(k.id) || 0;
      if (!k.pk || k.olu || k.ulus === b.ulus || k.zone !== b.zone || !k.hazir || (n >= 2 && b.hedef?.id !== k.id)) continue;
      if (b.bowl && (k.x - BOWL.x) ** 2 + (k.z - BOWL.z) ** 2 > 115 * 115) continue;   // (k259)
      const d = (k.x - b.x) ** 2 + (k.z - b.z) ** 2; if (d > (vuruldu ? 80 : 35) ** 2) continue;
      const puan = d + n * 625 + (k.hedef?.tur === 'bot' && k.hedef.id !== b.id ? 400 : 0);   // başkasıyla dövüşene daha az yönel
      if (puan < es) { es = puan; en = { tur: 'bot', id: k.id, k }; }
    }
    return en;
  }

  tick() {
    const simdi = Date.now(), dt = TICK / 1000, animlar = new Map();
    for (const [zone, g] of this.bolge) if (simdi - g.mobT > 5000) this.mobYukle(zone).catch(() => {});
    for (const g of this.bolge.values()) { let c = 0; for (const m of g.mob.values()) { m.vuran = 0; if (m.yerelOlu && m.yerelOlu < simdi) { m.yerelOlu = 0; } if (!m.olu) c++; } g.canliOran = g.mob.size ? c / g.mob.size : 1; }
    this.saldiran = new Map();   // hedef (oyuncu / bot) → kaç bot saldırıyor: bir oyuncuya en çok 3 bot
    // (k287) ayrışma: aynı haritada 1,8 m'den yakın canlı botlar birbirinden itilir (üst üste binip tek noktada yığılmasınlar)
    if (simdi - (this.ayrisT || 0) > 400) {
      this.ayrisT = simdi;
      const izg = new Map();
      for (const b of this.botlar) { if (!b.hazir || b.olu || b.pz || b.takip) continue; const k = b.anahtar + ':' + Math.floor(b.x / 4) + ':' + Math.floor(b.z / 4); (izg.get(k) || izg.set(k, []).get(k)).push(b); }
      for (const L of izg.values()) for (let i = 0; i < L.length; i++) for (let j = i + 1; j < L.length; j++) {
        const a = L[i], c = L[j], dx = c.x - a.x, dz = c.z - a.z, d = Math.hypot(dx, dz);
        if (d >= 1.8) continue;
        const ux = d > 0.01 ? dx / d : Math.cos(i + j), uz = d > 0.01 ? dz / d : Math.sin(i + j), it = (1.8 - d) * 0.5;
        if (a.zone !== "freezone_b" || !kapaliMi(a.x - ux * it, a.z - uz * it)) { a.x -= ux * it; a.z -= uz * it; }
        if (c.zone !== "freezone_b" || !kapaliMi(c.x + ux * it, c.z + uz * it)) { c.x += ux * it; c.z += uz * it; }
      }
    }
    for (const b of this.botlar) {
      if (b.hedef?.tur === 'mob' && !b.lider) { const m = this.bolge.get(b.zone)?.mob.get(b.hedef.id); if (m) m.vuran++; }
      else if (b.hedef && b.hedef.tur !== 'mob' && !b.olu) this.saldiran.set(b.hedef.id, (this.saldiran.get(b.hedef.id) || 0) + 1);
    }
    for (const b of this.botlar) {
      if (!b.hazir) continue;
      const g = this.bolge.get(b.zone); if (!g) continue;
      const eskiX = b.x, eskiZ = b.z, eskiClip = b.clip; b.vx = 0; b.vz = 0; b.clip = 'breath';
      if (b.pz) b.clip = 'sit_breath';   // pazarcı: tezgâhın başında oturur
      else if (b.olu) {
        if (b.oluBitis && simdi >= b.oluBitis && simdi - b.diriltIstendi > 3000) {   // kapıda yeniden doğ
          b.diriltIstendi = simdi; this.bekleyen.dirilt.push(b.id);
          if (b.rota) this.rotaBasla(b);   // (k281) kasabada doğar, Bowl yoluna baştan
          const p = b.rota ? null : b.bowl ? { x: BOWL.x + (b.r() - 0.5) * 50, z: BOWL.z + (b.r() - 0.5) * 50 } : b.bdw && this.bdwNokta ? (b.ulus === 1 ? { x: this.bdwNokta.kx, z: this.bdwNokta.kz } : { x: this.bdwNokta.ex, z: this.bdwNokta.ez }) : this.bas(b); if (p) { b.x = p.x + (b.r() - 0.5) * 12; b.z = p.z + (b.r() - 0.5) * 12; }   // (k256) Bowl botu Bowl çevresinde doğar
          b.hedef = null; b.wp = null;
        }
      } else if (simdi < b.bekle) { /* bekliyor */ }
      else if (b.alici && !b.takip) this.aliciAdim(b, simdi, dt);   // (k239)
      else if (b.takip) this.takipAdim(b, g, simdi, dt, animlar);   // (k193) oyuncunun partisindeki bot
      else if (b.lider && !b.lider.olu) this.uyeAdim(b, g, simdi, dt, animlar);
      else this.adim(b, g, simdi, dt, animlar);
      // yayın: hareket / klip değişince hemen (5 Hz), dururken saniyede bir
      const h = this.harita(b.anahtar);
      if ((b.clip !== eskiClip && simdi - b.sonGonder > 150) || ((b.x !== eskiX || b.z !== eskiZ) && simdi - b.sonGonder >= 380) || simdi - b.sonGonder > 1000) {   // (k190) hareket 2,5 Hz: oyuncuya giden veri yarıya
        b.sonGonder = simdi; b.s++;
        h.izgara.koy(b.id, b.x, b.z);
        h.bekle.set(b.id, JSON.stringify({ id: b.id, s: b.s, ts: simdi, x: +b.x.toFixed(2), y: 0, z: +b.z.toFixed(2), yaw: +b.yaw.toFixed(3), vx: +b.vx.toFixed(2), vz: +b.vz.toFixed(2), c: b.olu ? undefined : b.clip }));
      }
    }
    // (k257) bot ölüm / dirilme hareketi: 80 m içindeki oyunculara
    if (this.olumAnim.length) {
      const L = this.olumAnim; this.olumAnim = [];
      for (const { b, n, h } of L) { const hr = this.harita(b.anahtar); b.oluGoren = n === 'dead' ? new Set() : null;
        for (const o of hr.oyuncular.values()) if (o.ws.readyState === 1 && Math.abs(b.x - o.x) < 80 && Math.abs(b.z - o.z) < 80) try { o.ws.send(JSON.stringify({ t: 'ba', l: [{ id: b.id, n, h }] })); b.oluGoren?.add(o); } catch {} }
    }
    // (k268) sonradan yaklaşan / haritaya giren oyuncu ölü botu ayakta görmesin: ölü poz (klibin son karesi) bir kez gönderilir
    if (simdi - (this.oluTarama || 0) > 1000) {
      this.oluTarama = simdi;
      for (const b of this.botlar) {
        if (!b.olu || !b.hazir) continue;
        const hr = this.harita(b.anahtar); b.oluGoren ||= new Set();
        for (const o of hr.oyuncular.values()) {
          if (b.oluGoren.has(o) || o.ws.readyState !== 1 || Math.abs(b.x - o.x) >= 80 || Math.abs(b.z - o.z) >= 80) continue;
          try { o.ws.send(JSON.stringify({ t: 'ba', l: [{ id: b.id, n: 'dead', h: 1, b: 999 }] })); b.oluGoren.add(o); } catch {}
        }
      }
    }
    // vuruş animasyonları: 80 m içindeki oyunculara
    for (const [anahtar, l] of animlar) {
      const h = this.harita(anahtar);
      for (const o of h.oyuncular.values()) {
        if (o.ws.readyState !== 1 || o.ws.bufferedAmount > 262144) continue;
        const yakin = l.filter((a) => Math.abs(a.x - o.x) < 80 && Math.abs(a.z - o.z) < 80);
        if (yakin.length) try { o.ws.send(JSON.stringify({ t: 'ba', l: yakin.map((a) => (a.k ? { id: a.id, n: 'attack', h: 0, k: a.k } : { id: a.id, n: 'attack', h: 0 })) })); } catch {}
        const fx = yakin.flatMap((a) => [a.fx2 && { id: a.id, p: a.fx2 }, a.fx && { id: a.id, p: a.fx }].filter(Boolean));   // (k257) döküm + vuruş
        if (fx.length) try { o.ws.send(JSON.stringify({ t: 'bf', l: fx })); } catch {}
      }
    }
  }
  // (k239) pazar alıcıları: meydanda yavaşça dolaşır; 45 sn'de bir uygun oyuncu pazarı seçilir, boştaki bir alıcı oraya yürür,
  //   tezgâhın önünde birkaç saniye bakar, alır (bot_pazar_alici_al) ve satıcıya teşekkür PM'i atar
  aliciAdim(b, simdi, dt) {
    const a = b.alHedef;
    if (a) {
      if (simdi - a.t0 > 90000) { b.alHedef = null; return; }
      if (!this.yuru(b, a.x + a.ox, a.z + a.oz, dt, 0.6, Math.hypot(a.x - b.x, a.z - b.z) > 10 ? KOSU : YURU)) return;
      this.yuz(b, a.x, a.z);
      a.bak ??= simdi + 3000 + b.r() * 4000;
      if (simdi >= a.bak && !a.istek) { a.istek = true; this.aliciAl(b, a).finally(() => { b.alHedef = null; b.wp = null; b.bekle = Date.now() + 4000 + b.r() * 8000; }); }
      return;
    }
    if (!b.wp) b.wp = { x: PAZAR_MERKEZ.x + (b.r() - 0.5) * 70, z: PAZAR_MERKEZ.z + (b.r() - 0.5) * 40 };
    b.wpHiz ??= b.r() < 0.7 ? KOSU : YURU;   // (k280) oyuncular çoğunlukla koşarak dolaşır
    if (this.yuru(b, b.wp.x, b.wp.z, dt, 1, b.wpHiz)) { b.wp = null; b.wpHiz = null; b.bekle = simdi + 1500 + b.r() * 5000; }
  }
  // (k263) BDW: savaş sürerken her takımı 8'e tamamlayacak kadar bot açılır (gerçek oyuncu girdikçe azalır), savaş bitince kapanır
  async bdwTik() {
    if (!SIR || this.bdwMesgul) return; this.bdwMesgul = true;
    try {
      const r = await postJson(`${this.url}/rest/v1/rpc/bdw_bot_durum`, { apikey: SIR, 'Content-Profile': 'ko98' }, {}, 8000).catch(() => null);
      if (!r || r.durum !== 200 || !r.json) return;
      const d = r.json; if (Number.isFinite(Number(d.kx))) this.bdwNokta = { kx: Number(d.kx), kz: Number(d.kz), ex: Number(d.ex), ez: Number(d.ez) };
      for (const ulus of [1, 2]) {
        const L = this.botlar.filter((b) => b.bdw && b.ulus === ulus), ihtiyac = d.savas ? Math.max(0, 8 - Number(ulus === 1 ? d.k : d.e)) : 0;
        L.forEach((b, i) => {
          const ac = i < ihtiyac;
          if (ac && !b.hazir && this.bdwNokta) { const n = this.bdwNokta; b.x = (ulus === 1 ? n.kx : n.ex) + (b.r() - 0.5) * 8; b.z = (ulus === 1 ? n.kz : n.ez) + (b.r() - 0.5) * 8; b.hedef = null; b.wp = null; b.olu = false; b.bekle = Date.now() + 2000 + b.r() * 3000; b.hazir = true; }
          else if (!ac && b.hazir) { b.hazir = false; b.hedef = null; b.wp = null; }
        });
      }
      this.ist.bdw = { savas: !!d.savas, bot: this.botlar.filter((b) => b.bdw && b.hazir).length, k: d.k, e: d.e };
    } finally { this.bdwMesgul = false; }
  }
  async aliciTik() {
    if (!SIR || this.aliciMesgul) return; this.aliciMesgul = true;
    try {
      const bos = this.botlar.filter((b) => b.alici && b.hazir && !b.alHedef && !b.takip);
      if (!bos.length) return;
      const r = await postJson(`${this.url}/rest/v1/rpc/bot_pazar_alici_hedef`, { apikey: SIR, 'Content-Profile': 'ko98' }, {}, 8000).catch(() => null);
      if (!r || r.durum !== 200 || !Array.isArray(r.json)) return;
      for (const h of r.json.slice(0, 1 + Math.floor(Math.random() * 2))) {   // her turda 1-2 alım
        const i = Math.floor(Math.random() * bos.length), b = bos.splice(i, 1)[0]; if (!b) break;
        const ac = Math.random() * Math.PI * 2;
        b.alHedef = { s: Number(h.s), i: Number(h.i), x: Number(h.x), z: Number(h.z), ox: Math.sin(ac) * 2.2, oz: Math.cos(ac) * 2.2, t0: Date.now() };
        b.wp = null; b.bekle = 0;
      }
    } finally { this.aliciMesgul = false; }
  }
  async aliciAl(b, a) {
    const r = await postJson(`${this.url}/rest/v1/rpc/bot_pazar_alici_al`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p_satici: a.s, p_idx: a.i, p_bot: b.ad }, 8000).catch(() => null);
    if (!r || r.durum !== 200 || !r.json?.ok) return;
    this.ist.bot_pazar_alim = (this.ist.bot_pazar_alim || 0) + 1;
    const d = r.json, metin = `Selam! Pazarından ${d.ad}${d.adet > 1 ? ' x' + d.adet : ''} aldım (${Number(d.tutar).toLocaleString("tr-TR")} Noah). Teşekkürler!`;
    const o = this.harita(b.anahtar).oyuncular.get(String(a.s));
    if (o?.ws?.readyState === 1) try { o.ws.send(JSON.stringify({ t: 'pm', id: null, from_char: b.id, from_name: b.ad, to_char: a.s, metin, bot: true, created_at: new Date().toISOString() })); } catch {}
  }
  yuz(b, tx, tz) { if (Math.hypot(tx - b.x, tz - b.z) > 0.05) b.yaw = Math.atan2(tx - b.x, tz - b.z); return true; }   // hedefe dön
  // (k183) yetenekler: büyücü tek hedef büyüsü + ara ara alan büyüsü (Inferno / Blizzard / Thundercloud / Meteor Fall),
  //   savaşçı / rogue / priest yetenek vuruşu (KO hedef efekti). Efekt istemcide mobun / hedefin üstünde oynar.
  // (k257) gerçek oyuncu gibi yetenek kullanımı: sınıfın seviyede açık yeteneklerinden bekleme süresi dolmuş olanı (rastgele) kullanır;
  //   döküm efekti botun üstünde, vuruş efekti hedefte. Okçu / suikastçı / savaşçı / büyücü her vuruşta, rahip saldırı + müttefiklere şifa.
  // (k286) öldürme duyurusu (sol alt sohbet: "Öldüren -> Ölen"): o haritadaki herkese
  olumYayin(anahtar, a, an, v, vn, x, z) {
    const s = JSON.stringify({ t: 'kl', a, an, v, vn, x: Math.round(x), z: Math.round(z) });
    for (const o of this.harita(anahtar).oyuncular.values()) if (o.ws?.readyState === 1) try { o.ws.send(s); } catch {}
    this.ist.olum_duyuru = (this.ist.olum_duyuru || 0) + 1;
  }
  botVuruldu(id, o) {   // oyuncu bota vurdu: bot ölürse öldüren o oyuncu olarak duyurulur
    const b = this.botlar.find((x) => x.id === id); if (b && o) b.sonVuran = { ad: o.ad || 'Oyuncu', ulus: o.nation, t: Date.now() };
  }
  // (k287) her rota botunun kendi dolaşma merkezi: son noktanın 70 m çevresinde (her canında yeni) → kavgalar tek noktada yığılmaz, Bowl çevresine yayılır
  rotaMerkez(b) {
    if (!b.rotaM) { const R = b.yol || ROTA[b.ulus], [mx, mz] = R[R.length - 1], a = b.r() * Math.PI * 2, rr = 20 + b.r() * 50; b.rotaM = [mx + Math.sin(a) * rr, mz + Math.cos(a) * rr]; }
    return b.rotaM;
  }
  rotaBasla(b) {   // (k281) ulusunun kasabasında (Ronark Land üssü) doğar, yola baştan başlar
    const p = this.bas(b) || { x: ROTA[b.ulus][0][0], z: ROTA[b.ulus][0][1] };
    // (k282) yolun ilk noktası üssün 250 m'den uzağındaysa (ör. El Morad üssü haritanın batısında, verilen ilk noktalar Karus üssünün yanında) üsten doğrudan son noktaya gider
    const R0 = ROTA[b.ulus]; b.yol = Math.hypot(R0[0][0] - p.x, R0[0][1] - p.z) > 250 ? [R0[R0.length - 1]] : R0;
    b.x = p.x + (b.r() - 0.5) * 8; b.z = p.z + (b.r() - 0.5) * 8; b.rotaBas = { x: b.x, z: b.z }; b.rotaM = null; b.rotaI = 0; b.wp = null; b.hedef = null;
  }
  sabitYetenek(b) {
    if (b.sabitY !== undefined) return b.sabitY;
    const L = BOT_YET[b.sinif === 1 ? 'savasci' : 'okcu'] || [];
    const esik = b.seviye >= 70 ? 70 : b.seviye >= 60 ? 60 : b.seviye;
    const tek = L.filter((y) => !y.a && y.sv <= esik);
    const en = tek.length ? tek.filter((y) => y.sv === tek[tek.length - 1].sv) : [];
    // aynı seviyede birden çok yetenek varsa sınıfın ana saldırı sekmesinden olanı (savaşçı 60: Sword dancing, 70: Howling Sword; okçu 60: Shadow hunter, 70: Dark pursuer)
    const tercih = { savasci: ['Howling Sword', 'Sword dancing'], okcu: ['Dark pursuer', 'Shadow hunter'] }[b.sinif === 1 ? 'savasci' : 'okcu'];
    b.sabitY = en.find((y) => tercih.includes(y.ad)) || en[0] || null;
    return b.sabitY;
  }
  // (k277) oyuncu gibi yetenek seçimi: oyunun yetenek tablosundan (BOT_YET), seviyesine uygun en iyi ~6 yetenek arasından, gerçek bekleme süreleriyle
  yetenekSec(b, simdi) {
    const tur = b.sinif === 3 ? 'buyucu' : b.sinif === 4 ? 'rahip' : b.sinif === 2 ? (b.yay ? 'okcu' : 'suikast') : 'savasci';
    const cd = (b.cd ||= {}), L = BOT_YET[tur] || [];
    const uygun = L.map((y, i) => [y, i]).filter(([y]) => y.sv <= b.seviye).slice(-6);   // tablo seviyeye göre sıralı: en güçlü son 6
    const hazir = uygun.filter(([, i]) => (cd[i] || 0) <= simdi);
    if (!hazir.length) return null;
    const alan = hazir.filter(([y]) => y.a), tek = hazir.filter(([y]) => !y.a);
    const havuz = alan.length && (b.r() < 0.2 || !tek.length) ? alan : tek;
    const [y, i] = havuz[Math.floor(b.r() * havuz.length)];
    cd[i] = simdi + Math.max(1200, y.cd) + b.r() * 500;
    return y;
  }
  vur(b, simdi, animlar, hedef = null) {
    const okcu = b.sinif === 2 && b.yay;
    b.atkAra ??= (b.sinif === 3 ? 1500 : okcu ? 1100 : b.sinif === 4 ? 1300 : VURUS) + Math.floor(b.r() * 250);   // her bot biraz farklı hızda
    if (simdi - b.atk < b.atkAra) return false;
    b.atk = simdi; const l = animlar.get(b.anahtar) || [];
    const a = { id: b.id, x: b.x, z: b.z };
    b.sonKat = 1;   // (k275) yetenek vuruşu düz vuruştan güçlü (sunucu bot_vds_tick: k)
    if (hedef) {
      // (k275) gerçek oyuncu gibi: düz vuruş (R) ile yetenek karışık — okçu çoğunlukla yetenek, savaşçı / suikastçı yarı yarıya, rahip az
      // (k280) savaşçı ve okçu: seviyesinin yeteneğini sabit kullanır (60 → 60 yeteneği, 70 → 70 yeteneği), düz vuruş / yumruk yok
      const sabit = b.sinif === 1 || (b.sinif === 2 && b.yay);
      const oran = b.sinif === 4 ? 0.4 : 0.55;
      const y = sabit ? this.sabitYetenek(b) : b.r() < oran ? this.yetenekSec(b, simdi) : null;
      if (y) {
        b.sonKat = sabit ? 1.3 : y.a ? 1.3 : 1.5;   // (k280) sabit yetenek her vuruşta: hasar dengesi için 1,3
        a.k = y.k;   // kol animasyonu adayları (istemci ilk var olanı oynatır)
        const nova = !!y.a && !hedef.parti;
        if (y.c && y.c !== 500) a.fx2 = { k: 'o', id: y.c, o: b.id, b: 0.7 };   // döküm (yay çekme 500 hariç)
        const gec = y.t === 3 ? 300 : y.t === 2 ? 0 : 120;   // (k279) gecikme kısaltıldı: büyü 650 → 300, yakın 380 → 120 ms
        if (hedef.mob != null) a.fx = { k: 'z', id: y.h, m: hedef.mob, x: +hedef.x.toFixed(2), y: 0, z: +hedef.z.toFixed(2), ...(nova ? { tam: 1, b: 1 } : { b: 0.9 }) };
        else {
          const ms = Math.round(Math.max(150, Math.min(600, Math.hypot(hedef.x - b.x, hedef.z - b.z) * 25)));   // (k279) uçuş daha hızlı
          a.fx = { k: 'o', id: y.h, o: String(hedef.o), b: nova ? 1 : 0.9, ...(y.u ? { u: y.u, ums: ms, g: gec } : { g: gec }) };
        }
        if (nova) b.nova = true;
      }
    }
    l.push(a); animlar.set(b.anahtar, l);
    // rahip: yakındaki (savaşan öncelikli) müttefik bota ya da kendine şifa
    if (b.sinif === 4 && !b.olu && simdi - (b.sifaT || 0) > 4500 + b.r() * 4000) {
      b.sifaT = simdi;
      let m = b;
      const P = b.lider || (b.lider === null && this.botlar.some((k) => k.lider === b) ? b : null);   // (k260) önce kendi partisi
      for (const k of this.botlar) if (k !== b && !k.olu && k.hazir && k.zone === b.zone && k.ulus === b.ulus && Math.abs(k.x - b.x) < 18 && Math.abs(k.z - b.z) < 18) { const parti = P && (k === P || k.lider === P); if (parti || m === b) m = k; if (parti && k.hedef) break; }
      const grup = b.seviye >= 57 && b.r() < 0.3;
      l.push({ id: b.id, x: b.x, z: b.z, fx: { k: 'o', id: b.seviye >= 54 ? (grup ? 603 : 605) : 603, o: String(grup ? b.id : m.id), b: grup ? 1 : 0.8 }, fx2: { k: 'o', id: 2603, o: b.id, b: 0.7 } });
    }
    return true;
  }

  adim(b, g, simdi, dt, animlar) {
    // (k259) Bowl botu Bowl'dan uzaklaşmaz: 70 m'yi geçince hedefi bırakıp geri döner
    if (b.bowl && (b.x - BOWL.x) ** 2 + (b.z - BOWL.z) ** 2 > 110 * 110) {
      b.hedef = null;
      if (!b.wp || (b.wp.x - BOWL.x) ** 2 + (b.wp.z - BOWL.z) ** 2 > 90 * 90) { const a = b.r() * Math.PI * 2, rr = Math.sqrt(b.r()) * 80; b.wp = { x: BOWL.x + Math.sin(a) * rr, z: BOWL.z + Math.cos(a) * rr }; }
      if (this.yuru(b, b.wp.x, b.wp.z, dt, 1.5)) b.wp = null;
      return;
    }
    // (k281) rota botu tasması: kovaladığı hedef onu yolundan çok uzağa götürdüyse bırakır, yoluna döner (5 sn yeni kavga aramaz)
    if (b.rota) {
      const R = (b.yol || ROTA[b.ulus]), i = Math.min(b.rotaI, R.length - 1), [ax, az] = b.rotaI >= R.length ? this.rotaMerkez(b) : R[i];
      const onc = i > 0 ? { x: R[i - 1][0], z: R[i - 1][1] } : (b.rotaBas || { x: ax, z: az });
      const lim = b.rotaI >= R.length ? 90 : Math.max(150, Math.hypot(ax - onc.x, az - onc.z) + 60);
      if ((b.x - ax) ** 2 + (b.z - az) ** 2 > lim * lim) {
        if (b.hedef) { b.hedef = null; b.dusmanT = simdi + 5000; }
        b.wp = null; this.yuru(b, ax, az, dt, 3, KOSU); return;
      }
    }
    const menzil = b.yay ? UZAK : MELEE;
    // Ronark: düşman önceliklidir
    if (b.pk && this.kayitli) {
      if (!b.dusmanT || simdi - b.dusmanT > 1000) { b.dusmanT = simdi; const d = this.dusmanSec(b); if (d && (!b.hedef || b.hedef.tur === 'mob' || b.hedef.id !== d.id)) { b.hedef = d; b.pkAci = null; this.saldiran.set(d.id, (this.saldiran.get(d.id) || 0) + 1); } else if (!d && b.hedef && b.hedef.tur !== 'mob') b.hedef = null; }
      const h = b.hedef;
      if (h && h.tur !== 'mob') {
        const tx = h.tur === 'oyuncu' ? h.o.x : h.k.x, tz = h.tur === 'oyuncu' ? h.o.z : h.k.z;
        if ((h.tur === 'bot' && h.k.olu) || (h.tur === 'oyuncu' && (h.o.olu || simdi - h.o.t > 8000)) || Math.hypot(tx - b.x, tz - b.z) > 95) { b.hedef = null; return; }   // (k273) kovalama 45 → 95 m
        const ac = b.pkAci ??= b.r() * Math.PI * 2, mr = menzil * (0.6 + b.r() * 0.01 + (b.id.length % 3) * 0.12);   // (k257) her bot hedefin farklı yanında durur
        if (this.yuru(b, tx + Math.sin(ac) * mr, tz + Math.cos(ac) * mr, dt, 0.4, KOSU) && this.yuz(b, tx, tz) && this.vur(b, simdi, animlar, { o: h.id, x: tx, z: tz })) {
          if (h.tur === 'oyuncu') this.bekleyen.oyuncu.push({ bot: b.id, char: h.id, k: b.sonKat || 1 }); else { this.bekleyen.bot.push({ bot: b.id, hedef: h.id, k: b.sonKat || 1 }); h.k.sonVuran = { ad: b.ad, ulus: b.ulus, t: simdi }; }
        }
        return;
      }
    }
    // farm: mob
    if (b.hedef?.tur === 'mob') {
      const m = g.mob.get(b.hedef.id);
      if (!m || m.olu) { b.hedef = null; b.bekle = simdi + 500 + b.r() * 1500; return; }
      const k = this.mobKonum?.(b.zone, m.id) || m;   // (k202) mob motorundaki konum (oyuncuların gördüğü yer)
      const ac = b.aci ??= b.r() * Math.PI * 2, mr = menzil * 0.85, ax = k.x + Math.sin(ac) * mr, az = k.z + Math.cos(ac) * mr;
      const yakin = Math.hypot(ax - b.x, az - b.z) < 6;
      if (this.yuru(b, ax, az, dt, 0.3, KOSU) && this.yuz(b, k.x, k.z) && this.vur(b, simdi, animlar, { mob: m.id, x: k.x, z: k.z })) {
        if (b.nova) { b.nova = false; b.vurus += 2; }
        if (++b.vurus >= b.gerek) { b.aci = null; m.olu = true; m.yerelOlu = simdi + 30000; this.bekleyen.mob.push(m.id); this.onMobOldu?.(b.zone, m.id); b.hedef = null; b.bekle = simdi + 800 + b.r() * 2500; }
      }
      return;
    }
    if (!b.mobT || simdi - b.mobT > 1500) {
      b.mobT = simdi; const m = !b.bowl && !b.bdw && !b.rota && (g.canliOran ?? 1) >= 0.55 ? this.hedefSec(b, g) : null;   // (k190) bölgedeki mobların en az ~yarısı oyunculara kalsın
      if (m && b.r() < 0.85) { b.hedef = { tur: 'mob', id: m.id }; b.vurus = 0; b.gerek = 4 + Math.floor(b.r() * 6); m.vuran++; return; }
    }
    // dolaş (nokta okçusu noktasının 8 m çevresinde bekler)
    if (b.rota) {   // (k281) yol boyunca koşar (her noktada biraz dağınık), sonra son noktanın 100 m çevresinde dolaşır
      const R = (b.yol || ROTA[b.ulus]);
      if (b.rotaI < R.length) {
        if (!b.wp) { const [x, z] = R[b.rotaI]; b.wp = { x: x + (b.r() - 0.5) * 10, z: z + (b.r() - 0.5) * 10 }; }
        if (this.yuru(b, b.wp.x, b.wp.z, dt, 2, KOSU)) { b.wp = null; b.rotaI++; }
        return;
      }
      if (!b.wp) { const [mx, mz] = this.rotaMerkez(b), a = b.r() * Math.PI * 2, rr = Math.sqrt(b.r()) * 60; b.wp = { x: mx + Math.sin(a) * rr, z: mz + Math.cos(a) * rr }; b.wpHiz = b.r() < 0.6 ? KOSU : YURU; }
      if (this.yuru(b, b.wp.x, b.wp.z, dt, 1.5, b.wpHiz || KOSU)) { b.wp = null; b.bekle = simdi + 1000 + b.r() * 4000; }
      return;
    }
    if (!b.wp && b.bdw) { const n = this.bdwNokta, hd = n && (b.ulus === 1 ? { x: n.ex, z: n.ez } : { x: n.kx, z: n.kz }); if (hd) b.wp = { x: hd.x + (b.r() - 0.5) * 40, z: hd.z + (b.r() - 0.5) * 40 }; }   // (k263) karşı üsse doğru
    if (!b.wp) b.wp = b.bowl ? ((a, rr) => ({ x: BOWL.x + Math.sin(a) * rr, z: BOWL.z + Math.cos(a) * rr }))(b.r() * Math.PI * 2, Math.sqrt(b.r()) * 100) : b.spot ? { x: b.spot.x + (b.r() - 0.5) * 16, z: b.spot.z + (b.r() - 0.5) * 16 } : this.wpSec(b, g);
    if (!b.wp) return;
    if (this.yuru(b, b.wp.x, b.wp.z, dt, 1.5)) { b.wp = null; b.bekle = simdi + 1000 + b.r() * 5000; }
  }
  // (k193) oyuncu bota parti daveti gönderir → bot kabul eder: oyuncuyu izler, oyuncunun vurduğu moba (görsel olarak) eşlik eder
  partiKatil(o, id) {
    const b = this.botlar.find((x) => x.id === id);
    if (!b || !b.hazir || b.pz || b.olu) return { ok: false, reason: 'This character cannot join a party right now.' };
    if (b.anahtar !== o.anahtar) return { ok: false, reason: 'You cannot invite a player in another zone.' };
    if (b.ulus !== o.nation && b.zone !== 'moradon') return { ok: false, reason: 'You cannot invite a player of the other nation.' };
    if (b.takip && b.takip !== o && !b.takip.kapali) return { ok: false, reason: b.ad + ' is already in a party.' };
    if (Math.hypot(b.x - o.x, b.z - o.z) > 40) return { ok: false, reason: 'The player is too far away.' };
    let n = 0; for (const x of this.botlar) if (x.takip === o) n++;
    if (n >= 7) return { ok: false, reason: 'The party is full.' };
    for (const x of this.botlar) if (x.lider === b) { x.lider = null; x.ofs = null; }   // botun kendi partisi dağılır
    b.lider = null; b.hedef = null; b.wp = null; b.bekle = 0; b.takip = o; b.ofs = { x: (b.r() - 0.5) * 5, z: (b.r() - 0.5) * 5 };
    return { ok: true, ad: b.ad, sv: b.seviye, sinif: b.cls, irk: b.irk, ulus: b.ulus };
  }
  partiBirak(o, id = null) { for (const b of this.botlar) if (b.takip === o && (!id || b.id === id)) { b.takip = null; b.hedef = null; b.wp = null; } }
  takipAdim(b, g, simdi, dt, animlar) {
    const o = b.takip;
    if (o.kapali || o.anahtar !== b.anahtar || simdi - o.t > 120000) { b.takip = null; return; }
    if (b.sinif === 4 && SIR && !b.sifaIstek && simdi - (b.oSifaT || 0) > 5000 && Math.hypot(o.x - b.x, o.z - b.z) < 25) {   // (k260) partideki rahip bot oyuncuyu iyileştirir (gerçek HP)
      b.oSifaT = simdi; b.sifaIstek = true;
      const n = b.seviye >= 54 ? 960 : b.seviye >= 45 ? 720 : b.seviye >= 36 ? 480 : 240;
      postJson(`${this.url}/rest/v1/rpc/bot_sifa`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p_char: Number(o.id), p_miktar: n }, 5000).then((r) => {
        const d = r?.json; if (!d?.iyilesti) return;
        const l = animlar.get(b.anahtar) || []; l.push({ id: b.id, x: b.x, z: b.z, fx: { k: 'o', id: b.seviye >= 54 ? 605 : 603, o: String(o.id), b: 0.8 }, fx2: { k: 'o', id: 2603, o: b.id, b: 0.7 } }); animlar.set(b.anahtar, l);
        try { if (o.ws?.readyState === 1) o.ws.send(JSON.stringify({ t: 'bs', hp: d.hp, max_hp: d.max_hp, n: d.iyilesti, ad: b.ad })); } catch {}
      }).catch(() => {}).finally(() => { b.sifaIstek = false; });
    }
    // (k286) PvP bölgesinde partideki bot oyuncunun 45 m çevresindeki düşman oyuncu / bota saldırır (oyuncudan 60 m'den fazla uzaklaşmaz)
    if (b.pk && this.kayitli) {
      const yer = (h) => (h.tur === 'oyuncu' ? h.o : h.k);
      if (!b.dusmanT || simdi - b.dusmanT > 1000) {
        b.dusmanT = simdi; const d = this.dusmanSec(b);
        if (d && Math.hypot(yer(d).x - o.x, yer(d).z - o.z) <= 45) { if (!b.hedef || b.hedef.id !== d.id) { b.hedef = d; b.pkAci = null; } }
        else if (!d && b.hedef?.tur !== 'mob') b.hedef = null;
      }
      const h = b.hedef;
      if (h && h.tur !== 'mob') {
        const { x: tx, z: tz } = yer(h);
        if ((h.tur === 'bot' && h.k.olu) || (h.tur === 'oyuncu' && (h.o.olu || simdi - h.o.t > 8000)) || Math.hypot(tx - o.x, tz - o.z) > 60) b.hedef = null;
        else {
          const ac = b.pkAci ??= b.r() * Math.PI * 2, mr = (b.yay ? UZAK : MELEE) * 0.7;
          if (this.yuru(b, tx + Math.sin(ac) * mr, tz + Math.cos(ac) * mr, dt, 0.4, KOSU) && this.yuz(b, tx, tz) && this.vur(b, simdi, animlar, { o: h.id, x: tx, z: tz })) {
            if (h.tur === 'oyuncu') this.bekleyen.oyuncu.push({ bot: b.id, char: h.id, k: b.sonKat || 1 }); else { this.bekleyen.bot.push({ bot: b.id, hedef: h.id, k: b.sonKat || 1 }); h.k.sonVuran = { ad: b.ad, ulus: b.ulus, t: simdi, takip: o.id }; }   // (k294) takip: botun partisindeki oyuncu → öldürünce NP ona
          }
          return;
        }
      }
    }
    const m0 = o.hm != null && simdi - (o.hmT || 0) < 5000 ? g.mob.get(o.hm) : null;
    const k = m0 && (this.mobKonum?.(b.zone, m0.id) || m0);   // (k202) mob motorundaki gerçek konum: vuruş / büyü mobun durduğu yere iner
    if (m0 && !m0.olu && k && Math.hypot(k.x - o.x, k.z - o.z) < 25) {   // oyuncunun hedefi: yanına gidip vurur; hasar gerçek, son vuruşun ödülü oyuncunun
      const ac = (b.uyeAci ??= b.r() * Math.PI * 2), mr = (b.yay ? UZAK : MELEE) * 0.85;
      if (this.yuru(b, k.x + Math.sin(ac) * mr, k.z + Math.cos(ac) * mr, dt, 0.3, KOSU) && this.yuz(b, k.x, k.z)
        && this.vur(b, simdi, animlar, { mob: m0.id, x: k.x, z: k.z, parti: true })) this.partiVur.push({ o, mob: m0.id, x: k.x, z: k.z, zone: b.zone });
      return;
    }
    const tx = o.x + b.ofs.x, tz = o.z + b.ofs.z;
    if (Math.hypot(tx - b.x, tz - b.z) > 120) { b.x = tx; b.z = tz; return; }
    this.yuru(b, tx, tz, dt, 1.2, Math.hypot(tx - b.x, tz - b.z) > 6 ? KOSU : YURU);
  }
  uyeAdim(b, g, simdi, dt, animlar) {   // parti üyesi: liderin mobuna vurur, yoksa liderin yanında yürür
    const L = b.lider;
    if (L.hedef?.tur === 'mob') {
      const m = g.mob.get(L.hedef.id);
      if (m && !m.olu) { const k = this.mobKonum?.(b.zone, m.id) || m, ac = (L.aci ?? 0) + (b.uyeAci ??= (1 + b.r() * 4) * (b.r() < 0.5 ? -0.5 : 0.5)), mr = (b.yay ? UZAK : MELEE) * 0.85;
        if (this.yuru(b, k.x + Math.sin(ac) * mr, k.z + Math.cos(ac) * mr, dt, 0.3, KOSU) && this.yuz(b, k.x, k.z)) this.vur(b, simdi, animlar, { mob: m.id, x: k.x, z: k.z }); return; }
    }
    const tx = L.x + b.ofs.x, tz = L.z + b.ofs.z;
    if (Math.hypot(tx - b.x, tz - b.z) > 120) { b.x = tx; b.z = tz; return; }   // çok geride kaldıysa yanına (ışınlanma)
    this.yuru(b, tx, tz, dt, 1.2, Math.hypot(tx - b.x, tz - b.z) > 6 ? KOSU : YURU);
  }

  // (k202) parti botlarının vuruşları: bot_parti_vur (mob canı düşer; son vuruş oyuncu adına → tecrübe, ganimet, görev)
  async partiVurIsle() {
    if (!SIR || this.partiMesgul || !this.partiVur.length) return;
    const l = this.partiVur.splice(0, 40); this.partiMesgul = true;
    try {
      for (const v of l) {
        if (v.o.kapali) continue;
        const r = await postJson(`${this.url}/rest/v1/rpc/bot_parti_vur`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p_char: Number(v.o.id), p_mob: v.mob, p_mx: v.x, p_mz: v.z }, 5000).catch(() => null);
        if (!r || r.durum < 200 || r.durum >= 300) { this.ist.bot_db_hata++; if (r && this.ist.bot_db_hata % 30 === 1) console.warn('bot_parti_vur', r.durum, JSON.stringify(r.json).slice(0, 160)); continue; }
        const j = r.json || {};
        if (j.killed) { this.onMobOldu?.(v.zone, v.mob); try { if (v.o.ws?.readyState === 1) v.o.ws.send(JSON.stringify({ t: 'bpv', mob: v.mob, r: j })); } catch {} }
      }
    } finally { this.partiMesgul = false; }
  }
  async dbTick() {
    this.partiVurIsle().catch(() => {});
    if (SIR && this.partiNp?.length) {   // (k294) partideki botun öldürdüğü düşman: NP botun partisindeki oyuncuya (ve yakındaki parti üyelerine)
      const l = this.partiNp.splice(0, 50);
      postJson(`${this.url}/rest/v1/rpc/bot_parti_np`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p: l }, 8000)
        .then((r) => { if (r.durum >= 200 && r.durum < 300) this.ist.parti_np = (this.ist.parti_np || 0) + l.length; else this.ist.parti_np_hata = r.durum; }).catch(() => {});
    }
    if (!SIR || this.dbMesgul || !this.botlar.length) return;
    const p = this.bekleyen; this.bekleyen = { mob: [], oyuncu: [], bot: [], dirilt: [] };
    this.dbMesgul = true;
    try {
      const r = await postJson(`${this.url}/rest/v1/rpc/bot_vds_tick`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p }, 8000);
      if (r.durum < 200 || r.durum >= 300) { this.ist.bot_db_hata++; if (this.ist.bot_db_hata % 30 === 1) console.warn('bot_vds_tick', r.durum, JSON.stringify(r.json).slice(0, 200)); return; }
      const j = r.json || {};
      this.ist.bot_mob_olum += Number(j.mob) || 0; this.ist.bot_pk += Number(j.pk) || 0;
      // (k279) bot → oyuncu vuruşları doğrudan oyuncunun bağlantısına (Realtime yayınına güvenmeden): sağ bilgi çubuğunda hasar, can, ölüm
      if (Array.isArray(j.vl) && j.vl.length) {
        for (const v of j.vl) {
          const b = this.botlar.find((x) => x.id === v.from); if (!b) continue;
          const o = this.harita(b.anahtar).oyuncular.get(String(v.hedef)) || this.harita(b.anahtar).oyuncular.get(Number(v.hedef));
          if (o?.ws?.readyState === 1) try { o.ws.send(JSON.stringify({ t: 'pvp', p: v })); } catch {}
          if (v.dead && o) this.olumYayin(b.anahtar, b.ad, b.ulus, o.ad || 'Oyuncu', o.nation, o.x, o.z);   // (k286)
          if (v.dead && b.takip?.id != null) this.partiNp.push({ c: String(b.takip.id), h: Number(o?.nation) || (b.ulus === 1 ? 2 : 1) });   // (k294) partideki bot öldürdü → NP oyuncuya
        }
        this.ist.bot_vurus_ileti = (this.ist.bot_vurus_ileti || 0) + j.vl.length;
      }
      if (Array.isArray(j.botlar)) {
        const durum = new Map(j.botlar.map((a) => [a[0], a]));
        for (const b of this.botlar) {
          const a = durum.get(b.id); if (!a) continue;
          const olu = a[3] != null || (a[1] != null && Number(a[1]) <= 0);
          if (!olu && b.sonHp != null && Number(a[1]) < b.sonHp) { b.vurulduT = Date.now(); b.dusmanT = 0; }   // (k273) vuruldu: hemen karşılık ver
          b.sonHp = Number(a[1]);   // (k268) can 0 ama ölüm zamanı yoksa da ölü say
          if (olu && !b.olu) { const kv = b.sonVuran && Date.now() - b.sonVuran.t < 10000 ? b.sonVuran : null; if (kv) this.olumYayin(b.anahtar, kv.ad, kv.ulus, b.ad, b.ulus, b.x, b.z); if (kv?.takip != null) this.partiNp.push({ c: String(kv.takip), h: b.ulus }); b.sonVuran = null; b.olu = true; b.hedef = null; b.wp = null; b.vx = 0; b.vz = 0; this.olumAnim.push({ b, n: 'dead', h: 1 }); }   // (k257) yere düşer
          if (olu) b.oluBitis = a[3] != null ? Number(a[3]) : (b.oluBitis || Date.now() + 15000);
          else if (b.olu && Number(a[1]) > 0) { if (b.rota) { b.rotaI = 0; b.wp = null; } b.olu = false; b.oluBitis = 0; b.bekle = Date.now() + 1500; b.hedef = null; b.wp = null; this.olumAnim.push({ b, n: 'stopx', h: 0 }); }   // (k257) kalkar
        }
      }
    } catch (e) { this.ist.bot_db_hata++; }
    finally { this.dbMesgul = false; }
  }
}
