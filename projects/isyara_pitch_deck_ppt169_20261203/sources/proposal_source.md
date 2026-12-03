Alamat Jl. Tebet Timur 1c No. 11, RT.11/RW.5, Tebet Tim., Kec. Tebet, Kota Jakarta Selatan, Daerah

Khusus Ibukota Jakarta-12820 No Telp. 021 22834755

1. IDENTITAS TIM

Nama Inovasi: Isyara

Asal Universitas/Komunitas:

Universitas Yarsi

Kelompok: 24

Mentor: Yopi Henderiansah

Anggota Kelompok:

1.  Muhammad Rizal Anditama Nugraha

2.  Muhamad Ainnul Yaqien

3.  Debian Ambri Leslia

2. TOPIK INOVASI

Tema prioritas UNDP: Disability Inclusion (Inklusi Disabilitas)

Tema ini mencakup teknologi bantu berbasis AI, alat aksesibilitas, dan desain inklusif yang memberdayakan penyandang disabilitas. Isyara dikembangkan sebagai alat bantu komunikasi dua arah, pendamping kewaspadaan suara sekitar, serta media pembelajaran Bahasa Isyarat Indonesia (BISINDO) bagi Teman Tuli, pengguna kurang dengar konduktif, dan masyarakat dengar.

SDGs yang didukung:

•  SDG 10 (Reduced Inequalities): mengurangi kesenjangan akses komunikasi, keselamatan ruang publik, dan partisipasi sosial bagi Teman Tuli sesuai prinsip Leave No One Behind (LNOB).

•  SDG 4 (Quality Education): menyediakan pembelajaran BISINDO dinamis yang interaktif, adaptif terhadap dialek lokal, dan terukur.

•  SDG 11 (Sustainable Cities & Communities): mendukung aksesibilitas komunikasi di kampus, sekolah inklusif, transportasi publik, dan loket layanan perkotaan.

Lokasi sasaran: DKI Jakarta dan Jawa Barat, dengan fokus pada ekosistem kampus, sekolah inklusif, transportasi umum, dan loket layanan publik di kawasan Jabodetabek–Bandung, serta komunitas Tuli lokal seperti di sekitar BPKK Bekasi dan SLB.

3. MASALAH YANG INGIN DISELESAIKAN

3.1 Akar Masalah: Kesenjangan Komunikasi dan Keselamatan di Ruang Publik

Menurut data Badan Pusat Statistik (Long Form Sensus Penduduk 2020) dan pemutakhiran data sosial nasional, lebih dari 17,8 juta penduduk Indonesia hidup dengan disabilitas, sekitar sepertiganya belum menamatkan pendidikan dasar, dan DKI Jakarta mencatat persentase penduduk disabilitas berstatus komuter tertinggi secara nasional (2,64%). Sementara itu, Jawa Barat menampung konsentrasi besar penyandang disabilitas sensorik rungu dan wicara di wilayah padat seperti Bogor, Bandung, dan Bekasi.

Walaupun hak aksesibilitas telah dijamin dalam Undang-Undang Nomor 8 Tahun 2016 tentang Penyandang Disabilitas, interaksi harian Teman Tuli dan pengguna kurang dengar di kampus, sekolah inklusif, maupun loket layanan publik masih terhambat karena mayoritas masyarakat dengar belum menguasai bahasa isyarat dan ketersediaan Juru Bahasa Isyarat (JBI) terbatas. Dalam sesi diskusi maupun pembelajaran, ketiadaan JBI membuat Teman Tuli kerap terbatas pada komunikasi tulis yang lambat. Di luar ruang kelas, Teman Tuli yang bermobilitas di perkotaan juga menghadapi risiko keselamatan karena tidak dapat langsung mendengar klakson kendaraan, sirine ambulans, atau alarm darurat.

3.2 Keterbatasan Solusi Pembelajaran dan Alat Bantu yang Ada

