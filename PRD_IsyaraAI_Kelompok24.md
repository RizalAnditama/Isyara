# Product Requirements Document (PRD) — IsyaraAI (MVP)

**Versi:** 1.0 (MVP AI4SDGs Lab Indonesia 2026)  
**PIC Teknis:** Muhammad Rizal Anditama Nugraha (Kelompok 24)  
**Target Demo:** Mentoring 3 (2 Des 2026) & Innovation Pitch Day (12–13 Des 2026)  
**Lokasi Sasaran:** DKI Jakarta & Jawa Barat (Ekosistem Kampus, Sekolah Inklusif, Layanan Publik, & Komunitas Tuli)

---

## 1. Ringkasan Produk & Tujuan

### 1.1 Pernyataan Masalah
Masyarakat dengar di lingkungan kampus, sekolah inklusif, dan layanan publik di DKI Jakarta & Jawa Barat kesulitan berkomunikasi dengan Teman Tuli karena minimnya sarana belajar **BISINDO (Bahasa Isyarat Indonesia)** yang interaktif. Aplikasi yang ada umumnya pasif (hanya menampilkan video/avatar) atau sebatas alfabet statis, sementara Teman Tuli juga membutuhkan alat bantu komunikasi cepat saat berinteraksi dengan orang dengar.

### 1.2 Solusi & Tujuan MVP
Membangun aplikasi mobile **Flutter** yang berjalan secara **on-device** menggunakan **MediaPipe (Hands + Pose Landmarks)** dan **Sequence Model (LSTM/GRU via TFLite)** dengan dua mode utama:
1. **Mode Belajar Gamified (ala Duolingo):** Mengajarkan **15–25 kata/frasa dinamis BISINDO** dengan evaluasi gerakan real-time via kamera.
2. **Mode Jembatan Komunikasi (Assistive Mode):** Membantu komunikasi dua arah langsung melalui **Sign-to-Text** dan **Text-to-Sign**.

### 1.3 Non-Goals (Di Luar Scope MVP Pitch Day)
- Tidak mencakup penerjemahan kalimat panjang kontinu (*continuous sign language translation*) dengan ratusan/ribuan kata.
- Tidak membangun backend cloud video streaming atau penyimpanan akun pengguna di server (seluruh progres disimpan lokal di perangkat agar cepat dan aman secara privasi).
- Tidak menyertakan sistem *Speech-to-Text* kompleks jika belum stabil; cukup fokus pada *Text-to-Sign* yang reliabel untuk demo.

---

## 2. Target Pengguna (User Personas)

1. **Persona A — Masyarakat Dengar (Mahasiswa / Petugas Layanan Publik / Guru di Jakarta–Jabar):**
   - Ingin belajar BISINDO dasar secara cepat, menyenangkan, dan langsung tahu apakah gerakan tangannya sudah benar.
2. **Persona B — Teman Tuli (Pengguna Disabilitas Pendengaran):**
   - Membutuhkan alat bantu cepat (*Sign-to-Text* & *Text-to-Sign*) saat berkomunikasi dengan orang dengar yang belum fasih BISINDO, dengan antarmuka yang *visual-first* dan bebas ketergantungan audio.

---

## 3. Functional Requirements (FR)

### 3.1 Mode Belajar Gamified (Learning Path)
- **FR-01 — Kurikulum Terstruktur (3–4 Unit Tema):**
  - Unit 1: Salam & Sapaan (mis. *Halo, Terima Kasih, Maaf, Tolong, Sama-sama*).
  - Unit 2: Perkenalan & Identitas (mis. *Nama, Saya, Kamu, Teman, Belajar*).
  - Unit 3: Situasi Kampus & Layanan Publik / Darurat (mis. *Bantu, Sakit, Ruang, Daftar, Tanya, Mengerti, Tidak Mengerti*).
  - *(Total target MVP: 15–25 kata/frasa dinamis BISINDO)*.
