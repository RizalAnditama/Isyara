# IsyaraAI — Consolidated & Accessible Design System

> **Versi:** 1.0  
> **Basis Referensi:** Konsolidasi konvensi Duolingo Design System (*nexu-io/open-design*, *designmd.co*, *designsystems.one*, *shadcn.io*, *Refero*, & *Figma Community*) yang diadaptasi dengan standar **Aksesibilitas Inklusif (WCAG 2.2 AA/AAA & Prinsip LNOB)** untuk **Teman Tuli** dan masyarakat dengar di **IsyaraAI**.

---

## 1. Prinsip Desain Inti (Design Principles)

1. **Playful & Tactile (DNA Duolingo):** Tombol 3D dengan *bottom lip* `4px`, sudut membulat ramah (`12px–20px`), dan progres gamifikasi (XP, Streak, Unit Path) agar belajar BISINDO terasa menyenangkan, bukan kaku.
2. **Visual-First, Zero Audio Dependency:** Seluruh umpan balik, instruksi latihan, dan status AI wajib tampil jelas secara visual (teks + ikon + animasi) dan **haptic (getaran)**—tidak pernah bergantung pada suara saja.
3. **Colour-Independent Feedback:** Status benar/salah/peringatan tidak boleh hanya mengandalkan warna hijau/merah. Wajib berpasangan dengan **ikon + label teks** agar ramah bagi pengguna buta warna.
4. **WCAG-Safe Contrast & High Contrast Mode:** Warna cerah khas Duolingo tetap dipertahankan sebagai identitas, namun teks dan tombol penting memiliki pasangan kontras yang lolos WCAG AA (`>= 4.5:1`) serta tersedia **High Contrast Theme**.
5. **Motor-Friendly Touch Targets:** Semua area klik/sentuh minimal **48×48 dp** dengan jarak antar elemen minimal **8 dp** agar nyaman bagi pengguna dengan tremor atau keterbatasan motorik.

---

## 2. Sistem Warna (Color Tokens)

### 2.1 Brand & Gamification Palette (Light Mode)
| Token | Hex | Peran | Catatan Aksesibilitas |
| :--- | :--- | :--- | :--- |
| `brand.featherGreen` | `#58CC02` | Primary CTA, Lesson selesai | Gunakan teks gelap `#132A00` di atasnya, atau gunakan `brand.featherGreenAccessible` (`#2E7D00`) jika memakai teks putih `#FFFFFF`. |
| `brand.featherGreenDark` | `#46A302` | 3D button bottom shadow (`4px`) | Shadow solid tombol utama. |
| `brand.maskGreen` | `#89E219` | Highlight / hover / glow | Aksen dekoratif & progress bar highlight. |
| `brand.paleGreen` | `#D7FFB8` | Banner sukses / background feedback benar | Pasangkan dengan teks `#1F5C00` + ikon centang. |
| `accent.macawBlue` | `#1CB0F6` | Secondary CTA, Info, Mode Jembatan Komunikasi | Untuk teks putih di tombol, gunakan `accent.macawBlueAccessible` (`#0077B6`). |
| `accent.macawBlueDark` | `#1899D6` | 3D button bottom shadow biru | Shadow solid tombol sekunder. |
| `accent.streakOrange` | `#FF9600` | Streak counter, ikon api | Pasangkan dengan teks gelap `#2B1800` untuk kontras tinggi. |
| `accent.beeYellow` | `#FFC800` | XP, Trophy, Peringatan "Hampir Benar" | Gunakan teks gelap `#2D2300` (jangan putih). |
| `accent.beetlePurple` | `#CE82FF` | Fitur AI / Badge spesial | Aksen badge/unit spesial. |
| `semantic.cardinalRed` | `#FF4B4B` | Error / Gerakan "Coba Lagi" | Untuk teks putih di tombol, gunakan `#C81E1E`; background soft `#FFDFE0` dengan teks `#8A0F0F`. |

### 2.2 Neutrals (Light Mode)
| Token | Hex | Peran |
| :--- | :--- | :--- |
| `neutral.snowWhite` | `#FFFFFF` | Background utama kanvas |
| `neutral.polarGray` | `#F7F7F7` | Surface card sekunder / input background |
| `neutral.swanGray` | `#E5E5E5` | Border struktural tebal (`2px`) & divider |
| `neutral.hareGray` | `#AFAFAF` | Disabled state, teks placeholder |
| `neutral.wolfGray` | `#777777` | Subjudul / teks sekunder (rasio `4.48:1` di putih; gunakan `#595959` untuk AA aman) |
| `neutral.eelBlack` | `#3C3C3C` | Teks utama & heading (kontras `11.1:1` di putih) |

### 2.3 High Contrast Mode (Aksesibilitas LNOB)
Aktif saat pengguna menyalakan toggle **Mode Kontras Tinggi**:
- Background: `#0B0F14` (Dark High Contrast) atau `#FFFFFF` dengan border `#111827` (`2.5px`).
- Primary CTA: `#00E676` dengan teks `#000000`.
- Secondary / Bridge Mode: `#38BDF8` dengan teks `#000000`.
- Error: `#FF6B6B` dengan teks `#000000`.

---

## 3. Tipografi (Typography)

