// Herkes için sabit tam ekran düğmesi (sağ üst köşe): giriş, sunucu / karakter seçimi ve oyun boyunca görünür.
// GM'in kendi düğme şeridi (#ko-gm-ust) varsa o kullanılır, bu düğme gizlenir (client.css).
import { tamEkranDegis, tamEkranda } from './tablet.js';

export function tamEkranDugme() {
  if (document.getElementById('ko-tam-btn')) return;
  const b = document.createElement('button');
  b.id = 'ko-tam-btn'; b.type = 'button'; b.title = 'Fullscreen'; b.setAttribute('aria-label', 'Fullscreen');
  b.innerHTML = '<svg viewBox="0 0 24 24"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>';
  const durum = () => b.classList.toggle('acik', tamEkranda());
  b.addEventListener('pointerdown', (e) => e.stopPropagation());
  b.addEventListener('click', (e) => { e.stopPropagation(); tamEkranDegis(); setTimeout(durum, 150); });
  for (const ev of ['fullscreenchange', 'webkitfullscreenchange']) document.addEventListener(ev, durum);
  durum();
  (document.body ? Promise.resolve() : new Promise((r) => addEventListener('DOMContentLoaded', r, { once: true }))).then(() => document.body.append(b));
}