•  Kelas bahasa isyarat tatap muka jumlahnya terbatas dan berbiaya, sementara aplikasi belajar yang ada umumnya bersifat pasif (hanya menampilkan video atau avatar peragaan kata tanpa mengevaluasi gerakan tangan pengguna di kamera).

•  Banyak aplikasi pengenalan isyarat hanya berfokus pada abjad statis (A–Z), padahal bahasa sehari-hari komunitas Tuli Indonesia adalah BISINDO yang bersifat dinamis serta memadukan gerakan tangan, posisi tubuh, dan ekspresi wajah (non-manual markers).

•  Penerjemah otomatis yang mengabaikan tata bahasa BISINDO menghasilkan kalimat kaku kata per kata, dan model statis tidak mengenali variasi dialek BISINDO antardaerah (misalnya Jakarta, Bekasi, dan Bandung) maupun isyarat nama pribadi.

•  Alat bantu dengar konduksi tulang medis berbiaya tinggi bagi kelompok rentan, sedangkan fitur haptik komersial seperti Apple Music Haptics hanya berjalan di ekosistem tertutup iPhone seri tertentu dan tidak memproses suara lingkungan hidup pada ponsel Android.

3.3 Pihak yang Paling Terdampak

•  Teman Tuli dan pengguna kurang dengar di DKI Jakarta dan Jawa Barat (pelajar, mahasiswa inklusif, pekerja komuter, dan anggota komunitas Tuli lokal) yang membutuhkan alat bantu komunikasi dua arah serta kewaspadaan suara sekitar yang terjangkau.

•  Ekosistem sekitar, meliputi mahasiswa, dosen, guru SLB, keluarga, serta petugas loket kampus, rumah sakit, dan transportasi publik yang memerlukan sarana belajar BISINDO interaktif dan alat komunikasi tatap muka.

4. IDE DAN SOLUSI INOVASI

4.1 Gambaran Solusi Isyara

Isyara adalah aplikasi mobile lintas platform (Flutter) yang menjalankan seluruh model AI secara lokal di perangkat (on-device). Isyara berfokus secara mendalam pada ekosistem Teman Tuli, pengguna kurang dengar konduktif, dan masyarakat dengar melalui empat modul terpadu dalam satu aplikasi MVP:

1.  Mode Belajar Gamified, AR Trajectory Overlay, dan AI Roleplay: Kurikulum bertahap ala Duolingo (unit tema, poin XP, dan streak harian) untuk 15–25 kosakata serta frasa dinamis BISINDO sehari-hari. Di atas tampilan kamera, AR Trajectory Ribbon Overlay menggambar jalur panah lintasan dan titik target posisi tangan agar pemula mudah mengikuti alur gerak dinamis sambil menerima koreksi sudut tangan secara langsung (AI Corrective Coach). Setiap akhir unit dilengkapi simulasi AI Roleplay situasi nyata di Jakarta dan Jawa Barat, seperti transaksi di loket kampus, apotek/puskesmas, dan stasiun transportasi umum.

2.  Jembatan Komunikasi Dua Arah dengan Non-Manual Markers (NMM) dan Gloss Rewriter: Mendukung penerjemahan Sign-to-Text/Speech dan Text-to-Sign. Sistem membaca ekspresi wajah serta gerak kepala (alis terangkat dan condong kepala untuk kalimat tanya, serta gelengan kepala untuk negasi) agar konteks kalimat terbaca utuh. Pada lapisan bahasa, Two-Way BISINDO Gloss–Natural Indonesian Rewriter menyusun ulang deretan kata isyarat berpola Topic-Comment menjadi kalimat Bahasa Indonesia yang wajar saat Sign-to-Text, dan menyederhanakan imbuhan serta kata sambung dari kalimat lawan bicara menjadi urutan kartu BISINDO alami saat Text-to-Sign.

