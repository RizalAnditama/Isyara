<!-- ppt-master-schema: spec-lock/v1 -->
# Execution Lock

## canvas
- format: PPT 16:9
- viewBox: 0 0 1280 720

## communication
- primary_language: id-ID
- audience: Dewan Juri Innovation Pitch Day (UNDP, Tencent Foundation, InfraDigital Foundation) serta Mentor Kelompok 24
- objective: Menjelaskan akar masalah, 4 modul MVP pembeda Isyara, arsitektur AI on-device, Responsible AI, dan roadmap dampak agar layak lolos finalis dan peluang magang.
- core_message: Isyara menyatukan pembelajaran BISINDO dinamis dengan AR Trajectory, jembatan dua arah NMM & Gloss Rewriter, Meja Bicara 180° + Kamus Dialek FastDTW, dan FeelSound secara 100% on-device.
- consumption_mode: balanced

## mode
- mode: custom
- mode_references: narrative
- mode_behavior: Menggunakan alur cerita naratif (situasi masalah -> keterbatasan solusi -> terobosan 4 modul Isyara -> pembuktian arsitektur AI & Responsible AI -> dampak & peta jalan) dengan judul slide berupa pernyataan aktif dan catatan pembicara bergaya percakapan.

## visual_style
- visual_style: custom
- visual_style_references: soft-rounded
- visual_style_behavior: Kontainer kartu membulat ramah (radius 16 px), tag pill untuk kategori/SDGs, garis tepi struktural 2 px, dan bidang warna lembut untuk memisahkan hierarki informasi tanpa kepadatan berlebih.

## colors
- background: #FFFFFF
- secondary_bg: #F7F7F7
- primary: #2E7D00
- accent: #0077B6
- secondary_accent: #FF9600
- body_text: #3C3C3C
- secondary_text: #595959
- divider: #E5E5E5

## typography
- font_family: Calibri, sans-serif
- title_family: Trebuchet MS, sans-serif
- body_family: Calibri, sans-serif
- body: 24
- title: 40
- subtitle: 28
- annotation: 18
- footnote: 16

## icons
- library: tabler-filled
- inventory: tabler-filled/accessible, tabler-filled/alert-triangle, tabler-filled/award, tabler-filled/bell-ringing, tabler-filled/bolt, tabler-filled/building-bridge-2, tabler-filled/bulb, tabler-filled/camera, tabler-filled/circle-check, tabler-filled/compass, tabler-filled/device-mobile, tabler-filled/file-music, tabler-filled/heart, tabler-filled/map-pin

## page_rhythm
- P01: anchor
- P02: dense
- P03: dense
- P04: breathing
- P05: dense
- P06: dense
- P07: dense
- P08: dense
- P09: dense
- P10: dense
- P11: anchor

## pptx_structure
- mode: flat

## images
- p01: images/home_learning_path.png | source=user | crop=no-crop
- p05a: images/lesson_ai_camera_practice.png | source=user | crop=no-crop
- p05b: images/mode_jembatan_komunikasi.png | source=user | crop=no-crop
- p06a: images/mode_meja_bicara_180.png | source=user | crop=no-crop
- p06b: images/feelsound_radar_musik_taktil.png | source=user | crop=no-crop
- p08: images/pengaturan_aksesibilitas.png | source=user | crop=no-crop

## forbidden
- `mask`, `<style>`, `class`, external CSS, `<foreignObject>`, `textPath`, `@font-face`, `<animate*>`, `<set>`, `<script>` / event attributes, `<iframe>`
- HTML named entities in text; write typography as raw Unicode and escape XML reserved characters
