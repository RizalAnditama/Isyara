# Panduan Import Design System ke Figma (`Untitled`)

> **Catatan Transparansi:** Saat ini koneksi Figma MCP lokal (`http://127.0.0.1:3845/sse`) tidak terdaftar sebagai tool aktif di sesi ini (dan Figma Dev Mode MCP pada dasarnya bersifat *read-only* untuk membaca node, bukan menggambar layer ke kanvas Figma). Oleh karena itu, berikut panduan cepat 5 menit untuk memasukkan seluruh Design System ini ke file Figma kamu.

---

## Langkah 1 — Import `tokens.json` ke Figma
1. Buka file Figma kamu (`Untitled`).
2. Jalankan plugin **Tokens Studio for Figma** (gratis di Figma Community).
3. Pilih **Load from file / JSON** → arahkan ke file `tokens.json` di folder ini.
4. Klik **Create Styles / Variables** agar seluruh warna (`brand`, `accent`, `semantic`, `neutral`, `highContrast`) dan tipografi otomatis masuk ke *Figma Local Variables & Styles*.

## Langkah 2 — Pasang Font Open-Source (Setara Duolingo)
1. Pastikan Google Fonts berikut aktif di Figma (otomatis tersedia di Figma):
   - **Fredoka** (Bold `700`) → untuk Display & Heading (pengganti *Feather Bold*).
   - **Nunito** (SemiBold `600`, Bold `700`, ExtraBold `800`) → untuk Body, Tombol, & Badge (pengganti *DIN Next Rounded*).

## Langkah 3 — Buat 5 Komponen Utama (3D Tactile)
Gunakan ukuran frame **Mobile (390 × 844 px — iPhone 14/15)**:
1. **Button / Primary 3D:** Auto-layout, tinggi min `52px`, radius `16px`, fill `#2E7D00` (atau `#58CC02` dengan teks gelap), Drop Shadow (`X:0, Y:4, Blur:0, Spread:0`, warna `#46A302`).
2. **Card / Structural:** Fill `#FFFFFF` atau `#F7F7F7`, Stroke `2px` `#E5E5E5`, radius `20px`.
3. **Camera Practice Frame:** Rounded `20px`, Stroke `3px` dinamis (`#E5E5E5` netral, `#2E7D00` benar, `#C81E1E` coba lagi), plus **Privacy Pill** di pojok atas.
4. **Status Feedback Banner:** Wajib berisi **Ikon + Teks + Skor**, jangan warna saja.
5. **5 Layar MVP:** Ikuti daftar 5 layar di Bagian 6 file `DESIGN_SYSTEM.md`.
