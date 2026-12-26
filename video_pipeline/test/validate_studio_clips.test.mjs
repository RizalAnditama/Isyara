import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

import { validateStudioClips } from '../scripts/validate_studio_clips.mjs';

test('validateStudioClips rejects non-commercial attribution and oversized clips', () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'isyara_vid_val_'));
  try {
    const outputFile = path.join(tmpDir, 'assets/videos/bisindo/halo.mp4');
    fs.mkdirSync(path.dirname(outputFile), { recursive: true });
    fs.writeFileSync(outputFile, Buffer.alloc(150 * 1024));

    const manifest = {
      clips: [
        {
          signSystemId: 'bisindo',
          conceptId: 'halo',
          rawClipPath: 'raw/bisindo/halo.mp4',
          outputAssetPath: 'assets/videos/bisindo/halo.mp4',
        },
      ],
    };

    // 1. Rejects CC BY-NC attribution
    const badLic = validateStudioClips({
      manifest,
      attribution: {
        license: 'CC BY-NC 4.0',
        signers: [{ signerId: 's1', consentVerified: true, region: 'ID' }],
      },
      repoRoot: tmpDir,
    });
    assert.equal(badLic.ok, false);
    assert.match(badLic.errors.join(' '), /non-commercial/i);

    // 2. Rejects clip exceeding 400 KB budget
    const bigFile = path.join(tmpDir, 'assets/videos/bisindo/tolong.mp4');
    fs.writeFileSync(bigFile, Buffer.alloc(500 * 1024));
    const oversized = validateStudioClips({
      manifest: {
        clips: [
          ...manifest.clips,
          {
            signSystemId: 'bisindo',
            conceptId: 'tolong',
            rawClipPath: 'raw/bisindo/tolong.mp4',
            outputAssetPath: 'assets/videos/bisindo/tolong.mp4',
          },
        ],
      },
      attribution: {
        license: 'CC BY 4.0',
        signers: [{ signerId: 's1', consentVerified: true, region: 'ID' }],
      },
      repoRoot: tmpDir,
    });
    assert.equal(oversized.ok, false);
    assert.match(oversized.errors.join(' '), /size budget/i);

    // 3. Fails strict requireRendered check when an output clip is missing
    const missingStrict = validateStudioClips({
      manifest: {
        clips: [
          ...manifest.clips,
          {
            signSystemId: 'bisindo',
            conceptId: 'missing_one',
            rawClipPath: 'raw/bisindo/missing_one.mp4',
            outputAssetPath: 'assets/videos/bisindo/missing_one.mp4',
          },
        ],
      },
      attribution: {
        license: 'CC BY 4.0',
        signers: [{ signerId: 's1', consentVerified: true, region: 'ID' }],
      },
      repoRoot: tmpDir,
      requireRendered: true,
    });
    assert.equal(missingStrict.ok, false);

    // 4. Passes valid CC BY 4.0 studio clip within 300 KB size budget
    const okRes = validateStudioClips({
      manifest,
      attribution: {
        license: 'CC BY 4.0',
        signers: [{ signerId: 's1', consentVerified: true, region: 'ID' }],
      },
      repoRoot: tmpDir,
      requireRendered: true,
    });
    assert.equal(okRes.ok, true);
    assert.equal(okRes.checkedOutputs, 1);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});