Menggunakan padanan *open-source* (Google Fonts) yang identik dengan **Feather Bold** & **DIN Next Rounded** agar legal dan langsung tersedia di Flutter & Figma:
- **Display / Headings:** `Fredoka` (Weight `600` / `700`) — bulat, ramah, ekspresif.
- **UI / Body / Captions:** `Nunito` (Weight `600`, `700`, `800`) — sangat terbaca di layar HP.

| Style Token | Font | Size | Weight | Line Height | Penggunaan |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `display.lg` | Fredoka | `28sp` | 700 | `1.2` | Judul Unit / Layar Utama |
| `heading.md` | Fredoka | `22sp` | 700 | `1.25` | Header Lesson / Modal Hasil |
| `heading.sm` | Nunito | `18sp` | 800 | `1.3` | Judul Kartu / Section |
| `body.lg` | Nunito | `17sp` | 700 | `1.45` | Instruksi utama & terjemahan Sign-to-Text |
| `body.md` | Nunito | `15sp` | 600 | `1.45` | Deskripsi & petunjuk koreksi AI |
| `button.label` | Nunito | `15sp` | 800 | `1.1` | Label tombol (`UPPERCASE`, `letter-spacing: 0.8px`) |
| `caption.sm` | Nunito | `13sp` | 700 | `1.35` | Badge XP, label status kamera |

> **Aturan Skalabilitas:** Mendukung pembesaran teks sistem (*Text Scaling*) hingga `150%–200%` tanpa memotong teks (*overflow*).

---

## 4. Bentuk, Spasi, & Efek 3D Tactile (Shape & Elevation)

- **Spacing Grid:** Kelipatan `4dp` (`4, 8, 12, 16, 20, 24, 32`). Padding layar standar: `16dp` atau `20dp`.
- **Border Radius:**
  - Tombol 3D: `14dp` – `16dp`
  - Kartu / Container Lesson: `16dp` – `20dp`
  - Pill / Badge / Progress Bar: `9999dp` (full rounded)
- **Structural Borders:** Garis tepi tegas `2px` solid (`#E5E5E5` untuk netral, atau warna gelap yang sesuai).
- **Signature 3D Tactile Button:**
  - Keadaan normal: `border-bottom: 4px solid <shadowColor>` (atau `BoxShadow(offset: Offset(0, 4), blurRadius: 0)`).
  - Keadaan ditekan (*pressed*): bergeser turun `translateY(4px)` dan *shadow* menjadi `0px` (durasi `80ms`, *skip* animasi jika `prefers-reduced-motion` aktif).

---

## 5. Komponen Inti Aplikasi IsyaraAI

1. **Tactile3DButton:** Primary (Hijau), Secondary (Biru), Outline (Putih + border `#E5E5E5`), Danger (Merah). Minimal tinggi `52dp`.
2. **GamifiedHeaderBar:** Menampilkan ikon Streak (`#FF9600` + angka), XP (`#FFC800` + angka), dan tombol cepat ke **Pengaturan Aksesibilitas** (ikon kontras/mata).
3. **LearningPathNode:** Node lingkaran `72×72dp` dengan *3D lip* di bawahnya, ikon tema BISINDO, dan label teks jelas di bawah node.
4. **CameraPracticeViewport:**
   - Preview kamera depan dengan *rounded frame* (`20dp`) + border status (`3dp`).
   - **Privacy Pill Badge** di sudut atas: *"On-Device AI • Video Tidak Disimpan"* (ikon gembok).
   - **Skeleton Landmark Overlay** (toggleable) untuk membantu pengguna melihat posisi tangan yang terbaca MediaPipe.
   - **Feedback Banner** di bagian bawah: Ikon + Teks + Skor Kecocokan + *Haptic Feedback*.
5. **SignBridgeCard (Mode Jembatan Komunikasi):**
   - Area teks hasil **Sign-to-Text** berukuran besar (`24sp–28sp` Bold, kontras tinggi) agar mudah dibaca lawan bicara dari jarak lengan.
   - Tombol cepat **Text-to-Sign** dengan kontrol kecepatan peragaan (**1.0x / 0.75x / 0.5x**).

---

## 6. Blueprint Layar Utama (Untuk Desain Figma)

| No | Nama Layar | Elemen Utama |
| :-: | :--- | :--- |
| 1 | **Home — Learning Path** | Header (Streak, XP, Toggle Aksesibilitas), Bottom Nav (Belajar, Jembatan Komunikasi, Kamus, Profil), Jalur Unit 1–3 BISINDO dengan node 3D. |
| 2 | **Lesson — Peragaan Gerakan** | Kartu video/animasi BISINDO, tombol kecepatan `0.5x / 0.75x / 1.0x`, tombol Loop, dan CTA 3D *"Praktikkan dengan Kamera"*. |
| 3 | **Lesson — AI Camera Practice** | Kamera real-time + skeleton overlay, badge privasi *on-device*, indikator *30-frame window* / *Adaptive Pace*, banner hasil (*Benar / Hampir Benar / Coba Lagi* + haptic). |
| 4 | **Mode Jembatan Komunikasi** | Tab switch besar: **Isyarat → Teks** (kamera + kotak teks besar + tombol TTS opsional) dan **Teks → Isyarat** (input teks + kartu cepat + video peragaan). |
| 5 | **Pengaturan Aksesibilitas** | Toggle *High Contrast Mode*, *Adaptive Pace* (waktu deteksi lebih longgar), *Haptic Feedback*, *Skeleton Overlay*, dan *Ukuran Teks*. |
