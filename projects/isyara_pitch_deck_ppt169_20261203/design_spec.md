<!-- ppt-master-schema: design-spec/v1 -->
# Isyara Pitch Deck - Design Spec

## I. Project Information

| Item | Value |
| --- | --- |
| Project Name | Isyara Pitch Deck |
| Canvas Format | PPT 16:9 (1280×720) |
| Page Count | 11 |
| Primary Language | id-ID |
| Target Audience | Dewan Juri Innovation Pitch Day (UNDP, Tencent Foundation, InfraDigital Foundation) serta Mentor Kelompok 24 |
| Communication Intent | Menjelaskan akar masalah komunikasi & keselamatan Teman Tuli di DKI Jakarta–Jawa Barat, memaparkan arsitektur AI on-device Isyara beserta 4 modul MVP pembeda, serta membuktikan dampak, Responsible AI, dan keberlanjutannya. |
| Desired Audience Outcome | Juri dan mentor memahami keunikan Isyara dibanding solusi bahasa isyarat lain dan menilai kelompok layak lolos sebagai finalis serta penerima peluang magang. |
| Core Message / Ask / Action | Isyara menyatukan pembelajaran BISINDO dinamis dengan AR Trajectory, jembatan komunikasi dua arah berbasis ekspresi wajah (NMM) & Gloss Rewriter, Mode Meja Bicara 180° + Kamus Dialek FastDTW, serta FeelSound (YAMNet & taktil/konduksi tulang) secara 100% on-device. |
| Delivery Context | Presentasi Pitch Day berdurasi 5–7 menit dengan penyaji langsung (presenter-led) serta sesi tanya jawab dewan juri; juga digunakan sebagai bahan tinjauan Mentoring 3. |
| Artifact Afterlife | Sebagai bahan evaluasi juri pasca-presentasi dan dokumentasi resmi inovasi Kelompok 24. |
| Reading Mode | balanced |
| Content Strategy | Seimbang: mengikuti seluruh fakta, data BPS, dan 4 modul MVP dari proposal resmi secara akurat, disusun ulang menjadi alur pitch deck yang ringkas dan visual. |
| Design Style | Isyara Tactile Product (Narrative + Soft-Rounded) |
| AI Image Acquisition Path | not applicable |
| Generation Mode | continuous |
| Spec Refinement | disabled |
| Speaker Notes | enabled — proactive default enabled for presenter-led Pitch Day delivery |
| Custom Animations | disabled — confirmed stage-2 default |
| Narration Audio | disabled — confirmed stage-2 default |
| Created Date | 2026-12-03 |

## II. Canvas Specification

| Property | Value |
| --- | --- |
| Format | PPT 16:9 |
| Dimensions | 1280 × 720 |
| viewBox | `0 0 1280 720` |
| Margins | 48 px left/right, 44 px top/bottom |
| Content Area | 1184 × 632 (x: 48..1232, y: 44..676) |

## III. Visual Theme

### Theme Style

- **Mode**: custom
- **Mode References**: narrative
- **Mode Behavior**: Menggunakan alur cerita naratif (situasi masalah → keterbatasan solusi → terobosan 4 modul Isyara → pembuktian arsitektur AI & Responsible AI → dampak & peta jalan) dengan judul slide berupa pernyataan aktif dan catatan pembicara bergaya percakapan.
- **Visual style**: custom
- **Visual Style References**: soft-rounded
- **Visual Style Behavior**: Kontainer kartu membulat ramah (radius 16 px), tag pill untuk kategori/SDGs, garis tepi struktural 2 px, dan bidang warna lembut untuk memisahkan hierarki informasi tanpa kepadatan berlebih.
- **Theme**: Produk Teknologi Inklusif Ramah Tuli (terinspirasi estetika taktil Isyara)
- **Tone**: Jelas, empatik, berbasis data, dan percaya diri secara teknis

### Color Scheme