- **FR-02 — Kartu Peragaan Gerakan:**
  - Menampilkan video/animasi referensi gerakan BISINDO dengan kontrol kecepatan (**1.0x, 0.75x, 0.5x**) dan tombol ulang (*loop*).
- **FR-03 — Latihan Kamera Real-Time (AI Practice):**
  - Pengguna meniru gerakan di depan kamera depan HP.
  - Aplikasi menampilkan *skeleton overlay* (opsional toggle) dan indikator hitung mundur/jendela rekam (~2–3 detik).
  - AI memberikan hasil evaluasi: **Benar / Hampir Benar / Coba Lagi** beserta persentase *confidence* dan petunjuk visual sederhana (mis. posisi tangan terlalu rendah/kurang terlihat).
- **FR-04 — Gamifikasi Dasar:**
  - Sistem **XP (Experience Points)** per lesson selesai, **Streak** harian, dan *progress bar* per unit (disimpan lokal via `SharedPreferences` / SQLite).

### 3.2 Mode Jembatan Komunikasi (Assistive Bridge)
- **FR-05 — Sign-to-Text (Real-Time):**
  - Teman Tuli mengarahkan kamera ke gerakan isyarat BISINDO → AI mengenali kata dalam kosakata inti (15–25 kata) dan menampilkannya dalam **teks berukuran besar & kontras tinggi** di layar.
  - Opsional: tombol **TTS (Text-to-Speech)** lokal untuk membacakan teks hasil terjemahan bagi lawan bicara dengar.
- **FR-06 — Text-to-Sign (Quick Cards):**
  - Lawan bicara dengar mengetik atau memilih frasa cepat → aplikasi menampilkan video/GIF peragaan gerakan BISINDO yang sesuai agar mudah ditiru atau dilihat Teman Tuli.

### 3.3 Aksesibilitas & Inklusi LNOB
- **FR-07 — Visual-First & Haptic Feedback:**
  - Seluruh feedback keberhasilan/kesalahan wajib menggunakan indikator warna + ikon + teks (tidak hanya warna merah/hijau) serta **getaran (*haptic feedback*)** saat isyarat berhasil dikenali.
- **FR-08 — Pengaturan Aksesibilitas:**
  - Toggle **High Contrast Mode**, pengaturan ukuran teks, dan **Adaptive Pace** (jendela waktu deteksi lebih panjang untuk pengguna dengan variasi kecepatan motorik).

---

## 4. Arsitektur Teknis & AI/ML Pipeline

### 4.1 Tech Stack
- **Mobile Framework:** **Flutter** (Android/iOS)
- **Camera & Vision:** `camera` plugin + **MediaPipe Hands & Pose** (ekstraksi landmark *on-device*)
- **Inference Engine:** **TensorFlow Lite (`tflite_flutter`)**
- **Training Pipeline (Offline di Python/Colab):** TensorFlow / Keras → Export ke `.tflite` (dengan quantisasi `float16` atau `int8` agar ringan di HP)
- **Local Storage:** `shared_preferences` / `sqflite` (hanya menyimpan XP, streak, progres belajar — **tanpa data biometrik/video**)

### 4.2 Alur Data AI (End-to-End Pipeline)
1. **Input Frame:** Kamera mengambil stream ~15–30 FPS.
2. **Feature Extraction (MediaPipe):**
   - Ekstrak **21 landmarks per tangan × 2 tangan × 3 koordinat (x, y, z)** = 126 fitur (ditambah subset Pose landmarks bahu/siku jika diperlukan untuk konteks posisi relatif terhadap tubuh).
   - Lakukan **normalisasi koordinat** (relatif terhadap pergelangan tangan/pusat tubuh dan skala bahu) agar invarian terhadap jarak pengguna dari kamera.
