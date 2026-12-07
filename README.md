<div align="center">

<img src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" alt="ThalCare+ App Icon" width="112" />

<h1>ThalCare+</h1>

<p><strong>Offline-first, AES-256-GCM encrypted thalassemia care companion built with Flutter.</strong></p>

<p>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.x%20%7C%20Dart%20%5E3.10.1-02569B?logo=flutter&logoColor=white" alt="Flutter" /></a>
  <a href="https://developer.android.com"><img src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white" alt="Platform Android" /></a>
  <a href="#privacy--local-aes-256-gcm-encryption"><img src="https://img.shields.io/badge/Encryption-AES--256--GCM%20Local-059669" alt="AES-256-GCM Local Encryption" /></a>
  <a href="#build--test"><img src="https://img.shields.io/badge/Tests-242%20Passing-16A34A" alt="242 Tests Passing" /></a>
  <a href="https://github.com/CodeByArnob/ThalCare-Plus/releases/tag/v1.0.0"><img src="https://img.shields.io/github/v/release/CodeByArnob/ThalCare-Plus?label=Release&color=EA580C" alt="Release v1.0.0" /></a>
</p>

<p>
  <a href="#screenshots">Screenshots</a> ·
  <a href="#feature-highlights">Features</a> ·
  <a href="#architecture--key-engineering-details">Architecture</a> ·
  <a href="#closed-app-alarm-reliability">Reminder Reliability</a> ·
  <a href="#build--test">Build &amp; Test</a> ·
  <a href="https://github.com/CodeByArnob/ThalCare-Plus/releases/tag/v1.0.0">Download APK</a>
</p>

</div>

ThalCare+ helps thalassemia patients and families manage daily iron-chelation medications, blood transfusion cycles, Hemoglobin/Ferritin lab trends, bilingual clinical summaries, and emergency medical IDs—100% offline with zero accounts, zero cloud dependency, and zero tracking.

> **Medical Disclaimer:** ThalCare+ is a supportive personal care organizer only. It is **not** a diagnostic, clinical decision, or prescription tool. Always consult your hematologist or physician for treatment decisions.

---

## Clinical Problem & Solution

Managing transfusion-dependent thalassemia requires tight coordination across multiple moving parts every day:

| Daily Challenge | How ThalCare+ Solves It |
| --- | --- |
| **Missed iron chelation & supplement doses** | Pre-scheduled exact Android alarms (`RTC_WAKEUP` / `AlarmClock`) with **Taken / Skip / Snooze** notification actions that persist even when the app is swiped closed. |
| **Unpredictable transfusion intervals** | Transfusion log with cycle-progress ring, average interval analytics, and predicted next transfusion countdown. |
| **Scattered Hemoglobin & Ferritin lab papers** | Local lab tracking with interactive trend charts (`fl_chart`) and one-tap **English + Bengali** clinical PDF reports ready for hematologist visits. |
| **Sensitive pediatric/patient health data** | Strictly offline storage encrypted at rest with **AES-256-GCM** backed by device keystore (`FlutterSecureStorage`), plus excluded Android cloud backups. |
| **Urgent ER / blood bank handoffs** | Instant offline **Emergency Medical ID** displaying blood group, diagnosis, treating hematologist, local hospital/doctor directory, and red-flag guidance. |

---

## Screenshots

Captured on `Pixel_7` (Android API 36, `1080×2400`) running the R8-minified release build:

