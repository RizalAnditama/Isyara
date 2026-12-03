# Dokumen Acuan Penyusunan Proposal Inovasi — Kelompok 24

> **Tujuan Dokumen:** Menjadi panduan bersama (single source of truth) bagi **Ainnul** dan **Debian** dalam menyusun Proposal Inovasi sesuai [TEMPLATE PROPOSAL INOVASI AI4SDGs LAB 2026.pdf](file:///D:/DATA%20RIZAL/UNDP%20AI4SDGs/TEMPLATE%20PROPOSAL%20INOVASI%20AI4SDGs%20LAB%202026.pdf) dan **Rizal** dalam membangun prototipe MVP.

---

## 1. Identitas Tim & Konteks Program

- **Program:** Skill Our Future: AI4SDGs Lab Indonesia 2026 (UNDP × Tencent Foundation × InfraDigital Foundation)
- **Kelompok:** 24
- **Mentor:** Yopi Henderiansah
- **Anggota Aktif (untuk dicantumkan sementara di proposal):**
  1. Muhammad Rizal Anditama Nugraha — *Tech & AI Engineering*
  2. Muhamad Ainnul Yaqien — *Bagian Proposal: Masalah & Ide Solusi Inovasi*
  3. Debian Ambri Leslia — *Bagian Proposal: Dampak & Inklusivitas, Rencana Pengembangan*
- **Usulan Nama Inovasi (pilih salah satu saat diskusi grup):**
  - **IsyaraAI** *(rekomendasi utama — singkat, jelas, mencerminkan isyarat + AI)*
  - **SapaIsyarat** *(hangat, menekankan komunikasi dua arah)*
  - **GerakIsyara** *(menekankan deteksi gerakan dinamis BISINDO)*
- **Tema Prioritas UNDP:** **Disability Inclusion (Inklusi Disabilitas)**
  > *Definisi resmi di Mentor Handbook:* "AI-powered assistive technologies, accessibility tools, and inclusive design solutions that empower persons with disabilities."
- **SDGs yang Didukung:**
  - **SDG 10 (Reduced Inequalities):** Mengurangi kesenjangan akses komunikasi & partisipasi sosial bagi Teman Tuli (*Leave No One Behind / LNOB*).
  - **SDG 4 (Quality Education):** Menyediakan pembelajaran bahasa isyarat BISINDO yang inklusif, interaktif, dan mudah diakses.
  - **SDG 11 (Sustainable Cities & Communities):** Mendukung aksesibilitas layanan publik, kampus, dan ruang komunitas di perkotaan.
- **Lokasi Sasaran:** **DKI Jakarta & Jawa Barat** (fokus ekosistem kampus, sekolah inklusif, layanan publik di Jabodetabek–Bandung, serta komunitas Tuli lokal seperti di sekitar BPKK Bekasi dan SLB).

---

## 2. Konsep Inti Produk (Wajib Dipahami Sebelum Menulis)

Aplikasi mobile (**Flutter**) berbasis **AI Computer Vision** yang menggabungkan **dua mode dalam satu platform**:
1. **Mode Belajar Gamified (ala Duolingo):** Membekali masyarakat dengar (mahasiswa, guru, keluarga, petugas layanan publik) untuk belajar **BISINDO (Bahasa Isyarat Indonesia)** melalui jalur belajar bertahap, poin XP, *streak*, dan **evaluasi gerakan dinamis secara real-time** lewat kamera HP (bukan sekadar hafalan huruf alfabet statis).
2. **Mode Jembatan Komunikasi (Assistive Mode untuk Teman Tuli):**
   - **Sign-to-Text:** Teman Tuli melakukan isyarat BISINDO ke kamera → AI menerjemahkannya menjadi teks (dan opsi *text-to-speech*) untuk lawan bicara dengar.
   - **Text-to-Sign:** Lawan bicara mengetik kata/kalimat → aplikasi menampilkan panduan gerakan BISINDO agar komunikasi dua arah langsung terjadi.

**Mengapa dua arah (two-sided)?** Karena jika hanya mengajarkan orang dengar, juri bisa menilai manfaat langsung ke penyandang disabilitas (PWD) kurang kuat. Dengan adanya *Assistive Mode*, Teman Tuli langsung terbantu dalam komunikasi sehari-hari sekaligus ekosistem sekitarnya ikut teredukasi.

---

## 3. Panduan Penulisan Per Bagian Proposal

### A. Tugas Ainnul — Bagian 3: MASALAH YANG INGIN DISELESAIKAN
*(Bobot Juri: **Relevansi SDGs & Masalah — 25%**)*

**Poin kunci yang harus ada:**
1. **Akar Masalah Komunikasi di DKI Jakarta & Jawa Barat:**
   - Kesenjangan komunikasi antara Teman Tuli dan masyarakat dengar masih tinggi di ruang publik yang krusial: **kampus, sekolah inklusif, dan loket layanan publik** di wilayah Jabodetabek–Bandung.
   - Akibatnya, Teman Tuli sering mengalami hambatan akses informasi, layanan administrasi, pendidikan, hingga isolasi sosial.
2. **Keterbatasan Solusi Belajar Bahasa Isyarat Saat Ini:**
   - Kelas bahasa isyarat tatap muka jumlahnya terbatas dan berbiaya, sementara aplikasi belajar yang ada umumnya bersifat **pasif** (hanya menampilkan video/avatar peragaan kata tanpa bisa mengoreksi apakah gerakan tangan pengguna sudah benar) atau hanya fokus pada **alfabet statis (A–Z)**.
   - Padahal, bahasa isyarat yang digunakan sehari-hari oleh komunitas Tuli Indonesia adalah **BISINDO**, yang bersifat **dinamis** (menggunakan gerakan tangan, posisi tubuh, dan alur waktu).
3. **Siapa yang Paling Terdampak:**
   - **Teman Tuli** di DKI Jakarta & Jawa Barat (sebagai pihak yang hak komunikasinya terhambat di kampus, sekolah, dan layanan publik).
   - **Ekosistem sekitar** (mahasiswa, tenaga pendidik, keluarga, dan petugas layanan publik) yang ingin berkomunikasi namun tidak punya sarana belajar interaktif yang memberi umpan balik langsung.

---

### B. Tugas Ainnul — Bagian 4: IDE DAN SOLUSI INOVASI
*(Bobot Juri: **Arsitektur Solusi AI — 25%**)*

**Poin kunci yang harus ada:**
1. **Gambaran Solusi:**
   - Aplikasi mobile lintas platform (**Flutter**) yang menghadirkan pembelajaran BISINDO dinamis bergaya gamifikasi (seperti Duolingo) **sekaligus** fitur Jembatan Komunikasi dua arah bagi Teman Tuli.
2. **Bagaimana AI Bekerja (Jelaskan dengan Bahasa Sederhana & Akurat):**
   - **Tahap 1 — Ekstraksi Rangka Tangan & Pose (MediaPipe Hands + Pose Landmarks):** Kamera HP menangkap gerakan pengguna dan mengubahnya menjadi titik-titik koordinat sendi tangan dan tubuh (*skeleton landmarks*), bukan memproses gambar latar belakang yang berat.
   - **Tahap 2 — Klasifikasi Gerakan Dinamis (Sequence Model: LSTM / GRU via TFLite):** Urutan koordinat dari beberapa *frame* video berurutan (misalnya 30 *frame*) dibaca oleh model sekuensial (*LSTM/GRU*) untuk mengenali kata/frasa **BISINDO** yang bergerak dinamis (bukan hanya pose diam).
   - **Tahap 3 — Umpan Balik Real-Time & Terjemahan:**
     - Pada *Mode Belajar*, AI menilai akurasi gerakan pengguna dan memberi umpan balik langsung (skor kecocokan & petunjuk koreksi).
     - Pada *Mode Jembatan Komunikasi*, AI menerjemahkan gerakan BISINDO menjadi teks di layar (*Sign-to-Text*) dan menyediakan pencarian/tampilan gerakan dari teks (*Text-to-Sign*).
3. **Keunggulan Dibanding Solusi Lain (Mis. HearMe / Kamus Video Biasa):**
   - **Bukan kamus pasif:** Pengguna tidak hanya menonton avatar/video, tetapi **dipraktikkan dan dievaluasi langsung oleh AI** melalui kamera.
   - **Fokus gerakan dinamis BISINDO:** Menggunakan dataset kata dinamis (*WL-BISINDO / BISINDO-12*), lebih relevan untuk percakapan nyata dibanding sekadar pengenalan abjad statis.
   - **Berjalan di perangkat (On-device TFLite):** Ringan, respons cepat, dan tetap bisa digunakan meski koneksi internet di lapangan tidak stabil.

---

### C. Tugas Debian — Bagian 5: DAMPAK DAN INKLUSIVITAS
*(Bobot Juri: **Responsible AI & Etika — 20%** dan **Aksesibilitas & Inklusi LNOB — 15%**)*

**Poin kunci yang wajib menjawab 4 sub-pertanyaan template:**

1. **Siapa yang Mendapatkan Manfaat?**
   - **Penerima Manfaat Langsung (PWD):** Teman Tuli dan komunitas disabilitas pendengaran di DKI Jakarta & Jawa Barat (termasuk mahasiswa/pelajar inklusif dan peserta/komunitas seperti BPKK Bekasi) melalui *Mode Jembatan Komunikasi*.
   - **Penerima Manfaat Tidak Langsung / Penguat Ekosistem:** Mahasiswa, guru/dosen, keluarga, dan petugas layanan publik di Jabodetabek–Bandung yang belajar BISINDO agar lingkungan sekitar menjadi lebih inklusif.
2. **Apa Dampak yang Ingin Dicapai?**
   - Menurunkan hambatan komunikasi dua arah antara Teman Tuli dan masyarakat dengar di kampus, sekolah, dan layanan publik.
   - Meningkatkan literasi bahasa isyarat BISINDO di kalangan generasi muda Indonesia secara menyenangkan dan terukur.
3. **Bagaimana Solusi Dapat Digunakan oleh Penyandang Disabilitas dan Kelompok Rentan (Fitur Khusus LNOB)?**
   - **Desain Visual-First (Ramah Teman Tuli):** Seluruh instruksi, notifikasi, dan umpan balik latihan berbasis visual/animasi/teks jelas tanpa ketergantungan pada audio; dilengkapi *haptic feedback* (getaran) saat gerakan berhasil terdeteksi.
   - **Aksesibilitas Antarmuka:** Opsi mode kontras tinggi (*high contrast*), ukuran font yang dapat diperbesar, dan kecepatan video peragaan yang dapat diperlambat (*0.5x / 0.75x*).
   - **Toleransi Kecepatan Gerak (*Adaptive Pace*):** AI memberi kelonggaran jendela waktu deteksi bagi pengguna dengan variasi kecepatan motorik tangan.
4. **Bagaimana Menjaga Keamanan, Privasi Pengguna, dan Mitigasi Bias AI (Responsible AI — 20%)?**
   - **Privasi Data Kamera (*On-Device & Ephemeral Landmarks Only*):** Pemrosesan kamera berjalan langsung di perangkat HP (*on-device* via MediaPipe & TFLite). **Tidak ada foto atau rekaman video wajah pengguna yang disimpan atau dikirim ke server.** Yang diproses hanyalah koordinat vektor rangka tangan sementara di memori.
   - **Mitigasi Bias Algoritma:**
     - Menggunakan augmentasi pencerminan (*mirroring*) agar model adil bagi pengguna **tangan kanan maupun kidal**.
     - Pelatihan mempertimbangkan variasi pencahayaan, warna kulit, dan latar belakang agar akurasi tidak turun pada kondisi ruangan yang beragam.
     - Validasi kosakata mengacu pada standar komunitas Tuli (**BISINDO**) agar tidak memaksakan tata bahasa yang tidak alami bagi pengguna Tuli.

---

### D. Tugas Debian — Bagian 6: RENCANA PENGEMBANGAN
*(Bobot Juri: **Dampak & Keberlanjutan — 15%**)*

**Poin kunci yang harus ada:**
1. **Bentuk Awal Inovasi (Prototipe MVP — Target Pitch Day 12–13 Desember 2026):**
   - **Aplikasi Mobile (Flutter)** dengan integrasi model AI *on-device* (**MediaPipe + LSTM/GRU via TFLite**).
   - **Cakupan Materi MVP:** **15–25 kata/frasa dinamis BISINDO esensial sehari-hari** (tema: salam & sapaan, perkenalan diri, bantuan/darurat, serta interaksi dasar di kampus/layanan publik).
   - **Fitur MVP:**
     - Peta belajar gamified (Unit/Lesson, XP, *Streak* harian).
     - Latihan kamera real-time dengan skor akurasi AI.
     - *Mode Jembatan Komunikasi* dasar (*Sign-to-Text* untuk 15–25 kosakata inti + *Text-to-Sign* kartu gerakan).
2. **Rencana Pengembangan ke Depan (Roadmap Pasca-MVP):**
   - **Fase 1 (Bulan 1–2 pasca-program — Validasi Komunitas):** Uji coba langsung (*usability testing*) bersama Teman Tuli dan mitra lokal (mis. komunitas Tuli/SLB/BPKK Bekasi & unit layanan disabilitas kampus di Jakarta/Jabar) untuk memperkaya variasi dataset BISINDO.
   - **Fase 2 (Bulan 3–6 — Ekspansi Kosakata & Kalimat):** Memperluas cakupan dari 25 kata menjadi **100+ kosakata & frasa kontinu** (konteks kesehatan, perbankan, transportasi, dan layanan publik) serta integrasi *Speech-to-Text* Bahasa Indonesia agar lawan bicara cukup berbicara untuk diterjemahkan ke panduan isyarat.
   - **Fase 3 (Bulan 6–12 — Kemitraan & Keberlanjutan):** Kerja sama B2B/institusi dengan **universitas, sekolah inklusif, Pemda/layanan publik DKI Jakarta & Jawa Barat, serta program CSR/magang industri** untuk adopsi pelatihan staf pelayanan publik yang ramah disabilitas.

---

## 4. Checklist Cepat Sebelum Submit (Berdasarkan Rubrik Juri)

| Kriteria Juri | Bobot | PIC Utama | Sudah Terjawab Jika... |
| :--- | :---: | :--- | :--- |
| 1. Relevansi SDGs & Masalah | **25%** | Ainnul | Masalah komunikasi Teman Tuli di Jakarta/Jabar (kampus, sekolah, layanan publik) jelas & nyambung ke SDG 4, 10, 11. |
| 2. Arsitektur Solusi AI | **25%** | Ainnul + Rizal | Alur **Kamera → MediaPipe Landmarks → LSTM/GRU (TFLite)** untuk gerakan dinamis BISINDO dijelaskan logis & beda dari HearMe. |
| 3. Responsible AI & Etika | **20%** | Debian + Rizal | Tertulis jelas: **on-device, tidak simpan video/wajah**, serta mitigasi bias (kidal, pencahayaan, variasi kecepatan). |
| 4. Aksesibilitas & Inklusi LNOB | **15%** | Debian | Ada fitur khusus PWD: *Mode Jembatan Komunikasi*, UI *visual-first*, getaran (*haptic*), *high contrast*, *slow-motion*. |
| 5. Dampak & Keberlanjutan | **15%** | Debian | MVP 15–25 kata realistis untuk Pitch Day + roadmap kemitraan kampus/layanan publik & komunitas Tuli jelas. |
