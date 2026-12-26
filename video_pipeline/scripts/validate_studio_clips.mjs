import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

export const DEFAULT_MAX_CLIP_BYTES = 300 * 1024;

export function isCommercialSafeLicense(rawLicense) {
  const norm = String(rawLicense ?? '').trim().toUpperCase();
  if (!norm) return false;
  return !(
    norm.includes('NC') ||
    norm.includes('C-UDA') ||
    norm.includes('NON-COMMERCIAL')
  );
}

/**
 * Validates studio sign attribution metadata and compressed output clip budgets.
 */
export function validateStudioClips({
  manifest,
  attribution,
  repoRoot,
  maxBytes = DEFAULT_MAX_CLIP_BYTES,
  requireRendered = false,
}) {
  const errors = [];
  const license = attribution?.license ?? '';
  if (!isCommercialSafeLicense(license)) {
    errors.push(`Invalid or non-commercial attribution license: "${license}"`);
  }

  const signers = Array.isArray(attribution?.signers) ? attribution.signers : [];
  if (signers.length === 0) {
    errors.push('Missing studio signer attribution records');
  } else {
    for (const s of signers) {
      if (!s?.signerId || s.consentVerified !== true) {
        errors.push(`Signer "${s?.signerId ?? 'unknown'}" lacks verified consent`);
      }
    }
  }

  let checkedOutputs = 0;
  let missingOutputs = 0;
  const clips = Array.isArray(manifest?.clips) ? manifest.clips : [];

  for (const clip of clips) {
    const outPath = path.join(repoRoot, clip.outputAssetPath);
    if (!fs.existsSync(outPath)) {
      missingOutputs++;
      if (requireRendered) {
        errors.push(`Missing rendered clip: ${clip.outputAssetPath}`);
      }
      continue;
    }
    const stat = fs.statSync(outPath);
    checkedOutputs++;
    if (stat.size <= 0) {
      errors.push(`Empty rendered clip: ${clip.outputAssetPath}`);
    } else if (stat.size > maxBytes) {
      errors.push(
        `Clip exceeds size budget (${stat.size} > ${maxBytes}): ${clip.outputAssetPath}`,
      );
    }
  }

  if (requireRendered && checkedOutputs === 0) {
    errors.push('No rendered studio clips found for manifest');
  }

  return {
    ok: errors.length === 0,
    checkedOutputs,
    missingOutputs,
    errors,
  };
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const pipeDir = path.resolve(import.meta.dirname, '..');
  const root = path.resolve(pipeDir, '..');
  const manifestPath = path.join(pipeDir, 'clips.manifest.json');
  const attrPath = path.join(pipeDir, 'public', 'attribution.json');

  const manifest = fs.existsSync(manifestPath)
    ? JSON.parse(fs.readFileSync(manifestPath, 'utf8'))
    : { clips: [] };
  const attribution = fs.existsSync(attrPath)
    ? JSON.parse(fs.readFileSync(attrPath, 'utf8'))
    : { license: '', signers: [] };

  const res = validateStudioClips({ manifest, attribution, repoRoot: root });
  console.log(JSON.stringify(res, null, 2));
  process.exit(res.ok ? 0 : 1);
}
