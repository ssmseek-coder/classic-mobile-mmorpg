// Gölge mob testine katılabilecek karakterlerin izin listesini ve doğrulamasını yapar.
// Boş/bozuk liste tüm karakterleri reddeder; varsayılan kapalıdır.
const sayisalKimlik = (id) => id.length > 0 && [...id].every((ch) => ch >= '0' && ch <= '9');

export function mobGolgeIzinListesi(raw = '') {
  return new Set(String(raw ?? '').split(',').map((id) => id.trim()).filter(sayisalKimlik));
}

export function mobGolgeIzinli(karakterId, izinliler) {
  const id = String(karakterId ?? '');
  return sayisalKimlik(id) && izinliler instanceof Set && izinliler.has(id);
}
