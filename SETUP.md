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

**Build settings** live in `config.json`, never in the code. Copy `config.example.json`
to `config.json`, fill in what you have, and build with
`flutter build apk --release --dart-define-from-file=config.json`. `config.json` is
ignored by git. On GitHub, paste the same contents into a repository secret named
`APP_CONFIG` and the workflow uses it.

**Signing for the Play Store.** Without an upload key the build is signed with the
debug key, which is fine for testing only. To make a signed Play bundle:
1. Make a key once (keep the file and passwords safe; losing them locks you out of updates):
   `keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
2. Local builds: put `upload-keystore.jks` in `android/` and create `android/key.properties`:
   ```
   storePassword=...
   keyPassword=...
   keyAlias=upload
   storeFile=../upload-keystore.jks
   ```
   then `flutter build appbundle --release --dart-define-from-file=config.json`.
3. GitHub builds: add secrets `UPLOAD_KEYSTORE_BASE64` (`base64 -w0 upload-keystore.jks`),
   `UPLOAD_KEYSTORE_PASSWORD`, `UPLOAD_KEY_ALIAS` and `UPLOAD_KEY_PASSWORD`. Each run then
   also uploads **ai-teacher-play-bundle** (the .aab for Play).
4. Change `applicationId` in `android/app/build.gradle.kts` (now `com.vidyaai.ncert_learn`)
   to your own before the first upload; it can't change later.

## 2. Real phone sign-in with Firebase

The Firebase code is already in the app; it switches on when the settings are filled in.
1. Create a project at console.firebase.google.com.
2. Add an Android app with package name `com.vidyaai.ncert_learn` (or your own), and a
   Web app if you want the laptop version.
3. Add your signing keys' SHA-1 and SHA-256 to the Android app (debug key and upload key;
   `cd android && ./gradlew signingReport`, and Play's app-signing key from the Play
   Console). Phone sign-in needs these.
4. In **Authentication > Sign-in method**, turn on **Phone**. Add a test number
   (for example +91 99999 99999 with code 123456) to test without SMS charges. For the
   web version, add your web address under **Authorized domains**.
5. Put the values from **Project settings** into `config.json`: `FIREBASE_API_KEY`,
   `FIREBASE_APP_ID` (Android), `FIREBASE_WEB_APP_ID`, `FIREBASE_SENDER_ID`,
   `FIREBASE_PROJECT_ID`. These are not secrets; Firebase expects them in the app.
6. On the server set `FIREBASE_PROJECT_ID` to the same value. The server then refuses
   any request without a valid sign-in token.

Once set, the login screen sends real SMS codes and the "Demo mode" card disappears.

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
  `npm run make-packs -- --catalogue ../assets/data/catalogue.json --class 10`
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

To ship everything the server has made inside the app (so it works offline and in test
builds with no server), export notes, practice questions and ready answers together, then
merge them into the app's data:

    npm run make-packs -- --catalogue ../assets/data/catalogue.json --export-app made
    python3 ../tool/merge_content.py made

(These paths are for the GitHub repo, run from its `backend` folder. In the source zip,
where `app` and `backend` sit side by side, `../app/...` paths work too.)

The merge keeps chapters the app already has (add `--replace` to overwrite them) and
drops any question without four different options and a valid answer. Rough costs for
making content for every chapter, from the estimate: on `claude-haiku-5-5`, all 1,475
NCERT chapters about $28 with ready answers ($16 without), all 362 US STEM chapters about
$8 ($5 without). On the default model it is about forty times that.
Keep the cache on lasting storage (`CACHE_DIR` on a disk or volume), because Cloud Run's
`/tmp` is wiped on restart; progress backups and consent records are kept there too.

The app already carries content written by hand: study notes (summary, four key ideas
with mind-map labels and worked examples, and self-check questions) and five checked
practice questions for all 49 chapters of Class 10 Maths, Science and Social Science, plus
a few other chapters; and 812 ready answers for all 27 chapters of Class 10 Maths and
Science (about 30 per chapter). They were written from the syllabus,
not checked line by line against the latest books, so have a teacher look them over.

**Offline on the phone.** Offline voice questions use Android's on-device speech
recognition, which needs the phone's offline speech pack for English (Settings > Google >
Voice > Offline speech recognition, or the phone's own voice input settings). Spoken
answers use the phone's text-to-speech voice. Photographed questions are read on the
phone with Google ML Kit (Latin script, bundled in the app, about 4 MB extra); the photo
is also saved and sent to the teacher when online. YouTube videos are not saved for
offline use; offline, the avatar reads the chapter's notes aloud instead.

## 4. Videos

The Videos tab shows clean tiles (picture, title, length, and the chapter idea the video
explains); a tap plays the video inside the app in YouTube's privacy-enhanced player.
Links inside the player (logo, title, end-screen suggestions) do nothing. YouTube may
still show its own ads and its logo in the player; the app can't remove those.

### The YouTube key (one key, two places)

1. In Google Cloud Console, create a project, turn on **YouTube Data API v3**, and under
   Credentials create an **API key**. Restrict it to "YouTube Data API v3". It's free
   (10,000 units a day). Never put it in the app or paste it into a chat.
2. In GitHub: your repo > Settings > Secrets and variables > Actions > New repository
   secret. Name `YOUTUBE_API_KEY`, value the key.
3. On the teacher server (when you host it): add `YOUTUBE_API_KEY=` to its `.env`.

### Picked videos for every chapter

Actions tab > **Pick chapter videos** > Run workflow > mode `pick`. It reads every video
from the trusted channels in `tool/video_channels.json`, matches each chapter by its
title (an NCERT video must not name another class; a US video must fit the chapter's
OpenStax sections), checks each is public, embeddable, not age-restricted and 2 to 75
minutes long, and keeps up to 3 per chapter. The result goes to the `video-picks`
branch with `tool/video_review.tsv` (every pick, for checking) and
`tool/video_missing.txt` (chapters with no match). Merge it into `main` once checked.
A whole run uses about 1,000 to 2,000 units. The same workflow rechecks saved videos
once a month (mode `refresh`) and drops any that were removed, as YouTube's rules ask.

Lists are in `assets/data/videos.json` (chapter id to list); hand-picked entries are kept:
```
"10-jesc1-1": [
  {"youtubeId": "abc123XYZ00", "title": "Chemical Reactions and Equations", "channel": "Channel name",
   "minutes": 12, "idea": 0}
]
```
`idea` is the index of the chapter idea in its notes. The server's `CACHE_DIR/videos.json`
(same format) is used for chapters the app has none for.

### Search box

The search box in the Videos tab asks the teacher server, which joins the student's
words to the chapter's topic, uses YouTube's strict safe search, returns only videos
that can play in the app, and keeps results for 30 days so repeat searches are free.
Each new search costs 100 units, so `SEARCH_DAILY_LIMIT` (default 90) caps new searches a
day. `SEARCH_TRUSTED_ONLY=1` with `TRUSTED_CHANNELS` (channel ids) shows only those
channels.

**Without the teacher server** (free, about 10 minutes), a small Google script can answer
the search box instead, holding the key so the app never sees it:

1. Go to script.google.com and click **New project**. Name it "AI Teacher video search".
2. Delete what's in the editor and paste all of `tool/video_search_apps_script.gs`. Save.
3. Click the gear (**Project settings**) > **Script properties** > **Add script property**.
   Property `YOUTUBE_API_KEY`, value your YouTube key. Save.
4. Click **Deploy** > **New deployment** > the gear next to "Select type" > **Web app**.
   Execute as: **Me**. Who has access: **Anyone**. Click **Deploy**, allow the access it
   asks for, and copy the **Web app URL** (it ends in `/exec`).
5. In GitHub: Settings > Secrets and variables > Actions > **Variables** tab >
   New repository variable. Name `VIDEO_SEARCH_URL`, value that address. The next build
   uses it.

The script allows 15 new searches a day while the chapter-video picker is still
searching (both share the key's free allowance), and keeps each answer for 6 hours.
Raise `DAILY_LIMIT` at the top of the script to about 80 once the picker is done.

With neither, the search box looks through the lessons already in the app for the
chapter and the rest of its class and subject.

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
- Privacy policy and account deletion: the server serves `/privacy` and
  `/delete-account` pages. Set `PRIVACY_CONTACT` to the email parents can write to, and
  give Play the two addresses (`https://your-server/privacy`, `.../delete-account`).
  Students can also delete everything from **Settings > Delete my account**.
