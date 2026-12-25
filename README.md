# AI Teacher: free NCERT and US STEM learning app (Android, Flutter)

Every NCERT textbook for Classes 1 to 12 (English medium, 2026-27 books), with an AI
teacher that answers from the chapter itself, by chat and by voice, with an animated
talking avatar, plus hand-picked YouTube videos played inside the app.

Learning features: checked practice with hints (Practice tab), chapter progress that the
teacher can see, a 5-minute **Revise today** set on Home that works offline, and
**photo doubts** (photograph a question or your working and the teacher explains it).

Two syllabuses: the student first picks **India (NCERT)** or **US STEM**, then the class or
grade. US STEM uses 13 OpenStax open textbooks (Grades 7 to 12 maths, biology, chemistry,
physics, statistics, calculus, astronomy and Python), read page by page inside the app with
proper maths, pictures and worked answers. Grades 1 to 6, and middle-school science, are
topic lists taught by the AI teacher, because no open textbook covers them that may be used
here (see "Licences" below). Practice, progress, revision and photo doubts work the same in both.

**Works offline.** Download a class or a subject (the size is shown first, and downloads
can be managed and deleted). A downloaded chapter keeps its book pages or PDF, pictures,
notes, practice questions and about 50 ready-made teacher answers. Offline, the teacher
matches a typed or spoken question to the closest ready answer, voice uses the phone's own
speech recognition and voice, the avatar reads the chapter notes aloud in place of videos,
and a photographed question is read on the phone. Anything it can't answer is saved and
sent when the phone is back online, together with progress and practice scores.

**Parent consent.** After sign-in the app asks the student's age. For students under 18,
progress stays on the phone until a parent agrees with a code sent to the parent's phone
(demo code 123456 until SMS is set up). The parent can withdraw later, which deletes the
server's copy. Class 10 Maths and Science already carry about 30 ready answers per chapter
inside the app; the server's answer-set maker fills in other classes once the AI key is added.

