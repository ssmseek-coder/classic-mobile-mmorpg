#!/usr/bin/env python3
import sys, os, json, glob, traceback
sys.path.insert(0, os.path.dirname(__file__))
import zemin, nesne
Z, D, OUT = 'ham/data/Zones', 'ham/data', 'cikti'
rapor = {}
for gtd in sorted(glob.glob(f'{Z}/*.gtd')):
    h = os.path.basename(gtd)[:-4]; c = os.path.join(OUT, h); r = {}
    try:
        meta = zemin.donustur(Z, f'{D}/DTex', h, c); r['N'] = meta['size']
        w = zemin.su_donustur(Z, D, h, c)
        if w: meta['water'] = w; r['su'] = len(w['ponds'])
        json.dump(meta, open(os.path.join(c, 'meta.json'), 'w'), separators=(',', ':'))
        if os.path.exists(f'{Z}/{h}.opd'):
            o = nesne.donustur(f'{Z}/{h}.opd', D, os.path.join(c, 'objects')); r.update(sekil=o['sekil'], doku=o['doku'], eksik=o['eksik_say'], mb=o['mb'])
            if o['eksik_say']: r['eksik_ornek'] = o['eksik'][:5]
    except Exception as e:
        r['HATA'] = f'{type(e).__name__}: {e}'; traceback.print_exc()
    rapor[h] = r; print(h, r, flush=True)
json.dump(rapor, open(os.path.join(OUT, 'rapor.json'), 'w'), ensure_ascii=False, indent=1)