| Role | HEX | Purpose |
| --- | --- | --- |
| Background | #FFFFFF | Kanvas utama bersih dan terang |
| Secondary background | #F7F7F7 | Latar kartu konten dan panel diagram |
| Primary | #2E7D00 | Warna utama Isyara ramah kontras WCAG AA |
| Accent | #0077B6 | Warna sekunder untuk jembatan komunikasi & diagram AI |
| Secondary accent | #FF9600 | Sorotan metrik kunci, badge MVP, & peringatan |
| Body text | #3C3C3C | Teks isi utama dan judul |
| Secondary text | #595959 | Subjudul, keterangan, dan nomor halaman |
| Divider | #E5E5E5 | Garis batas kartu dan pemisah struktural |

## IV. Typography System

### Font Plan

| Role | Character (Reference) | Primary | English if non-English | Fallback tail |
| --- | --- | --- | --- | --- |
| Title | Friendly geometric sans | Trebuchet MS | — | sans-serif |
| Body | Clean readable sans | Calibri | — | sans-serif |

- **Title stack**: Trebuchet MS, sans-serif
- **Body stack**: Calibri, sans-serif

### Font Size Hierarchy

| Purpose | Anchor Size (px) |
| --- | ---: |
| Body | 24 |
| Title | 40 |
| Subtitle | 28 |
| Annotation | 18 |
| Footnote | 16 |

## V. Layout Principles

### Deck-wide Direction

