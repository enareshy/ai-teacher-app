// Runs the server in mock mode and checks the progress backup and the parent page.
// Run with: npm test (in backend/).
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";

const PORT = 8000 + Math.floor(Math.random() * 900);
const BASE = `http://127.0.0.1:${PORT}`;
let server, dir;

before(async () => {
  dir = await mkdtemp(path.join(tmpdir(), "ai-teacher-"));
  server = spawn(process.execPath, ["server.mjs"], {
    cwd: path.join(import.meta.dirname, ".."),
    env: { ...process.env, MOCK_MODE: "1", CACHE_DIR: dir, PORT: String(PORT), FIREBASE_PROJECT_ID: "", APP_TOKEN: "" },
    stdio: "ignore",
  });
  for (let i = 0; i < 50; i++) {
    try {
      if ((await fetch(`${BASE}/health`)).ok) return;
    } catch {}
    await new Promise((r) => setTimeout(r, 100));
  }
  throw new Error("server did not start");
});
after(async () => {
  server?.kill();
  await rm(dir, { recursive: true, force: true });
});

const post = async (url, body) => {
  const r = await fetch(BASE + url, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
  return { status: r.status, body: await r.json() };
};

const subject = {
  name: "Science", total: 13, mastered: 1, practised: 2, read: 1, right: 8, tried: 10,
  answersWeek: 10, answersLastWeek: 0, minutesWeek: 25, minutesLastWeek: 5, minutesTotal: 30,
  videos: 2, classes: 1, ideas: 4, weak: ["Acids and bases"], last: Date.now(),
};
const backup = (at) => ({
  read: ["7-gesc1-1"], attempts: [], review: [],
  study: { "2026-12-21": { "7-gesc1-1": 1500 } },
  videos: [{ c: "7-gesc1-1", v: "abc", at }],
  rewards: { stars: 12 },
  report: {
    curriculum: "ncert", current: 7, streak: 3, stars: 12, daysWeek: 3, minutesWeek: 25,
    levels: [{ label: "Class 7", subjects: [subject] }], at,
  },
  at,
});

test("a parent sees each subject of every child they agreed for, and nothing after withdrawing", async () => {
  const parentPhone = "+919876543210";
  const kids = ["childphone01", "childphone02"];
  // Without consent, nothing is kept.
  assert.equal((await post("/api/sync", { deviceId: kids[0], progress: backup(1) })).status, 403);
  for (const deviceId of kids) {
    assert.equal((await post("/api/consent/start", { deviceId, parentPhone, purpose: "give" })).status, 200);
    const v = await post("/api/consent/verify", { deviceId, parentPhone, purpose: "give", code: "123456", noticeVersion: "2026-12-21" });
    assert.equal(v.status, 200);
    assert.equal((await post("/api/sync", { deviceId, progress: backup(Date.now()) })).body.ok, true);
  }
  // A backup from an older app (no report) is still accepted.
  assert.equal((await post("/api/sync", { deviceId: kids[1], progress: { read: [], attempts: [], review: [], at: Date.now() + 1 } })).body.ok, true);

  // Another number gets the same answer but no code works for it.
  assert.equal((await post("/parent-api/start", { parentPhone: "+919999999999" })).body.sent, true);
  assert.equal((await post("/parent-api/verify", { parentPhone: "+919999999999", code: "123456" })).status, 400);

  assert.equal((await post("/parent-api/start", { parentPhone })).body.sent, true);
  assert.equal((await post("/parent-api/verify", { parentPhone, code: "000000" })).status, 400);
  const ok = await post("/parent-api/verify", { parentPhone, code: "123456" });
  assert.equal(ok.status, 200);
  assert.equal(ok.body.children.length, 2);
  const withReport = ok.body.children.find((c) => c.report);
  assert.equal(withReport.report.levels[0].subjects[0].name, "Science");
  assert.equal(withReport.report.levels[0].subjects[0].minutesWeek, 25);
  assert.equal(ok.body.children.filter((c) => c.report === null).length, 1, "the older backup has no report yet");
  assert.equal(JSON.stringify(ok.body).includes("childphone"), false, "device ids are not shown");

  // The session refreshes without a new code, and a changed token is refused.
  assert.equal((await post("/parent-api/report", { token: ok.body.token })).body.children.length, 2);
  assert.equal((await post("/parent-api/report", { token: ok.body.token + "0" })).status, 401);

  // Withdrawing for one child removes that child from the page.
  await post("/api/consent/start", { deviceId: kids[0], parentPhone, purpose: "withdraw" });
  await post("/api/consent/verify", { deviceId: kids[0], parentPhone, purpose: "withdraw", code: "123456", noticeVersion: "2026-12-21" });
  assert.equal((await post("/parent-api/report", { token: ok.body.token })).body.children.length, 1);
});

test("the parent page escapes nothing into HTML and its script is valid", async () => {
  const html = await (await fetch(`${BASE}/parent`)).text();
  assert.match(html, /Your child's progress/);
  const script = html.slice(html.indexOf("<script>") + 8, html.indexOf("</script>"));
  assert.doesNotMatch(script, /innerHTML/);
  new Function(script); // throws on a syntax error
  assert.match(script, /replace\(\/\\D\/g/);
});