| Home Dashboard | Transfusion History | Medicines & Reminders |
| :---: | :---: | :---: |
| <img src="docs/screenshots/home.png" alt="Home dashboard with adherence ring and transfusion countdown" width="240" /> | <img src="docs/screenshots/history.png" alt="Blood transfusion history and 28-day cycle ring" width="240" /> | <img src="docs/screenshots/meds.png" alt="Medicines and chelation reminders" width="240" /> |
| **Reports Overview** | **Hemoglobin Trend** | **CareChat (EN / বাংলা)** |
| <img src="docs/screenshots/reports.png" alt="Reports overview with Doctor-share Mode and PDF export" width="240" /> | <img src="docs/screenshots/reports_hb_trend.png" alt="Hemoglobin trend chart and readiness analytics" width="240" /> | <img src="docs/screenshots/carechat.png" alt="CareChat offline bilingual medical assistant" width="240" /> |
| **Emergency Medical ID** | **Settings** | **More & Care Tools** |
| <img src="docs/screenshots/emergency.png" alt="Emergency Medical ID card" width="240" /> | <img src="docs/screenshots/settings.png" alt="Clinical profile and notification settings" width="240" /> | <img src="docs/screenshots/more.png" alt="More hub with CareChat, Emergency ID, Baby Age, PDF Export, and Caregiver Mode" width="240" /> |

---

## Feature Highlights

- **Medicine & Chelation Scheduler**: Daily, weekly-day, and multi-dose schedules with stock tracking, adherence history, and interactive notification actions (`Taken`, `Skip`, `Snooze`).
- **Transfusion & Hospital Visit Tracker**: Record transfusion volume, pre/post Hemoglobin, blood donor history, and hospital visits with adaptive next-cycle prediction.
- **Clinical Reports & Bilingual PDF Export**: Interactive Hemoglobin and Ferritin trend charts, Doctor-Share Mode, and formatted PDF exports with embedded `NotoSans` and `NotoSansBengali` typography.
- **CareChat (Offline Bilingual Assistant)**: Deterministic local NLP engine supporting English and Bengali (`বাংলা`) queries (e.g., next transfusion date, adherence summaries) and confirmation-gated record drafts with zero external API calls.
- **Emergency Medical ID & BD Care Directory**: High-contrast emergency card plus bundled offline hematologist and hospital datasets (`assets/data/doctors_bd.json`, `assets/data/hospitals_bd.json`).
- **Pediatric Baby Age & Caregiver Tools**: Age/growth helper (`BabyAgeScreen`), caregiver mode, and user-controlled encrypted backup/restore.

---

## Architecture & Key Engineering Details

### Project Structure

```text
lib/
├── main.dart                     # Fail-closed storage init, StorageRecoveryApp, root providers
├── core/
│   ├── care_chat/                # Offline bilingual parser, lab text extractor, read/write handlers
│   ├── providers/                # MedicineProvider state & care coordination
│   ├── services/                 # StorageService (AES-256-GCM), NotificationService, PdfReportService,
│   │                             # AdherenceAnalyzer, CyclePredictionService, SafeDiagnostics
│   ├── theme/                    # AppColors, spacing, Liquid Glass visual tokens
│   └── utils/                    # Schedule calculators, patient ID & time formatters
├── features/                     # Home, Meds, Transfusion, Reports, CareChat, Emergency, Settings, More, About
└── shared/                       # Domain models, Liquid Glass & medical selector widgets
android/
└── app/
    ├── build.gradle.kts          # Release signing validation, R8 minification, ABI splits, en/bn resources
    ├── proguard-rules.pro        # R8 full-mode keep rules (Flutter, JNI, Tink, Gson, PDF/Printing)
    └── src/main/kotlin/.../
        └── NotificationRescheduleReceiver.kt
```

### Privacy & Local AES-256-GCM Encryption

