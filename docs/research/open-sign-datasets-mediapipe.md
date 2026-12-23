# Open ASL and ASEAN Sign System Datasets Compatible with MediaPipe `[1, 30, 144]`

**Issue:** [`RizalAnditama/Isyara#3`](https://github.com/RizalAnditama/Isyara/issues/3)  
**Scope:** Primary-source audit of open `ASL` and ASEAN `Sign System` datasets (`BISINDO`, `BIM`, `FSL`, `TSL`, `SgSL`, `VSL`), license constraints for offline-first mobile distribution, vocabulary overlap with Isyara's 20 core signs, compatibility with Isyara's `[1, 30, 144]` MediaPipe Hands + Pose representation, and architecture recommendations for `ml_pipeline` and `SignRecognitionService`.

---

## 1. Isyara Baseline: `[1, 30, 144]` Feature Contract & 20 Core Glosses

### 1.1 Feature Representation (`[1, 30, 144]`)

Inspected directly in [`IsyaraVisionBridge.kt`](../../isyara_app/android/app/src/main/kotlin/id/ai4sdgs/isyara/isyara_app/IsyaraVisionBridge.kt#L207-L330), [`FastDtwEngine`](../../isyara_app/lib/services/fast_dtw_engine.dart#L27-L56), [`SignRecognitionService._normalize144`](../../isyara_app/lib/services/sign_recognition_service.dart#L1737-L1771), and [`prepare_wl_bisindo.py`](../../ml_pipeline/prepare_wl_bisindo.py#L72-L81):

| Slice | Dimensions | Source Landmarks | Normalization |
| :--- | :--- | :--- | :--- |
| `0..62` | `21 × 3` (63) | Canonical **Right Hand** (`x, y, z`) from MediaPipe HandLandmarker | Centered at wrist (`lm[0]`), divided by `max(1e-4, \|\|lm[9] - lm[0]\|\|)` (wrist-to-middle-MCP). Zero-filled if hand absent. |
| `63..125` | `21 × 3` (63) | Canonical **Left Hand** (`x, y, z`) from MediaPipe HandLandmarker | Same per-hand wrist-centered + middle-MCP scaling. Zero-filled if hand absent. |
| `126..143` | `6 × 3` (18) | **Upper Pose** (`x, y, z`) from MediaPipe PoseLandmarker indices `[11, 12, 13, 14, 15, 16]` (`left_shoulder`, `right_shoulder`, `left_elbow`, `right_elbow`, `left_wrist`, `right_wrist`) | Centered at midpoint of shoulders `(lm[11] + lm[12]) / 2`, divided by `max(0.08, \|\|lm[11] - lm[12]\|\|)`. |

**Important pipeline details observed in code:**
- **Sequence length:** Fixed `30` frames via uniform index resampling (`_resampleTo30`), exported as fixed `batch_shape=(1, 30, 144)` pure `TFLITE_BUILTINS` in [`train_bisindo_model.py`](../../ml_pipeline/train_bisindo_model.py#L79-L86) (Conv1D `k=3,5` + Residual Bi-GRU).
- **Pose availability nuance:** In `IsyaraVisionBridge.kt`, Pose inference runs only when `needPose == true` (i.e., when `_targetWord != null` in practice/roleplay modes) and is staggered every 12 frames (`curFrame % 12 == 2`), holding `lastPose18` between updates. When `needPose == false` (e.g., open recognition without a target word), `features[126..143]` remain zeros. Training data augmentation should therefore include pose-dropout (`126..143 = 0`) so models do not fail when pose is disabled.
- **Current `ml_pipeline` gap:** `prepare_wl_bisindo.py` currently synthesizes 5,200 forward-kinematic sequences (`260` per class × 20 classes); its `--videos-dir` flag prints an info message without reading external video files yet.

### 1.2 Isyara's 20 Core Curriculum Glosses

Verified in [`bisindo_curriculum.dart`](../../isyara_app/lib/data/bisindo_curriculum.dart#L8-L390) and [`prepare_wl_bisindo.py`](../../ml_pipeline/prepare_wl_bisindo.py#L16-L37):

| Unit | BISINDO Gloss | English Concept | Hands (`bisindo_curriculum.dart`) | NMM Marker |
| :--- | :--- | :--- | :--- | :--- |
| Unit 1: Sapaan Dasar | `HALO` | hello | 1 | Neutral |
| Unit 1: Sapaan Dasar | `TERIMA KASIH` | thank you | 1 | Neutral |
| Unit 1: Sapaan Dasar | `MAAF` | sorry | 1 | Neutral |
| Unit 1: Sapaan Dasar | `PERMISI` | excuse me | 1 | Neutral |
| Unit 1: Sapaan Dasar | `TOLONG` | help | 2 | Neutral |
| Unit 1: Sapaan Dasar | `PAGI` | morning | 2 | Neutral |
| Unit 2: Keluarga & Identitas | `SAYA` | I / me | 1 | Neutral |
| Unit 2: Keluarga & Identitas | `TEMAN` | friend | 2 | Neutral |
| Unit 2: Keluarga & Identitas | `KELUARGA` | family | 2 | Neutral |
| Unit 2: Keluarga & Identitas | `IBU` | mother | 1 | Neutral |
| Unit 2: Keluarga & Identitas | `AYAH` | father | 1 | Neutral |
| Unit 2: Keluarga & Identitas | `NAMA` | name | 2 | Neutral |
| Unit 2: Keluarga & Identitas | `BELAJAR` | learn | 2 | Neutral |
| Unit 3: Kampus & Layanan Publik | `APA` | what | 2 | Question |
| Unit 3: Kampus & Layanan Publik | `DIMANA` | where | 1 | Question |
| Unit 3: Kampus & Layanan Publik | `KAPAN` | when | 2 | Question |
| Unit 3: Kampus & Layanan Publik | `SIAPA` | who | 1 | Question |
| Unit 3: Kampus & Layanan Publik | `CARI` | search | 1 | Neutral |
| Unit 3: Kampus & Layanan Publik | `BERANGKAT` | go / leave / depart | 1 | Neutral |
| Unit 3: Kampus & Layanan Publik | `DATANG` | come | 1 | Neutral |

---

## 2. Open `ASL` Datasets

### 2.1 Comparison Matrix

| Dataset | Primary Source | Modality & Format | Scale & Classes | License | Commercial / App Distribution | `[30, 144]` Compatibility |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **GISLR (`asl-signs`) / PopSign ASL v1.0** | [Kaggle `asl-signs`](https://www.kaggle.com/c/asl-signs), [PopSign ASL v1.0 (Georgia Tech / NeurIPS 2023)](https://neurips.cc/virtual/2023/poster/73556) | **MediaPipe Holistic Parquet** (`face`, `pose`, `left_hand`, `right_hand` `x,y,z`) | **250 signs**; **94,477** clips in Kaggle train split (21 Deaf signers); 200k+ in full PopSign corpus | **CC BY 4.0** | **Permitted** with attribution (strongest open option) | **Native / Direct**: slice `right_hand` (21×3), `left_hand` (21×3), `pose[11..16]` (6×3) and apply Isyara normalization + 30-frame resampling |
| **WLASL** | [`dxli94/WLASL`](https://github.com/dxli94/WLASL) (WACV 2020) | RGB video URLs (`WLASL_v0.3.json`) + `Pose-TGCN` scripts | **2,000 glosses** (`100/300/1000/2000` subsets); ~12k–21k clips, >100 signers | **C-UDA v1.0** (`dxli94/WLASL` specifies academic/computational use only, no commercial usage) | **Risky / Restricted**: C-UDA exempts trained model weights ("Results"), *but* WLASL authors restrict to non-commercial academic use | **Requires extraction**: decode remaining live URLs with MediaPipe Hands + Pose; third-party Kaggle/HF landmark mirrors inherit upstream restrictions |
| **MS-ASL** | [Microsoft Research MS-ASL](https://www.microsoft.com/en-us/research/project/ms-asl/) | YouTube URLs + timestamps/bboxes (`MSASL_*.json`) | **1,000 glosses** (`100/200/500/1000`); >25,000 clips, >200 signers | **C-UDA v1.0** ([`microsoft/Computational-Use-of-Data-Agreement`](https://github.com/microsoft/Computational-Use-of-Data-Agreement)) | **Nuanced**: C-UDA prohibits raw video redistribution and limits use to computational analysis; imposes no restrictions on trained "Results" (weights) with ≤ *de minimis* data. Severe YouTube link rot | **Requires extraction**: `yt-dlp` + bbox crop + MediaPipe Hands/Pose; incomplete due to deleted YouTube videos |
| **ASL Citizen** | [`microsoft/ASL-citizen-code`](https://github.com/microsoft/ASL-citizen-code) | Direct RGB `.mp4` downloads (Microsoft Download Center) | **2,731 signs** (ASL-LEX); ~83,399–84,000 clips, 52 Deaf/HoH signers | **Microsoft Research License Terms** (code is MIT) | **Blocked**: strictly non-commercial, non-revenue-generating research only (unless separately licensed via `ASL_Citizen@microsoft.com`) | **Requires extraction**: clean direct videos → MediaPipe Hands/Pose → `[30, 144]`, suitable only for non-commercial benchmarks |
| **How2Sign** | [How2Sign Project](https://how2sign.github.io/) | Continuous RGB + Panoptic 3D + OpenPose; HF MediaPipe derivatives | ~80h continuous instructional ASL | **CC BY-NC 4.0** | **Blocked** for commercial product (all derived MediaPipe/OpenPose packages inherit CC BY-NC 4.0) | **Requires segmentation + extraction**: continuous sentences, not isolated glosses |
| **OpenASL** | [`chevalierNoir/OpenASL`](https://github.com/chevalierNoir/OpenASL) (EMNLP) | Continuous YouTube news/community ASL + bboxes | ~288h continuous ASL, >200 signers | **CC BY-NC-ND 4.0** | **Blocked** for commercial use & derivative distribution | **Requires segmentation + extraction** |
| **SignAvatars / SignLLM (Prompt2Sign)** | [SignAvatars GitHub](https://github.com/ZhengdiYu/SignAvatars) / [Prompt2Sign](https://signllm.github.io/) | SMPL-X / MANO / MediaPipe-style pose annotations | Multi-source ASL pose benchmarks | **Non-Commercial Research** / **CC BY-NC 4.0** | **Blocked** for commercial product | Pose schema requires retargeting to `[30, 144]` |

### 2.2 Detailed Notes on `ASL` Overlap with Isyara's 20 Core Concepts

1. **GISLR (`asl-signs`) / PopSign ASL v1.0 (Recommended Primary `ASL` Source):**
   - **Vocabulary coverage:** PopSign targets early-childhood and daily conversational ASL (MacArthur-Bates CDI vocabulary). Direct index lookups in [`sign_to_prediction_index_map.json`](https://huggingface.co/sign/kaggle-asl-signs-1st-place/raw/main/sign_to_prediction_index_map.json) and the PopSign/GISLR 250-sign specification confirm coverage of core concepts including `hello` (`113`), `thankyou` (`214`), `morning` (`147`), `dad` (`55`), `mom` (`145`), `where` (`237`), `who` (`239`), as well as `help`, `friend`, `family`, `sorry`, `learn`, `what`, `when`, `go`, `come`, and `name`. Concepts such as `excuse me`, `I/me`, and `search` should be verified programmatically against `sign_to_prediction_index_map.json` once downloaded (and supplemented if absent).
   - **Schema mapping to `[30, 144]`:** Each GISLR Parquet frame stores 543 MediaPipe Holistic landmarks (`face`: 468, `left_hand`: 21, `pose`: 33, `right_hand`: 21) with `(x, y, z)` coordinates. Note that MediaPipe Holistic outputs `NaN` when a hand is not detected in a frame—these must be converted to `0.0` before calling `normalize_hand_block`, matching Isyara's `energy < 1e-5` zero-gate.
   - **Why it fits Isyara best:** Same landmark generator family (**MediaPipe**), **CC BY 4.0** commercial compatibility, smartphone selfie camera framing (matching Isyara's front-camera mobile UX), and zero video-decoding bottleneck.

2. **WLASL & MS-ASL (Secondary / Academic Reference Only):**
   - **WLASL** covers almost all 20 concepts across `WLASL100`–`WLASL2000` (`hello`, `thank you`, `sorry`, `help`, `morning`, `friend`, `family`, `mother`, `father`, `name`, `learn`, `what`, `where`, `when`, `who`, `go`, `come`, etc.), and **MS-ASL** provides broad conversational coverage across 1,000 glosses.
   - **Practical drawbacks:** Both suffer from YouTube video link rot (missing clips when downloading from source URLs), require full video decoding + MediaPipe extraction, and carry C-UDA / academic-only constraints from the WLASL project site. Third-party Kaggle/HuggingFace MediaPipe landmark exports of WLASL inherit the upstream WLASL license regardless of wrapper script licenses.

3. **ASL Citizen (High Quality, Non-Commercial Only):**
   - With 2,731 ASL-LEX signs and ~84k clips from 52 Deaf signers via direct download, ASL Citizen is the cleanest raw-video ASL corpus, but **Microsoft Research License Terms** explicitly forbid commercial or revenue-generating deployment without separate licensing.

---

## 3. Open ASEAN `Sign System` Datasets & Dictionaries

Open machine-learning corpora across ASEAN `Sign System`s are far sparser and more fragmented than `ASL`, with important license splits between `CC BY 4.0` and `CC BY-NC 4.0` / controlled access:

| `Sign System` | Dataset / Resource | Primary Source | Scale & Vocabulary | License | `[30, 144]` Compatibility & Utility |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`BISINDO` (Indonesia)** | **WL-BISINDO** | [`AceKinnn/WL-BISINDO`](https://github.com/AceKinnn/WL-BISINDO) / [Kaggle](https://www.kaggle.com/datasets/graceoktavianikindy/wl-bisindo) | **32 word glosses**, 1,600 RGB `.mp4` videos, 5 signers (Banten `Dialect`) | **CC BY-NC 4.0** | **14/20 Isyara glosses** match (`TERIMA KASIH`, `MAAF`, `PAGI`, `SAYA`, `TEMAN`, `KELUARGA`, `BELAJAR`, `APA`, `DIMANA`, `KAPAN`, `SIAPA`, `CARI`, `BERANGKAT`, `DATANG`). Missing 6 (`HALO`, `PERMISI`, `TOLONG`, `IBU`, `AYAH`, `NAMA`). Usable for **academic evaluation / non-commercial validation**, not commercial `.tflite` training. |
| **`BISINDO` (Indonesia)** | **BISINDO Landmark Extraction for NMM** | [Mendeley Data `10.17632/yzhzkzbnmw`](https://data.mendeley.com/datasets/yzhzkzbnmw) (BINUS) | MediaPipe `.npy` landmark sequences at 30 FPS (motion + non-manual markers) | **CC BY 4.0** | **Commercially usable.** Check exact gloss manifest in Mendeley archive and map MediaPipe hand/pose indices to `[30, 144]`. |
| **`BISINDO` (Indonesia)** | **BISINDO Alphabets / Hand-Sign Detection** | [Kaggle (`achmadnoer`)](https://www.kaggle.com/datasets/achmadnoer/indonesian-sign-language-bisindo-alphabets), [`rhiosutoyo/...`](https://github.com/rhiosutoyo/Indonesian-Sign-Language-BISINDO-Hand-Sign-Detection-Dataset), [TUD-BISINDO](https://ijain.org/) | Static A–Z images (e.g., 12 images/letter × 3 backgrounds in `achmadnoer`) | Varies (verify per Kaggle/repo) | Static fingerspelling only; **not** dynamic `[30, 144]` word sequences. |
| **`BIM` (Malaysia)** | **BIM-SIGN Pose** | [Zenodo `10.5281/zenodo.21631884`](https://doi.org/10.5281/zenodo.21631884) / [`bim-sign.github.io`](https://bim-sign.github.io/) | **117 isolated glosses** (greetings, family, food, transport, question words, verbs), >15,200 clips, ~220 signers | **CC BY-NC 4.0** (raw videos `10.5281/zenodo.21635765` are restricted) | **Already MediaPipe Holistic**: ships `keypoints_258` (body + hands) and `landmarks_full_1662` (`33×4` pose + `468×3` face + `21×3×2` hands). Trivially sliceable to `[30, 144]`, but **non-commercial only**. |
| **`FSL` (Philippines)** | **FSL-105** | [Mendeley Data `10.17632/48y2y99mb9`](https://data.mendeley.com/datasets/48y2y99mb9) / [HF `SEACrowd/fsl_105`](https://huggingface.co/datasets/SEACrowd/fsl_105) | **105 isolated signs** across **10 categories** (Greetings incl. *hello, good morning, thank you, sorry*; Family incl. *father, mother*, etc.), **2,130 RGB clips**, adult Deaf signers | **CC BY 4.0** | **Best open ASEAN dataset for commercial transfer**: CC BY 4.0, conversational categories overlapping Isyara's Units 1–2, clean blue-background RGB clips easily extracted via MediaPipe to `[30, 144]`. |
| **`TSL` (Thailand)** | **TSL-51** | [HF `Namonpas/thai-sign-language-tsl51`](https://huggingface.co/datasets/Namonpas/thai-sign-language-tsl51) | **51 classes** (video + MediaPipe pose/hand landmarks) | **CC BY-NC-SA 4.0** | MediaPipe landmarks available, but **NC-SA** blocks commercial bundling. |
| **`TSL` (Thailand)** | **One-Stage-TFS** | [Mendeley Data `10.17632/rknd3wbz42.1`](https://data.mendeley.com/datasets/rknd3wbz42.1) | Thai fingerspelling consonants | **CC BY 4.0** | Static/fingerspelling scope only; does not cover word-level `TSL` glosses. |
| **`SgSL` (Singapore)** | **Kaggle SgSL / SgSL Sign Bank / GitHub** | [Kaggle SgSL](https://www.kaggle.com/datasets), [SgSL Sign Bank (SADeaf/NTU)](http://www.sgslsignbank.org.sg/), [`GloriaNeo/SgSL-Sign-Language-Recognition`](https://github.com/GloriaNeo/SgSL-Sign-Language-Recognition) | Kaggle: 6 MRT/landmarks (180 clips); GitHub: 26 alphabet signs; Sign Bank: public learning dictionary | Kaggle: **Unknown**; Sign Bank: **SADeaf IP/Copyright** | **No commercially usable word-level open ML corpus.** Requires SADeaf partnership or community-recorded `FastDTW` packs. |
| **`VSL` (Vietnam)** | **VSL400** | [Zenodo `10.5281/zenodo.17943573`](https://doi.org/10.5281/zenodo.17943573) | **400 isolated glosses**, **74,259 clips**, 28 signers, 3 RGB views | **Controlled Access (VSL400 DUA)** | High-quality multi-view corpus, but requires DUA approval and is not freely redistributable. |
| **`VSL` (Vietnam)** | **Kaggle VSL / GitHub MediaPipe VSL** | [`bao222cld/Sign-Language-Detection`](https://github.com/bao222cld/Sign-Language-Detection), [`photienanh/Vietnamese-Sign-Language-Recognition`](https://github.com/photienanh/Vietnamese-Sign-Language-Recognition), Kaggle VSL (QIPEDC/Cropped ~472 glosses) | Cropped video / MediaPipe holistic pipelines (`134`-dim upper-body+hands in `bao222cld`) | Mixed / MIT (code); check Kaggle data provenance | Code patterns (`Conv1D + BiLSTM`) align closely with Isyara, but QIPEDC-crawled video licensing is ambiguous for commercial use. |

---

## 4. Architecture Implications for `ml_pipeline` and `SignRecognitionService`

### 4.1 Transfer Learning / Shared ASL Backbone vs. Per-`Sign System` `.tflite` + `FastDTW` Packs

Evaluating the two architectures against real data and license constraints:

1. **Why a Shared `ASL` Spatiotemporal Backbone Works (Pre-training Only):**
   - Isyara's [`build_architecture`](../../ml_pipeline/train_bisindo_model.py#L20-L38) separates naturally into a **spatiotemporal encoder** (`Conv1D(k=3,5)` + `LayerNorm` + residual `Bi-GRU(64)` + `GRU(48)` → 48-dim sequence embedding) and a **`Dense(96)` + softmax classification head**.
   - Pre-training this `[1, 30, 144]` encoder on **Google `asl-signs` / PopSign ASL v1.0** (94,477 sequences, 250 signs, **CC BY 4.0**) teaches generalizable MediaPipe handshape kinematics, velocity arcs, handedness symmetry, and upper-body spatial anchoring without any video decoding or license risk.
   - Fine-tuning from that backbone requires far fewer samples per class for ASEAN `Sign System`s—especially valuable for `FSL` (which shares historical ASL lexical influence, via `FSL-105` **CC BY 4.0**) and small first-party `BISINDO` collections.

2. **Why Per-`Sign System` Lightweight `.tflite` Models Beat a Single Joint Classifier:**
   - **Linguistic separation:** Per [`GLOSSARY.md`](../../GLOSSARY.md), each `Sign System` (`BISINDO`, `ASL`, `FSL`, `BIM`, `TSL`, `SgSL`, `VSL`) defines distinct canonical handshapes, trajectories, and non-manual markers. Mixing glosses across `Sign System`s in one softmax head increases false positives on visually similar signs with different meanings.
   - **Mobile footprint & modularity:** Exporting per-`Sign System` `[1, 30, 144]` `.tflite` models (with `TFLITE_BUILTINS` dynamic-range quantization) keeps each asset compact and loadable on demand when a user switches `Sign System` in [`SignRecognitionService`](../../isyara_app/lib/services/sign_recognition_service.dart).

3. **Role of `FastDTW` Community & Regional `Dialect` Packs:**
   - For `Sign System`s lacking commercially usable open datasets (`SgSL`, `TSL`, `BIM`, `VSL`) and for missing core `BISINDO` signs or regional `Dialect` variations (Jakarta, Bekasi, Bandung, Banten), `FastDtwEngine` provides immediate **3-to-5-shot** recognition without cloud servers or model retraining.
   - **Schema gap to address:** `FastDtwEngine` currently matches `126`-dim hand-only vectors (`FastDtwEngine.normalizeHandVector126`), ignoring body location (`126..143`). Signs distinguished primarily by body anchor (e.g., `IBU` at chin vs. `AYAH` at forehead) benefit from either incorporating normalized upper-pose coordinates (`144`-dim) or face-anchor height into `FastDTW` scoring.

### 4.2 License Firewall & Actionable Recommendations

| Tier | Datasets | Permitted Use in Isyara |
| :--- | :--- | :--- |
| **Tier 1 — Production / Commercial Safe (`CC BY 4.0`)** | **GISLR (`asl-signs`) / PopSign ASL v1.0**, **FSL-105** (`10.17632/48y2y99mb9`), **BINUS BISINDO NMM** (`10.17632/yzhzkzbnmw`), first-party Deaf-community recordings | Train shipped `.tflite` backbone & `Sign System` models + redistribute derived assets with attribution. |
| **Tier 2 — Academic / Non-Commercial Evaluation Only (`CC BY-NC*` / `C-UDA` / `MS Research`)** | **WL-BISINDO**, **BIM-SIGN Pose**, **TSL-51**, **WLASL**, **MS-ASL**, **ASL Citizen**, **How2Sign**, **OpenASL** | Offline accuracy benchmarking, ablation studies, and non-commercial research prototypes only—**do not** mix into production `.tflite` weights unless explicit commercial clearance is obtained. |
| **Tier 3 — Restricted / Unknown** | **VSL400** (DUA), **SgSL Kaggle** (Unknown), **SgSL Sign Bank** (SADeaf IP) | Obtain explicit institutional DUA/partnership or replace with community-contributed `FastDTW` packs. |

**Concrete Next Steps for `ml_pipeline`:**
1. **Add `asl-signs` (`CC BY 4.0`) Parquet → `[30, 144]` loader** in `ml_pipeline/` to pre-train the `Conv1D + Residual Bi-GRU` backbone on real MediaPipe coordinates (with `pose` dropout augmentation to match `needPose=false` inference).
2. **Implement real MediaPipe extraction in `prepare_wl_bisindo.py`** using `mediapipe` Python Tasks (`hand_landmarker.task` + `pose_landmarker_lite.task` already downloaded by `ml_pipeline/download_models.py`), keeping synthetic kinematic data only for unit tests or missing-class bootstrapping.
3. **Bootstrap `FSL` (`FSL-105`, `CC BY 4.0`) and `ASL` (`asl-signs`, `CC BY 4.0`)** as the first two real-video-backed `Sign System` `.tflite` packs alongside `BISINDO` (paired with Deaf-community recording sprints for the 20 `BISINDO` core glosses under `CC BY 4.0` / Isyara contributor consent).
4. **Ship `FastDTW` seed packs** for `Dialect` variants and underserved ASEAN `Sign System`s (`BIM`, `TSL`, `SgSL`, `VSL`) while extending `FastDtwEngine` to support body-anchor cues (`144`-dim or face-anchor height).

---

## 5. Sources

- **Isyara Codebase:** `ml_pipeline/prepare_wl_bisindo.py`, `ml_pipeline/train_bisindo_model.py`, `ml_pipeline/download_models.py`, `isyara_app/lib/data/bisindo_curriculum.dart`, `isyara_app/lib/services/fast_dtw_engine.dart`, `isyara_app/lib/services/sign_recognition_service.dart`, `isyara_app/android/app/src/main/kotlin/id/ai4sdgs/isyara/isyara_app/IsyaraVisionBridge.kt`, `GLOSSARY.md`.
- **GISLR / PopSign ASL v1.0:** Kaggle Competition (`https://www.kaggle.com/c/asl-signs`), PopSign ASL v1.0 (NeurIPS 2023 Datasets & Benchmarks, `https://neurips.cc/virtual/2023/poster/73556`), label map (`https://huggingface.co/sign/kaggle-asl-signs-1st-place/raw/main/sign_to_prediction_index_map.json`).
- **WLASL:** Official GitHub (`https://github.com/dxli94/WLASL`), WACV 2020 paper (`https://openaccess.thecvf.com/content_WACV_2020/html/Li_Word-level_Deep_Sign_Language_Recognition_from_Video_A_New_Large-scale_WACV_2020_paper.html`).
- **MS-ASL & C-UDA:** Microsoft Research MS-ASL (`https://www.microsoft.com/en-us/research/project/ms-asl/`), C-UDA v1.0 (`https://github.com/microsoft/Computational-Use-of-Data-Agreement`).
- **ASL Citizen:** Official GitHub (`https://github.com/microsoft/ASL-citizen-code`), Microsoft Research Project (`https://www.microsoft.com/en-us/research/project/asl-citizen/`).
- **How2Sign & OpenASL:** How2Sign (`https://how2sign.github.io/`), OpenASL (`https://github.com/chevalierNoir/OpenASL`).
- **BISINDO:** WL-BISINDO (`https://github.com/AceKinnn/WL-BISINDO`, `https://www.kaggle.com/datasets/graceoktavianikindy/wl-bisindo`), BISINDO Landmark Extraction for NMM (Mendeley Data `https://data.mendeley.com/datasets/yzhzkzbnmw`, DOI `10.17632/yzhzkzbnmw`), BISINDO Alphabets (`https://www.kaggle.com/datasets/achmadnoer/indonesian-sign-language-bisindo-alphabets`), BISINDO Hand-Sign Detection (`https://github.com/rhiosutoyo/Indonesian-Sign-Language-BISINDO-Hand-Sign-Detection-Dataset`).
- **BIM:** BIM-SIGN Pose (Zenodo `https://doi.org/10.5281/zenodo.21631884`), BIM-SIGN Videos (Zenodo `https://doi.org/10.5281/zenodo.21635765`), Project Page (`https://bim-sign.github.io/`).
- **FSL:** FSL-105 (Mendeley Data `https://data.mendeley.com/datasets/48y2y99mb9`, DOI `10.17632/48y2y99mb9`; HuggingFace `https://huggingface.co/datasets/SEACrowd/fsl_105`).
- **TSL:** TSL-51 (`https://huggingface.co/datasets/Namonpas/thai-sign-language-tsl51`), One-Stage-TFS (Mendeley Data DOI `10.17632/rknd3wbz42.1`).
- **SgSL:** SgSL Sign Bank (`http://www.sgslsignbank.org.sg/`), SADeaf (`https://sadeaf.org.sg/`), `GloriaNeo/SgSL-Sign-Language-Recognition` (`https://github.com/GloriaNeo/SgSL-Sign-Language-Recognition`).
- **VSL:** VSL400 (Zenodo `https://doi.org/10.5281/zenodo.17943573`, metadata `https://doi.org/10.5281/zenodo.21366957`), `bao222cld/Sign-Language-Detection` (`https://github.com/bao222cld/Sign-Language-Detection`), `photienanh/Vietnamese-Sign-Language-Recognition` (`https://github.com/photienanh/Vietnamese-Sign-Language-Recognition`).
