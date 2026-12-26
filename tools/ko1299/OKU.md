# KO 1299 dönüştürücü

KO 1299 istemci verisini (Zones, DTex, Object, Chr, Item, Data/*.tbl) oyunun biçimine çevirir. Çıktı `zones-1299` dalına konur; yayın akışı onu `web/zones`'a kopyalar.

- `tumu.py`: 21 haritanın hepsi (zemin, su, nesneler) → `cikti/<harita>/`
- `zemin.py`: GTD/GTT/TCT → terrain.bin, tiles.bin, colormap.jpg, su (water.bin)
- `nesne.py`, `opd.py`: OPD + n3pmesh → objects/
- `npc.py`: NPC_Looks.tbl + n3joint/n3anim/n3cpart → npc/modeller.json + npc_<pid>.bin (TAKMA: 1299'da olmayan NPC'lere yakın görünüm)
- `esya.py`: Item/*.n3cplug (silah) ve *.n3cpart (zırh) → esya/esya.json + p_*.bin, z_*.bin

Biçim okuyucuları için OpenKO-blender (github.com/Open-KO/OpenKO-blender) gerekir.