**Guided classes.** Every chapter has a Start class button. The avatar teacher runs the
class the way a good classroom teacher does: a warm-up on the basics from the chapter before,
short steps with the main line on a board, a quick question after each step (with a simpler
explanation and one more try when it's missed), a pause for doubts in the middle and at the
end, a recap of the key points, and homework that comes back in Revise today. Students earn
stars for right answers and finished classes and keep a daily streak. A plan card on Home
suggests the next class and a weak topic to practise, and the menu has a weekly report for
parents. Classes work offline from the chapter's notes and practice questions; for other
chapters the server makes one. These are general teaching methods; the comparison with
Oda Class that led to them is in a separate shared doc.

**Notes and games.** The Notes tab shows each chapter as bright swipe cards (a summary card,
one card per key idea with a worked example, and a quick win at the end), as a mind map that
fills in as ideas are learned, or as a plain list. Listen has the avatar teacher read the notes
aloud in English or Hindi. The quick win is 3 questions that earn stars once a day per chapter.
Stars add up to levels (Beginner to Legend), there is a daily goal of 10 stars, and 17 badges
pop up with a banner when earned. All of it is private to the device: there is no leaderboard,
nothing to buy and no ads.

**Chapter map and boss battles (every NCERT chapter).** Each NCERT subject has a map (the card at
the top of its chapter list): every book is a winding path of chapter "worlds". In each book chapter 1
is open, and each chapter opens the next once it is finished: its boss beaten, its practice mastered,
or its Play game won. Each chapter ends in a boss battle (also on its Practice tab): 8 questions against
the clock with 3 hearts, built on the phone from the chapter's practice questions (5 per chapter, 15 in most chapters of Classes 6 to 12), its 4 key ideas
and its ready answers, with the student's weak topics and not-yet-right questions picked first. A win
pays 10 stars plus 2 per heart left (later wins pay only what they add) and a crown on the map; there
are four boss badges. 1,503 of the 1,513 NCERT chapters have a boss; Class 9 Hindi *Reva* (10 chapters)
has no questions yet, so its worlds open by reading. The map is only a game: every chapter can still
be studied from the chapter list. Code in `lib/play/boss.dart`, `boss_screen.dart`, `chapter_map.dart`.

**More practice questions.** The "Make practice questions" workflow (Actions tab) writes more
questions for every chapter of one class from its NCERT pages, with `backend/make-questions.mjs`
and the `ANTHROPIC_API_KEY` repository secret, at the Message Batches API's half price. It counts the
tokens first and sends nothing if the estimate is over the limit you set (US$15 by default). New
questions land on the `more-questions` branch with `tool/question_review.tsv` for checking.

**Learn by playing (sample, 3 chapters).** Class 10 Maths ch 1 *Real Numbers* ("The Prime
Code"), Science ch 1 *Chemical Reactions and Equations* ("Kitchen Lab Detective") and Economics
ch 1 *Development* ("Mission Development") open on a **Play** tab instead of the PDF. Each is a
story with 6 or 7 levels. A level starts with a short lesson video that the app draws and
narrates itself (scenes build up while the teacher speaks, with captions, pause, replay, scene
skip and speed; the phone's Indian English voice is used when it has one), then a game:
factor tree, equation balancing, sorting, putting a proof in order, typed answers or a quiz,
with three hearts, hints after every wrong move and up to 3 stars. Every fact, number and
example comes from the 2026-27 NCERT chapter; real-world links are marked "Real world".
The lessons are JSON files in `assets/play/` (format in `lib/play/play_models.dart`), so more
chapters need only new files, plus the id in `PlayLibrary.ids`. A Home card lists them.

## What's in this folder

| Path | What it is |
|---|---|
| `lib/` | The Flutter app (Dart). |
| `lib/play/` | Play lessons: story map and levels, the narrated scene player (lesson video), the six game types, chemical formula helper. |
| `assets/play/` | One JSON file per play lesson. |
| `lib/screens/` | Sign-in, class picker, subjects, books and chapters, chapter page, video player. |
| `lib/screens/settings_screen.dart` | Profile (name, class, board, school, avatar, parent link), Settings (language, offline packs, linked AI accounts, privacy, download my data, delete account, sign out), and the AI accounts screen. |
| `lib/screens/video_screen.dart` | Plays a picked video inside the app in YouTube's privacy-enhanced player, with the chapter's other videos beside it. Links inside the player do nothing. |
| `lib/services/ai_link_service.dart` | A student's own Claude, ChatGPT, Gemini or Grok API key (secure storage on the phone) and the calls to that company. |
| `lib/services/firebase_auth_service.dart` | Real phone sign-in with Firebase; on when `config.json` has the Firebase settings. |
| `lib/widgets/read_tab.dart` | Opens the chapter PDF inside the app, and keeps a copy for offline reading. For US STEM it lists the chapter's OpenStax sections. |
| `lib/layout.dart` | Phone and tablet sizes. Tablets get wider, centred columns; in landscape (1000 wide or more) the AI teacher sits beside the chapter and the home screen uses two columns. Phones are unchanged. |
| `lib/services/pdf_loader.dart` | Gets a chapter PDF: the copy on the phone, a sample chapter inside the app (`assets/books/samples.txt`, downloaded when the APK is built), NCERT over HTTPS, then over HTTP (NCERT's certificate uses a Let's Encrypt root most phones don't trust yet), then the teacher server's `/api/book/<file>.pdf`. |
| `lib/openstax/` | US STEM book reader: reads OpenStax's source pages (CNXML), turns their maths (MathML) into rendered formulas, keeps pages for offline reading. |
| `lib/screens/section_screen.dart` | One OpenStax section, with Previous and Next and the licence credit. |
| `lib/widgets/notes_tab.dart` | Notes as swipe cards, a mind map or a list, with Listen mode (English or Hindi) and a quick win. |
| `lib/widgets/notes_views.dart` | The swipe cards, the chapter mind map and the 3-question quick win. |
| `lib/services/achievements.dart` | Levels and badges. |
| `lib/screens/badges_screen.dart` | My stars and badges: level, daily goal and every badge. |
| `lib/widgets/celebrations.dart` | The banner that pops up for a new badge, level or daily goal. |
| `lib/widgets/videos_tab.dart` | Clean video tiles (picture and title) for the chapter's picked videos, from the app or the server. |
| `lib/widgets/teacher_tab.dart` | Ask the teacher: chat, voice input (speech to text), spoken answers (text to speech), and photo doubts (camera or gallery). |
| `lib/widgets/practice_tab.dart` | Practice: tap-to-answer questions marked at once, with a hint first, and short written answers the teacher marks. Shows the chapter's progress and weak topics. |
| `lib/widgets/quiz_runner.dart` | Runs a set of questions: hint after a wrong first try, then the answer and a short explanation. |
| `lib/screens/revise_screen.dart` | Revise today: missed questions come back after 1, 3, 7 and 21 days. |
| `lib/services/progress_service.dart` | Progress kept on the phone only: chapter status (not started, read, practised, mastered), answers, revision schedule, recent mistakes for the teacher. |
| `lib/services/subject_progress.dart`, `lib/screens/progress_screen.dart` | Progress by subject (My progress): chapters, first-try score, study time, videos, classes, weak topics and the summary sent with the consented backup for the parent page (`/parent` on the server). |
| `lib/widgets/teacher_avatar.dart` | The animated teacher (drawn in code, mouth moves while she speaks). |
| `lib/offline/` | Offline: download packs (`pack_service.dart`), ready-made answer matching (`answer_matcher.dart`, `offline_teacher.dart`), saved questions and progress sync (`sync_service.dart`), on-device photo reading (`ocr_mlkit.dart`), online/offline status. |
| `lib/screens/consent_screens.dart` | Age question after sign-in, and the parent consent screen (parent's phone code, agree, withdraw and delete the backup). |
| `lib/services/consent_service.dart` | Keeps the age answer and consent status; progress is backed up only for adults or after a parent agrees. |
| `lib/screens/packs_screen.dart` | Download for offline: pick a class or subject, see the size, download, delete. |
| `lib/screens/class_screen.dart` | Guided class: warm-up, short steps with a check after each, doubt pauses, recap, homework and stars. |
| `lib/offline/lesson_plan.dart` | Builds a class from a chapter's notes and practice questions, or reads one from the server. |
| `lib/widgets/class_cards.dart` | Start class card on the chapter page, and the plan-for-today card on Home. |
| `lib/services/rewards_service.dart` | Stars, levels, badges, the daily goal, daily streak, learned ideas and finished classes, kept on the phone. Stars are only a score; nothing can be bought with them and there is no leaderboard. |
| `lib/screens/parent_report_screen.dart` | Weekly report for parents, made on the phone from the last 7 days. |
| `lib/widgets/lesson_player.dart` | Spoken lesson: the avatar reads the chapter notes aloud, line by line (used offline in place of videos). |
| `lib/widgets/offline_card.dart` | Home card for saved questions waiting to send and answers that came back. |
| `assets/data/answers.json` | Ready-made answers written in our own words: a pilot of 812 for all 27 chapters of Class 10 Maths and Science, plus samples for 7 other chapters. Downloads add about 50 per chapter from the server once its answer-set maker has run. |
| `lib/services/auth_service.dart` | Sign-in interface and the demo sign-in used until Firebase is set up. |
| `lib/services/teacher_api.dart` | Calls the teacher server. Falls back to demo answers if the server is off. |
| `assets/data/catalogue.json` | 12 classes, 161 books, 1,513 chapters, 1,314 chapter PDF links. |
| `assets/data/videos.json` | Curated videos per chapter (easy to extend, see SETUP.md). |
| `assets/data/us_catalogue.json` | US STEM: Grades 1 to 12, 362 chapters, 13 OpenStax books with their section lists and licences. |
| `assets/stem/` | Three OpenStax chapters bundled so they open offline (Physics ch. 2, Concepts of Biology ch. 1, Prealgebra ch. 1). Other chapters load from OpenStax's public source on first open. |
| `assets/data/notes.json` | Hand-written study notes for 1728 chapters: Class 1 to 9 chapters written after reading each NCERT chapter book, every Class 10 chapter (all books), and Class 11 and 12 Physics, Chemistry, Maths, Biology, English Core and Elective, Hindi Core and Elective, Sanskrit Core and Elective, Economics, Business Studies, Political Science, History, Geography (theory and practical), Sociology, Psychology, Accountancy, Computer Science, Informatics Practices, Biotechnology, Fine Arts, Home Science and Class 11 Health and PE, plus 4 Class 8 Science chapters, and all 225 US STEM chapters from the 13 OpenStax books (Grades 7 to 12), each written after reading that chapter's OpenStax source pages. Each has a summary, four ideas with mind-map labels and pictures, and two quick-win prompts. |
| `assets/data/questions.json` | 8640 practice questions (5 each for the same 1728 chapters), written in our own words. Other chapters get questions from the teacher server, or from `make-packs --export-app`. |
| `tool/build_assets.py` | Rebuilds the asset files from the catalogue research files. |
| `tool/pick_videos.py` | Picks up to 3 YouTube lessons per chapter from the trusted channels in `tool/video_channels.json`, checks each, and writes `assets/data/videos.json`. Run by the "Pick chapter videos" workflow with the `YOUTUBE_API_KEY` secret (see SETUP.md). |
| `tool/build_us_catalogue.py` | Rebuilds the US STEM catalogue from OpenStax collection files. |
| `tool/merge_content.py` | Adds notes, questions and ready answers made by `make-packs --export-app` to the app's data. |
| `.github/workflows/build-apk.yml` | Builds the APK, the laptop (web) version and, once the upload key is set, the Play bundle, on GitHub for free. |
| `windows/` | The Windows desktop app (same code). Videos there play through `lib/widgets/windows_video_player.dart`. |
| `config.example.json` | Build settings (server address, Firebase, AI companies offered). Copy to `config.json`. |
| `DATA.md` | What personal data the app and server keep, where and why (for the DPDP Act and Play's Data safety form). |
| `../backend/` | The small teacher server that holds the AI key. |

Start with **SETUP.md**.

## Licences (US STEM)

- **OpenStax** books are free under Creative Commons. Physics and Introductory Statistics are
  CC BY 4.0; the other 11 books are CC BY-NC-SA 4.0, which allows only **noncommercial** use and
  asks that adaptations are shared under the same licence. The app shows the credit OpenStax
  asks for (book title, "OpenStax", licence, openstax.org) on every chapter and page. If the app
  ever charges money or shows ads, ask OpenStax for permission first. Notes and questions that
  the AI teacher writes from an NC-SA book may count as adaptations under the same licence.
- **CK-12** is not used. Its licence allows educational use only, bars aggregators and
  for-profit offerings even when free, and bars making new content from it with automated
  tools or AI. Using CK-12 needs written permission from CK-12 (legal@ck12.org).
- Videos and NCERT books are unchanged from before.
