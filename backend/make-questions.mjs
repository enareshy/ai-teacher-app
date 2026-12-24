// Makes more tap-to-answer practice questions for every chapter of one NCERT
// class, reading each chapter's book pages, and adds them to
// assets/data/questions.json for the app's practice and boss battles.
//
// Runs on GitHub (.github/workflows/make-questions.yml) with the
// ANTHROPIC_API_KEY repository secret, through the Message Batches API, which
// costs half the usual price. Before anything is sent it counts the tokens and
// stops if the estimate is over MAX_USD.
//
//   CLASS=10 PER_CHAPTER=10 MAX_USD=15 node make-questions.mjs
//   BATCH_IDS=msgbatch_a,msgbatch_b node make-questions.mjs   (collect results of batches already sent)
//   CHAPTERS=10-jemh1-1,10-jesc1-2 ...                        (only these chapters, e.g. to redo failed ones)
//   DRY_RUN=1 ...                                             (count tokens and stop)
import fs from "node:fs/promises";
import path from "node:path";
import Anthropic from "@anthropic-ai/sdk";

const ROOT = path.resolve(import.meta.dirname, "..");
const CLASS = Number(process.env.CLASS || 10);
const PER_CHAPTER = Number(process.env.PER_CHAPTER || 10);
const MAX_USD = Number(process.env.MAX_USD || 15);
const MODEL = process.env.ANTHROPIC_MODEL || "claude-opus-5-5";
// Batch prices, US$ per million tokens (half of $4 input / $20 output for Opus 5.5).
const IN_PER_M = Number(process.env.IN_PER_M || 2);
const OUT_PER_M = Number(process.env.OUT_PER_M || 10);
// Output tokens a chapter is expected to use (thinking + 10 questions), for the estimate.
const OUT_GUESS = 3000;
const MAX_TOKENS = 8000;
const PDF_DIR = process.env.PDF_DIR || "/tmp/ncert-pdfs";
const SUMMARY = process.env.GITHUB_STEP_SUMMARY;

const log = (s) => console.log(s);
async function summary(s) {
  log(s);
  if (SUMMARY) await fs.appendFile(SUMMARY, s + "\n");
}

const client = new Anthropic();

const catalogue = JSON.parse(await fs.readFile(path.join(ROOT, "assets/data/catalogue.json"), "utf8"));
const questionsPath = path.join(ROOT, "assets/data/questions.json");
const questions = JSON.parse(await fs.readFile(questionsPath, "utf8"));

/** Every chapter of the class, with its subject and book. */
const only = new Set((process.env.CHAPTERS || "").split(",").map((x) => x.trim()).filter(Boolean));
const chapters = [];
for (const k of catalogue.classes) {
  if (k.class !== CLASS) continue;
  for (const s of k.subjects) {
    for (const b of s.books) {
      for (const c of b.chapters ?? []) {
        if (!only.size || only.has(c.id)) chapters.push({ ...c, subject: s.name, book: b.title });
      }
    }
  }
}
log(`Class ${CLASS}: ${chapters.length} chapters`);

/** Downloads a chapter PDF, keeping only a whole file. NCERT's site is slow and
 * its HTTPS certificate isn't trusted on GitHub's servers, so plain HTTP is used. */
async function pdfFor(c) {
  if (!c.pdf) return null;
  const name = c.pdf.split("/").pop();
  const file = path.join(PDF_DIR, name);
  const whole = (buf) =>
    buf.length > 1000 && buf.subarray(0, 4).toString() === "%PDF" && buf.subarray(-2048).toString("latin1").includes("%%EOF");
  try {
    const buf = await fs.readFile(file);
    if (whole(buf)) return buf;
  } catch {}
  for (let attempt = 1; attempt <= 4; attempt++) {
    try {
      const res = await fetch(c.pdf.replace(/^https:/, "http:"), {
        headers: { "User-Agent": "Mozilla/5.0 AITeacherBuild/1.0" },
        signal: AbortSignal.timeout(300_000),
      });
      const buf = Buffer.from(await res.arrayBuffer());
      if (res.ok && whole(buf)) {
        await fs.mkdir(PDF_DIR, { recursive: true });
        await fs.writeFile(file, buf);
        return buf;
      }
      log(`  ${name}: try ${attempt} gave ${res.status}, ${buf.length} bytes`);
    } catch (e) {
      log(`  ${name}: try ${attempt} failed: ${e.message}`);
    }
    await new Promise((r) => setTimeout(r, 5000 * attempt));
  }
  return null;
}