3.  Mode Meja Bicara (Split-Screen 180°) dan Kamus Dialek Pribadi (Few-Shot): Untuk percakapan tatap muka di loket tanpa saling mengoper ponsel, satu ketukan membagi layar berlawanan arah 180 derajat: sisi atas menghadap petugas (teks terjemahan isyarat dan mikrofon), sedangkan sisi bawah menghadap Teman Tuli (live caption, kamera BISINDO, dan balasan cepat), disertai tombol Hapus Sesi untuk membersihkan riwayat obrolan setelah transaksi. Selain itu, Kamus Dialek Pribadi memungkinkan pengguna atau komunitas Tuli merekam dialek lokal (Jakarta, Bekasi, Bandung) maupun isyarat nama pribadi cukup dalam 1–3 kali rekaman agar langsung dikenali di perangkat.

4.  FeelSound (Radar Suara Sekitar, Musik Taktil, dan Mode Kurang Dengar Konduktif): Modul pengganti sensorik pendengaran yang dapat berjalan murni di ponsel maupun dipasangkan dengan headset konduksi tulang (headset pelari). Murni di ponsel, radar suara offline mendeteksi klakson, sirine, alarm, bel pintu, dan panggilan untuk memicu kilatan layar kontras tinggi serta pola getaran berbeda per sumber suara; sementara Mode Musik Taktil menerjemahkan frekuensi bass (20–250 Hz) menjadi ketukan ritmis di motor getar ponsel disertai visualisasi spektrum layar. Bagi pengguna kurang dengar tipe konduktif yang memakai headset konduksi tulang atau earpiece ponsel, tersedia equalizer adaptif yang mengangkat rentang vokal 1.000–3.000 Hz guna mengompensasi redaman alami tulang tengkorak. Fitur audio ini merupakan alat bantu komunikasi non-medis, bukan pengganti alat bantu dengar klinis atau diagnosis audiolog, dan tidak memulihkan pendengaran pada tuli sensorineural berat.

4.2 Arsitektur dan Cara Kerja AI

Seluruh komputasi AI pada Isyara dijalankan di perangkat pengguna (on-device) melalui lima komponen utama:

•  Ekstraksi Rangka Tangan, Pose, dan Wajah (MediaPipe Hands + Pose + Face Landmarker): Kamera mengekstrak koordinat sendi tangan, posisi relatif tubuh terhadap bahu, sudut kepala (pitch, yaw, roll), serta blendshapes wajah tanpa menyimpan gambar latar belakang. Pada penanda alis dan ekspresi wajah, sistem menerapkan temporal smoothing dan confidence gating berbasis visibilitas titik untuk meredam getaran pelacakan.

•  Klasifikasi Gerakan Dinamis (Bi-LSTM/GRU via TFLite) dan Panduan AR Trajectory: Urutan 30 frame koordinat yang telah dinormalisasi terhadap pergelangan tangan dan lebar bahu diklasifikasikan oleh model sekuensial berbasis dataset kata dinamis BISINDO (WL-BISINDO / BISINDO-12), sekaligus menghitung deviasi sudut untuk menampilkan umpan balik korektif serta lintasan AR Trajectory di layar.

•  Pengenalan Dialek Kustom (Few-Shot FastDTW): Gerakan baru pada Kamus Dialek Pribadi dicocokkan langsung di perangkat menggunakan Fast Dynamic Time Warping dengan pemicu kecepatan gerak tangan, sehingga 1–3 sampel rekaman dapat dikenali secara real-time tanpa melatih ulang jaringan saraf di server.

•  Penata Bahasa Dua Arah (Two-Stage Cascaded Linguistic Engine): Setelah jeda antarisyarat (~0,8 detik), modul pemetaan pola sintaksis dan pengisian slot menyusun urutan gloss BISINDO menjadi kalimat Bahasa Indonesia alami dalam waktu di bawah 5 milidetik sebelum ditampilkan atau dibacakan oleh mesin Text-to-Speech (TTS) lokal.

