# AskAgain

**AskAgain: A Mobile Application for Active Recall Revision and Spaced-Repetition Mastery Supporting SDG 4**

- **Version:** `1.7.7+17`
- **Application ID:** `com.shanthini.askagain`
- **Course:** CSM3114 Framework Based Mobile Application Development (Universiti Malaysia Terengganu)
- **SDG Alignment:** UN SDG 4 — Quality Education (Targets 4.3 and 4.4)

AskAgain is a Flutter-based Android revision notebook built for short, consistent active-recall study sessions. Learners organise materials by colour-coded subjects and chapters, create structured study notes manually or with optional Gemini AI drafting from selectable-text PDFs and pasted text, verify every AI draft against verbatim source-page quotes, and practise through flashcards, written answers, locally generated fill-in-the-blanks, and matching exercises scheduled with spaced repetition.

---

## Key Features

- **Study Organisation:** Colour-coded subject folders (`colourIndex`), chapter groupings, saved notes library (`VisualNotesLibraryPage`), and upcoming exam trackers (`ExamsPage`) that prioritise due revision by nearest exam date.
- **Manual & Traceable AI Note Authoring:**
  - Create structured notes manually with optional camera/gallery photo attachments (`ImagePicker`, compressed to `1280px` / `75%` quality and stored in Cloud Storage under a 5 MB cap).
  - Generate optional AI notes (`Concept map`, `Process steps`, or `Compare ideas`) from selectable-text PDFs (up to **24 MB** and **80 meaningful pages**) or pasted text (up to **160,000 characters**) in English, Bahasa Melayu, Tamil, Simplified Chinese, or the source notes' language.
  - Every AI point includes a source page number and verbatim quote validated client-side, requiring manual review before saving.
- **Multi-Format Active Recall & Spaced Repetition:**
  - **Read & Learn** flashcards with source-page references and 3-level recall self-rating.
  - **Matching** and **Fill in the Blanks** generated locally on-device with zero additional AI calls.
  - **Written / Problem Solving** with self-check Answer Checkpoints, math symbol chips (`√`, `²`, `π`, `±`) + unit selector, and optional advisory **Check my answer with AI** feedback.
  - **Needs Attention** filter for forgotten or partially remembered concepts, plus subject mastery tracking and timestamped session history.
- **Inclusive Accessibility (SDG 4):**
  - Guest mode with seamless account upgrade/import (`linkWithCredential` + `pendingGuestImport`).
  - Five offline Open Font License (OFL) fonts (**Inter**, **Roboto**, **Open Sans**, **Lexend**, **Libre Baskerville**).
  - Adjustable text scaling (`Small 90%`, `Standard 100%`, `Large 115%`, `Extra large 130%`), light/dark themes, a **Colour-friendly palette** toggle with live preview swatches, **Preferred Explanation Depth** (`Quick review`, `Balanced`, `In-depth`), and daily local reminders with **10 pm–7 am Quiet Hours**.

---

## Architecture & Tech Stack

- **Framework & UI:** Flutter, Dart `^3.14.0`, `material_ui ^1.1.0` (Material 3).
- **State Management:** `provider ^6.1.5+1` in three tiers — shared `Notebook` (`ChangeNotifier`), singleton AI job controllers (`VisualNotesJob`, `GenerationJob`), and local `setState()` for transient UI state.
- **On-Device PDF Extraction:** Pure Dart via `syncfusion_flutter_pdf ^35.2.12` (`lib/services/source_notes.dart`), skipping non-content pages (tables of contents, references, bibliographies, or pages under 30 characters) and generating a SHA-256 content fingerprint without uploading PDFs.
- **Native Android Integration (`android/app/src/main/kotlin/com/shanthini/askagain/`):**
  - `MainActivity.kt` exposes two Kotlin `MethodChannel`s:
    - `askagain/config` — reads Firebase (`google_app_id`) and Google Sign-In (`default_web_client_id`) resource IDs at runtime.
    - `askagain/background` — controls `GenerationForegroundService.kt` (`FOREGROUND_SERVICE_TYPE_DATA_SYNC`, WakeLock/WifiLock, and progress/result notification channels) so long AI jobs continue reliably while the screen is locked or another app is open.
