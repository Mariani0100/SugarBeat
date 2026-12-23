# SugarBeat — *Your Health. Your Rhythm.*

A Malaysian chronic-care mobile app (Flutter/Android) and Clinician Web Portal (`lib/clinician_portal/`) for **Hypertension** and **Type 2 Diabetes (T2DM)** self-management, built for Final Year Project (FYP) compliance with Malaysian MOH Clinical Practice Guidelines and PDPA 2010 principles.

## Tech Stack
- **Mobile App:** Flutter Material 3, `provider`, `firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_messaging`, `google_sign_in`, `sqflite` (offline cache + `pending_deletes` tombstone sync), `fl_chart`, `flutter_local_notifications` + `timezone` (`Asia/Kuala_Lumpur`), `flutter_dotenv`, `pdf` + `printing`, `mobile_scanner`, `image_picker`, `url_launcher`, `shimmer`.
- **AI Insights:** Groq API (`llama-3.1-8b-instant`) via `lib/services/groq_service.dart` with bilingual EN/BM risk-tailored fallbacks.
- **Clinician Web Portal (`lib/clinician_portal/`):** Vanilla HTML5, CSS3 (`styles.css`), modular JS (`app.js`, Firebase Web SDK v10.14.1), Chart.js 4.4.3, QRCode.js 1.0.0, jsPDF 2.5.2 + autoTable 3.8.2 (with SHA-384 SRI hashes), hosted on Firebase Hosting with strict CSP headers & least-privilege `firestore.rules`.

## Clinical Rules (MOH Malaysia CPG)
Implemented in `lib/services/clinical_risk_engine.dart` and mirrored in `lib/clinician_portal/app.js`:
1. **Hypertension — MOH CPG 2018 Table 1-A**
   - `< 120` & `< 80 mmHg` → Optimal (`LOW`)
   - `120–129` and/or `80–84 mmHg` → Normal (`LOW`) (`120/80` is strictly Normal)
   - `130–139` and/or `85–89 mmHg` → At Risk / Prehypertension (`MODERATE`)
   - `140–159` and/or `90–99 mmHg` → Stage 1 Mild (`HIGH`)
   - `160–179` and/or `100–109 mmHg` → Stage 2 Moderate (`HIGH`)
   - `>= 180` and/or `>= 110 mmHg` → Stage 3 Severe (`HIGH`)
2. **Blood Glucose — MOH CPG 2020 SMBG**
   - `< 3.9 mmol/L` → Hypoglycemia Alert (`HIGH`)
   - **Before meal:** `4.4–7.0` (`LOW`), `7.1–9.9` (`MODERATE`), `>= 10.0` (`HIGH`)
   - **Post-meal (2h):** `< 8.5` (`LOW`), `8.5–11.0` (`MODERATE`), `>= 11.1` (`HIGH`)
3. **3×3 Combined Alert Priority Matrix (FYP Table 4.7.2 — Option B)**
   - `Low + Low` → `LOW`
   - `Low + Moderate` / `Moderate + Low` → `MODERATE`
   - `Moderate + Moderate` → `MODERATE` **(Both flagged)**
   - `Low + High` / `High + Low` / `Moderate + High` / `High + Moderate` → `HIGH`
   - `High + High` → `HIGH` **(Both flagged)**
4. **Condition Feature Control:** HTN-only profiles ignore glucose; DM-only profiles ignore BP.

## Design System (6-Color Palette)
- **Clean White (`#FFFFFF`, 55%):** Main background
- **Deep Navy (`#17105C`, 20%):** Primary — navigation, hero banner, headings, primary buttons
- **Rose Pink (`#E83B83`, 12%):** Secondary — highlights, active tabs, BP accent, floating `+`
- **Soft Grey (`#F3F4F8`, 6%):** Surface — cards & section containers
- **Coral Red (`#E7474F`, 5%):** Accent — alerts & high-risk warnings
- **Purple (`#7620B5`, 2%):** Brand accent — subtle decorative touches

Dark mode uses Midnight Navy surfaces (`#0B0826`, `#14103B`, `#1B164A`, `#251E5E`) with adaptive contrast helpers in `lib/utils/ui_helpers.dart`.

## Setup & Verification Commands
```powershell
flutter pub get
flutter analyze
flutter test test/clinical_risk_engine_test.dart
flutter test test/widget_test.dart
flutter test -r expanded test/full_system_audit_test.dart
```

To syntax-check the clinician portal JS:
```powershell
Get-Content -Raw lib/clinician_portal/app.js | node --input-type=module --check
```

## Known Production Limitations (Deferred for Post-FYP Release)
- **`.env` / Groq API Key Proxy (`S01`):** For FYP demo convenience, `GROQ_API_KEY` is loaded via `.env` on the client. For production deployment, move Groq API calls behind a Firebase Cloud Function proxy (requires Blaze plan) and remove `.env` from bundled assets.
- **Android Release Signing & R8 Shrinking (`S05`/`S06`):** `android/app/build.gradle.kts` currently uses debug signing without R8/ProGuard shrinking for FYP testing. Configure a dedicated release keystore and enable `isMinifyEnabled` / `isShrinkResources` before Play Store release.
- **Tailwind Play CDN (`SW03`):** `lib/clinician_portal/index.html` uses the unpinned `cdn.tailwindcss.com` Play CDN (without SRI) to avoid requiring a Node/PostCSS build step. Compile a pinned static CSS bundle for production hosting.