•  Klasifikasi Suara Lingkungan dan Pemrosesan Haptik (YAMNet TFLite + Sub-Bass FFT): Model pralatih yamnet.tflite (521 kelas AudioSet) memproses cuplikan audio 16 kHz mono di RAM untuk membedakan suara bahaya, panggilan, dan musik secara offline. Pada Mode Musik Taktil, Fast Fourier Transform (FFT) mengisolasi energi sub-bass (20–250 Hz) dengan pembatasan interval (~60 ms) ke VibrationEffect Android yang menyesuaikan motor getar LRA (kontrol amplitudo 0–255) maupun fallback pola durasi pada perangkat ERM.

Ringkasan Alur Pemrosesan AI On-Device Isyara:

| Kamera HP | MediaPipe: tangan, pose, & wajah (NMM) | 30 frame koordinat + FastDTW | Bi-LSTM/GRU (TFLite) + Gloss Rewriter | AR Trajectory, skor koreksi, teks & TTS |

|---|---|---|---|---|

| Mikrofon / Audio HP | Cuplikan 16 kHz mono di RAM | YAMNet (521 kelas) & Sub-Bass FFT | Pemilah bahaya, musik, & EQ 1–3 kHz | Flash layar, getar LRA/ERM, & headset tulang |

4.3 Keunggulan Dibanding Solusi Lain

•  Evaluasi gerak aktif dan panduan AR di kamera: Pengguna langsung mempraktikkan gerakan dengan panduan lintasan AR Trajectory dan koreksi posisi tangan dari AI, berbeda dengan kamus video atau avatar pasif seperti HearMe.

•  Pengenalan BISINDO dinamis, ekspresi wajah NMM, dan tata bahasa gloss: Tidak berhenti pada abjad statis A–Z, Isyara membaca gerakan kata dinamis, penanda tanya/negasi pada wajah, serta merapikan struktur kalimat dua arah.

•  Adaptif terhadap dialek lokal lewat Few-Shot FastDTW: Pengguna atau komunitas Tuli dapat menambah kosakata daerah maupun isyarat nama pribadi dalam 1–3 rekaman singkat tanpa server.

•  Gabungan komunikasi tatap muka dan kewaspadaan suara dalam satu paket: Memadukan Mode Meja Bicara 180 derajat dengan FeelSound (radar suara bahaya, musik taktil murni dari ponsel, serta dukungan equalizer vokal untuk headset konduksi tulang).

•  Berjalan sepenuhnya luring (offline-first): Seluruh model AI tertanam di ponsel sehingga responsif, bebas biaya langganan API server, dan tetap berfungsi di area dengan sinyal terbatas.

5. DAMPAK DAN INKLUSIVITAS

5.1 Penerima Manfaat (Beneficiaries)

Isyara ditujukan bagi ekosistem komunikasi inklusif di wilayah DKI Jakarta dan Jawa Barat:

•  Penerima Manfaat Utama (Primer): Teman Tuli dan pengguna kurang dengar konduktif di kalangan pelajar, mahasiswa, pekerja komuter, dan komunitas Tuli lokal (seperti di sekitar BPKK Bekasi dan SLB) yang membutuhkan alat bantu komunikasi dua arah serta kewaspadaan suara lingkungan.

•  Penerima Manfaat Pendukung (Sekunder): Masyarakat dengar yang berinteraksi langsung dengan Teman Tuli, mencakup mahasiswa, dosen, guru SLB, keluarga, serta petugas loket layanan publik di kampus, rumah sakit, dan transportasi perkotaan.

5.2 Dampak yang Ingin Dicapai

•  Jangka Pendek: Memperlancar komunikasi tatap muka di loket kampus, fasilitas kesehatan, dan ruang publik tanpa bergantung sepenuhnya pada ketersediaan JBI atau catatan tulis; meningkatkan kewaspadaan terhadap bahaya lalu lintas dan alarm melalui getaran; serta memudahkan masyarakat dengar mempelajari kosakata dinamis BISINDO.

