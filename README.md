# Isyara: On-Device ASEAN & ASL Sign Learning, Two-Way Bridge & FeelSound

> **AI4SDGs Lab Indonesia 2026 (UNDP APAC Expansion) | Kelompok 24** *(UNDP x Tencent Foundation x InfraDigital Foundation)*  
> **Priority Theme:** Disability Inclusion (SDG 10, SDG 4, SDG 11, SDG 17) • **Locations:** DKI Jakarta & West Java (On-Ground Anchor) + ASEAN & Global ASL (Online Co-Validation)

**Isyara** is an offline-first Flutter Android application that runs vision, linguistic, and audio AI models strictly **on-device** under **Zero-Raw-Data Storage** principles for Deaf communities (*Teman Tuli*), conductive hard-of-hearing users, and hearing society. Users configure **App Locale** (`id-ID`, `en-US`, `ms-MY` complete; `fil-PH`, `th-TH`, `vi-VN`, `km-KH`, `my-MM` foundational) independently from **Sign System** (`BISINDO`, `ASL`, `BIM` end-to-end; additional ASEAN packs via `manifest.json` v1.0).

---

## Core Modules

1. **Gamified Learning + Unified 3D Avatar + Zero-YouTube Offline Video**
   - 20 core `conceptId`s across 3 thematic units (*Basic Greetings*, *Family & Identity*, *Campus & Public Services*) with XP, daily streaks, `0.5x / 0.75x / 1.0x` playback speeds, **AR Trajectory Ribbon**, **AI Coach**, and **Boss AI Roleplay**.
   - Pairs the `2.93 MB` rigged 3D GLB avatar (`xbot_avatar.glb`, receiving `(signSystemId, conceptId)` IK keyframes via `setSignConfig`) with build-time Remotion H.265/VP9 local clips (`video_player`, zero YouTube embeds) and instant 3D fallback when unshot.

2. **Two-Way Bridge + Non-Manual Markers (NMM) + `conceptId` Gloss Rewriter**
   - Sign-to-Text/Speech and Text-to-Sign translation reading MediaPipe eyebrow/head NMMs (`?` / `X`), routing through canonical `conceptId`s in `GlossRewriterService` (`id-ID`, `en-US`, `ms-MY` templates) with offline-checked `TtsService` and `EXTRA_PREFER_OFFLINE` `SpeechRecognizer` (`IsyaraSpeechBridge.kt`).

3. **180-Degree Talk Table & Personal Dialect Dictionary (`FastDTW` 144-Dim)**
   - **Talk Table 180°:** Dual-facing split screen with localized quick chips and one-tap **Clear Session**.
   - **Personal Dialect Dictionary:** Record 1-3 takes tagged by `signSystemId` and `communityTag` (SQLite v2), matched via `144`-dim `Hands + Upper Pose` `FastDTW`, with `isyara-skeleton-pack-v2` zero-video/face JSON export & import for remote ASEAN Deaf partner co-curation.

4. **FeelSound (Energy-Gated Radar, Pocket Boost & Conductive EQ)**
   - **Audio Radar & Pocket Boost:** `yamnet.tflite` (521 AudioSet classes) gated behind lightweight RMS/sub-bass energy thresholds (+ 1s hangover) triggers screen flashes, semantic haptics, and `350-500 ms` **Pocket Boost** bursts (`USAGE_ACCESSIBILITY`), plus a `WearableAlertRelay` interface stubbed for Phase 2 BLE/Wear OS wrist alerts.
   - **Tactile Music (20-250 Hz) & Conductive EQ (1,000-3,000 Hz):** 1024-pt Radix-2 FFT + non-medical Biquad vocal equalizer *(non-medical communication aid only; not a clinical hearing-aid substitute)*.

---

## On-Device AI & Pack Architecture

| Component | Technology / Spec | Location / Details |
| :--- | :--- | :--- |
| **Thermal-Protected Vision** | MediaPipe Tasks (`hand`, `pose`, `face`) + `PowerManager` `20 -> 12 -> 8 FPS` Governor + `Delegate.GPU`/CPU fallback | `isyara_app/android/.../IsyaraVisionBridge.kt` |
| **Dynamic Sign Classifiers** | Swappable `[1, 30, 144]` Conv1D + Residual Bi-GRU `.tflite` packs (`BISINDO`, `ASL`, `BIM`; `asl-signs` `CC BY 4.0` pre-trained) | `isyara_app/assets/packs/<signSystemId>/` & `ml_pipeline/` |
| **Few-Shot Dialects & Packs** | `144`-dim `FastDtwEngine` (126-dim fallback) + `SignPackManager` (`manifest.json` v1.0 SHA-256 staging) | `isyara_app/lib/services/` |
| **Two-Way Grammar** | Canonical `conceptId` slot-template & morphological rewriter (`id`, `en`, `ms` + ASEAN fallback) | `isyara_app/lib/services/gloss_rewriter_service.dart` |
| **Offline Video Build** | Build-time Remotion + `ffmpeg` H.265/VP9 clip standardization (`480x480`) | `video_pipeline/` |
| **FeelSound DSP & Haptics** | RMS/sub-bass gated `yamnet.tflite` + 1024-pt FFT + `Pocket Boost` + `WearableAlertRelay` stub | `isyara_app/lib/services/feelsound_service.dart` |

---

## Repository Layout

```text
.
├── isyara_app/                          # Flutter Android app (minSdk 24, compileSdk 36)
├── ml_pipeline/                         # CC BY 4.0 dataset prep (asl-signs, FSL-105) & TFLite training
├── video_pipeline/                      # Build-time Remotion + ffmpeg offline sign clip pipeline
├── isyara-design-system/                # WCAG 2.2 AA/AAA Design System + tokens.json
├── GLOSSARY.md                          # Canonical domain vocabulary (App Locale, Sign System, Dialect, Manually Coded System)
├── Isyara_Innovation_Proposal_AI4SDGs_Lab_2026_EN.docx
└── Isyara_Innovation_Proposal_AI4SDGs_Lab_2026_EN.pdf
```

---

## Build & Run

### 1. Flutter App (`isyara_app/`)
```bash
cd isyara_app
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
flutter build apk --debug
```

### 2. ML Pipeline (`ml_pipeline/`)
```bash
cd ml_pipeline
python -m venv .venv
python download_models.py
python train_bisindo_model.py
```

### 3. Build-Time Video Pipeline (`video_pipeline/`)
```bash
cd video_pipeline
npm install
npm run build:manifest
```

---

## Team Kelompok 24 (AI4SDGs Lab 2026)

- **Muhammad Rizal Anditama Nugraha** (Tech & AI Engineering)
- **Muhamad Ainnul Yaqien** (Problem & Innovation Design)
- **Debian Ambri Leslia** (Impact, Inclusivity & Roadmap)
- **Mentor:** Yopi Henderiansah
