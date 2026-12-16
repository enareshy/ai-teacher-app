// Run it from the backend folder of the GitHub repo, where the app's data is in
// ../assets/data. (In the source zip, where app and backend sit side by side,
// use ../app/assets/data instead; either path is accepted.)
//
// Makes the teacher content for offline download packs ahead of time: study
// notes, practice questions and about 50 ready-made answers per chapter, read
// from the chapter itself and saved in the server's cache. Every student's
// download (/api/pack) then carries them.
//
// This makes AI calls, which cost money. It first prints how many chapters are
// left and a rough cost, and only starts when you add --yes. It can be stopped
// and run again: finished chapters are kept and skipped.
//
//   npm run make-packs -- --catalogue ../assets/data/catalogue.json --class 10
//   npm run make-packs -- --catalogue ../assets/data/catalogue.json --class 10 --subject Mathematics --yes
//   npm run make-packs -- --catalogue ../assets/data/us_catalogue.json --class 9 --yes
//   npm run make-packs -- --catalogue ../assets/data/catalogue.json --class 10 --export answers-10.json
//
// Options: --catalogue <file> (required), --class <n>, --subject <name>,
// --limit <n>, --skip-answers, --yes (start), --export <file> (write the ready
// answers already made for this selection, in the app's answers.json format, so
// they can also be shipped inside the app), --export-app <folder> (write the
// notes, practice questions and ready answers already made for this selection
// as notes.json, questions.json and answers.json in the app's formats; then run
// tool/merge_content.py to add them to app/assets/data).
//
//   npm run make-packs -- --catalogue ../assets/data/catalogue.json --export-app made
import fs from "node:fs/promises";
import { MOCK, cacheFile, makeAnswers, makeNotes, makeQuiz, Chapter } from "./server.mjs";

/** @param {string} name */
function arg(name) {
  const i = process.argv.indexOf(`--${name}`);
  return i > 0 ? process.argv[i + 1] : undefined;
}
const flag = (/** @type {string} */ name) => process.argv.includes(`--${name}`);

const file = arg("catalogue");
if (!file) {
  console.error("Give the app's catalogue file with --catalogue (see the top of this file).");
  process.exit(1);
}
const onlyClass = arg("class") ? Number(arg("class")) : null;
const onlySubject = arg("subject")?.toLowerCase();
const limit = arg("limit") ? Number(arg("limit")) : Infinity;
const skipAnswers = flag("skip-answers");
const model = process.env.ANTHROPIC_MODEL || "claude-opus-5-5";

// Accept both layouts: the repo (../assets/data) and the source zip (../app/assets/data).
const catFile = await fs.access(file).then(
  () => file,
  async () => {
    const other = file.includes("/app/assets/") ? file.replace("/app/assets/", "/assets/") : file.replace("/assets/", "/app/assets/");
    return fs.access(other).then(() => other, () => file);
  },
);
const cat = JSON.parse(await fs.readFile(catFile, "utf8"));
const curriculum = cat.curriculum === "us" ? "us" : "ncert";

/** @typedef {import("zod").infer<typeof Chapter>} ChapterInfo */
/** @type {{c: ChapterInfo, bookTokens: number}[]} */
const chapters = [];
for (const c of cat.classes) {
  if (onlyClass != null && c.class !== onlyClass) continue;
  for (const s of c.subjects) {
    if (onlySubject && s.name.toLowerCase() !== onlySubject) continue;
    for (const b of s.books) {
      for (const ch of b.chapters) {
        const sections = (ch.sections || []).slice(0, 12);
        const openstax = Boolean(b.repo && sections.length);
        // Rough size of the chapter the AI reads: an NCERT chapter PDF is often
        // 15 to 35 pages at about 2,000 tokens a page; OpenStax text is ~4 characters a token.
        const bookTokens = openstax
          ? Math.round(sections.reduce((/** @type {number} */ n, /** @type {any} */ x) => n + (x.s || 8000), 0) / 4)
          : ch.pdf
            ? 50_000
            : 1_000;
        chapters.push({
          bookTokens,
          c: Chapter.parse({
            chapterId: ch.id,
            classNo: c.class,
            subject: s.name,
            book: b.title,
            chapterNo: ch.no,
            chapterTitle: ch.title,
            pdfUrl: ch.pdf ?? null,
            curriculum,
            ...(openstax
              ? {
                  openstax: {
                    repo: b.repo,
                    license: b.license ?? undefined,
                    modules: sections.map((/** @type {any} */ x) => x.m),
                  },
                }
              : {}),
          }),
        });
      }
    }
  }
}
const selected = chapters.slice(0, limit);

/** @param {string} f */
const exists = (f) => fs.access(f).then(
  () => true,
  () => false,
);