- **Hierarchy direction**: Judul pernyataan di atas, diikuti oleh fokus visual/kartu utama di tengah atau kiri-kanan, dan ringkasan poin kunci di bawah.
- **Composition tendency**: Variasi antar slide antara kartu 2-kolom, matriks perbandingan, alur pipeline horizontal, dan angka hero agar ritme visual tidak monoton.
- **Cross-page continuity**: Header pill kategori kecil di kiri atas dan nomor halaman konsisten di kanan bawah, serta pengulangan warna semantik (#2E7D00 untuk belajar/BISINDO, #0077B6 untuk komunikasi/AI, #FF9600 untuk metrik/sorotan).
- **Spacing posture**: Seimbang (margin 48 px, jarak antar blok lega agar nyaman dibaca saat presentasi).
- **Spacing anchors**: 48 px margin, 20 px block gap, 24 px column gutter, 16 px corner radius, 1.35 body leading.

## VI. Icon Usage Specification

- **Primary bundled library**: tabler-filled

| Icon Path | Suitable Scenarios |
| --- | --- |
| tabler-filled/accessible | Inklusi disabilitas, LNOB, aksesibilitas |
| tabler-filled/alert-triangle | Masalah, keterbatasan solusi, risiko keselamatan |
| tabler-filled/award | Keunggulan kompetitif, kriteria juri |
| tabler-filled/bell-ringing | Radar suara bahaya YAMNet, notifikasi visual |
| tabler-filled/bolt | Pemrosesan cepat on-device, <5 ms |
| tabler-filled/building-bridge-2 | Jembatan komunikasi dua arah |
| tabler-filled/bulb | Ide inovasi, insight solusi |
| tabler-filled/camera | Deteksi kamera MediaPipe, AR Trajectory |
| tabler-filled/circle-check | Checklist, validasi, fitur terpenuhi |
| tabler-filled/compass | Roadmap, peta jalan pengembangan |
| tabler-filled/device-mobile | Aplikasi mobile Flutter on-device |
| tabler-filled/file-music | FeelSound Mode Musik Taktil |
| tabler-filled/heart | Dampak sosial, empati pengguna |
| tabler-filled/map-pin | Lokasi sasaran DKI Jakarta & Jawa Barat |

## VIII. Image Resource List

| Filename | Dimensions | Ratio | Purpose | Type | Image pattern | Crop Policy | Acquire Via | Status | Reference | text_policy | page_role |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| home_learning_path.png | 960x1840 | 0.52 | Pratinjau layar utama jalur belajar BISINDO di Slide 01 | UI Screenshot | Bingkai ponsel di sisi kanan sampul | no-crop | user | Existing | stitch_minimalist_duolingo_style_app/home_learning_path | none | hero_page |
| lesson_ai_camera_practice.png | 960x1840 | 0.52 | Pratinjau latihan kamera AI di Slide 05 | UI Screenshot | Bingkai ponsel di sebelah kartu Modul 1 | no-crop | user | Existing | stitch_minimalist_duolingo_style_app/lesson_ai_camera_practice | none | local |
| mode_jembatan_komunikasi.png | 960x1840 | 0.52 | Pratinjau jembatan komunikasi dua arah di Slide 05 | UI Screenshot | Bingkai ponsel di sebelah kartu Modul 2 | no-crop | user | Existing | stitch_minimalist_duolingo_style_app/mode_jembatan_komunikasi | none | local |
| mode_meja_bicara_180.png | 960x1840 | 0.52 | Pratinjau Mode Meja Bicara 180° di Slide 06 | UI Screenshot | Bingkai ponsel di kartu Mode Meja Bicara | no-crop | user | Existing | stitch_minimalist_duolingo_style_app/mode_meja_bicara_180 | none | local |
| feelsound_radar_musik_taktil.png | 960x1840 | 0.52 | Pratinjau FeelSound di Slide 06 | UI Screenshot | Bingkai ponsel di kartu FeelSound | no-crop | user | Existing | stitch_minimalist_duolingo_style_app/feelsound_radar_musik_taktil | none | local |
| pengaturan_aksesibilitas.png | 960x1840 | 0.52 | Pratinjau pengaturan aksesibilitas di Slide 08 | UI Screenshot | Bingkai ponsel di sisi kanan Slide 08 | no-crop | user | Existing | stitch_minimalist_duolingo_style_app/pengaturan_aksesibilitas | none | local |

## IX. Content Outline

### Part 1: Masalah & Konteks Inklusi

#### Slide 01 - Sampul: Isyara
- **Audience move**: Penasaran dengan solusi baru → langsung menangkap identitas Isyara sebagai inovasi Disability Inclusion Kelompok 24.
- **Relationships**: Judul inovasi Isyara memayungi tagline dua arah dan metadata tim Kelompok 24 (parent-child).
- **Composition**: Bidang aksen hijau melengkung lembut di sisi kanan dengan ikon aksesibilitas & ponsel, judul hero dan badge SDG/kelompok di kiri.
- **Title**: Isyara
- **Core message**: Aplikasi mobile AI on-device untuk belajar BISINDO dinamis, komunikasi dua arah Teman Tuli, dan kewaspadaan suara sekitar.
- **Content**:
  - Tagline: Belajar BISINDO Dinamis & Jembatan Komunikasi Dua Arah On-Device
  - Program: AI4SDGs Lab Indonesia 2026 • Kelompok 24 • Mentor: Yopi Henderiansah
  - Tema: Disability Inclusion (SDG 10, SDG 4, SDG 11) • DKI Jakarta & Jawa Barat

#### Slide 02 - Akar Masalah di DKI Jakarta & Jawa Barat
- **Audience move**: Menganggap bahasa isyarat sekadar masalah niche → menyadari skala masalah nyata komunikasi & keselamatan di Jakarta–Jabar.
- **Relationships**: Tiga angka data BPS mendukung dua dampak utama (hambatan komunikasi tanpa JBI & risiko keselamatan ruang publik) (order/cause).
- **Composition**: Tiga kartu angka hero BPS di atas, diikuti dua panel dampak nyata di bawah (kampus/layanan publik & keselamatan jalan raya).
- **Title**: Jutaan Penyandang Disabilitas Terhambat Komunikasi & Keselamatan Harian
- **Core message**: Data BPS menunjukkan mobilitas komuter disabilitas tertinggi ada di DKI Jakarta (2,64%), sementara keterbatasan JBI dan risiko suara jalan raya menghambat Teman Tuli setiap hari.
- **Content**:
  - 17,8+ Juta penduduk disabilitas nasional; ~1/3 belum tamat pendidikan dasar (BPS/Kemenko PMK)
  - 2,64% persentase komuter disabilitas di DKI Jakarta (tertinggi nasional, Long Form SP2020 BPS)
  - Jawa Barat: konsentrasi padat disabilitas rungu/wicara di Bogor, Bandung, & Bekasi
  - Dampak: sulit akses kampus/loket publik tanpa JBI (meski dijamin UU No. 8/2016) & risiko tidak mendengar klakson/sirine di ruang ramai

#### Slide 03 - Keterbatasan Solusi yang Ada
- **Audience move**: Mengira aplikasi isyarat sudah banyak → melihat empat celah nyata yang belum diselesaikan solusi lama.
- **Relationships**: Empat perbandingan kontras antara solusi lama vs kebutuhan nyata BISINDO & Android Indonesia (contrast).
- **Composition**: Grid perbandingan 2×2 kartu masalah dengan tag merah/oranye di atas dan ringkasan peluang Isyara di pita bawah.
- **Title**: Mengapa Aplikasi Belajar Isyarat & Alat Bantu Saat Ini Belum Cukup?
- **Core message**: Solusi yang ada masih pasif, terpaku pada abjad statis, mengabaikan tata bahasa/dialek BISINDO, atau mahal dan tertutup di ekosistem iOS.
- **Content**:
  - Kelas tatap muka terbatas & berbiaya; aplikasi seperti HearMe atau kamus video bersifat pasif tanpa koreksi kamera
  - Fokus abjad statis A–Z, padahal percakapan nyata memakai BISINDO dinamis + ekspresi wajah (NMM)
  - Penerjemah kaku kata-per-kata tanpa penyusunan tata bahasa BISINDO maupun dukungan dialek Jakarta/Bekasi/Bandung
  - Alat konduksi tulang medis mahal; fitur seperti Apple Music Haptics tertutup di iPhone tertentu dan tidak memproses suara sekitar di Android

### Part 2: Solusi & Keunggulan Teknis Isyara

#### Slide 04 - Solusi Terpadu Isyara (4 Modul MVP)
- **Audience move**: Bertanya apa bedanya Isyara dari kelompok lain → melihat satu kesatuan 4 modul MVP yang kohesif dan fokus di ranah Tuli.
- **Relationships**: Empat modul MVP berdiri sejajar di bawah satu payung arsitektur Flutter on-device (membership).
- **Composition**: Empat kartu modul membulat sejajar dengan ikon warna semantik berbeda dan badge "100% On-Device MVP".
- **Title**: Isyara: Satu Aplikasi Flutter On-Device dengan 4 Modul MVP Terpadu
- **Core message**: Semua fitur dirancang fokus untuk Teman Tuli, pengguna kurang dengar konduktif, dan masyarakat dengar tanpa perlu server cloud.
- **Content**:
  - Modul 1: Belajar BISINDO Dinamis + AR Trajectory Overlay + AI Roleplay
  - Modul 2: Jembatan Dua Arah dengan Non-Manual Markers (NMM) & Gloss Rewriter
  - Modul 3: Mode Meja Bicara (Split-Screen 180°) + Kamus Dialek Pribadi (FastDTW)
  - Modul 4: FeelSound (Radar Suara YAMNet, Musik Taktil FFT, & Equalizer Headset Konduksi Tulang)

#### Slide 05 - Modul 1 & 2: Belajar Aktif & Jembatan Linguistik BISINDO
- **Audience move**: Membayangkan hanya kuis hafalan → memahami kedalaman interaksi kamera AR dan pemahaman bahasa BISINDO nyata.
- **Relationships**: Dua kolom berdampingan membandingkan alur Modul 1 (Belajar) dan Modul 2 (Komunikasi Dua Arah) (contrast/parallel).
- **Composition**: Dua panel tinggi dengan header berwarna berbeda (Hijau untuk Modul 1, Biru untuk Modul 2) dan langkah alur di dalamnya.
- **Title**: Bukan Kamus Pasif: Panduan AR Trajectory, NMM, & Penata Bahasa BISINDO
- **Core message**: Isyara memandu lintasan tangan langsung di kamera sekaligus memahami ekspresi wajah tanya/negasi dan tata bahasa Topic-Comment BISINDO.
- **Content**:
  - Modul 1 (Belajar): 15–25 kata/frasa dinamis (XP & streak), AR Trajectory Ribbon Overlay (panah lintasan & target posisi), AI Corrective Coach, serta AI Roleplay skenario kampus/stasiun/puskesmas
  - Modul 2 (Komunikasi): Sign-to-Text/Speech & Text-to-Sign; deteksi NMM (alis terangkat & condong kepala = tanya; gelengan = negasi); Two-Way Gloss Rewriter (<5 ms) yang merapikan susunan kata BISINDO ke Bahasa Indonesia alami dan sebaliknya

#### Slide 06 - Modul 3 & 4: Tatap Muka, Dialek Lokal, & FeelSound
- **Audience move**: Penasaran bagaimana Isyara dipakai di dunia nyata & tanpa internet → melihat fitur Meja Bicara, dialek 1–3x rekam, dan FeelSound.
- **Relationships**: Tiga blok fitur (Meja Bicara 180°, Kamus Dialek Few-Shot, FeelSound HP & Headset Pelari) (membership).
- **Composition**: Tiga kartu vertikal seimbang dengan penekanan batasan jujur non-medis di kartu FeelSound.
- **Title**: Meja Bicara 180°, Kamus Dialek 1–3x Rekam, & FeelSound di Ponsel
- **Core message**: Mendukung percakapan loket tanpa saling oper HP, adaptif terhadap dialek Jakarta–Jabar, serta mengubah suara sekitar/musik menjadi getaran dan audio vokal terjangkau.
- **Content**:
  - Mode Meja Bicara: layar terbagi 180° (sisi petugas & sisi Teman Tuli) + tombol Hapus Sesi sekali tekan
  - Kamus Dialek Pribadi: Few-Shot FastDTW merekam dialek Jakarta/Bekasi/Bandung atau isyarat nama cukup 1–3 kali tanpa re-training server
  - FeelSound: murni di HP via yamnet.tflite (klakson, sirine, alarm, bel → flash & getar berbeda) + Musik Taktil (FFT 20–250 Hz ke motor getar LRA/ERM); plus equalizer vokal 1.000–3.000 Hz non-medis untuk headset konduksi tulang (khusus tuli konduktif)

#### Slide 07 - Arsitektur AI On-Device (Bobot Juri 25%)
- **Audience move**: Ingin memverifikasi kelayakan teknis AI → melihat pipeline ganda Vision/NLP dan Audio/Haptic yang ringan dan terukur.
- **Relationships**: Dua alur horizontal berurutan dari input sensor ke output aplikasi (order).
- **Composition**: Dua jalur diagram panah bertingkat (Jalur 1: Vision & Bahasa; Jalur 2: Audio & Haptik) dengan 5 blok tahapan per jalur.
- **Title**: Arsitektur Dual-Pipeline AI On-Device Tanpa Ketergantungan Cloud
- **Core message**: Seluruh inferensi MediaPipe, Bi-LSTM/GRU TFLite, FastDTW, Gloss Rewriter, dan YAMNet berjalan lokal di Flutter.
- **Content**:
  - Jalur Vision & Bahasa: Kamera HP → MediaPipe Hands + Pose + Face (temporal smoothing & confidence gating) → 30 Frame + FastDTW → Bi-LSTM/GRU TFLite (WL-BISINDO/BISINDO-12) + Gloss Rewriter (<5 ms) → AR Trajectory, Skor Koreksi, Teks & TTS
  - Jalur Audio & Haptik: Mikrofon 16 kHz di RAM → YAMNet TFLite (521 kelas) & Sub-Bass FFT (20–250 Hz) → Pemilah Bahaya, Musik, & EQ 1–3 kHz → Flash Layar, Getar LRA/ERM (throttle ~60 ms), & Headset Tulang

### Part 3: Inklusi, Etika, Dampak, & Rencana Pengembangan

#### Slide 08 - Aksesibilitas & Inklusi LNOB (Bobot Juri 15%)
- **Audience move**: Menilai apakah aplikasi benar-benar ramah PWD → melihat standar desain inklusif dan keterjangkauan perangkat.
- **Relationships**: Tiga pilar aksesibilitas (Visual-First UI, Adaptive Pace, Offline-First & Terjangkau) melayani penerima manfaat primer dan sekunder (parent-child).
- **Composition**: Panel kiri merangkum Penerima Manfaat Primer & Sekunder; sisi kanan menampilkan tiga kartu fitur aksesibilitas LNOB.
- **Title**: Dirancang Visual-First, Adaptif Motorik, & Ringan di Ponsel Menengah
- **Core message**: Setiap interaksi bebas ketergantungan audio, ramah buta warna, mendukung ponsel spesifikasi menengah, serta transparan atas batas non-medis.
- **Content**:
  - Penerima Manfaat: Primer (Teman Tuli & kurang dengar konduktif di Jakarta–Jabar) & Sekunder (mahasiswa, guru SLB, keluarga, petugas loket)
  - Visual-First & Colour-Independent: ikon + teks selalu berpasangan, tombol minimal 48 dp, Mode Kontras Tinggi, kecepatan video 0,5x / 0,75x / 1,0x
  - Adaptive Pace: jendela deteksi AI lebih longgar untuk variasi motorik tangan
  - Offline-First: hemat kuota & baterai; headset konduksi tulang opsional jauh lebih terjangkau daripada alat medis (dengan disclaimer non-medis)

#### Slide 09 - Responsible AI, Privasi, & Mitigasi Bias (Bobot Juri 20%)
- **Audience move**: Mengkhawatirkan privasi kamera/mikrofon dan bias algoritma → yakin dengan arsitektur Zero-Raw-Data dan mitigasi bias konkret.
- **Relationships**: Tiga mekanisme perlindungan (Zero-Raw-Data, Anonimisasi & Hapus Sesi, Mitigasi Bias & Komunitas) menjawab standar etika AI (membership).
- **Composition**: Tiga kolom vertikal bersih dengan badge nomor besar dan detail teknis terukur di bawahnya.
- **Title**: Privasi Mutlak di RAM Perangkat & Mitigasi Bias Berbasis Komunitas
- **Core message**: Tidak ada video wajah atau rekaman audio yang disimpan maupun dikirim ke server, disertai mitigasi bias tangan kidal, pencahayaan, dan tata bahasa BISINDO.
- **Content**:
  - Zero-Raw-Data Storage: frame kamera & audio 16 kHz diproses di RAM lalu langsung dibuang (nol penyimpanan video wajah/suara percakapan)
  - Koordinat Anonim & Hapus Sesi: hanya vektor sendi anonim yang diproses; Mode Meja Bicara punya tombol Hapus Sesi sekali tekan
  - Mitigasi Bias Algoritma: augmentasi pencerminan (tangan kanan & kidal), normalisasi jarak bahu, variasi pencahayaan, serta rujukan BISINDO komunitas Tuli lokal

#### Slide 10 - Dampak & Peta Jalan Pengembangan (Bobot Juri 15%)
- **Audience move**: Ingin memastikan proyek berlanjut pasca-kompetisi → melihat target dampak terarah dan 3 fase roadmap yang realistis.
- **Relationships**: Dua ringkasan dampak di atas mengarah ke linimasa 3 fase berurutan pasca-MVP (order).
- **Composition**: Dua kartu dampak (Jangka Pendek & Jangka Panjang) di bagian atas, diikuti linimasa horizontal 3 fase di bagian bawah.
- **Title**: Dampak Terukur & Peta Jalan Adopsi Pasca-Pitch Day (12–13 Des 2026)
- **Core message**: Dimulai dari validasi komunitas sekitar BPKK Bekasi & SLB hingga perluasan 100+ kosakata dan adopsi di unit layanan disabilitas kampus serta loket publik.
- **Content**:
  - Dampak: komunikasi loket tanpa ketergantungan penuh pada JBI, kewaspadaan suara bahaya perkotaan, serta pengurangan isolasi sosial Teman Tuli di Jakarta–Jabar
  - Fase 1 (Bulan 1–2): uji ketergunaan lapangan & kalibrasi tangan kanan/kidal bersama Teman Tuli (BPKK Bekasi & SLB Jabodetabek–Bandung)
  - Fase 2 (Bulan 3–4): ekspansi 100+ kata/frasa, upgrade Micro-Seq2Seq, & ekspor koordinat skeleton anonim untuk kurasi dialek komunitas
  - Fase 3 (Bulan 5–12): program percontohan di unit layanan disabilitas kampus DKI Jakarta–Jabar, sekolah inklusif, & pelatihan staf layanan publik

#### Slide 11 - Penutup: Kesiapan Kelompok 24 & Nilai Juri
- **Audience move**: Mengingat kembali keseluruhan kekuatan proposal → menyimpulkan bahwa Isyara siap didemokan dan unggul di kelima kriteria juri.
- **Relationships**: Ringkasan kesesuaian terhadap 5 bobot penilaian juri (25%, 25%, 20%, 15%, 15%) dan identitas tim Kelompok 24 (membership).
- **Composition**: Lima kartu skor/kriteria juri di bagian utama, diakhiri pita identitas tim Kelompok 24 (Rizal, Ainnul, Debian • Mentor: Yopi Henderiansah).
- **Title**: Isyara: Siap Menjembatani Komunikasi Inklusif di DKI Jakarta & Jawa Barat
- **Core message**: Memenuhi kelima kriteria Pitch Day melalui inovasi AI on-device yang fokus, privat, ramah PWD, dan siap diuji bersama komunitas.
- **Content**:
  - Relevansi SDGs & Masalah (25%): data BPS 2,64% komuter DKI & 17,8+ juta nasional + fokus BISINDO dinamis
  - Arsitektur AI (25%): Dual-Pipeline on-device (MediaPipe + Bi-LSTM + FastDTW + Gloss Rewriter + YAMNet/FFT)
  - Responsible AI (20%): Zero-Raw-Data RAM-only, Hapus Sesi, mitigasi bias kidal & cahaya
  - Aksesibilitas LNOB (15%) & Keberlanjutan (15%): Visual-First, Adaptive Pace, roadmap BPKK Bekasi & kampus
  - Tim Kelompok 24: Muhammad Rizal Anditama Nugraha, Muhamad Ainnul Yaqien, Debian Ambri Leslia • Mentor: Yopi Henderiansah

## X. Speaker Notes Requirements

- **Generation**: enabled
- **Filename**: match each SVG filename under `notes/`
- **Content**: Ringkas, natural dalam Bahasa Indonesia, menyoroti poin pembeda dan transisi antar slide tanpa membaca ulang seluruh teks di layar.
- **Total duration**: 6 menit
- **Notes style**: conversational
- **Presentation purpose**: Menjelaskan akar masalah komunikasi & keselamatan Teman Tuli di DKI Jakarta–Jawa Barat, memaparkan arsitektur AI on-device Isyara beserta 4 modul MVP pembeda, serta membuktikan dampak, Responsible AI, dan keberlanjutannya.