•  Jangka Panjang: Mendorong terbentuknya lingkungan kampus, transportasi, dan layanan publik yang inklusif di DKI Jakarta dan Jawa Barat, mengurangi isolasi sosial serta risiko keselamatan Teman Tuli, dan memperkaya dokumentasi variasi dialek BISINDO lokal.

5.3 Aksesibilitas bagi Penyandang Disabilitas dan Kelompok Rentan

•  Antarmuka Visual-First dan Bebas Ketergantungan Audio: Seluruh navigasi, instruksi, dan umpan balik AI menggunakan kombinasi ikon, label teks jelas, kontras warna tinggi, mode kontras tinggi, tombol sentuh minimal 48 dp, kilatan layar, serta getaran haptik. Status hasil latihan selalu memadukan ikon dan teks (bukan warna saja) agar ramah bagi pengguna buta warna, dilengkapi kontrol kecepatan video peragaan (0,5x, 0,75x, dan 1,0x).

•  Toleransi Kecepatan Gerak (Adaptive Pace): Pengguna dapat mengaktifkan jendela waktu deteksi yang lebih longgar agar variasi kecepatan motorik tangan tetap terbaca akurat oleh AI.

•  Keterjangkauan Perangkat dan Mode Offline-First: Seluruh fitur berjalan lokal di ponsel Android kelas menengah ke bawah tanpa kuota internet besar, sehingga terjangkau bagi pengguna berpenghasilan rendah maupun di wilayah pinggiran. Modul FeelSound juga dapat dipakai langsung lewat ponsel atau dikombinasikan dengan headset konduksi tulang olahraga yang jauh lebih terjangkau daripada perangkat medis, dengan batasan non-medis yang dinyatakan secara transparan di dalam aplikasi.

5.4 Keamanan, Privasi Pengguna, dan Mitigasi Bias (Responsible AI)

•  Pemrosesan Lokal Tanpa Penyimpanan Data Mentah (Zero-Raw-Data Storage): Seluruh frame kamera dan cuplikan audio mikrofon diproses sementara di RAM perangkat oleh MediaPipe, TFLite, dan YAMNet lalu langsung dibuang. Tidak ada video wajah, foto ruangan, maupun rekaman percakapan yang disimpan ke memori permanen atau dikirim ke server.

•  Ekstraksi Koordinat Anonim dan Penghapusan Sesi Sekali Tekan: Sistem hanya mengolah koordinat vektor sendi tangan, pose, dan wajah secara anonim. Pada Mode Meja Bicara, tombol Hapus Sesi langsung membersihkan seluruh riwayat obrolan di layar setelah percakapan selesai di loket atau klinik.

•  Mitigasi Bias Algoritma dan Keterlibatan Komunitas: Model gerakan dinamis dilatih dengan augmentasi pencerminan (mirroring) agar adil bagi pengguna tangan kanan maupun kidal, normalisasi jarak kamera terhadap lebar bahu, serta variasi pencahayaan dan sudut pandang. Penyesuaian tata bahasa dan verifikasi kosakata melibatkan rujukan BISINDO komunitas Tuli lokal agar sistem tidak memaksakan struktur bahasa yang keliru.

6. RENCANA PENGEMBANGAN

6.1 Bentuk Awal Inovasi (Minimum Viable Product / MVP)

Bentuk awal inovasi untuk Innovation Pitch Day (12–13 Desember 2026) adalah aplikasi mobile lintas platform berbasis Flutter yang seluruh komponen AI-nya berjalan luring di perangkat dan mencakup empat modul inti secara utuh:

•  Mode Belajar Gamified, AR Trajectory Overlay, dan AI Roleplay: Pembelajaran 15–25 kosakata dan frasa dinamis BISINDO esensial (salam, perkenalan, kampus, transportasi, dan layanan publik) lengkap dengan poin XP, streak, lintasan AR Trajectory di kamera, AI Corrective Coach, serta simulasi percakapan dua hingga tiga gerakan beruntun.