- Fill in Play's Data safety form from `DATA.md`.
- Progress and practice answers are backed up to your server (`/api/sync`, under a
  random phone id, no name or number) only for students who say they are 18 or older, or
  after a parent has agreed (see **Parental consent** below). Build with
  `BACKUP_PROGRESS=false` in `config.json` to keep progress on the phone for everyone.
- "Report this answer" saves reports to `CACHE_DIR/reports.jsonl` on the server; read it
  to fix bad answers.
- Replace the launcher icon (`flutter_launcher_icons` makes this easy).

## 7. The laptop version

The same app runs in a laptop browser with a wide layout, mouse and keyboard
(Esc goes back from a video).
- Build: `flutter build web --release --dart-define-from-file=config.json`, or download
  **ai-teacher-web** from a GitHub Actions run.
- Easiest hosting: copy `build/web` to the server and set `WEB_DIR` to that folder. The
  teacher server then serves the app at its own address, so no extra setup is needed.
- Or host `build/web` on any static host (Firebase Hosting, Netlify, Cloudflare Pages).
  Then the server must allow that address to call it (add a CORS rule).
- To try it on your own computer: `cd build/web && python3 -m http.server 8000`, then open
  http://localhost:8000.
- Known gap: NCERT book pages don't open in the web version because NCERT's site doesn't
  allow other sites to load its PDFs. Notes, the teacher, videos and practice work.
