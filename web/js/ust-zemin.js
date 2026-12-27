// (k329) Nesnelerin görünen üst yüzeyleri (sur / köprü / platform tepesi) yürünebilir zemin olarak.
// 1299 haritalarının .opd çarpışma üçgenlerinde bazı merdivenlerin vardığı sur / köprü tepelerinde zemin yok: oyuncu merdivenle çıkıp
// tepeye adım atınca 10–20 m aşağı düşüyordu. Yalnız oyuncunun yürüyüşünde (moveStep) kullanılır; NPC / canavar yerleşimi eski çarpışmayla kalır.
// Seçilen üçgenler: yukarı bakan (normal y > 0,85), araziden en az 1,5 m yüksek, saydam / kesik dokulu (yaprak, çit) olmayan nesne yüzleri.
import * as THREE from '../vendor/three.module.min.js';
import { Collision } from './collision.js';

export function ustZeminUret(objs, world, heightAt, worldSize) {
  if (!objs) return null;
  objs.updateMatrixWorld(true); world.updateMatrixWorld(true);
  const wInv = new THREE.Matrix4().copy(world.matrixWorld).invert();
  const out = [], M = new THREE.Matrix4(), I = new THREE.Matrix4(), N3 = new THREE.Matrix3();
  const a = new THREE.Vector3(), b = new THREE.Vector3(), c = new THREE.Vector3(), n = new THREE.Vector3(), sph = new THREE.Sphere();
  objs.traverse((o) => {
    if (!o.isMesh || !o.geometry?.attributes?.position) return;
    const mt = Array.isArray(o.material) ? o.material[0] : o.material;
    if (!mt || mt.transparent || mt.alphaTest > 0 || mt.alphaToCoverage) return;
    const g = o.geometry, P = g.attributes.position, Nr = g.attributes.normal, idx = g.index;
    if (!Nr) return;
    g.boundingSphere || g.computeBoundingSphere();
    const adet = o.isInstancedMesh ? o.count : 1;
    for (let k = 0; k < adet; k++) {
      if (o.isInstancedMesh) { o.getMatrixAt(k, I); M.multiplyMatrices(wInv, o.matrixWorld).multiply(I); } else M.multiplyMatrices(wInv, o.matrixWorld);
      sph.copy(g.boundingSphere).applyMatrix4(M);
      if (sph.radius < 1) continue;
      const cx = sph.center.x, cz = sph.center.z, th = heightAt(cx, cz);
      if (sph.center.y + sph.radius < th + 1.5) continue;   // araziye gömülü / alçak nesne
      N3.getNormalMatrix(M);
      const tri = idx ? idx.count / 3 : P.count / 3;
      for (let t = 0; t < tri; t++) {
        const i0 = idx ? idx.getX(t * 3) : t * 3, i1 = idx ? idx.getX(t * 3 + 1) : t * 3 + 1, i2 = idx ? idx.getX(t * 3 + 2) : t * 3 + 2;
        n.set(Nr.getX(i0) + Nr.getX(i1) + Nr.getX(i2), Nr.getY(i0) + Nr.getY(i1) + Nr.getY(i2), Nr.getZ(i0) + Nr.getZ(i1) + Nr.getZ(i2)).applyMatrix3(N3).normalize();
        if (n.y < 0.85) continue;
        a.fromBufferAttribute(P, i0).applyMatrix4(M); b.fromBufferAttribute(P, i1).applyMatrix4(M); c.fromBufferAttribute(P, i2).applyMatrix4(M);
        const my = (a.y + b.y + c.y) / 3, mx = (a.x + b.x + c.x) / 3, mz = (a.z + b.z + c.z) / 3;
        if (my < heightAt(mx, mz) + 1.5) continue;
        const alan = Math.abs((b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)) / 2; if (alan < 0.05) continue;
        out.push(a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z);
      }
    }
  });
  return out.length ? new Collision(new Float32Array(out), worldSize) : null;
}
