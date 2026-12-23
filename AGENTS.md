# SugarBeat — Project Context & Agent Rules

## 1. Project Overview
- **App Name:** SugarBeat (*"Your Health. Your Rhythm."*)
- **Workspace:** `C:\Users\Darmen\AndroidStudioProjects\chronic_care_app` (Windows, Android Studio / Flutter Material 3, package `com.example.chronic_care_app`).
- **Scope:** Malaysian chronic-care mobile app (Flutter/Android) + Clinician Web Portal (`lib/clinician_portal/`) for Hypertension & Type 2 Diabetes self-management.
- **Compliance:** Malaysian MOH Clinical Practice Guidelines (CPG Hypertension 5th Ed. 2018 & T2DM 6th Ed. 2020) and PDPA 2010 (versioned `v1.0` consent timestamps, read-only doctor sharing).

## 2. Tech Stack
- **Mobile App:** Flutter Material 3, `provider` (`UserProvider`, `LanguageProvider`, `ThemeProvider`), `firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_messaging`, `google_sign_in`, `sqflite` + `path_provider` (offline cache with 2s cloud timeout fallback & auto-sync), `fl_chart`, `flutter_local_notifications` + `timezone` (`Asia/Kuala_Lumpur`), `flutter_dotenv` (`.env` -> `GROQ_API_KEY`), `pdf` + `printing`, `mobile_scanner`, `image_picker`, `url_launcher`, `shimmer`.
- **AI Insights:** Groq API (`llama-3.1-8b-instant`) in `lib/services/groq_service.dart` with EN/BM bilingual risk-tailored fallbacks.
- **Clinician Web Portal (`lib/clinician_portal/`):** Vanilla HTML5, CSS3 (`styles.css`), modular JS (`app.js`, Firebase Web SDK v10.14.1), Chart.js 4.4.3, QRCode.js, jsPDF 2.5.2 + autoTable 3.8.2. Hosted on Firebase Hosting with strict CSP headers & `firestore.rules`.

## 3. Core Clinical Rules (DO NOT BREAK)
Source of truth: `lib/services/clinical_risk_engine.dart`, mirrored in `lib/clinician_portal/app.js`, tested in `test/clinical_risk_engine_test.dart`.
1. **Hypertension — MOH CPG 2018 Table 1-A:**
    - `< 120` & `< 80 mmHg` -> Optimal (`LOW`)
    - `120–129` and/or `80–84 mmHg` -> **Normal (`LOW`)** (`120/80` is strictly Normal, NOT Prehypertension)
    - `130–139` and/or `85–89 mmHg` -> At Risk / Prehypertension (`MODERATE`)
    - `140–159` and/or `90–99 mmHg` -> Stage 1 Mild (`HIGH`)
    - `160–179` and/or `100–109 mmHg` -> Stage 2 Moderate (`HIGH`)
    - `>= 180` and/or `>= 110 mmHg` -> Stage 3 Severe (`HIGH`)
2. **Blood Glucose — MOH CPG 2020 SMBG:**
    - `< 3.9 mmol/L` -> Hypoglycemia Alert (`HIGH`)
    - **`Before meal`:** `4.4–7.0` (`LOW`), `7.1–9.9` (`MODERATE`), `>= 10.0` (`HIGH`)
    - **`Post-meal (2h)`:** `< 8.5` (`LOW`), `8.5–11.0` (`MODERATE`), `>= 11.1` (`HIGH`)
    - UI only exposes **`Before meal`** and **`Post-meal (2h)`** (keep legacy `Fasting`/`Random` parsing only for historical Firestore records).
3. **Combined Alert Priority Matrix (3×3, FYP Table 4.7.2 — Option B):**
    - `Low + Low` -> `LOW`
    - `Low + Moderate` / `Moderate + Low` -> `MODERATE`
    - `Moderate + Moderate` -> `MODERATE` **(Both flagged)**
    - `Low + High` / `High + Low` / `Moderate + High` / `High + Moderate` -> `HIGH`
    - `High + High` -> `HIGH` **(Both flagged)**
4. **Condition Feature Control:** Hypertension-only users are NOT evaluated/shown glucose; Diabetes-only users are NOT evaluated/shown BP.