•  Jembatan Komunikasi Dua Arah, NMM, dan Gloss Rewriter: Penerjemahan Sign-to-Text/Speech dan Text-to-Sign yang mendeteksi penanda tanya dan negasi pada wajah/kepala (NMM) serta merapikan susunan kata gloss BISINDO menjadi kalimat Bahasa Indonesia alami (dan sebaliknya).

•  Mode Meja Bicara dan Kamus Dialek Pribadi: Antarmuka layar terbagi 180 derajat untuk percakapan tatap muka dengan tombol Hapus Sesi, serta fitur rekam gerakan 1–3 kali berbasis FastDTW untuk menyimpan dialek daerah maupun isyarat nama pribadi.

•  FeelSound (Murni HP dan Dukungan Headset Konduksi Tulang): Radar suara sekitar berbasis yamnet.tflite (klakson, sirine, alarm, bel/ketukan), Mode Musik Taktil berbasis FFT sub-bass (20–250 Hz) dengan adaptasi motor getar LRA/ERM, serta equalizer vokal 1.000–3.000 Hz non-medis untuk headset konduksi tulang olahraga atau earpiece bagi pengguna tuli konduktif.

6.2 Peta Jalan Pengembangan Pasca-MVP (Roadmap ke Depan)

•  Fase 1 – Uji Ketergunaan Lapangan dan Kalibrasi Komunitas (Bulan 1–2 pasca-program): Melakukan uji coba langsung bersama Teman Tuli, pengguna kurang dengar konduktif, dan tenaga pendidik di komunitas lokal (termasuk sekitar BPKK Bekasi dan SLB di Jabodetabek–Bandung) untuk mengukur kecepatan transaksi komunikasi di loket simulasi, memvalidasi kesetaraan akurasi tangan kanan/kidal di beragam pencahayaan, dan menyempurnakan kestabilan deteksi ekspresi wajah.

•  Fase 2 – Ekspansi Kosakata, Micro-Seq2Seq, dan Kurasi Dialek Terbuka (Bulan 3–4): Memperluas perbendaharaan BISINDO dari 25 menjadi lebih dari 100 kata dan frasa (konteks medis dasar, perkuliahan, administrasi publik, dan kesiapsiagaan darurat), meningkatkan Gloss Rewriter ke model Micro-Seq2Seq terkuantisasi untuk kalimat majemuk, serta menambahkan mekanisme ekspor koordinat skeleton anonim (tanpa video wajah) agar instruktur komunitas Tuli dapat memverifikasi dialek daerah sebelum masuk ke kamus bersama.

•  Fase 3 – Adopsi Kampus, Layanan Publik, dan Keberlanjutan (Bulan 5–12): Menjalin program percontohan dengan unit layanan disabilitas perguruan tinggi di DKI Jakarta dan Jawa Barat, sekolah inklusif, serta instansi pelayanan publik untuk memanfaatkan Isyara sebagai media pelatihan BISINDO bagi staf layanan depan dan sarana bantu komunikasi di loket layanan.

7. KRITERIA PENILAIAN INNOVATION PITCH DAY

| Kriteria Evaluasi | Bobot | Fokus Penilaian Utama Juri |

|---|---|---|

| 1. Relevansi SDGs &  Masalah | 25% | Kejelasan rumusan masalah di lokasi target & kesesuaian dengan 4 Area Tematik UNDP. |

| 2. Arsitektur Solusi AI | 25% | Kualitas integrasi teknologi AI, keaslian ide, serta keunggulan solusi yang diusulkan. |

| 3. Responsible AI & Etika | 20% | Perlindungan privasi data, keamanan digital, serta mitigasi bias algoritma. |

| 4. Aksesibilitas & Inklusi  LNOB | 15% | Fitur khusus ramah penyandang disabilitas (PWD) dan keberpihakan pada kelompok rentan. |

| 5. Dampak &  Keberlanjutan | 15% | Kelayakan prototipe MVP, potensi penyaluran magang, dan rencana pengembangan. |