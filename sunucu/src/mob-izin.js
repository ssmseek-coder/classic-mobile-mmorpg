// Gölge mob testine katılabilecek karakterlerin izin listesini ve doğrulamasını yapar.
// Boş/bozuk liste tüm karakterleri reddeder; varsayılan kapalıdır.
export function mobGolgeIzinListesi(raw = '') {
  return new Set(String(raw ?? '').split(',').map((id) => id.trim()).filter((id) => /^\\d+$/.test(id)));
}

export function mobGolgeIzinli(karakterId, izinliler) {
  const id = String(karakterId ?? '');
  return /^\\d+$/.test(id) && izinliler instanceof Set && izinliler.has(id);
}