## 4. Current Design System (REPLACES Old Blue→Teal Theme)
All UI must use the new **6-Color Palette** defined in `lib/utils/ui_helpers.dart` and `lib/clinician_portal/styles.css`:
- **Clean White (`#FFFFFF`, 55%):** Main background (`UIHelpers.bg` in light mode, `--surface-bg`).
- **Deep Navy (`#17105C`, 20%):** Primary — navigation, hero banner, headings, primary buttons (`UIHelpers.deepNavy`, `--sb-navy`).
- **Rose Pink (`#E83B83`, 12%):** Secondary — highlights, selected tabs, active indicators, BP accent, floating `+` button (`UIHelpers.rosePink`, `--sb-rose`).
- **Soft Grey (`#F3F4F8`, 6%):** Surface — cards, headers, section backgrounds (`UIHelpers.softGrey`, `--surface-card`). Inputs inside Soft Grey cards use Clean White (`#FFFFFF`) with crisp `#DCDFE9` border.
- **Coral Red (`#E7474F`, 5%):** Accent — blood glucose alerts, high-risk warnings, error snackbars (`UIHelpers.coralRed`, `--sb-coral`).
- **Purple (`#7620B5`, 2%):** Brand accent — small decorative details only (e.g., avatar heart badge, AI icon, corner ring).

**Dark Mode Tokens:**
- Background `#0B0826`, Card `#14103B`, Input/Subtle `#1B164A`, Topbar `#100C33`, Borders `#251E5E` / `#2D2570`, Text `#FFFFFF`, Muted `#A9A4CC`, Rose Pink `#F46AA3`, Coral Red `#FF949A`.
- On dark cards, never render raw `UIHelpers.deepNavy` (`#17105C`) as text/icons; use `UIHelpers.primaryAdaptive(context)`, `UIHelpers.secondaryAdaptive(context)`, or `UIHelpers.accentPurpleAdaptive(context)`.

**UI Invariants (Keep Intact):**
- **App Logo:** Uses `assets/icon/app_icon.png` via `SugarBeatLogo` (`assets/icon/` declared in `pubspec.yaml`).
- **Web Portal Auth Showcase (`lib/clinician_portal/index.html`):** Uses simple app+web chips: `Vitals Tracking`, `Medication Schedule`, `Doctor Connected` (no regulatory buzzwords like "Read-Only Consent", "MOH CPG 2018 & 2020", "PDPA Audit Logs" on the login showcase).
- **Bottom Nav (`main_layout.dart`):** Floating Deep Navy capsule with 4 items (`Home`, `Trends`, `Meds`, `Profile`), custom `_CapsulePillIcon`, Rose Pink active indicators, elevated circular Rose Pink `+` button with Clean White halo opening `LogHealthDataScreen()`.
- **Dashboard (`dashboard_screen.dart`):** Deep Navy rounded hero banner (avatar, greeting, clinic/condition subtitle, notification bell with Coral Red unread dot); inner white risk card (floating orb, risk headline, 3-segment bar, `Updated [time]` pill in Rose Pink tint, full date — NO "Stable" pill, NO "HTN + T2DM" tag inside hero card, NO location icon).
- **Latest Readings:** Blood Pressure and Blood Glucose cards are strictly **side by side**; NO "Normal" or "In target" pills (only show pills for warnings/optimal/no data).
- **Clinician Portal Integrity:** Do NOT rename or remove existing DOM element IDs or `data-*` attributes in `lib/clinician_portal/index.html` referenced by `app.js`. Super Admin uses Firebase Auth + Firestore `admins/{uid}` allow-list; 15-min `Date.now()` idle timeout; DOM wipe on logout; MMC number removed.

