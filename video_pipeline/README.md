# Isyara Build-Time Remotion Video Pipeline

Deterministic build-time pipeline for standardizing native Deaf human clips across `BISINDO`, `ASL`, and `BIM` into compact `480x480` offline H.265 MP4 assets (`~150-300 KB/clip`) under `isyara_app/assets/videos/<signSystemId>/<conceptId>.mp4`.

## Usage

1. Place studio or community Deaf-signer clips at `video_pipeline/public/raw_clips/<signSystemId>/<conceptId>.mp4`.
2. Regenerate `clips.manifest.json` from `isyara_app/assets/packs/<signSystemId>/curriculum.json`:
   ```bash
   npm run build:manifest
   ```
3. Render Remotion overlays and compress via `ffmpeg`:
   ```bash
   npm run render:all
   ```

Any concept without a raw clip is skipped cleanly; `HumanSignVideoPlayer` in `isyara_app` falls back to `RiggedHand3DViewer` automatically.