const schema = {
  type: "object",
  additionalProperties: false,
  required: ["questions"],
  properties: {
    questions: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: ["q", "options", "answer", "hint", "explain", "topic"],
        properties: {
          q: { type: "string" },
          options: { type: "array", items: { type: "string" } },
          answer: { type: "integer" },
          hint: { type: "string" },
          explain: { type: "string" },
          topic: { type: "string" },
        },
      },
    },
  },
};

const system =
  "You write practice questions for Indian school students using the NCERT textbook chapter you are given. " +
  "Everything must be correct according to the chapter. Write in your own words; do not copy the book's exercises.";

function prompt(c) {
  const have = (questions[c.id] ?? []).map((q) => `- ${q.q}`).join("\n");
  return (
    `This is Class ${CLASS} ${c.subject}, ${c.book}, chapter ${c.no}: "${c.title}".\n\n` +
    `Write ${PER_CHAPTER} new multiple-choice practice questions on this chapter. ` +
    "Each has exactly 4 short, different 'options', the index of the right one in 'answer' (0 to 3), " +
    "a 'hint' that nudges without giving the answer away, a one- or two-sentence 'explain' of why the answer is right, " +
    "and a 'topic' of two to four words naming the part of the chapter it tests. " +
    "Exactly one option must be right. Spread the questions across the whole chapter, mix easy and harder ones, " +
    "and vary which option is right. Write in the language the chapter is taught in " +
    "(Hindi for Hindi and Sanskrit chapters, English otherwise).\n\n" +
    (have ? `The app already has these questions, so do not repeat them:\n${have}\n` : "")
  );
}

function params(c, pdf) {
  return {
    model: MODEL,
    max_tokens: MAX_TOKENS,
    system,
    messages: [
      {
        role: "user",
        content: [
          {
            type: "document",
            source: { type: "base64", media_type: "application/pdf", data: pdf.toString("base64") },
            title: c.title,
          },
          { type: "text", text: prompt(c) },
        ],
      },
    ],
    output_config: { effort: "low", format: { type: "json_schema", schema } },
  };
}

/** A usable question, or null. */
function clean(x, c, existing) {
  if (!x || typeof x.q !== "string" || !Array.isArray(x.options)) return null;
  const q = x.q.trim();
  const options = x.options.map((o) => String(o).trim());
  if (!q || options.length !== 4 || options.some((o) => !o)) return null;
  if (new Set(options.map((o) => o.toLowerCase())).size !== 4) return null;
  if (!Number.isInteger(x.answer) || x.answer < 0 || x.answer > 3) return null;
  if (existing.has(q.toLowerCase())) return null;
  return {
    q,
    options,
    answer: x.answer,
    hint: String(x.hint ?? "").trim(),
    explain: String(x.explain ?? "").trim(),
    topic: String(x.topic ?? "").trim(),
  };
}

