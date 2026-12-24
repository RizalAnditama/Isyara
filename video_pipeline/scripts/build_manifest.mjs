import fs from 'node:fs';
import path from 'node:path';

const ROOT = path.resolve(import.meta.dirname, '..', '..');
const PACKS_DIR = path.join(ROOT, 'isyara_app', 'assets', 'packs');
const OUT_MANIFEST = path.join(import.meta.dirname, '..', 'clips.manifest.json');

const ACCENTS = {
  bisindo: '#2E7D00',
  asl: '#0077B6',
  bim: '#B45309',
};

const clips = [];
for (const sysId of ['bisindo', 'asl', 'bim']) {
  const currPath = path.join(PACKS_DIR, sysId, 'curriculum.json');
  if (!fs.existsSync(currPath)) continue;
  const data = JSON.parse(fs.readFileSync(currPath, 'utf8'));
  for (const item of data.items ?? []) {
    const rawRel = `raw_clips/${sysId}/${item.conceptId}.mp4`;
    const localeKey = sysId === 'asl' ? 'en' : sysId === 'bim' ? 'ms' : 'id';
    clips.push({
      signSystemId: sysId,
      conceptId: item.conceptId,
      glossLabel: item.gloss,
      appLocaleLabel: item.labels?.[localeKey] ?? item.gloss,
      rawClipPath: rawRel,
      outputAssetPath: `isyara_app/assets/videos/${sysId}/${item.conceptId}.mp4`,
      accentColor: ACCENTS[sysId] ?? '#0077B6',
    });
  }
}

fs.writeFileSync(OUT_MANIFEST, JSON.stringify({ clips }, null, 2) + '\n', 'utf8');
console.log(`Generated ${clips.length} clip definitions -> ${OUT_MANIFEST}`);
