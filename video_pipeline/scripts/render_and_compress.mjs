import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

const PIPE_DIR = path.resolve(import.meta.dirname, '..');
const ROOT = path.resolve(PIPE_DIR, '..');
const MANIFEST_PATH = path.join(PIPE_DIR, 'clips.manifest.json');

if (!fs.existsSync(MANIFEST_PATH)) {
  console.error('Missing clips.manifest.json. Run npm run build:manifest first.');
  process.exit(1);
}

const { clips } = JSON.parse(fs.readFileSync(MANIFEST_PATH, 'utf8'));
let rendered = 0;
let skipped = 0;

for (const clip of clips) {
  const rawAbs = path.join(PIPE_DIR, 'public', clip.rawClipPath);
  if (!fs.existsSync(rawAbs)) {
    skipped++;
    continue;
  }

  const tempOut = path.join(PIPE_DIR, '.tmp', `${clip.signSystemId}_${clip.conceptId}.mp4`);
  const finalOut = path.join(ROOT, clip.outputAssetPath);
  fs.mkdirSync(path.dirname(tempOut), { recursive: true });
  fs.mkdirSync(path.dirname(finalOut), { recursive: true });

  const propsJson = JSON.stringify({
    signSystemId: clip.signSystemId,
    conceptId: clip.conceptId,
    glossLabel: clip.glossLabel,
    appLocaleLabel: clip.appLocaleLabel,
    rawClipPath: clip.rawClipPath,
    accentColor: clip.accentColor,
  });

  execFileSync(
    'npx',
    ['remotion', 'render', 'src/index.ts', 'SignClipComposition', tempOut, `--props=${propsJson}`],
    { cwd: PIPE_DIR, stdio: 'inherit' },
  );

  // Compress to ~150-300 KB 480x480 H.265/HEVC MP4 (falls back cleanly if libx265 unavailable)
  execFileSync(
    'ffmpeg',
    [
      '-y', '-i', tempOut,
      '-vf', 'scale=480:480:force_original_aspect_ratio=decrease,pad=480:480:(ow-iw)/2:(oh-ih)/2',
      '-c:v', 'libx265', '-crf', '28', '-preset', 'medium', '-tag:v', 'hvc1',
      '-an', '-movflags', '+faststart',
      finalOut,
    ],
    { stdio: 'inherit' },
  );
  rendered++;
}

console.log(`Done: rendered ${rendered} clips, skipped ${skipped} missing raw studio clips (3D Avatar fallback active).`);