- **Encryption at Rest**: All sensitive clinical keys (`thalcare_medicines`, `thalcare_transfusions`, `thalcare_labs`, `thalcare_settings`, `thalcare_dose_history`, `thalcare_symptoms`, `thalcare_hospital_visits`, `thalcare_patient_profiles`, `thalcare_blood_donors`, `thalcare_growth_records`, recovery snapshots, and intelligence caches) are encrypted with **AES-256-GCM** (`package:cryptography`) using the `tcenc:v1:<nonce>:<mac>:<ciphertext>` envelope.
- **Hardware-Backed Key Storage**: The 256-bit secret key is generated and stored in `FlutterSecureStorage` (`AndroidOptions(resetOnError: false)`).
- **Fail-Closed Startup**: If secure storage is inaccessible or a key is missing while encrypted records exist, `main.dart` boots into `StorageRecoveryApp` rather than silently overwriting or downgrading records.
- **Zero Cloud Backup Leakage**: `AndroidManifest.xml` sets `android:allowBackup="false"`, and both `backup_rules.xml` and `data_extraction_rules.xml` exclude `root`, `file`, `database`, `sharedpref`, and `external` domains from cloud backups and device transfers.
- **Safe Diagnostics**: Release builds log fixed diagnostic event codes via `SafeDiagnostics` without dynamic clinical payloads or PII.

### Closed-App Alarm Reliability

Android OEM background restrictions frequently kill scheduled medication reminders once an app is swiped from Recents. ThalCare+ hardens delivery across four layers:

1. **Exact `AlarmClock` / `RTC_WAKEUP` Pre-Scheduling**: `NotificationService` pre-schedules a rolling 14-day window (up to 70 alarms) in `Asia/Dhaka` with `SCHEDULE_EXACT_ALARM` and high-importance channel `med_reminders_v2_high`.
2. **Background Action Isolate**: Notification actions (`Taken`, `Skip`, `Snooze`) execute in `@pragma('vm:entry-point') notificationTapBackground` via `ActionBroadcastReceiver`, updating persisted dose adherence even when the UI process is dead.
3. **Native Boot & Package Rescheduler**: `NotificationRescheduleReceiver` (`@Keep`) intercepts `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`, `QUICKBOOT_POWERON`, `TIME_SET`, `TIMEZONE_CHANGED`, and `SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED`, acquires a brief partial `WakeLock`, and normalizes persisted alarms without Gson reflection on Android 12+.
4. **Battery Optimization Onboarding**: Guides caregivers through `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` during reminder setup.

### R8 Full-Mode APK Optimization

Enabling R8 minification (`isMinifyEnabled = true`), resource shrinking (`isShrinkResources = true`), locale resource filtering (`en`, `bn`), and targeted ProGuard keep rules (`android/app/proguard-rules.pro`) for JNI-bridged plugins, Tink `GeneratedMessageLite`, Gson `TypeToken`, and `printing` reduced release split APK sizes by **~60%** with zero runtime reflection regressions:

| Split ABI | Baseline Release | Optimized Release (R8) | Reduction |
| --- | ---: | ---: | ---: |
| `arm64-v8a` | `28.65 MiB` (`30,042,749` B) | **`11.56 MiB`** (`12,116,705` B) | **`-59.7%`** |
| `armeabi-v7a` | `26.84 MiB` (`28,143,377` B) | **`11.32 MiB`** (`11,871,193` B) | **`-57.8%`** |
| `x86_64` | `30.04 MiB` (`31,500,105` B) | **`11.74 MiB`** (`12,312,681` B) | **`-60.9%`** |

---

## Build & Test

### Prerequisites

- Flutter SDK (Dart SDK `^3.10.1`)
- Android SDK & Java 17 (required by `android/app/build.gradle.kts`)

### Run Analysis & Tests

```bash
flutter pub get
flutter analyze
flutter test
```

### Build Debug / Run Locally

Debug builds do not require release signing credentials:

```bash
flutter run
# or
flutter build apk --debug
```

### Build Signed Release Split APKs

Release builds enforce fail-closed signing validation in `android/app/build.gradle.kts`. Copy the example properties file and point it to your local upload keystore (never commit `android/key.properties` or `*.jks`):

```bash
cp android/key.properties.example android/key.properties
# Edit android/key.properties with your storePassword, keyPassword, keyAlias, and storeFile path
flutter build apk --release --split-per-abi
```

Output APKs are generated under `build/app/outputs/flutter-apk/` and can be verified with:

```bash
apksigner verify --verbose build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```