- **Firebase Backend:**
  - **Firebase Authentication:** Email/Password, Google Sign-In, and Anonymous guest sessions.
  - **Cloud Firestore:** Single UID-scoped subcollection (`users/{uid}/records/{recordId}`) protected by `firestore.rules` (separate `read`/`create`/`update`/`delete` rules plus anti-tampering guards for `usage-YYYYMMDD` and `guest-trial`), chunked 400-operation `WriteBatch` writes, and `runTransaction` for AI concurrency locks and daily quotas.
  - **Cloud Storage:** Optional note photos at `users/{uid}/note-images/{noteId}/{pointId}` protected by `storage.rules` (UID ownership, `image/*` MIME types, 5 MB cap).
  - **Firebase AI Logic & App Check:** Calls Gemini (`gemini-3.8-flash` with automatic fallback to `gemini-3.5-flash-lite`), strict JSON `responseSchema`, `ThinkingLevel.low` on `gemini-3.*` note generation and simple theory Q&A, protected by `FirebaseAppCheck` (`AndroidDebugProvider` in debug; `AndroidPlayIntegrityProvider` in release).

---

## Quick Start

### 1. Run Locally in Guest Mode (No Firebase Required)
1. Open the folder containing `pubspec.yaml` in Android Studio or VS Code.
2. Run `flutter pub get`.
3. Connect an Android device (USB debugging enabled) and run `flutter run` (or launch `lib/main.dart`).
4. Tap **Try as guest** on the sign-in screen to explore subjects, chapters, manual notes, flashcards, local matching/blanks, progress tracking, and accessibility settings using local `SharedPreferences` storage.

### 2. Connect Your Own Firebase Project (Full Cloud & AI Features)
> **Security Note:** Private files (`android/app/google-services.json`, `android/key.properties`, `android/local.properties`, and release keystores) are intentionally excluded from this repository via `.gitignore`. Never commit keys or signing passwords.

1. Create a project in the [Firebase Console](https://console.firebase.google.com/) and register an Android app with package name `com.shanthini.askagain` (adding your debug/release SHA-1 and SHA-256 fingerprints).
2. Enable **Email/Password**, **Google**, and **Anonymous** sign-in under **Authentication → Sign-in method**.
3. Download the updated `google-services.json` and place it at `android/app/google-services.json`.
4. Create a Cloud Firestore `(default)` database (e.g., `asia-southeast1` Singapore) and deploy the repository's rules:
   ```bash
   firebase deploy --only firestore,storage
   ```
5. Enable **Firebase AI Logic (Gemini Developer API)** in the Firebase Console.
6. Register your test device's `DebugAppCheckProvider` token (printed in Logcat) under **App Check → Apps → Manage debug tokens** so AI Logic requests are authorized in debug builds.

---

## Project Structure

```text
├── lib/
│   ├── main.dart                # StartupApp, Provider setup, global NavigatorKey, StudyTextScaler
│   ├── data/                    # Notebook store, spaced-repetition schedules, visual notes & models
│   ├── services/                # Auth, pure-Dart PDF extraction, Gemini AI, background jobs, reminders
│   └── ui/                      # Screens, forms, themes, colour-friendly palette, shared widgets
├── android/
│   └── app/src/main/kotlin/com/shanthini/askagain/
│       ├── MainActivity.kt                  # askagain/config & askagain/background MethodChannels
│       └── GenerationForegroundService.kt   # Android foreground service for background AI jobs
├── assets/fonts/                # 5 bundled offline OFL fonts (Inter, Roboto, Open Sans, Lexend, Libre Baskerville)
├── test/                        # 18 unit, domain, and widget test files
├── docs/CODE_GUIDE.md           # Codebase architecture and requirement reference
├── firestore.rules              # UID-scoped Firestore security & quota anti-tampering rules
├── storage.rules                # UID-scoped note-photo Storage rules (image/*, < 5 MB)
└── firebase.json                # Firebase rules deployment config
```

---

## Checks & Tests

```bash
flutter analyze
flutter test
flutter build apk --release
```

*(Release APK signing requires a local `android/key.properties` and release keystore kept outside version control.)*

---

## Prototype Limitations

- Supports selectable-text PDFs and pasted text only (no OCR for scanned image-only PDFs or handwritten notes yet).
- AI drafting, optional written-answer feedback, and cloud sync require internet access and remain subject to daily quotas.
- Serves strictly as a self-paced revision aid rather than a replacement for lectures, textbooks, or personal verification.
