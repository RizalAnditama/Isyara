# Isyara — On-Device BISINDO Learning, Two-Way Sign Bridge & FeelSound

> **AI4SDGs Lab Indonesia 2026 — Kelompok 24** *(UNDP × Tencent Foundation × InfraDigital Foundation)*  
> **Tema Prioritas:** Disability Inclusion (SDG 10, SDG 4, SDG 11) • **Lokasi Sasaran:** DKI Jakarta & Jawa Barat

**Isyara** adalah aplikasi mobile lintas platform berbasis **Flutter** yang menjalankan seluruh pipeline kecerdasan buatan secara **100% luring di perangkat (*on-device* & *offline-first*)** dengan prinsip privasi **Zero-Raw-Data Storage** untuk memecah hambatan komunikasi dan keselamatan ruang publik bagi **Teman Tuli**, **pengguna kurang dengar tipe konduktif**, dan **masyarakat dengar**.

---

## Fitur Utama MVP

1. **Mode Belajar Gamified BISINDO + AR Trajectory + AI Roleplay**
   - Kurikulum bertahap **20 kata/frasa dinamis BISINDO** dalam 3 Unit (*Sapaan Dasar*, *Keluarga & Identitas*, *Layanan Publik*) lengkap dengan poin XP, streak harian, kontrol kecepatan peragaan (`0.5x / 0.75x / 1.0x`), dan **Kartu Darurat Tuli** (*Deaf Emergency Passport*) offline.
   - **AR Trajectory Ribbon Overlay** (`CustomPainter`) + **AI Corrective Coach** di atas pratinjau kamera depan untuk memandu arah gerakan tangan pemula.
   - **Boss Level AI Roleplay** untuk simulasi percakapan beruntun di Loket KRL, Kelas Inklusif, dan Loket Puskesmas.

2. **Jembatan Komunikasi Dua Arah + NMM + Two-Way Gloss Rewriter**
   - **Sign-to-Text/Speech** & **Text-to-Sign** dengan pembacaan **Non-Manual Markers (NMM)** (ekspresi alis & gerak kepala untuk menandai kalimat *Tanya (?)* dan *Negasi (X)*).
   - **Two-Way BISINDO Gloss ↔ Natural Indonesian Rewriter** (< 5 ms offline) yang merapikan struktur *Topic-Comment* BISINDO menjadi Bahasa Indonesia alami (dan menyederhanakan imbuhan/kata sambung ke urutan gloss BISINDO).

3. **Mode Meja Bicara 180° & Kamus Dialek Pribadi (Few-Shot FastDTW)**
   - **Meja Bicara 180°:** Antarmuka *split-screen* berlawanan arah untuk percakapan tatap muka di loket tanpa saling mengoper HP, dilengkapi tombol **Akhiri & Hapus Sesi** (*Instant Privacy Wipe*).
   - **Kamus Dialek Pribadi:** Rekam 1–3 contoh gerakan dialek lokal (Jakarta, Bekasi, Bandung) atau isyarat nama pribadi secara instan di perangkat menggunakan **FastDTW** (`O(N)` Sakoe-Chiba) + ekspor JSON koordinat skeleton anonim (tanpa video wajah) untuk verifikasi komunitas Tuli.

4. **FeelSound (Radar Suara Sekitar, Musik Taktil, & Conductive EQ Non-Medis)**
   - **Radar Suara Bahaya & Panggilan:** Menggunakan model pralatih `yamnet.tflite` (521 kelas AudioSet) untuk mendeteksi sirine, klakson, bel pintu/ketukan, dan panggilan suara → memicu kilatan layar kontras tinggi dan pola getaran semantik LRA/ERM.
   - **Musik Taktil (20–250 Hz):** Isolasi sub-bass via Radix-2 FFT 1024-titik di Dart `Isolate` + equalizer 7-band & getaran ber-*throttle* (`>= 60 ms`).
   - **Conductive EQ (1.000–3.000 Hz):** Penguat vokal Biquad opsional bagi pengguna kurang dengar konduktif yang memakai headset konduksi tulang / earpiece. *(Catatan Non-Medis: Alat bantu komunikasi & sensorik non-medis, bukan pengganti alat bantu dengar klinis atau diagnosis audiolog, dan tidak memulihkan pendengaran pada tuli sensorineural berat.)*

---

## Arsitektur AI On-Device & Privasi