async function main() {
  let batchIds = (process.env.BATCH_IDS || "").split(",").map((s) => s.trim()).filter(Boolean);
  const byId = new Map(chapters.map((c) => [c.id, c]));
  const noPdf = [];

  if (!batchIds.length) {
    // 1. Book pages, a few at a time.
    const ready = [];
    let i = 0;
    async function worker() {
      while (i < chapters.length) {
        const c = chapters[i++];
        const pdf = await pdfFor(c);
        if (pdf) ready.push({ c, pdf });
        else noPdf.push(c);
      }
    }
    await Promise.all([worker(), worker(), worker(), worker()]);
    log(`Book pages for ${ready.length} chapters; missing for ${noPdf.length}`);

    // 2. Count the tokens and estimate the cost before sending anything.
    let inTokens = 0;
    const requests = [];
    for (const { c, pdf } of ready) {
      const p = params(c, pdf);
      const n = await client.messages.countTokens({ model: p.model, system: p.system, messages: p.messages });
      inTokens += n.input_tokens;
      requests.push({ custom_id: c.id, params: p });
    }
    const estimate = (inTokens / 1e6) * IN_PER_M + ((requests.length * OUT_GUESS) / 1e6) * OUT_PER_M;
    const worst = (inTokens / 1e6) * IN_PER_M + ((requests.length * MAX_TOKENS) / 1e6) * OUT_PER_M;
    await summary(
      `### Class ${CLASS}: ${requests.length} chapters, ${inTokens.toLocaleString()} input tokens\n` +
        `Estimated cost US$${estimate.toFixed(2)} (most it could be: US$${worst.toFixed(2)}); limit US$${MAX_USD}.`,
    );
    if (noPdf.length) await summary(`No book pages for: ${noPdf.map((c) => c.id).join(", ")}`);
    if (estimate > MAX_USD) {
      await summary(`Stopped: the estimate is over the US$${MAX_USD} limit. Nothing was sent.`);
      process.exit(2);
    }
    if (process.env.DRY_RUN) {
      await summary("Dry run: nothing was sent.");
      return;
    }

    // 3. Send in batches small enough for the 256 MB limit.
    const groups = [[]];
    let size = 0;
    for (const r of requests) {
      const s = JSON.stringify(r).length;
      if (size + s > 150e6 && groups.at(-1).length) {
        groups.push([]);
        size = 0;
      }
      groups.at(-1).push(r);
      size += s;
    }
    for (const g of groups) {
      const b = await client.messages.batches.create({ requests: g });
      batchIds.push(b.id);
      await summary(`Sent batch ${b.id} with ${g.length} chapters.`);
    }
  }

  // 4. Wait for the batches to finish.
  for (const id of batchIds) {
    for (;;) {
      const b = await client.messages.batches.retrieve(id);
      if (b.processing_status === "ended") break;
      log(`${id}: ${b.processing_status}, ${b.request_counts.processing} still working`);
      await new Promise((r) => setTimeout(r, 60_000));
    }
  }

  // 5. Read the results, check each question and add the good ones.
  let usedIn = 0;
  let usedOut = 0;
  let added = 0;
  const failed = [];
  const review = ["chapter\tquestion\tright answer\tother options\ttopic"];
  for (const id of batchIds) {
    for await (const r of await client.messages.batches.results(id)) {
      const c = byId.get(r.custom_id);
      if (!c) continue;
      if (r.result.type !== "succeeded") {
        failed.push(`${r.custom_id} (${r.result.type})`);
        continue;
      }
      const m = r.result.message;
      const u = m.usage;
      usedIn += (u.input_tokens ?? 0) + (u.cache_creation_input_tokens ?? 0) + (u.cache_read_input_tokens ?? 0);
      usedOut += u.output_tokens ?? 0;
      if (m.stop_reason !== "end_turn") {
        failed.push(`${r.custom_id} (${m.stop_reason})`);
        continue;
      }
      let data;
      try {
        data = JSON.parse(m.content.filter((b) => b.type === "text").map((b) => b.text).join(""));
      } catch {
        failed.push(`${r.custom_id} (unreadable answer)`);
        continue;
      }
      const list = questions[c.id] ?? (questions[c.id] = []);
      const existing = new Set(list.map((q) => q.q.toLowerCase()));
      let n = list.filter((q) => /\.x\d+$/.test(q.id)).length;
      for (const x of data.questions ?? []) {
        const q = clean(x, c, existing);
        if (!q) continue;
        existing.add(q.q.toLowerCase());
        n++;
        list.push({ id: `${c.id}.x${n}`, ...q });
        added++;
        const other = q.options.filter((_, k) => k !== q.answer).join(" | ");
        review.push([c.id, q.q, q.options[q.answer], other, q.topic].map((s) => s.replace(/\s+/g, " ")).join("\t"));
      }
    }
  }
  await fs.writeFile(questionsPath, JSON.stringify(questions, null, 1));
  await fs.writeFile(path.join(ROOT, "tool/question_review.tsv"), review.join("\n") + "\n");
  const cost = (usedIn / 1e6) * IN_PER_M + (usedOut / 1e6) * OUT_PER_M;
  await summary(
    `### Result\nAdded ${added} questions. Tokens used: ${usedIn.toLocaleString()} in, ${usedOut.toLocaleString()} out. ` +
      `Cost about US$${cost.toFixed(2)}.` +
      (failed.length ? `\nNot made: ${failed.join(", ")}` : ""),
  );
}

await main();