3. **Sequence Buffering (Sliding Window):**
   - Kumpulkan urutan koordinat sebanyak **30 frame** (shape input: `(1, 30, N_features)`).
   - Jika tangan belum terdeteksi penuh di awal frame, lakukan *zero-padding* atau *masking*.
4. **Sequence Classification (LSTM / GRU):**
   - Arsitektur ringan untuk mobile: `Masking -> Bi-LSTM/GRU (64) -> Dropout (0.3) -> LSTM/GRU (32) -> Dense (64, ReLU) -> Softmax (num_classes)`.
   - Output: label kata BISINDO + *confidence score* (threshold kelulusan misal `>= 0.70` untuk Mode Belajar).

### 4.3 Strategi Dataset (10-Day Sprint)
- **Sumber Utama:** Dataset terbuka **WL-BISINDO** (`AceKinnn/WL-BISINDO`) dan **BISINDO-12** (Kaggle) yang sudah berfokus pada kata dinamis BISINDO.
- **Kurasi & Tambahan Sampel:** Pilih 15–25 kelas kata yang paling konsisten dan relevan dengan skenario kampus/layanan publik. Jika ada kelas yang sampelnya kurang, rekam 20–30 klip pendek per kata dari anggota tim dengan variasi sudut & pencahayaan, lalu ekstrak landmark-nya ke format `.npy`.
- **Data Augmentation:**
  - *Horizontal Mirroring* (simulasi tangan kidal vs tangan kanan).
  - *Temporal Speed Perturbation* (mempercepat/memperlambat urutan frame untuk simulasi kecepatan gerak berbeda).
  - *Gaussian Noise* kecil pada koordinat landmark.

---

## 5. Non-Functional Requirements & Responsible AI (Bobot 20%)

1. **Privasi Mutlak (*Privacy-by-Design*):**
   - **Zero Video/Image Storage:** Frame kamera hanya hidup di RAM untuk diekstrak menjadi koordinat vektor MediaPipe, lalu langsung dibuang. Tidak ada gambar wajah atau video yang disimpan ke penyimpanan lokal maupun dikirim ke cloud.
2. **Performa Real-Time:**
   - Target latensi inferensi < **100 ms** per jendela prediksi di perangkat Android kelas menengah agar terasa responsif.
3. **Transparansi AI:**
   - Tampilkan indikator status kamera aktif secara jelas dan beri informasi singkat di awal bahwa pemrosesan dilakukan sepenuhnya di perangkat (*on-device*).

---

## 6. Rencana Eksekusi Teknis Menuju Pitch Day (1–12 Desember 2026)

| Hari / Target | Fokus Pekerjaan (Rizal) | Output |
| :--- | :--- | :--- |
| **1–2 Des** *(Mentoring 3)* | Finalisasi daftar 15–25 kata BISINDO dari WL-BISINDO/BISINDO-12, ekstrak landmark, latih model LSTM/GRU & export ke `.tflite`. | File `bisindo_model.tflite` + `labels.txt` |
| **3–5 Des** | Setup project Flutter, integrasi kamera + MediaPipe landmark extractor + `tflite_flutter` inference pipeline. | Core AI camera detection berjalan di HP |
| **6–8 Des** | Bangun UI **Mode Belajar Gamified** (Home, Unit/Lesson, Video referensi + slow-mo, Camera Practice, XP/Streak). | Fitur belajar ala Duolingo selesai |
| **9–10 Des** | Bangun **Mode Jembatan Komunikasi** (*Sign-to-Text* + *Text-to-Sign*) & fitur aksesibilitas (*high contrast*, *haptic*, *adaptive pace*). | Seluruh fitur MVP lengkap |
| **11 Des** | Testing end-to-end (pencahayaan berbeda, tangan kiri/kanan), rekam video backup demo untuk antisipasi kendala sinyal/kamera saat Pitch Day. | APK siap demo + video cadangan |
| **12–13 Des** | **Innovation Pitch Day** — Live Demo MVP bersama Ainnul & Debian. | Presentasi & Demo Final |