const exportApp = arg("export-app");
if (exportApp) {
  /** @param {string} file */
  const read = (file) => fs.readFile(file, "utf8").then(JSON.parse, () => null);
  /** @type {Record<string, any>} */ const notes = {};
  /** @type {Record<string, any>} */ const questions = {};
  /** @type {Record<string, any>} */ const answers = {};
  for (const { c } of selected) {
    const n = await read(cacheFile(c, "notes"));
    if (n) notes[c.chapterId] = n;
    const q = await read(cacheFile(c, "quiz"));
    if (Array.isArray(q) && q.length) {
      questions[c.chapterId] = q.map((x, i) => ({ id: `${c.chapterId}.q${i + 1}`, ...x }));
    }
    const a = await read(cacheFile(c, "answers"));
    if (a) answers[c.chapterId] = a;
  }
  await fs.mkdir(exportApp, { recursive: true });
  for (const [name, data] of Object.entries({ notes, questions, answers })) {
    await fs.writeFile(`${exportApp}/${name}.json`, JSON.stringify(data, null, 1));
  }
  console.log(
    `Of ${selected.length} chapters: notes for ${Object.keys(notes).length}, questions for ${Object.keys(questions).length}, ` +
      `ready answers for ${Object.keys(answers).length}. Written to ${exportApp}/.`,
  );
  console.log(`To ship them inside the app: python3 ../tool/merge_content.py ${exportApp}`);
  process.exit(0);
}

const exportTo = arg("export");
if (exportTo) {
  /** @type {Record<string, unknown>} */
  const out = {};
  for (const { c } of selected) {
    try {
      out[c.chapterId] = JSON.parse(await fs.readFile(cacheFile(c, "answers"), "utf8"));
    } catch {
      /* not made yet */
    }
  }
  await fs.writeFile(exportTo, JSON.stringify(out));
  console.log(`Wrote ready answers for ${Object.keys(out).length} of ${selected.length} chapters to ${exportTo}.`);
  console.log("To ship them inside the app, merge them into app/assets/data/answers.json.");
  process.exit(0);
}

// What is still missing (finished parts are skipped, so the run can be resumed).
const todo = [];
for (const x of selected) {
  const need = {
    notes: !(await exists(cacheFile(x.c, "notes"))),
    quiz: !(await exists(cacheFile(x.c, "quiz"))),
    answers: !skipAnswers && !(await exists(cacheFile(x.c, "answers"))),
  };
  if (need.notes || need.quiz || need.answers) todo.push({ ...x, need });
}

// Rough prices, US dollars per million tokens: input, output, cache write, cache read.
/** @type {Record<string, number[]>} */
const PRICES = {
  "claude-opus-5-5": [4, 20, 5, 0.2],
  "claude-sonnet-5-5": [2, 10, 2.5, 0.1],
  "claude-haiku-5-5": [0.1, 0.5, 0.125, 0.01],
};
const [pin, pout, pwrite, pread] = PRICES[model] || PRICES["claude-opus-5-5"];
let dollars = 0;
for (const { bookTokens, need } of todo) {
  const prompt = bookTokens + 2_000;
  // Output tokens per call (with thinking): notes (with Hindi), questions, ready answers.
  const calls = [need.notes ? 4_000 : 0, need.quiz ? 5_000 : 0, need.answers ? 16_000 : 0].filter((n) => n > 0);
  // The first call writes the chapter to the prompt cache; the others read it.
  calls.forEach((out, i) => {
    dollars += ((i === 0 ? prompt * pwrite : prompt * pread) + 300 * pin + out * pout) / 1e6;
  });
}
console.log(
  `${selected.length} chapters selected, ${todo.length} still to make` +
    `${skipAnswers ? " (notes and questions only)." : " (notes, questions and about 50 ready answers each)."}`,
);
console.log(
  `Rough cost with ${model}: about $${dollars.toFixed(2)}` +
    ` (about $${todo.length ? (dollars / todo.length).toFixed(2) : "0"} a chapter; the real cost depends on chapter length).`,
);
if (!flag("yes")) {
  console.log("Nothing was made. Add --yes to start.");
  process.exit(0);
}
if (MOCK) {
  console.error("The server is in mock mode (no AI key), so there is nothing real to make. Set the key in .env first.");
  process.exit(1);
}

let done = 0;
let failed = 0;
async function worker() {
  for (;;) {
    const x = todo.shift();
    if (!x) return;
    const c = x.c;
    try {
      // Notes first, so the chapter is in the prompt cache for the other two.
      const notes = await makeNotes(c);
      /** @type {Promise<unknown>[]} */
      const rest = [makeQuiz(c)];
      if (!skipAnswers) rest.push(makeAnswers(c));
      const got = [notes, ...(await Promise.all(rest))];
      if (got.some((v) => !v)) failed++;
    } catch (err) {
      failed++;
      console.error(`${c.chapterId}: ${err instanceof Error ? err.message : err}`);
    }
    done++;
    console.log(`${done} done, ${failed} with something missing (latest: ${c.chapterId} ${c.chapterTitle})`);
  }
}
await Promise.all([worker(), worker()]);
console.log(`Finished: ${done} chapters, ${failed} with something missing. Run again to retry those; finished parts are kept.`);