| Komponen | Teknologi / Model | Lokasi / Detail |
| :--- | :--- | :--- |
| **Ekstraksi Landmark (RAM-Only)** | MediaPipe Tasks Vision `0.10.14` (`hand_landmarker.task`, `face_landmarker.task`, `pose_landmarker_lite.task`) | `isyara_app/android/.../IsyaraVisionBridge.kt` |
| **Klasifikasi Gerakan Dinamis** | Bi-GRU TFLite (`bisindo_model.tflite`, 391 KB, input `[1, 30, 144]` → output `[1, 20]`, pure builtin ops) di Dart `Isolate` | `isyara_app/assets/models/bisindo_model.tflite` |
| **Few-Shot Dialek Kustom** | Wrist-centered & middle-MCP normalized FastDTW + `sqflite` lokal | `isyara_app/lib/services/fast_dtw_engine.dart` |
| **Tata Bahasa Dua Arah** | Slot-template & POS reordering engine | `isyara_app/lib/services/gloss_rewriter_service.dart` |
| **Audio Radar & Sub-Bass FFT** | `yamnet.tflite` (`[15600]` → `[1, 521]`) + 1024-pt FFT + Biquad EQ + `VibrationEffect` LRA/ERM | `isyara_app/lib/services/feelsound_service.dart` & `IsyaraAudioBridge.kt` |

- **Zero-Raw-Data Storage:** Frame kamera dan cuplikan PCM 16 kHz mono hanya diproses di RAM lalu dibuang. Tidak ada gambar wajah, video, maupun rekaman suara yang ditulis ke penyimpanan permanen atau dikirim ke server.
- **Aksesibilitas LNOB:** Light Mode + **High Contrast Mode (`#0B0F14`)**, *text scaling* `100%–150%`, **Adaptive Pace** (jendela 45 frame), umpan balik visual ikon + teks (bebas ketergantungan warna/audio), tombol tactile minimal `48×48 dp`, dan font lokal `Fredoka` + `Nunito`.

---

## Struktur Repositori

```text
.
├── isyara_app/                             # Aplikasi Flutter MVP (Android, minSdk 24, compileSdk 36)
│   ├── lib/                                # Theme, models, 20-word curriculum, services, Dart Isolates, 12 screens
│   ├── android/app/src/main/kotlin/        # Native MediaPipe Vision & Audio/EQ/Haptic bridges
│   ├── assets/                             # bisindo_model.tflite, yamnet.tflite, labels, & offline fonts
│   └── test/                               # Unit & widget smoke tests (13/13 passing)
├── ml_pipeline/                            # Skrip unduh model, preparasi dataset BISINDO, & training Bi-GRU TFLite
├── isyara-design-system/                   # Design System WCAG 2.2 AA/AAA + tokens.json + Flutter theme acuan
├── stitch_minimalist_duolingo_style_app/   # 12 prototipe HTML Google Stitch acuan
├── research-strategi-superapp/             # Dokumen riset arsitektur, haptic, konduksi tulang, & diferensiasi
├── projects/isyara_pitch_deck_ppt169_20261203/ # Pitch deck PPTX & SVG visual final
├── PRD_IsyaraAI_Kelompok24.md              # Product Requirements Document (nama produk final: Isyara)
└── PROPOSAL INOVASI AI4SDGs LAB 2026.docx # Proposal Inovasi Kelompok 24
```

---

## Cara Menjalankan & Membangun

### 1. Aplikasi Flutter (`isyara_app/`)

Prasyarat: **Flutter 3.50+ (Dart 3.14+)**, **Android SDK (API 36)**, dan **NDK**.

```bash
cd isyara_app
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Output APK tersedia di `isyara_app/build/app/outputs/flutter-apk/app-debug.apk` (atau unduh langsung dari halaman **[GitHub Releases](../../releases)**).

### 2. Pipeline ML Python (`ml_pipeline/`)

```bash
cd ml_pipeline
python -m venv .venv
# Aktifkan .venv lalu pasang tensorflow-cpu, numpy, requests
python download_models.py          # Mengunduh yamnet.tflite & MediaPipe .task models
python prepare_wl_bisindo.py       # Menyiapkan dataset (gunakan --videos-dir <folder> untuk video WL-BISINDO)
python train_bisindo_model.py      # Melatih Bi-GRU & mengekspor bisindo_model.tflite + labels.txt
```

> **Catatan Dataset MVP:** `bisindo_model.tflite` bawaan MVP dilatih pada 20 kelas lintasan kerangka BISINDO (1.600 sampel dengan *mirroring* kanan/kidal & variasi kecepatan; **95,42% akurasi validasi**, 48/50 sampel terverifikasi di TFLite). Untuk kalibrasi dengan rekaman video penutur asli `WL-BISINDO` / `BISINDO-12`, gunakan `--videos-dir` pada `prepare_wl_bisindo.py` lalu latih ulang.

---

## Tim Kelompok 24 — AI4SDGs Lab Indonesia 2026

- **Muhammad Rizal Anditama Nugraha** — Tech & AI Engineering
- **Muhamad Ainnul Yaqien** — Problem & Innovation Design
- **Debian Ambri Leslia** — Impact, Inclusivity & Roadmap
- **Mentor:** Yopi Henderiansah
