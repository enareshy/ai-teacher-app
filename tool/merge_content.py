#!/usr/bin/env python3
"""Adds AI-made chapter content to the app's bundled data.

Takes the folder written by `make-packs --export-app <folder>` (notes.json,
questions.json, answers.json) and merges it into assets/data. Chapters that
already have content in the app are kept as they are unless --replace is given.
Questions that don't have four different options and a valid answer are dropped.

    python3 tool/merge_content.py backend/made
    python3 tool/merge_content.py backend/made --replace
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, '..', 'assets', 'data')


def load(path):
    try:
        with open(path, encoding='utf-8') as f:
            return json.load(f)
    except FileNotFoundError:
        return {}


def good_question(q):
    opts = q.get('options') or []
    return (isinstance(q.get('q'), str) and q['q'].strip() and len(opts) == 4
            and len(set(opts)) == 4 and isinstance(q.get('answer'), int) and 0 <= q['answer'] < 4)


def good_notes(n):
    return isinstance(n.get('summary'), str) and n['summary'].strip() and n.get('ideas')


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    if not args:
        print(__doc__)
        sys.exit(1)
    src, replace = args[0], '--replace' in sys.argv
    for name, check in (('notes', good_notes), ('questions', None), ('answers', None)):
        made = load(os.path.join(src, f'{name}.json'))
        target = os.path.join(DATA, f'{name}.json')
        have = load(target)
        added = skipped = 0
        for cid, value in made.items():
            if cid in have and not replace:
                skipped += 1
                continue
            if name == 'questions':
                value = [q for q in value if good_question(q)]
                if not value:
                    continue
            elif check and not check(value):
                continue
            have[cid] = value
            added += 1
        with open(target, 'w', encoding='utf-8') as f:
            json.dump(have, f, ensure_ascii=False, indent=1)
        print(f'{name}: added {added}, kept {skipped} the app already had, now {len(have)} chapters')


if __name__ == '__main__':
    main()
