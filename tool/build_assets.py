"""Merge the catalogue work files into the app's asset files.
Usage: python3 build_assets.py <eduapp_dir> <app_assets_dir>"""
import json, re, sys, os
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
a = json.load(open(f"{src}/catalogue_work/classes_1_8.json"))
b = json.load(open(f"{src}/catalogue_work/classes_9_12.json"))
old = json.load(open(f"{src}/ncert_catalogue.json"))
notes_old = json.load(open(f"{src}/sample_study_notes.json"))

def slug(s): return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")
classes = []
legacy = {}  # "class|subject|no" -> chapter id, for books that are the only book of the subject
for d in (a, b):
    for c in sorted(d["classes"], key=int):
        subs = []
        for s, books in d["classes"][c]["subjects"].items():
            bl = []
            for bk in books:
                bid = f"{c}-{bk.get('code') or slug(bk['title'])}"
                chs = []
                for ch in bk.get("chapters", []):
                    cid = f"{bid}-{ch['no']}"
                    chs.append({"id": cid, "no": ch["no"], "title": ch.get("title") or f"Chapter {ch['no']}", "pdf": ch.get("pdf")})
                bl.append({"id": bid, "title": bk["title"], "code": bk.get("code"), "bookPage": bk.get("book_page"),
                           "chapterCount": bk.get("chapter_count") or len(chs), "chapters": chs})
            subs.append({"name": s, "books": bl})
            if len(bl) == 1:
                for ch in bl[0]["chapters"]:
                    legacy[f"{c}|{s}|{ch['no']}"] = ch["id"]
        classes.append({"class": int(c), "subjects": subs})

cat = {"session": "2026-27", "language": "English medium", "built": "2026-12-13",
       "notes": ["PDF links follow NCERT's file names and were checked against public mirrors of NCERT's book list, not against ncert.nic.in itself.",
                 "Chapters with no pdf link open the book's NCERT page instead."],
       "classes": classes}
json.dump(cat, open(f"{out}/catalogue.json", "w"), ensure_ascii=False, separators=(",", ":"))

videos = {}
for k, vs in old.get("videos", {}).items():
    cid = legacy.get(k)
    if not cid: print("no match for video key", k); continue
    videos[cid] = [{"youtubeId": v["youtube_id"], "title": v["title"], "channel": None if v.get("channel") == "not checked" else v.get("channel")} for v in vs]
json.dump({"_how_to_add": "Key = chapter id from catalogue.json (class-bookcode-chapterNo). Value = list of {youtubeId, title, channel}.", "videos": videos},
          open(f"{out}/videos.json", "w"), ensure_ascii=False, indent=1)
notes = {}
for k, n in notes_old.items():
    cid = legacy.get(k)
    if not cid: print("no match for notes key", k); continue
    notes[cid] = n
json.dump(notes, open(f"{out}/notes.json", "w"), ensure_ascii=False, indent=1)
nb = sum(len(s["books"]) for c in classes for s in c["subjects"])
nc = sum(len(bk["chapters"]) for c in classes for s in c["subjects"] for bk in s["books"])
print("classes", len(classes), "books", nb, "chapters", nc, "videos for", len(videos), "chapters; notes", len(notes))
