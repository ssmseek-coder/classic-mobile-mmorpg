import { createHash } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { readdir, readFile, stat, writeFile } from 'node:fs/promises';
import path from 'node:path';

const webRoot = path.resolve('web');
const buildId = (process.env.GITHUB_SHA || Date.now().toString(36)).slice(0, 12);
const files = {};
// Launcher'ın oyuncu cihazına önceden indirmediği klasörler: oyunda gerektiğinde tek tek yüklenir.
// assets/dunya-kutup: GM dünya editörünün obje kütüphanesi (~3.900 dosya, ~100 MB); eski listede de yoktu.
const ONBELLEK_DISI = ['assets/dunya-kutup/'];

async function digest(file) {
  const hash = createHash('sha256');
  for await (const chunk of createReadStream(file)) hash.update(chunk);
  return hash.digest('hex').slice(0, 12);
}

async function walk(relativeDir) {
  const absoluteDir = path.join(webRoot, relativeDir);
  for (const entry of await readdir(absoluteDir, { withFileTypes: true })) {
    const relativePath = path.posix.join(relativeDir, entry.name);
    const absolutePath = path.join(webRoot, relativePath);
    if (entry.isDirectory()) {
      await walk(relativePath);
    } else if (entry.isFile()) {
      if (ONBELLEK_DISI.some((onek) => relativePath.startsWith(onek))) continue;
      const info = await stat(absolutePath);
      files[relativePath] = [info.size, await digest(absolutePath)];
    }
  }
}

for (const directory of ['assets', 'js', 'vendor']) {
  await walk(directory);
}
const cssPath = path.join(webRoot, 'client.css');
const cssInfo = await stat(cssPath);
files['client.css'] = [cssInfo.size, await digest(cssPath)];

await writeFile(
  path.join(webRoot, 'ko-manifest.json'),
  JSON.stringify({ v: buildId, files }, null, 2) + '\n',
  'utf8'
);

for (const entry of await readdir(webRoot, { withFileTypes: true })) {
  if (!entry.isFile() || !entry.name.endsWith('.html')) continue;
  const file = path.join(webRoot, entry.name);
  let source = await readFile(file, 'utf8');
  // Yalnız atama satırı değişir (window.KO_SURUM = '...';). Önceki desen KO_V fonksiyonunun gövdesini de
  // yakalıyordu; KO_V her adres için sürüm kimliğini döndürünce bütün ?v= ekli resimler 404 alıyordu.
  source = source.replace(/window[.]KO_SURUM\s*=\s*(['"])[^'"]*\1\s*;/g, `window.KO_SURUM = '${buildId}';`);
  source = source.replaceAll('mw83hhfw', buildId).replaceAll('skbar1209', buildId);
  if (/KO_V\s*=\s*function\s*\([^)]*\)\s*\{\s*return\s+window[.]KO_SURUM\s*=/.test(source)) {
    throw new Error(`${entry.name}: KO_V bozuldu, yayın durduruldu`);
  }
  await writeFile(file, source, 'utf8');
}

console.log(`ASGARD cache manifest ${buildId}: ${Object.keys(files).length} files`);