## 5. Completed Modules & Architecture State
- **Auth:** Email/Password registration (saves full profile + `v1.0` consents, sends verification email, signs out immediately), Google Sign-In, login validation & 1-click verification resend.
- **Profile & Contacts:** Gallery/Camera avatar picker, Age/BMI/Conditions stats, `EditProfileScreen` (*"Update profile successfully"*), `EmergencyContactsScreen` (multi-contact CRUD + Primary flag + direct dial), App Settings (Dark/Light, BM/EN).
- **Medications:** `MedicationModel` (`amountPerDose`, `Tablet`/`Capsule`/`Liquid`/`Other`, `mg`/`ml`/`g`/`units`, `Once daily`/`Twice daily`/`3 times daily`), 9 local notification slots per medication, `MedicationReminderDialog` (`Taken`/`Missed`), 2-hour auto-skip with undo, soft delete via 3-dot bottom sheet.
- **Logging & History:** Pulse removed; Glucose restricted to `Before meal` / `Post-meal (2h)`; date-grouped `ReadingHistoryScreen` with Range/Risk/Type filters, Sort, CRUD + SQLite/Firestore sync, and PDF Export.
- **Trend Charts:** `Day` (6am–9pm), `Week` (Sun–Sat), `Month` (Weeks) with `< >` stepper; BP Y-axis `40–180` (`BP (mmHg)`); Glucose Y-axis `4–15` (`Glucose (mmol/L)`); 30-day adherence bar & donut charts.
- **Clinician Portal:** Clean white split auth screen, widescreen sidebar + right quick-triage rail, 30-day default detail window (`7D | 30D | 90D | All`), paginated table (25 rows + Show More), all emergency contacts shown.

## 6. Current Theme & Audit Migration Status
### Completed
1. `pubspec.yaml` — registered `assets/icon/`.
2. `lib/widgets/sugarbeat_logo.dart` — displays `assets/icon/app_icon.png` / `app_icon_dark.png` with Deep Navy/White wordmark.
3. `lib/utils/ui_helpers.dart` — migrated to new 6-color palette + adaptive dark-mode helpers (`primaryAdaptive`, `secondaryAdaptive`, `accentPurpleAdaptive`).
4. `lib/main.dart` — Material 3 Light & Dark `ThemeData` updated.
5. `lib/screens/main_layout.dart` — Deep Navy floating capsule, Rose Pink active indicators & `+` button.
6. `lib/screens/dashboard_screen.dart` — Deep Navy hero, Clean White canvas, Soft Grey cards, Rose Pink highlights/BP, Coral Red glucose alerts, Purple tiny accents.
7. `lib/screens/login_screen.dart` & `lib/screens/register_screen.dart` — migrated palette + dark contrast.
8. `lib/clinician_portal/index.html`, `styles.css`, `app.js` — new 6-color palette, `app_icon.png` logo & favicon, SHA-384 SRI hashes on pinned jsdelivr scripts, XSS escaping on `innerHTML` vitals, `writeAuditLog` warning logs, Option B 3×3 matrix & `>= 8.5` post-meal threshold.
9. Remaining 18 Flutter screens/widgets/PDF service — migrated off legacy Blue/Teal hex colors, replaced `print()` with `debugPrint()`, replaced deprecated `.withOpacity()` with `.withValues(alpha:)`, and updated `doctor_link_screen.dart` badge from `MMC VERIFIED` to `VERIFIED`.
10. Phase 1 Backend & Security hardening — least-privilege `firestore.rules` (removed `/_connection_test`), `systolic <= diastolic` & edit re-evaluation alerts, safe `DateTime.tryParse` in models, `MedicationService` error propagation & bounded `adherence_logs` queries, SQLite v2 `pending_deletes` tombstone sync, deterministic FNV-1a notification IDs with weekday-aware `medDays` scheduling & condition-aware daily reminders.
11. Phase 2 Config, Tests & Docs — aligned `firebase.json` & `lib/clinician_portal/firebase.json`, branded `web/index.html` & `web/manifest.json`, added Firebase-free `test/widget_test.dart`, updated `README.md`, and fixed `F11` regex in `test/full_system_audit_test.dart`.

### Deferred for Post-FYP Production Release
- `S01`: Move Groq API key behind a Firebase Cloud Function proxy (requires Blaze plan) and remove `.env` from APK assets.
- `S05`/`S06`: Configure dedicated Android release keystore and enable R8/ProGuard shrinking in `android/app/build.gradle.kts`.
- `SW03`: Replace `cdn.tailwindcss.com` Play CDN with a compiled static CSS bundle.

## 7. Working Preferences
- Work **step by step**, updating **one complete file at a time** (no partial snippets, no placeholders, no omissions).
- Never print or modify secrets in `.env`.
- Before finishing any code change batch, confirm `flutter analyze` and clinical risk tests pass if requested.
- Note: Do NOT assume `clinician_portal/` shares paths with Flutter `assets/` — it is hosted separately via Firebase Hosting.