- For book pages on a laptop, use the Windows app below.

**Windows app (for testing).** The same app built for Windows. Book pages open there,
because a desktop app isn't held back by the browser rule that blocks NCERT's PDFs.
- Download **ai-teacher-windows** from a GitHub Actions run (or build on a Windows PC with
  Visual Studio 2022 and `flutter build windows --release --dart-define-from-file=config.json`).
- Unzip the whole folder and run `AITeacher.exe`. Keep the other files beside it.
- The test build isn't signed, so Windows SmartScreen says "Windows protected your PC".
  Click **More info**, then **Run anyway**. Before giving it to students, sign it with a
  code-signing certificate or publish it through the Microsoft Store.
- Videos play in Microsoft Edge WebView2, which comes with Windows 10 and 11.
- Not on Windows: taking a photo with the camera (choosing a saved photo works), real SMS
  sign-in (Firebase has no phone sign-in on Windows; the demo sign-in is used), and
  reading a photographed question with no internet. Voice input uses Windows' own
  speech recognition.
- **Test builds with no teacher server** (no `BACKEND_URL`) say so plainly and use what
  ships in the app: ready answers in Ask, notes made from the ready answers, questions with
  answers in Practice, and the picked videos. Class 10 Maths chapter 1 (Real Numbers) has
  everything, including a copy of the book chapter, so it is the one to demo. Adding your own
  AI key in **Settings > Your AI accounts** lets Ask answer anything without a server.
- If Windows says there is no network while the internet works (it can, behind some
  proxies), the app checks with a real request and stays online.

## 8. Free and paid AI teachers

**Free students** use your server and its key. Set `ANTHROPIC_MODEL=claude-haiku-5-5` for
the lowest cost per question; ready-made answers (offline packs) cost nothing per
student once made. The model is a setting, so you can change it any time.

**Students with their own AI subscription** can link it in **Settings > Your AI accounts**.
Two ways:
1. **Connector (no key, uses their chat app's subscription).** The server offers an MCP
   connector at `https://your-server/mcp` with the chapter list, notes, practice
   questions, ready answers and a class plan. The student adds that address as a custom
   connector in their chat app on the web:
   - Claude: Settings > Connectors > Add custom connector.
   - ChatGPT: Settings > Apps, turn on Developer mode, then create an app with the address.
   - Gemini: Settings > Connected services, then add a custom server. Reported to be
     limited to some countries and adults at first.
   - Grok: grok.com/connectors, add a custom connector.
   These menus change often; the app shows the current steps. The connector shares only
   book content, nothing personal. Turn it off with `MCP_ENABLED=0`.
2. **Own API key (inside this app).** The student pastes a key from Anthropic, OpenAI,
   Google or xAI; it is kept in the phone's secure storage and goes only to that
   company. Questions then go straight from the phone to that company, billed to the
   student. Choose which companies to offer with `AI_PROVIDERS` in `config.json`.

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
  child is then asked again. (It was raised to `2026-12-21` when the backup started to
  include study time, videos watched and the summary by subject.)

### Progress by subject and the parent page

- On the phone, **My progress** (chart button on the home screen) shows each subject of the
  student's class: chapters mastered, practised and read, first-try score, study time this
  week against last week, videos watched, classes finished, weak topics and a next step.
  Tapping a subject lists its chapters. The weekly parent report has the same summary.
  This all works offline.
- Study time counts while a chapter or a class is on screen and the app is in front (a
  stretch counts 30 minutes at most, and under 5 seconds not at all). A video counts as
  watched after 30 seconds on screen.
- With consent, the backup also carries that summary by subject (counts and topic names,
  no name). The parent opens `https://YOUR-SERVER/parent` on their own phone, enters the
  number that gave consent and a code sent to it (demo code 123456), and sees every child
  that number agreed for. The page keeps a signed session for an hour. A number that never
  gave consent gets the same "code is on its way" answer, and no text is sent.
- These routes (`/parent`, `/parent-api/...`) sit outside `/api`, because the parent's
  browser has no student sign-in. They have their own limits: 5 codes an hour per number,
  20 an hour per network address.
- Server test: `cd backend && npm test`.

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
