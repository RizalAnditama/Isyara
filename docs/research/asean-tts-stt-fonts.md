# Android Offline TTS/STT and Font Coverage for ASEAN App Locales

**Issue:** [`#4`](https://github.com/RizalAnditama/Isyara/issues/4) (`wayfinder:research`, blocks [`#7`](https://github.com/RizalAnditama/Isyara/issues/7))  
**Scope:** Target `App Locale`s across ASEAN + English: `id-ID`, `en-US` / `en-SG`, `ms-MY`, `fil-PH`, `th-TH`, `vi-VN`, `km-KH`, `my-MM`.

---

## Executive Summary

1. **TTS (`flutter_tts` / Android `TextToSpeech`):** Google's official TalkBack / Google Text-to-Speech language matrix supports `id-ID`, `en-US`, `ms-MY`, `fil-PH`, `th-TH`, `vi-VN`, and `km-KH`, while **`my-MM` (Burmese) and `en-SG` (English Singapore) are absent**. Currently, [`TtsService`](../isyara_app/lib/services/tts_service.dart) hardcodes `setLanguage('id-ID')` and ignores `setLanguage` return values; on Android (`FlutterTtsPlugin.kt`), unsupported or uninstalled locales silently retain the prior engine language unless verified with `isLanguageInstalled()` and guarded with an explicit fallback chain.
2. **STT (`android.speech.SpeechRecognizer`):** [`IsyaraSpeechBridge.kt`](../isyara_app/android/app/src/main/kotlin/id/ai4sdgs/isyara/isyara_app/IsyaraSpeechBridge.kt) does not set `RecognizerIntent.EXTRA_PREFER_OFFLINE`, does not check `SpeechRecognizer.isOnDeviceRecognitionAvailable` (API 31+) or `checkRecognitionSupport` (API 33+), and lumps `ERROR_LANGUAGE_NOT_SUPPORTED` (`12`) and `ERROR_LANGUAGE_UNAVAILABLE` (`13`) into a generic error string. Because offline speech pack availability varies by OEM, Android version, and locale (widely available for `id-ID`, `en-US`, `ms-MY`, `fil-PH`, `th-TH`, `vi-VN`; limited or frequently cloud-dependent for `km-KH`, `my-MM`, `en-SG`), runtime probing on API 33+ plus graceful fallback is required.
3. **Font Glyph Coverage (`Fredoka.ttf` & `Nunito.ttf`):** Local TTF `cmap` inspection proves that bundled [`Fredoka.ttf`](../isyara_app/assets/fonts/Fredoka.ttf) (v2.001, 320 codepoints) contains **0** glyphs in `U+1E00–U+1EFF` and **misses 102 of 134 Vietnamese diacriticized characters** (`ă`, `ơ`, `ư`, `đ`, and stacked tone vowels) as well as all Thai, Khmer, and Burmese glyphs. Bundled [`Nunito.ttf`](../isyara_app/assets/fonts/Nunito.ttf) (v3.602, 938 codepoints) covers **134/134 Vietnamese characters** (`0` missing) plus `₫` (`U+20AB`) and `₱` (`U+20B1`), but has **0** Thai, Khmer, or Burmese glyphs. Adding `fontFamilyFallback: ['Nunito']` to `Fredoka` text styles prevents mixed-font rendering in Vietnamese, while Android's AOSP `fonts.xml` (`NotoSansThai`, `NotoSansKhmer`, `NotoSansMyanmar`) covers non-Latin ASEAN scripts via system fallback without bloating the APK.

---

## 1. Current `isyara_app` Baseline

| Layer | Current Implementation | Gap for ASEAN Multi-`App Locale` |
|---|---|---|
| Android SDK config | `minSdk = 24`, `targetSdk = 35`, `compileSdk = 36` ([`build.gradle.kts`](../isyara_app/android/app/build.gradle.kts#L30-L35)) | API 24–28 devices predate Android 10 Myanmar Unicode standardization; API 31+ (`isOnDeviceRecognitionAvailable`) and API 33+ (`checkRecognitionSupport`) require SDK guards. |
| Manifest queries | Declares `RECORD_AUDIO` and `<queries><intent><action android:name="android.speech.RecognitionService"/></intent></queries>` ([`AndroidManifest.xml`](../isyara_app/android/app/src/main/AndroidManifest.xml#L3-L61)) | Already compliant for Android 11+ package visibility when querying `SpeechRecognizer`. |
| TTS service | `flutter_tts: ^4.2.0` ([`pubspec.yaml`](../isyara_app/pubspec.yaml#L17)); [`TtsService.init()`](../isyara_app/lib/services/tts_service.dart#L8-L18) hardcodes `'id-ID'` | No dynamic `App Locale` switching, no `isLanguageInstalled` / `areLanguagesInstalled` check, no fallback when voice data is missing. |
| STT bridge | [`IsyaraSpeechBridge.kt`](../isyara_app/android/app/src/main/kotlin/id/ai4sdgs/isyara/isyara_app/IsyaraSpeechBridge.kt#L178-L216) uses `SpeechRecognizer.createSpeechRecognizer(context)` with `activeLocale = "id-ID"` | Never sets `RecognizerIntent.EXTRA_PREFER_OFFLINE`; no API 33+ `checkRecognitionSupport` / `triggerModelDownload`; `errorMessageFor` does not handle codes `12` or `13`. |
| Typography | `Fredoka` (`displaySmall`, `headlineSmall` + 9 screens) and `Nunito` (`ThemeData.fontFamily` + body/label styles) ([`isyara_theme.dart`](../isyara_app/lib/theme/isyara_theme.dart#L244-L369)) | Zero `fontFamilyFallback` rules configured; `Fredoka.ttf` breaks Vietnamese headings. |

---

## 2. Android Offline TTS & STT Support by ASEAN `App Locale`

### 2.1 BCP-47 Locale Matrix

| `App Locale` | Canonical BCP-47 Tag | Google TalkBack / TTS Official Support | Offline TTS Voice Pack Expectation (`com.google.android.tts`) | Offline STT Pack Expectation (`SpeechRecognizer` / Google Speech) | Recommended Fallback Chain |
|---|---|---|---|---|---|
| Indonesian | `id-ID` | **Yes** (`Indonesian (Indonesia)`) | Downloadable / often preinstalled | Downloadable offline pack | `id-ID` |
| English (US) | `en-US` | **Yes** (`English (United States)`) | Preinstalled or downloadable | Preinstalled or downloadable | `en-US` |
| English (Singapore) | `en-SG` | **Not listed** on TalkBack page (listed: `AU`, `IN`, `NG`, `UK`, `US`) | Exact `en-SG` voice often absent; falls back to `en` or `en-GB`/`en-US` | Supported in Cloud STT; on-device pack frequently falls back to `en-US` / `en-GB` | `en-SG` → `en-GB` → `en-US` |
| Malay | `ms-MY` | **Yes** (`Malay (Malaysia)`) | Downloadable | Downloadable offline pack on modern Google Speech Services | `ms-MY` → `id-ID` (TTS/UI optional) or silent/caption |
| Filipino | `fil-PH` *(prefer over `tl-PH`)* | **Yes** (`Filipino (Philippines)`) | Downloadable (`fil-PH`) | Downloadable offline pack (`fil-PH`); Taglish code-switching degrades offline | `fil-PH` → `tl-PH` |
| Thai | `th-TH` | **Yes** (`Thai (Thailand)`) | Downloadable | Downloadable offline pack | `th-TH` |
| Vietnamese | `vi-VN` | **Yes** (`Vietnamese (Vietnam)`) | Downloadable | Downloadable offline pack (also supported in Android Live Caption on newer devices) | `vi-VN` |
| Khmer | `km-KH` | **Yes** (`Khmer (Cambodia)`) | Downloadable via TalkBack/Google TTS, though OEM availability varies | Cloud STT supported; offline on-device pack availability is inconsistent across Android builds/OEMs | `km-KH` → online fallback / text-only alert |
| Burmese | `my-MM` | **No** (absent from TalkBack/Google TTS list) | **Not provided** by Google TTS on standard Android devices | Cloud STT supported (`my-MM`); offline on-device pack generally unavailable | Visual-only mode + prompt if third-party TTS engine installed |

**Primary sources for language coverage:**
- Google Android Accessibility Help — *Languages supported by TalkBack* (lists Google Text-to-Speech languages, explicitly including `Indonesian (Indonesia)`, `English (United States)`, `Malay (Malaysia)`, `Filipino (Philippines)`, `Thai (Thailand)`, `Vietnamese (Vietnam)`, `Khmer (Cambodia)`, and omitting `Burmese`/`Myanmar` and `English (Singapore)`): <https://support.google.com/accessibility/android/answer/11101402?hl=en>
- Google Cloud Speech-to-Text — *Supported languages* (confirms canonical BCP-47 tags `id-ID`, `en-SG`, `en-US`, `ms-MY`, `fil-PH`, `th-TH`, `vi-VN`, `km-KH`, `my-MM` in Google's ASR taxonomy): <https://cloud.google.com/speech-to-text/docs/speech-to-text-supported-languages>
- Google Android Accessibility Help — *Live Caption* (notes Vietnamese support on newer Android devices): <https://support.google.com/accessibility/android/answer/9350862?hl=en>

> [!NOTE]
> Google does **not** publish a static, cross-OEM table of downloadable offline STT packs inside *Speech Recognition & Synthesis from Google* (`com.google.android.tts` / `com.google.android.as`). Offline availability depends on device manufacturer, Google app / Speech Services version, and user-downloaded packs, which is why Android API 33 introduced `SpeechRecognizer.checkRecognitionSupport()`.

### 2.2 Android TTS (`TextToSpeech` & `flutter_tts`) Failure & Fallback Behavior

Inspection of [`FlutterTtsPlugin.kt`](https://github.com/dlutton/flutter_tts/blob/master/android/src/main/kotlin/com/eyedeadevelopment/fluttertts/FlutterTtsPlugin.kt#L467-L512) (`dlutton/flutter_tts`, matched to `flutter_tts: ^4.2.0`) shows exact Android runtime semantics:

1. **`isLanguageAvailable(String)`** returns `tts.isLanguageAvailable(locale) >= TextToSpeech.LANG_AVAILABLE` (`0`). Per [`TextToSpeech`](https://developer.android.com/reference/android/speech/tts/TextToSpeech), return codes `LANG_MISSING_DATA` (`-1`) and `LANG_NOT_SUPPORTED` (`-2`) both evaluate to `false`, while `LANG_AVAILABLE` (`0`, language-only match, e.g., `en` for `en-SG`), `LANG_COUNTRY_AVAILABLE` (`1`), and `LANG_COUNTRY_VAR_AVAILABLE` (`2`) evaluate to `true`.
2. **`setLanguage(String)` silently keeps the old language on failure:** If `isLanguageAvailable(locale)` is `false`, `FlutterTtsPlugin.kt` does **not** assign `tts.language` and returns `0` (`false` on Dart depending on wrapper). If [`TtsService`](../isyara_app/lib/services/tts_service.dart) ignores that return value, TTS will read e.g. Burmese or unconfigured-Khmer text using the previously active `id-ID` or system default voice.
3. **`isLanguageInstalled(String)` / `areLanguagesInstalled(List<String>)`** (Android-only) iterate `tts.voices` checking `v.locale == locale && !v.isNetworkConnectionRequired && !v.features.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)`. Note two subtleties:
   - Strict `v.locale == locale` means `isLanguageInstalled('en-SG')` returns `false` if only `en-US` or `en-GB` voices exist, even when `isLanguageAvailable('en-SG')` returned `true` via language-only match.
   - A voice whose data is not downloaded offline carries `KEY_FEATURE_NOT_INSTALLED` or `isNetworkConnectionRequired == true`, so `isLanguageInstalled` accurately detects offline readiness.
4. **Prompting voice data download:** `TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA` launches the active TTS engine's voice download UI, but third-party/OEM engines may lack that Activity and throw `ActivityNotFoundException`, so it must be wrapped in `try/catch` or checked with `PackageManager.resolveActivity` before launching.

### 2.3 Android STT (`SpeechRecognizer` & `EXTRA_PREFER_OFFLINE`) Behavior

Inspection of AOSP [`RecognizerIntent.java`](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/speech/RecognizerIntent.java) and [`SpeechRecognizer.java`](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/speech/SpeechRecognizer.java) (and [Android API reference](https://developer.android.com/reference/android/speech/SpeechRecognizer)) shows:

1. **`RecognizerIntent.EXTRA_PREFER_OFFLINE`** (`"android.speech.extra.PREFER_OFFLINE"`): Boolean extra telling the recognizer to *"only use an offline speech recognition engine"* (`false` by default). However, the AOSP spec explicitly warns: *"Depending on the recognizer implementation, these values may have no effect."* Some OEM/cloud recognizers ignore it or fall back to network if no offline pack exists.
2. **Error codes when an offline pack is absent:**
   - `SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED` (`12`): Requested language is not supported by the recognizer.
   - `SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE` (`13`): Requested language is supported, but not currently available (e.g., offline model not downloaded yet).
   - `SpeechRecognizer.ERROR_NETWORK` (`2`) / `ERROR_NETWORK_TIMEOUT` (`1`): Fired when offline mode is unavailable or ignored and the device has no network connection.
   - Note that [`IsyaraSpeechBridge.kt`](../isyara_app/android/app/src/main/kotlin/id/ai4sdgs/isyara/isyara_app/IsyaraSpeechBridge.kt#L121-L150) treats codes `12` and `13` as `consecutiveHardErrors` and emits a generic `"Speech-to-Text berhenti ($code)"` message after 2 retries instead of surfacing a "download offline language pack" / "switch to online or text mode" prompt.
3. **API 31+ & API 33+ deterministic offline checks:**
   - **API 31+ (`Android 12`):** `SpeechRecognizer.isOnDeviceRecognitionAvailable(context)` and `SpeechRecognizer.createOnDeviceSpeechRecognizer(context)` explicitly bind to on-device recognition without network streaming.
   - **API 33+ (`Android 13`):** `checkRecognitionSupport(intent, executor, callback)` returns [`RecognitionSupport`](https://developer.android.com/reference/android/speech/RecognitionSupport) with:
     - `getInstalledOnDeviceLanguages()` — BCP-47 tags ready for immediate offline STT;
     - `getSupportedOnDeviceLanguages()` — downloadable via `SpeechRecognizer.triggerModelDownload(intent)`;
     - `getPendingOnDeviceLanguages()` — download in progress;
     - `getOnlineLanguages()` — cloud-only fallback languages.

**Recommended `IsyaraSpeechBridge.kt` strategy:**
- Pass `EXTRA_PREFER_OFFLINE = true` when offline-first mode is requested (or when network is unavailable), and keep an explicit toggle/fallback to cloud `SpeechRecognizer` if `ERROR_LANGUAGE_UNAVAILABLE` (`13`) or `ERROR_LANGUAGE_NOT_SUPPORTED` (`12`) occurs while online.
- On API 33+, expose `checkRecognitionSupport(locale)` and `triggerModelDownload(locale)` over `isyara/speech` so Settings / Mode Meja Bicara can show per-`App Locale` offline pack status (`Ready Offline`, `Download Needed`, `Online Only`) before the user hits a microphone error.
- Stop retrying immediately on `ERROR_LANGUAGE_NOT_SUPPORTED` (`12`) and `ERROR_LANGUAGE_UNAVAILABLE` (`13`) instead of burning `consecutiveHardErrors` retries.

---

## 3. Font Glyph Coverage & `fontFamilyFallback` Strategy

### 3.1 Local TTF Binary Verification (`cmap` Inspection)

Direct binary parsing of the `name` and `cmap` tables of the two fonts bundled in [`isyara_app/assets/fonts/`](../isyara_app/assets/fonts/) yielded exact codepoint coverage:

| Unicode Block / Test Set | [`Fredoka.ttf`](../isyara_app/assets/fonts/Fredoka.ttf) (v2.001, `Fredoka-Light`, 159 KB, 320 glyphs) | [`Nunito.ttf`](../isyara_app/assets/fonts/Nunito.ttf) (v3.602, `Nunito-ExtraLight`, 277 KB, 938 glyphs) | Relevant `App Locale`s |
|---|---|---|---|
| Basic Latin (`U+0020–U+007E`) | **95 / 95** | **95 / 95** | `en-*`, `id-ID`, `ms-MY`, `fil-PH` |
| Latin-1 Supplement (`U+00A0–U+00FF`, incl. `ñ`/`Ñ`) | **95 / 96** (`ñ`/`Ñ` present) | **96 / 96** (`ñ`/`Ñ` present) | `fil-PH` |
| Latin Extended-A (`U+0100–U+017F`, incl. `đ`/`Đ`) | **10 / 128** (`đ`/`Đ` missing) | **126 / 128** (`đ`/`Đ` present) | `vi-VN` |
| Latin Extended-B (`U+0180–U+024F`, incl. `ơ`/`ư`) | **1 / 208** (`ơ`/`ư` missing) | **76 / 208** (`ơ`/`ư` present) | `vi-VN` |
| Combining Diacritical Marks (`U+0300–U+036F`) | **13 / 112** (missing `U+0309`, `U+031B`, `U+0323`) | **26 / 112** (includes `U+0309`, `U+031B`, `U+0323`) | `vi-VN` (NFD) |
| Latin Extended Additional (`U+1E00–U+1EFF`) | **0 / 256** | **164 / 256** | `vi-VN` (NFC) |
| **Vietnamese 134-char test** (`ăâêôơưđ` + all tones) | **32 / 134 (102 missing)** | **134 / 134 (0 missing)** | `vi-VN` |
| Currency symbols (`₫` `U+20AB`, `₱` `U+20B1`, `฿` `U+0E3F`, `៛` `U+17DB`) | None | `₫` (`U+20AB`), `₱` (`U+20B1`) only | `vi-VN`, `fil-PH`, `th-TH`, `km-KH` |
| Thai (`U+0E00–U+0E7F`) | **0 / 128** | **0 / 128** | `th-TH` |
| Khmer (`U+1780–U+17FF`, `U+19E0–U+19FF`) | **0 / 160** | **0 / 160** | `km-KH` |
| Myanmar / Burmese (`U+1000–U+109F`, `AA60–AA7F`, `A9E0–A9FF`) | **0 / 224** | **0 / 224** | `my-MM` |

**Upstream Google Fonts comparison:**
- [`google/fonts` `ofl/fredoka/METADATA.pb`](https://github.com/google/fonts/blob/main/ofl/fredoka/METADATA.pb) declares subsets `hebrew`, `latin`, `latin-ext`, `menu` — **no `vietnamese` subset**. Even replacing the bundled subsetted `Fredoka.ttf` with upstream `Fredoka[wdth,wght].ttf` will **not** add Vietnamese support.
- [`google/fonts` `ofl/nunito/METADATA.pb`](https://github.com/google/fonts/blob/main/ofl/nunito/METADATA.pb) declares `cyrillic`, `cyrillic-ext`, `latin`, `latin-ext`, `menu`, `vietnamese`, matching our local verification that `Nunito.ttf` fully supports Vietnamese.

### 3.2 Android System Font Fallback (`fonts.xml`) & Flutter `fontFamilyFallback`

Per Flutter's [`TextStyle.fontFamilyFallback`](https://api.flutter.dev/flutter/painting/TextStyle/fontFamilyFallback.html) and [`ThemeData`](https://api.flutter.dev/flutter/material/ThemeData/ThemeData.html) specification:
1. Flutter resolves glyphs from `fontFamily` first, then sequentially across `fontFamilyFallback`, and finally delegates any remaining missing glyphs to the platform font fallback chain (Skia/Impeller on Android).
2. AOSP's [`data/fonts/fonts.xml`](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/data/fonts/fonts.xml) already registers Noto system fallback families for all three non-Latin ASEAN scripts:
   - Thai (`lang="und-Thai"`): `NotoSansThai-Regular.ttf` / `NotoSansThai-Bold.ttf` (`elegant`) and `NotoSansThaiUI-Regular.ttf` (`compact`)
   - Khmer (`lang="und-Khmr"`): `NotoSansKhmer-VF.ttf` (`elegant`) and `NotoSansKhmerUI-Regular.ttf` (`compact`)
   - Burmese / Myanmar (`lang="und-Mymr"`): `NotoSansMyanmar-Regular.otf` / `-Medium.otf` / `-Bold.otf` (`elegant`) and `NotoSansMyanmarUI-Regular.otf` (`compact`)

### 3.3 Recommendations for `isyara_app`

1. **Fix `Fredoka` Vietnamese fallback immediately (zero new assets required):**
   - In [`IsyaraTheme`](../isyara_app/lib/theme/isyara_theme.dart#L246-L259) and the 9 screens that specify `fontFamily: 'Fredoka'` directly, add `fontFamilyFallback: const ['Nunito']` (or route `displaySmall` / `headlineSmall` to `Nunito` when `App Locale == vi-VN`). Without this, Vietnamese headings render ASCII letters in `Fredoka` and `ă`/`ơ`/`ư`/`đ`/toned vowels in system Roboto.
   - Set `fontFamilyFallback: const ['Nunito']` at the `ThemeData` level as well so any ad-hoc `Fredoka` `TextStyle` falls back to `Nunito` before hitting Android system fonts.
2. **Use Android system Noto fallback by default for `th-TH`, `km-KH`, `my-MM`:**
   - Do **not** bundle `NotoSansThai`, `NotoSansKhmer`, and `NotoSansMyanmar` in `assets/fonts/` upfront unless device QA reveals broken OEM fonts; relying on Android system fallback keeps APK size minimal while covering Thai, Khmer, and Burmese (as well as `฿` and `៛`).
   - Always store and render Burmese localization strings in canonical **Unicode UTF-8** (never Zawgyi). Be aware that on `minSdk = 24` through API 28, older Myanmar-market devices with Zawgyi-only OEM system ROM modifications could misrender Unicode unless `NotoSansMyanmar` is bundled — if Myanmar field testing includes pre-Android 10 devices, bundling `NotoSansMyanmar[wdth,wght].ttf` (`ofl/notosansmyanmar`) as a `fontFamilyFallback` entry resolves that risk cleanly.
3. **Verify line-height (`height`) headroom for stacked Southeast Asian scripts:**
   - [`IsyaraTheme`](../isyara_app/lib/theme/isyara_theme.dart#L246-L300) uses tight line heights (`1.15` on `labelLarge`, `1.2` on `displaySmall`, `1.25` on `headlineSmall`). Thai stacked tone marks, Khmer subscripts (`ជើង`), and Burmese stacked medials/kinzi require taller vertical bounds (`height >= 1.35–1.5` or `StrutStyle`) to avoid clipping inside fixed-height buttons and badges.
4. **Separate `App Locale` from `Sign System` and `Dialect`:**
   - Keep `App Locale` (UI, TTS, STT, written translation) independent from `Sign System` (e.g., `BISINDO`, `ASL`, `FSL`, `BIM`, `TSL`, `SgSL`, `VSL`) and `Dialect` so a user can pair any `Sign System` with a reliable offline `App Locale` (e.g., `en-US` or `id-ID`) even when `my-MM` or `km-KH` offline speech models are unavailable.
