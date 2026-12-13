# Setup guide

The app runs today with **no keys at all**: demo sign-in, demo teacher answers, real
NCERT books and videos. Each section below turns one stand-in into the real thing.

## 1. Build and install the test APK

Pick one way.

**A. On GitHub (no Android tools needed on your computer)**
1. Push this folder to a private GitHub repository.
2. Open the repository's **Actions** tab, choose **Build test APK**, press **Run workflow**.
3. When it finishes (about 10 minutes), open the run and download **ai-teacher-apk**.
4. Copy `app-release.apk` to an Android phone and open it (allow "Install unknown apps" once).

**B. On your own computer**
1. Install Flutter 3.50 or later and Android Studio (it brings the Android SDK).
2. In this folder run:
   ```
   flutter pub get
   flutter test
   flutter build apk --release
   ```
3. The APK is at `build/app/outputs/flutter-apk/app-release.apk`.
   Or connect a phone with USB debugging on and run `flutter run`.

**Demo sign-in:** any 10-digit mobile number, code `123456`.

The release build is signed with the debug key, which is fine for testing. Before the
Play Store, create an upload key and change `applicationId` in
`android/app/build.gradle.kts` (now `com.vidyaai.ncert_learn`) to your own.

## 2. Real phone sign-in with Firebase

1. Create a project at console.firebase.google.com.
2. Add an Android app with package name `com.vidyaai.ncert_learn` (or your own, see above).
3. Add your signing key's SHA-1 and SHA-256 (`cd android && ./gradlew signingReport`).
   Phone sign-in needs these.
4. In **Authentication > Sign-in method**, turn on **Phone**. Add a test number
   (for example +91 99999 99999 with code 123456) so you can test without SMS charges.
5. Install the FlutterFire CLI and connect the app:
   ```
   dart pub global activate flutterfire_cli
   flutterfire configure
   flutter pub add firebase_core firebase_auth
   ```
   This creates `lib/firebase_options.dart` and `android/app/google-services.json`.
6. In `lib/services/auth_service.dart`, uncomment `FirebaseAuthService` at the bottom
   (and its imports).
7. In `lib/main.dart`, add `await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);`
   and replace `MockAuthService()` with `FirebaseAuthService()`.
8. Remove the "Demo mode" card in `lib/screens/login_screen.dart`.
9. On the server, check the sign-in token: in `backend/server.mjs` the access-control
   block has a TODO showing where to verify the `Authorization: Bearer` token with
   `firebase-admin`.

## 3. The teacher server and the AI key

The app never holds the AI key. It sends the question and the chapter's NCERT link to
the server; the server downloads that chapter PDF from ncert.nic.in, gives it to Claude
with the question, and sends the answer back.

**Run it on your computer**
```
cd backend
npm install
cp .env.example .env      # put your key in ANTHROPIC_API_KEY
npm start                 # or: npm run mock   (no key, canned answers)
```
Check it: open http://localhost:8080/health.

Credentials on your own computer: `ant auth login` (Anthropic CLI browser sign-in, then
start the server with `USE_ANT_LOGIN=1 npm start`), or set `ANTHROPIC_API_KEY`.
On a hosted server, use an API key from console.anthropic.com (Settings > API keys).
If you use Claude Code and it warns that its own `/login` is expiring or has ended, run
`/login` there first, or Claude Code can switch to the `ant` sign-in on its own, which
bills that Console organization.

**Point the app at it**
- Android emulator: works as is (`http://10.0.2.2:8080`).
- Phone on the same Wi-Fi: build with
  `flutter build apk --dart-define=BACKEND_URL=http://<your-computer-ip>:8080`
- Hosted server: build with `--dart-define=BACKEND_URL=https://your-server`
  (or fill **backend_url** when running the GitHub workflow).

**Host it** (any one): Google Cloud Run, Render or Railway, using `backend/Dockerfile`.
Set `ANTHROPIC_API_KEY` as a secret environment variable there, not in the code.
Optional: set `APP_TOKEN` on the server and build the app with
`--dart-define=APP_TOKEN=<same value>` so only your app can use the server.

**Model and cost:** the server uses `claude-opus-5-5` at low effort, and caches each
chapter PDF so follow-up questions on the same chapter cost much less. To lower the cost
per question, set `ANTHROPIC_MODEL=claude-haiku-5-5` in `.env`. Answers that the model
declines are retried on a fallback model automatically (server-side fallback is on).
Generated notes and practice questions are cached on the server per chapter. The server
allows 40 questions per 10 minutes per device (downloads and progress backups have their
own, larger allowance).

**What the server does**

