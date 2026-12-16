// GM (yalnız state.ghost): dokunmatik ekranda iki küçük düğme — Gizlen (oyunculardan saklan) ve Hız (%300 yürüyüş, klavyedeki V).
export function gmDugmeleri(state, hud) {
  let el = null;
  const kur = () => {
    el = document.createElement('div'); el.id = 'ko-gm-dugme';
    el.innerHTML = '<button type="button" data-g="gizle">Gizlen</button><button type="button" data-g="hiz">Hız</button><button type="button" data-g="tara">Tara</button>';
    document.body.append(el);
    const boya = () => {
      el.querySelector('[data-g="gizle"]').classList.toggle('acik', !!state.net?.gizli);
      el.querySelector('[data-g="hiz"]').classList.toggle('acik', !!state.hizli);
    };
    el.addEventListener('click', (e) => {
      const b = e.target.closest('button[data-g]'); if (!b) return; e.stopPropagation();
      if (b.dataset.g === 'tara') { state.engelTara?.(); return; }
      if (b.dataset.g === 'hiz') { state.hizli = !state.hizli; hud.notice?.(state.hizli ? 'GM speed: 300%' : 'GM speed: normal'); }
      else { const v = !state.net?.gizli; state.net?.setGizli?.(v); hud.notice?.(v ? 'GM: hidden from players' : 'GM: visible to players'); }
      setTimeout(boya, 50);
    });
    boya();
  };
  setInterval(() => {
    const gm = !!state.ghost;
    if (gm && !el) kur();
    if (el) el.hidden = !gm;
  }, 1500);
}