| Endpoint | Used for |
|---|---|
| `/api/ask` | Chat answers from the chapter. The app also sends the student's last few wrong practice answers, so the teacher can clear up those gaps. |
| `/api/notes` | One-minute notes for a chapter. |
| `/api/quiz` | 8 new tap-to-answer practice questions for any chapter. |
| `/api/check` | Marks a short written answer: correct, partly or not yet, with a tip. |
| `/api/doubt` | Photo doubts: reads the photo, explains the question step by step, or finds the mistake in the student's working. Photos up to about 4 MB (JPG, PNG, WebP). |
| `/api/lesson` | A guided class for a chapter (warm-up, 6 to 10 steps each with a check question and a simpler explanation, recap, homework). Made once per chapter and cached. The app asks for it only when the phone has no notes and questions to build a class from. |
| `/api/book/<file>.pdf` | A chapter's NCERT PDF, fetched once and cached, for phones that can't reach NCERT directly. |
| `/api/pack` | Offline downloads: one chapter's notes, practice questions and ready-made answers. |
| `/api/sync` | Backs up a phone's progress and practice scores when it comes back online. |

Without the server, the app still works: bundled practice, progress and Revise today run
on the phone; the other features show a short demo message.

**Offline packs and ready-made answers.** When a student downloads a class or subject,
the app asks `/api/pack` for each chapter. Notes and practice questions are made and cached
as usual. The ready-made answers (about 50 per chapter, written from the chapter's own text)
are one larger AI call per chapter, made once and then cached for every student, so they
are **off by default**: a download then carries only answers already in the server's cache.
Two ways to make them:
- Ahead of time, with the answer-set maker. Run it first without `--yes`: it only counts
  what is still missing and prints a rough cost, and calls nothing.
  `npm run make-packs -- --catalogue ../app/assets/data/catalogue.json --class 10`
  Then add `--yes` to start. Add `--subject Mathematics` to narrow it, `--limit 5` to try a
  few chapters first, or `--skip-answers` for notes and practice only. US STEM: use
  `us_catalogue.json`. It can be stopped and run again: finished chapters are skipped.
  Rough costs from the estimate with the default model (the real cost is printed as it runs):
  Class 10 NCERT, all 122 chapters, about $91; Class 10 Maths alone about $10; with
  `ANTHROPIC_MODEL=claude-haiku-5-5` the whole of Class 10 is about $2.30, with simpler answers.
- Or on demand: set `PACK_ANSWERS_ON_REQUEST=1`, and the first download of each chapter
  makes them.

`--export answers-10.json` writes the cached answers for the chosen chapters in the app's
`assets/data/answers.json` format, so you can also ship them inside the app.
Keep the cache on lasting storage (`CACHE_DIR` on a disk or volume), because Cloud Run's
`/tmp` is wiped on restart; progress backups and consent records are kept there too.

The app already carries a pilot set written by hand: 812 answers for all 27 chapters of
Class 10 Maths and Science (about 30 per chapter). They were written from the syllabus,
not checked line by line against the latest books, so have a teacher look them over.

**Offline on the phone.** Offline voice questions use Android's on-device speech
recognition, which needs the phone's offline speech pack for English (Settings > Google >
Voice > Offline speech recognition, or the phone's own voice input settings). Spoken
answers use the phone's text-to-speech voice. Photographed questions are read on the
phone with Google ML Kit (Latin script, bundled in the app, about 4 MB extra); the photo
is also saved and sent to the teacher when online. YouTube videos are not saved for
offline use; offline, the avatar reads the chapter's notes aloud instead.

## 4. Videos

Videos live in `assets/data/videos.json`, keyed by chapter id:
```
"10-jesc1-1": [
  {"youtubeId": "abc123XYZ00", "title": "Chemical Reactions and Equations", "channel": "Channel name"}
]
```
The chapter id is `class-bookcode-chapterNo`; find it in `assets/data/catalogue.json`.
The `youtubeId` is the part after `v=` in a YouTube link. 8 chapters have videos today
(Class 8 Science); every chapter also has a "Find more videos" button, which shows a YouTube search inside the app.
Nothing in the app opens an outside browser: book pages, videos and video search all stay inside it.
Prefer channels that allow embedding; a video whose owner blocks embedding shows an
error in the player.

## 5. Updating the book list

`assets/data/catalogue.json` is built from the research files in
`eduapp/catalogue_work/`. After editing those, run:
```
python3 tool/build_assets.py <path-to-eduapp-folder> assets/data
```

Known gaps (also in the research files' notes):
- PDF links follow NCERT's file names, checked against public mirrors of NCERT's book
  list, not against ncert.nic.in itself, which could not be reached from the build
  machine. Open a few from a phone before launch.
- 182 chapters have no PDF link yet (they open the book's NCERT page instead, where
  one is known): Class 4 and 5 Bansuri, Class 4 Khel Yoga, Class 6 to 8 Kriti and
  Deepakam, Class 7 and 8 Kaushal Bodh, Class 8 Khel Yatra and Exploring Society Part 2,
  Class 9 Reva, and Class 12 Antra.
- 7 books have no chapter titles yet and show "Chapter list coming soon": Class 5 Khel
  Yoga, Class 7 Khel Yatra, Class 9 Irawati and ICT, Abhivyakti aur Madhyam (11 and 12),
  and Class 12 Human Ecology and Family Sciences Part I.
- Hindi and Sanskrit titles in Classes 1 to 8 came from third-party sites; check the
  spellings against each book's first pages.

## 6. Before you publish

- `android:usesCleartextTraffic="true"` in `AndroidManifest.xml` lets the app talk to a
  test server over plain http. Remove it once the server has an https address.
- Add a privacy policy (the app records voice only while the mic button is on, and
  sends questions and photos the student chooses to your server).
- Progress and practice answers are backed up to your server (`/api/sync`, under a
  random phone id, no name or number) only for students who say they are 18 or older, or
  after a parent has agreed (see **Parental consent** below). Build with
  `--dart-define=BACKUP_PROGRESS=false` to keep progress on the phone for everyone.
- Replace the launcher icon (`flutter_launcher_icons` makes this easy).

## Parental consent (India's DPDP Act)

After sign-in the app asks the student's age once. Students who say they are 18 or older
carry on as before. For a student under 18:
- Progress and practice scores stay on the phone. Nothing is backed up yet.
- The **Parent consent** screen (also in the Home menu) shows a short notice of what is
  backed up and why, takes the parent's mobile number, and sends the parent a 6-digit code.
  The parent enters the code and ticks that they are the parent or guardian and agree.
- Then the backup starts. The server keeps a consent record in `CACHE_DIR/consent/` with the
  phone id, a one-way scrambled form of the parent's number (not the number itself), the
  last 4 digits for display, the notice version, the time, and a history of changes.
- The parent can withdraw at any time from the same screen with a new code sent to the
  same number. The server then deletes the backed-up progress, marks the record withdrawn,
  and refuses further backups from that phone. Progress on the phone itself stays.
- If you change the notice wording, raise `noticeVersion` in `consent_service.dart`; every
  child is then asked again.

Server settings (`.env`):
- `CONSENT_DEMO=1` (or mock mode) accepts the demo code **123456** and sends no SMS.
- For real codes, set `SMS_WEBHOOK_URL` (and `SMS_WEBHOOK_TOKEN` if needed). The server
  POSTs `{"to": "+91...", "text": "..."}` there; a small function at your SMS provider
  (MSG91, Twilio, Gupshup and similar) sends it. In India, commercial SMS needs DLT
  registration of your sender id and message template first.
- `CONSENT_SECRET` scrambles parents' numbers. If unset, the server makes one and saves it
  in the cache folder; set it yourself when you run more than one server.
- Pending codes are kept in the server's memory (10 minutes, 5 tries). With more than one
  server, move them to a shared store such as Redis or Firestore.

**For a lawyer to check before launch** (this is a working first version, not legal advice):
- The age question is the student's own answer. Decide whether that is enough.
- A code sent to a phone shows that someone holds that phone, not that they are the
  parent. Decide whether a stronger check (for example DigiLocker) is needed.
- Whether chat questions, voice and photos sent to the teacher server also need a parent's
  consent first. Right now only the progress backup waits for consent.
- The notice text, and Hindi and other language versions of it.
- How long to keep consent records and withdrawal history after withdrawal.
- A grievance contact and the other details the DPDP Rules ask for, in the app and the
  privacy policy.
- Data processing terms with Anthropic (AI answers), the SMS provider and the cloud host,
  and where the data is stored.

## US STEM books

The app reads OpenStax pages from `https://raw.githubusercontent.com/openstax/<book repo>/main/`
the first time a page is opened, then keeps a copy on the phone. The teacher server reads the
same pages for its answers (it accepts only `osbooks-...` repositories under the `openstax`
account, so it can't be used to fetch other sites). To bundle more chapters for offline use,
copy their `modules/<id>/index.cnxml` files into `assets/stem/<id>.cnxml`. To change which
books are used for which grade, edit `assets/data/us_catalogue.json` (each book has its
repository, licence and chapters with section module ids). Licence notes are in README.md.
