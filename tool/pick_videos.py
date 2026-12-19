#!/usr/bin/env python3
"""Picks 2 or 3 YouTube lessons for every chapter that has notes, from trusted
channels only, and writes them to assets/data/videos.json.

How it works, using as little of YouTube's free daily allowance as it can:
1. Each trusted channel in tool/video_channels.json is looked up by @handle and
   its full list of uploads is read (1 unit for every 50 videos).
2. Every chapter is matched against those titles: the chapter's own title words
   must be in the video title, an NCERT video must not name a different class,
   and a US video can also match one of the chapter's OpenStax section titles.
3. The best few per chapter are checked with YouTube (public, embeddable, not
   age-restricted, not a Short or a live stream, 2 to 75 minutes long).
4. Up to 3 are kept per chapter, each tagged with the chapter idea it explains
   when its title names one. Chapters that already have videos keep them.

Every pick is also written to tool/video_review.tsv so a person can check it.

    YOUTUBE_API_KEY=... python3 tool/pick_videos.py            # pick
    YOUTUBE_API_KEY=... python3 tool/pick_videos.py --refresh  # recheck saved videos
    python3 tool/pick_videos.py --fixture tool/video_fixture.json  # offline test

The key is read from the environment only. It never goes into the app.
"""
import argparse
import html
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, 'assets', 'data')
CACHE = os.path.join(ROOT, 'tool', '.video_cache')
API = 'https://www.googleapis.com/youtube/v3/'
KEEP = 3          # videos per chapter
SHORTLIST = 7     # candidates checked with YouTube per chapter
PER_CHANNEL = 2   # at most this many from one channel per chapter
REUSE = 2         # one video can serve at most this many chapters (best fits first)

STOP = set('''a an the of and or in on to for with by at as from is are be its it this that these those
your our my their what how why when where which who into about over under between we you i
chapter chapters ch chap lesson lessons class std standard grade ncert cbse part full complete
explanation explained explain video videos lecture lectures intro introduction basics basic
new syllabus book textbook notes solution solutions session term unit cl l
का की के को में से है हैं और पर एक यह वह भी ने तो ही था थी थे कर एवं तथा या
पाठ अध्याय कक्षा विषय भाग व्याख्या अभ्यास सम्पूर्ण संपूर्ण एव इव सः'''.split())
NOISE = re.compile(r'\b(shorts?|live|livestream|trailer|promo|announcement|admission|result|results|'
                   r'paper|papers|sample|pyq|pyqs|marathon|giveaway|old video|last minute|'
                   r'training|webinar|workshop|orientation|tally|प्रशिक्षण|कार्यशाला|वेबिनार|'
                   r'u\d+_l\d+\w*)\b')
SOFT_NOISE = re.compile(r'\b(isl|audio ?book|audio prog\w*|mcq|mcqs|question answer|questions answers|extra questions|worksheet|'
                        r'one shot|revision|quiz|test)\b')
# Videos that say they are about another subject never fit, whatever their title words.
# Longer names come first so "political science" isn't also read as "science".
SUBJECT_WORDS = [
    ('political science', 'polsci'), ('computer science', 'cs'), ('home science', 'homesci'),
    ('information technology', 'it'), ('social science', 'sst'), ('business studies', 'bst'), ('informatics practices', 'ip'),
    ('physical education', 'pe'), ('jeev vigyan', 'bio'), ('जीव विज्ञान', 'bio'),
    ('mathematics', 'maths'), ('maths', 'maths'), ('math', 'maths'), ('गणित', 'maths'),
    ('physics', 'phy'), ('भौतिकी', 'phy'), ('chemistry', 'chem'), ('रसायन', 'chem'),
    ('biology', 'bio'), ('biotechnology', 'biotech'), ('science', 'sci'), ('विज्ञान', 'sci'),
    ('english', 'eng'), ('अंग्रेजी', 'eng'), ('hindi', 'hin'), ('हिंदी', 'hin'), ('हिन्दी', 'hin'),
    ('sanskrit', 'san'), ('संस्कृत', 'san'), ('urdu', 'urdu'), ('उर्दू', 'urdu'), ('history', 'hist'), ('इतिहास', 'hist'),
    ('geography', 'geo'), ('भूगोल', 'geo'), ('civics', 'polsci'), ('economics', 'eco'),
    ('अर्थशास्त्र', 'eco'), ('accountancy', 'acc'), ('accounts', 'acc'), ('sociology', 'soc'),
    ('psychology', 'psy'), ('sst', 'sst'), ('evs', 'evs'), ('python', 'cs'), ('cs', 'cs'),
    ('information technology', 'it'), ('ict', 'it'), ('legal studies', 'legal'),
    ('entrepreneurship', 'ent'),
]
SUBJECT_ALLOWS = {
    'Mathematics': {'maths'}, 'Science': {'sci', 'phy', 'chem', 'bio'}, 'Physics': {'phy', 'sci'},
    'Chemistry': {'chem', 'sci'}, 'Biology': {'bio', 'sci', 'biotech'}, 'Biotechnology': {'biotech', 'bio', 'sci'},
    'English': {'eng'}, 'English Elective': {'eng'}, 'Hindi': {'hin'}, 'Sanskrit': {'san'},
    'Social Science': {'sst', 'hist', 'geo', 'polsci', 'eco'}, 'History': {'hist', 'sst'},
    'Geography': {'geo', 'sst'}, 'Political Science': {'polsci', 'sst'}, 'Economics': {'eco', 'sst'},
    'Accountancy': {'acc'}, 'Business Studies': {'bst'}, 'Sociology': {'soc'}, 'Psychology': {'psy'},
    'Computer Science': {'cs', 'it'}, 'Informatics Practices': {'ip', 'cs', 'it'},
    'Information Technology': {'it', 'cs', 'ip'}, 'Home Science': {'homesci'},
    'EVS (The World Around Us)': {'evs', 'sci'}, 'Statistics': {'maths'}, 'Astronomy': {'phy', 'sci'},
    'Physical Education and Well-being': {'pe'}, 'Health and Physical Education': {'pe'},
}
# Calculus words don't belong in a chapter before calculus unless the chapter itself uses them.
CALCULUS = {'derivative', 'differentiation', 'differentiate', 'integral', 'integration', 'integrate',
            'antiderivative', 'calculu'}


PARTS = {'i': ('i', '1'), 'ii': ('ii', '2'), 'iii': ('iii', '3'), 'iv': ('iv', '4')}


def phrase_in(need, have):
    n = len(need)
    return n > 0 and any(have[i:i + n] == need for i in range(len(have) - n + 1))


OTHER_LANG = re.compile(r'\b(telugu|tamil|kannada|malayalam|marathi|bengali|bangla|gujarati|odia|oriya|punjabi|'
                        r'assamese|urdu)\b')
US_COURSES = {
    'math': re.compile(r'\b(pre-?algebra|algebra|geometry|precalculus|calculus|arithmetic|math|mathematics)\b'),
    'stats': re.compile(r'\b(statistics|probability)\b'),
    'bio': re.compile(r'\b(biology|anatomy|physiology|ecology)\b'),
    'chem': re.compile(r'\bchemistry\b'),
    'phys': re.compile(r'\bphysics\b'),
    'astro': re.compile(r'\b(astronomy|cosmology|space science|geology)\b'),
    'cs': re.compile(r'\b(python|computer science|computing|programming|intro to cs)\b'),
}
US_ALLOWS = {'us-python': {'cs'}, 'us-stats': {'stats'}, 'us-astro': {'astro', 'phys'},
             'us-cbio': {'bio'}, 'us-apbio': {'bio'}, 'us-chem': {'chem'}, 'us-phys': {'phys'},
             'us-sci': {'bio', 'chem', 'phys', 'astro'}}
US_BOILER = re.compile(r'(?i)crash ?course(?: kids| biology| astronomy| chemistry| physics| computer science|'
                       r' statistics| anatomy (?:&|and) physiology| ecology| big history)?\s*#?\s*\d*|'
                       r'python (?:programming )?tutorials?(?: for beginners)?\s*\d*\s*:?|'
                       r'\bpart\s*\d+\b|\bap bio(?:logy)?\b')


def subjects_in(title):
    t = ' ' + re.sub(r'[^\w\u0900-\u097F]+', ' ', title.lower()) + ' '
    found = set()
    for name, code in SUBJECT_WORDS:
        if ' ' + name + ' ' in t:
            found.add(code)
            t = t.replace(' ' + name + ' ', ' ')
    return found


ROMAN = {'i': 1, 'ii': 2, 'iii': 3, 'iv': 4, 'v': 5, 'vi': 6, 'vii': 7, 'viii': 8, 'ix': 9,
         'x': 10, 'xi': 11, 'xii': 12}
CLASS_RE = [
    re.compile(r'\b(?:class|std|standard|grade|cl)\s*[-:.]?\s*(\d{1,2}|xii|xi|x|ix|viii|vii|vi|v|iv|iii|ii|i)(?:st|nd|rd|th)?\b'),
    re.compile(r'\b(\d{1,2})(?:st|nd|rd|th)\s*(?:class|std|standard|grade)\b'),
    re.compile(r'कक्षा\s*[-:]?\s*(\d{1,2})'),
]
CH_RE = re.compile(r'\b(?:chapter|ch|chap|lesson)\s*[-.:#]?\s*(\d{1,2})\b|(?:पाठ|अध्याय)\s*[-:]?\s*(\d{1,2})')


def words(s):
    out = []
    # Devanagari vowel signs aren't \w, so keep them inside words ("चश्मा", not "च", "श", "म").
    for w in re.findall(r'[\w\u0900-\u0963\u0966-\u097F]+', s.lower()):
        if len(w) < 2 and not w.isdigit() and w not in ROMAN:
            continue
        if len(w) > 3 and w.endswith('s') and not w.endswith('ss'):
            w = w[:-1]
        out.append(w)
    return out


def content(s):
    return {w for w in words(s) if w not in STOP and not w.isdigit()}


def classes_in(title):
    t = title.lower()
    found = set()
    for rx in CLASS_RE:
        for m in rx.finditer(t):
            g = m.group(1)
            n = ROMAN.get(g) if not g.isdigit() else int(g)
            if n and 1 <= n <= 12:
                found.add(n)
    return found


def chapters_in(title):
    return {int(a or b) for a, b in CH_RE.findall(title.lower())}


def coverage(need, have):
    return len(need & have) / len(need) if need else 0.0


# ---------------------------------------------------------------- chapters --

def load_chapters():
    notes = json.load(open(os.path.join(DATA, 'notes.json')))
    out = []
    cat = json.load(open(os.path.join(DATA, 'catalogue.json')))
    for cl in cat['classes']:
        for s in cl['subjects']:
            for b in s['books']:
                for c in b['chapters']:
                    if c['id'] in notes:
                        out.append(dict(id=c['id'], syl='ncert', cls=cl['class'], subject=s['name'],
                                        book=b['id'], no=c['no'], title=c['title'], sections=[],
                                        labels=notes[c['id']].get('labels') or []))
    us = json.load(open(os.path.join(DATA, 'us_catalogue.json')))
    for cl in us['classes']:
        for s in cl['subjects']:
            for b in s['books']:
                for c in b['chapters']:
                    if c['id'] in notes:
                        out.append(dict(id=c['id'], syl='us', cls=cl['class'], subject=s['name'],
                                        book=b['id'], no=c['no'], title=c['title'],
                                        sections=[x['t'] for x in c.get('sections', [])],
                                        labels=notes[c['id']].get('labels') or []))
    for c in out:
        c['vocab'] = content(c['title']) | {w for x in c['sections'] + c['labels'] for w in content(x)}
    return out


# --------------------------------------------------------------------- api --

class ApiError(Exception):
    """One request YouTube would not answer; the run carries on without it."""


class YouTube:
    def __init__(self, key, fixture=None):
        self.key, self.fixture, self.units = key, fixture, 0

    def get(self, endpoint, **params):
        self.units += 100 if endpoint == 'search' else 1
        if self.fixture is not None:
            return self.fixture_get(endpoint, params)
        params['key'] = self.key
        url = API + endpoint + '?' + urllib.parse.urlencode(params)
        last = 'no answer'
        for attempt in range(6):
            try:
                with urllib.request.urlopen(url, timeout=60) as r:
                    return json.load(r)
            except urllib.error.HTTPError as e:
                body = e.read().decode('utf-8', 'replace')
                if 'quotaExceeded' in body or 'dailyLimitExceeded' in body:
                    raise SystemExit("YouTube's free daily allowance is used up. Run again tomorrow; "
                                     "lists already read are kept in tool/.video_cache.")
                if e.code in (401, 403) or 'keyInvalid' in body or 'accessNotConfigured' in body:
                    raise SystemExit(f'YouTube refused the key ({e.code}). Check the key allows '
                                     f'"YouTube Data API v3". Details: {body[:300]}')
                last = f'{e.code}: {body[:200]}'
                if e.code in (400, 404):
                    break
            except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
                last = str(e)[:200]
            time.sleep(min(2 ** attempt, 20))
        raise ApiError(f'{endpoint} ({last})')

    def fixture_get(self, endpoint, p):
        f = self.fixture
        if endpoint == 'channels':
            ch = f['channels'].get(p.get('forHandle', ''))
            if not ch:
                return {'items': []}
            return {'items': [{'id': ch['id'], 'snippet': {'title': ch['title']},
                               'contentDetails': {'relatedPlaylists': {'uploads': 'UU' + ch['id']}}}]}
        if endpoint == 'search':
            return {'items': [{'id': {'videoId': x['id']}, 'snippet': {'title': x['title'], 'channelId': x['ch'],
                                                                     'channelTitle': x.get('chTitle', '')}}
                              for x in f.get('search', {}).get(p['q'], [])]}
        if endpoint == 'playlists':
            return {'items': [{'id': x['id'], 'snippet': {'title': x['title']}}
                              for x in f.get('playlists', {}).get(p['channelId'], [])]}
        if endpoint == 'playlistItems' and p['playlistId'] in f.get('playlist_items', {}):
            return {'items': [{'snippet': {'title': v['title'], 'resourceId': {'videoId': v['id']}}}
                              for v in f['playlist_items'][p['playlistId']]]}
        if endpoint == 'playlistItems':
            ch = next(c for c in f['channels'].values() if 'UU' + c['id'] == p['playlistId'])
            return {'items': [{'snippet': {'title': v['title'], 'description': v.get('description', ''),
                                           'resourceId': {'videoId': v['id']}}} for v in ch['videos']]}
        if endpoint == 'videos':
            ids = p['id'].split(',')
            items = []
            for ch in f['channels'].values():
                for v in ch['videos']:
                    if v['id'] in ids and not v.get('gone'):
                        items.append({'id': v['id'], 'snippet': {'title': v['title'], 'channelTitle': ch['title'],
                                                                 'liveBroadcastContent': 'none'},
                                      'contentDetails': {'duration': v.get('duration', 'PT10M'),
                                                         'contentRating': v.get('rating', {})},
                                      'status': {'embeddable': v.get('embeddable', True), 'privacyStatus': 'public',
                                                 'uploadStatus': 'processed'}})
            return {'items': items}
        raise KeyError(endpoint)


def cached(name, days, make):
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, re.sub(r'[^\w.-]', '_', name) + '.json')
    if os.path.exists(path) and time.time() - os.path.getmtime(path) < days * 86400:
        return json.load(open(path))
    data = make()
    json.dump(data, open(path, 'w'))
    return data


def channel_uploads(yt, conf, use_cache):
    key = conf.get('handle') or conf['id']

    def make():
        if conf.get('handle'):
            r = yt.get('channels', part='snippet,contentDetails', forHandle=conf['handle'])
        else:
            r = yt.get('channels', part='snippet,contentDetails', id=conf['id'])
        if not r.get('items'):
            return None
        it = r['items'][0]
        uploads = it['contentDetails']['relatedPlaylists']['uploads']
        vids, note = playlist_videos(yt, uploads)
        return dict(id=it['id'], title=it['snippet']['title'], videos=vids, note=note)
    return cached('uploads-' + key, 7, make) if use_cache else make()


def playlist_videos(yt, playlist_id):
    vids, token, note = [], None, ''
    while True:
        q = dict(part='snippet', playlistId=playlist_id, maxResults=50)
        if token:
            q['pageToken'] = token
        try:
            page = yt.get('playlistItems', **q)
        except ApiError as e:
            if not vids:
                raise
            note = f'stopped after {len(vids)} videos: {e}'
            break
        for x in page.get('items', []):
            sn = x['snippet']
            vid = (sn.get('resourceId') or {}).get('videoId')
            if vid:
                vids.append(dict(id=vid, title=sn['title'], description=(sn.get('description') or '')[:300]))
        token = page.get('nextPageToken')
        if not token:
            break
    return vids, note


def channel_playlists(yt, channel_id, wanted, use_cache, max_units):
    """Videos from the channel's own playlists whose titles fit chapters still without videos.
    YouTube lists only a channel's newest 20,000 uploads, so older lessons are reached this way."""
    def make():
        out, token = [], None
        while True:
            q = dict(part='snippet', channelId=channel_id, maxResults=50)
            if token:
                q['pageToken'] = token
            page = yt.get('playlists', **q)
            out += [dict(id=x['id'], title=x['snippet']['title']) for x in page.get('items', [])]
            token = page.get('nextPageToken')
            if not token:
                break
        return out
    lists = cached('playlists-' + channel_id, 7, make) if use_cache else make()
    vids, read, skipped = [], 0, 0
    for pl in lists:
        if not wanted(pl['title']):
            continue
        path = os.path.join(CACHE, 'pl-' + re.sub(r'[^\w.-]', '_', pl['id']) + '.json')
        fresh = use_cache and os.path.exists(path) and time.time() - os.path.getmtime(path) < 7 * 86400
        if not fresh and yt.units >= max_units:
            skipped += 1
            continue
        try:
            got = cached('pl-' + pl['id'], 7, lambda: playlist_videos(yt, pl['id'])[0]) if use_cache \
                else playlist_videos(yt, pl['id'])[0]
        except ApiError:
            continue
        read += 1
        vids += got
    return vids, read, skipped


def minutes(iso):
    m = re.fullmatch(r'P(?:(\d+)D)?T?(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?', iso or '')
    if not m:
        return 0
    d, h, mi, s = (int(x or 0) for x in m.groups())
    return d * 1440 + h * 60 + mi + s / 60


def details(yt, ids, strict=False):
    """videoId -> {title, channel, minutes} for videos a student can watch in the app."""
    ok = {}
    ids = list(dict.fromkeys(ids))
    for i in range(0, len(ids), 50):
        try:
            r = yt.get('videos', part='snippet,contentDetails,status', id=','.join(ids[i:i + 50]), maxResults=50)
        except ApiError as e:
            if strict:
                raise SystemExit(f'YouTube did not answer, so nothing was changed: {e}')
            print(f'Skipped a batch of {len(ids[i:i + 50])} videos: {e}', flush=True)
            continue
        for it in r.get('items', []):
            st, cd, sn = it.get('status', {}), it.get('contentDetails', {}), it.get('snippet', {})
            if not st.get('embeddable') or st.get('privacyStatus') != 'public':
                continue
            if st.get('uploadStatus', 'processed') != 'processed':
                continue
            if (cd.get('contentRating') or {}).get('ytRating') == 'ytAgeRestricted':
                continue
            if sn.get('liveBroadcastContent', 'none') != 'none':
                continue
            mins = minutes(cd.get('duration'))
            if not 2 <= mins <= 75:
                continue
            ok[it['id']] = dict(title=sn.get('title', ''), channel=sn.get('channelTitle'), minutes=round(mins))
    return ok


# ---------------------------------------------------------------- matching --

def score(ch, v):
    """How well a video title fits a chapter, or None when it doesn't fit."""
    title = v['title']
    low = title.lower()
    if NOISE.search(low) or '#short' in low:
        return None
    if ch['syl'] == 'us':
        # "What is a variable? | Introduction to algebra | Khan Academy" is algebra, not Python.
        named = {k for k, rx in US_COURSES.items() if rx.search(low)}
        allowed = US_ALLOWS.get(re.sub(r'\d+$', '', ch['book']), {'math', 'stats'})
        if named and not named & allowed:
            return None
        # Series names and channel tags aren't about the topic: "The Sun: Crash Course Astronomy #10".
        title = US_BOILER.sub(' ', title.split('|')[0])
    have = content(title)
    need = content(ch['title'])
    # Subject words that are part of the chapter's own title ("The Science of Music") don't count.
    named = subjects_in(title) - subjects_in(ch['title'])
    allowed = SUBJECT_ALLOWS.get(ch['subject'], set())
    if named and not named & allowed:
        return None
    if ch['subject'] in ('Hindi', 'Sanskrit') and re.search(r'[\u0600-\u06FF]', title):
        return None   # the Urdu edition of a Hindi lesson
    if have & ch.get('avoid', set()):
        return None
    if ch['syl'] == 'us' and have & CALCULUS and not ch['vocab'] & CALCULUS:
        return None
    if 'linear algebra' in low:
        return None
    s = 0.0
    if ch['syl'] == 'ncert':
        cls = classes_in(title)
        if cls and ch['cls'] not in cls:
            return None
        if not need:
            return None
        cov = coverage(need, have)
        nums = chapters_in(title)
        if len(need) >= 3:
            if cov < 0.6:
                return None
        elif cov < 1:
            return None
        if not cls and (len(need) < 3 or cov < 0.8):
            return None
        if len(need) == 1 and not (cls or ch['no'] in nums):
            return None
        main = re.sub(r'\([^)]*\)', ' ', ch['title'])
        if main != ch['title'] and content(main) and coverage(content(main), have) < 0.5:
            return None   # "परिवार (चित्र और बातचीत)" needs परिवार, not just the bracketed part
        tail = re.split(r'\s[–—-]\s|:\s', ch['title'])
        if len(tail) > 1 and content(tail[-1]) and coverage(content(tail[-1]), have) < 0.5:
            return None   # "Skills of Sports – Table Tennis" must not take the Athletics video
        tw, vw = words(ch['title']), words(title)
        if nums and ch['no'] not in nums and not phrase_in(tw, vw):
            return None   # names another chapter and doesn't carry this chapter's full title
        part = tw[-1] if tw and tw[-1] in PARTS else None
        if part and not any(phrase_in(tw[:-1] + [x], vw) for x in PARTS[part]):
            return None   # "House of Hundreds - I" must not take "House of Hundreds II"
        s = cov + (0.3 if cls else 0) + (0.2 if ch['no'] in nums else 0) - (0.3 if nums and ch['no'] not in nums else 0)
    else:
        cov = coverage(need, have) if len(need) >= 2 else (1.0 if need and need <= have and len(have) <= 4 else 0)
        best = 0.0
        for sec in ch['sections']:
            st = content(sec)
            if len(st) >= 2:
                c = coverage(st, have)
                if c >= 0.75 and len(have - st - need) <= 4:
                    best = max(best, c)
            elif len(st) == 1 and st <= have and len(have) <= 3:
                best = max(best, 0.8)
        if cov < 0.75 and best < 0.75:
            return None
        # Most of the video title's own words must belong to this chapter, so a
        # maths video called "Graphs of functions" can't land in a Python chapter.
        if not have or len(have & ch['vocab']) / len(have) < 0.75:
            return None
        s = max(cov, best)
    if ' '.join(words(ch['title'])) in ' '.join(words(title)):
        s += 0.1
    if SOFT_NOISE.search(low):
        s -= 0.15
    return round(s, 3)


def idea_for(ch, title):
    have = content(title)
    best, at = 0.0, None
    for i, lab in enumerate(ch['labels']):
        need = content(lab)
        if len(need) >= 1:
            c = coverage(need, have)
            if c > best and (c >= 0.67 if len(need) >= 2 else c == 1):
                best, at = c, i
    return at


def channel_allows(ch_conf, chapter):
    books = ch_conf.get('books')
    return not books or any(chapter['book'].startswith(b) for b in books)


def search_query(ch):
    if ch['syl'] == 'us':
        return f"{ch['title']} {ch['subject']}"
    return f"Class {ch['cls']} {ch['subject']} {ch['title']} NCERT"


def searched(chapter_id):
    path = os.path.join(CACHE, 'search-' + chapter_id + '.json')
    if os.path.exists(path) and time.time() - os.path.getmtime(path) < 30 * 86400:
        return json.load(open(path))
    return None


def search_missing(yt, args, missing, trusted):
    """One YouTube search per chapter still without videos (100 units each), kept 30 days.
    Only results from the trusted channels count; the others are listed so a person can judge them."""
    os.makedirs(CACHE, exist_ok=True)
    todo = [c for c in missing if searched(c['id']) is None]
    done, others = 0, {}
    for ch in todo:
        if done >= args.search or yt.units + 100 > args.max_units:
            break
        try:
            r = yt.get('search', part='snippet', q=search_query(ch), type='video', safeSearch='strict',
                       videoEmbeddable='true', videoSyndicated='true', maxResults=25,
                       relevanceLanguage='hi' if ch['subject'] in ('Hindi', 'Sanskrit') else 'en')
        except ApiError as e:
            print(f'Search skipped for {ch["id"]}: {e}', flush=True)
            continue
        hits = []
        for it in r.get('items', []):
            sn = it.get('snippet', {})
            vid = (it.get('id') or {}).get('videoId')
            if vid and sn.get('liveBroadcastContent', 'none') == 'none':
                hits.append(dict(id=vid, title=html.unescape(sn.get('title', '')), ch=sn.get('channelId'),
                                 chTitle=sn.get('channelTitle', '')))
        json.dump(hits, open(os.path.join(CACHE, 'search-' + ch['id'] + '.json'), 'w'), ensure_ascii=False)
        done += 1
        for h in hits:
            if h['ch'] not in trusted:
                k = (h['ch'], h['chTitle'])
                others[(k[0], ' '.join(k[1].split()))] = others.get((k[0], ' '.join(k[1].split())), 0) + 1
    left = len(todo) - done
    out = [f'- Searched YouTube for {done} chapters still without videos; {left} left for later runs']
    top = sorted(others.items(), key=lambda x: -x[1])[:25]
    if top:
        out.append('- Other channels that came up most in these searches:')
        out += [f'  - {t} ({i}): {n}' for (i, t), n in top]
    return out


def pick(args, yt):
    conf = json.load(open(os.path.join(ROOT, 'tool', 'video_channels.json')))
    chapters = load_chapters()
    have_now = json.load(open(os.path.join(DATA, 'videos.json')))['videos']
    gap = {}   # class -> subject codes of NCERT chapters still without videos
    for ch in chapters:
        if ch['syl'] == 'ncert' and (args.replace or not have_now.get(ch['id'])):
            gap.setdefault(ch['cls'], set()).update(SUBJECT_ALLOWS.get(ch['subject'], {'other'}))
    all_codes = set().union(*gap.values()) if gap else set()

    def wanted(pl_title):
        cls, subj = classes_in(pl_title), subjects_in(pl_title)
        if cls:
            return any(c in gap and (not subj or subj & gap[c] or 'other' in gap[c]) for c in cls)
        return bool(subj & all_codes)
    pools = {}
    report = []
    trusted = {}   # channel id -> (title, settings); search results from other channels are never used
    for syl in ('ncert', 'us'):
        pools[syl] = []
        for c in conf[syl]:
            label = c.get('handle') or c.get('name') or c.get('id')
            print(f'Reading {label} ...', flush=True)
            try:
                up = channel_uploads(yt, c, not args.no_cache)
            except ApiError as e:
                report.append(f'- Could not read {label} this time: {e}')
                continue
            if not up:
                report.append(f'- Not found on YouTube: {label} ({c.get("name", "")})')
                continue
            line = f'- {up["title"]} ({label}): {len(up["videos"])} videos read'
            vids = up['videos']
            if c.get('playlists'):
                try:
                    more, read, skipped = channel_playlists(yt, up['id'], wanted, not args.no_cache, args.max_units)
                except ApiError as e:
                    more, read, skipped = [], 0, 0
                    line += f'; playlists not read: {e}'
                known = {v['id'] for v in vids}
                extra = [v for v in more if v['id'] not in known and not known.add(v['id'])]
                vids = vids + extra
                line += f', plus {len(extra)} older ones from {read} playlists'
                if skipped:
                    line += f' ({skipped} playlists left for the next run, to stay inside the daily allowance)'
            report.append(line + (f' ({up["note"]})' if up.get('note') else ''))
            trusted[up['id']] = (up['title'], c)
            for v in vids:
                pools[syl].append(dict(v, channel=up['title'], conf=c))
    for syl in ('ncert', 'us'):
        for c in conf.get('search_channels', {}).get(syl, []):
            trusted.setdefault(c['id'], (c.get('name', ''), c))
    # Index by word so each chapter only scores videos that share a title word.
    index = {}
    for syl, vids in pools.items():
        for n, v in enumerate(vids):
            for w in content(v['title']):
                index.setdefault((syl, w), set()).add(n)

    out_path = os.path.join(DATA, 'videos.json')
    current = json.load(open(out_path))
    videos = current['videos']
    bl_path = os.path.join(ROOT, 'tool', 'video_blocklist.json')
    bl = json.load(open(bl_path)) if os.path.exists(bl_path) else {}
    blocked, blocked_any, avoid = bl.get('chapters', {}), bl.get('any', []), bl.get('avoid_words', {})
    blocked_channels = set(bl.get('channels', []))
    wider = bool(conf.get('search_any_channel'))
    if args.search:
        report += search_missing(yt, args, [c for c in chapters if not videos.get(c['id'])], trusted)
    shortlist = {}
    for ch in chapters:
        if videos.get(ch['id']) and not args.replace:
            continue
        no = set(blocked.get(ch['id'], [])) | set(blocked_any)
        ch['avoid'] = {w for x in avoid.get(ch['id'], []) for w in content(x)}
        keys = content(ch['title']) | {w for s in ch['sections'] for w in content(s)}
        cand = set()
        for w in keys:
            cand |= index.get((ch['syl'], w), set())
        found = []
        for x in searched(ch['id']) or []:
            if x['ch'] in trusted:
                found.append(dict(id=x['id'], title=x['title'], channel=trusted[x['ch']][0], conf=trusted[x['ch']][1]))
            elif wider and x['ch'] not in blocked_channels:
                # Allowed by the owner for chapters the trusted channels don't cover; marked in the data.
                found.append(dict(id=x['id'], title=x['title'], channel=' '.join(x.get('chTitle', '').split()),
                                  conf={'wider': True, 'channelId': x['ch']}))
        scored = []
        for v in [pools[ch['syl']][n] for n in cand] + found:
            if not channel_allows(v['conf'], ch) or v['id'] in no:
                continue
            s = score(ch, v)
            if s is None:
                continue
            if v['conf'].get('wider'):
                # Stricter for channels nobody has vetted: the title must name the class (NCERT)
                # or fit the chapter closely (US), and trusted lessons always rank first.
                if ch['syl'] == 'ncert' and ch['cls'] not in classes_in(v['title']):
                    continue
                if ch['syl'] == 'us' and s < 0.9:
                    continue
                if OTHER_LANG.search(v['title'].lower()):
                    continue   # explained in a language the app doesn't teach in
                s -= 0.5
            scored.append((s, v))
        scored.sort(key=lambda x: -x[0])
        seen = set()
        top = []
        for s, v in scored:
            if v['id'] in seen:
                continue
            seen.add(v['id'])
            top.append((s, v))
            if len(top) >= SHORTLIST:
                break
        if top:
            shortlist[ch['id']] = (ch, top)

    ok = details(yt, [v['id'] for _, top in shortlist.values() for _, v in top])
    review = ['chapter\tchapter title\tscore\tyoutubeId\tvideo title\tchannel\tminutes\tidea\tsource']
    # Best fits first across all chapters, so a video shared by several chapters
    # goes to the ones it suits most.
    allfits = sorted(((s, cid, v) for cid, (ch, top) in shortlist.items() for s, v in top if v['id'] in ok),
                     key=lambda x: -x[0])
    chosen, per, titles, used = {}, {}, {}, {}
    for s, cid, v in allfits:
        ch = shortlist[cid][0]
        d = ok[v['id']]
        got = chosen.setdefault(cid, [])
        if len(got) >= KEEP or used.get(v['id'], 0) >= REUSE:
            continue
        if per.get((cid, v['channel']), 0) >= PER_CHANNEL:
            continue
        key = ' '.join(sorted(content(d['title'])))
        if key in titles.setdefault(cid, set()):
            continue
        titles[cid].add(key)
        per[(cid, v['channel'])] = per.get((cid, v['channel']), 0) + 1
        used[v['id']] = used.get(v['id'], 0) + 1
        item = dict(youtubeId=v['id'], title=' '.join(d['title'].split()),
                    channel=' '.join((d['channel'] or v['channel']).split()), minutes=d['minutes'])
        if v['conf'].get('wider'):
            item['fromSearch'] = True
            item['channelId'] = v['conf']['channelId']
        idea = idea_for(ch, d['title'])
        if idea is not None:
            item['idea'] = idea
        got.append(item)
        review.append('\t'.join(str(x) for x in (cid, ch['title'], s, v['id'], d['title'], item['channel'],
                                                  d['minutes'], '' if idea is None else ch['labels'][idea],
                                                  'search' if v['conf'].get('wider') else 'trusted')))
    added = 0
    for cid, got in chosen.items():
        if got:
            videos[cid] = got
            added += 1
    current['videos'] = dict(sorted(videos.items()))
    extra = {}
    for got in current['videos'].values():
        for it in got:
            if it.get('fromSearch'):
                extra[it['channel']] = extra.get(it['channel'], 0) + 1
    if extra:
        report.append('- Lessons from channels outside the trusted list (marked "fromSearch" in videos.json):')
        report += [f'  - {k}: {n}' for k, n in sorted(extra.items(), key=lambda x: -x[1])]
    current['_source'] = ('Picked by tool/pick_videos.py from the trusted channels in tool/video_channels.json, '
                          'checked against each chapter title; refreshed monthly as YouTube asks. Lessons marked '
                          '"fromSearch" came from a strict safe search on other channels, for chapters the trusted '
                          'channels do not cover; add a channel id to "channels" in tool/video_blocklist.json to drop it.')
    json.dump(current, open(out_path, 'w'), ensure_ascii=False, indent=1)
    open(os.path.join(ROOT, 'tool', 'video_review.tsv'), 'w').write('\n'.join(review) + '\n')
    have = sum(1 for ch in chapters if videos.get(ch['id']))
    missing = [ch for ch in chapters if not videos.get(ch['id'])]
    lines = [f'Chapters with notes: {len(chapters)}', f'Chapters given new videos: {added}',
             f'Chapters with videos now: {have}', f'Chapters still without videos: {len(missing)}',
             f'YouTube allowance used: {yt.units} units', 'Channels:'] + report
    open(os.path.join(ROOT, 'tool', 'video_missing.txt'), 'w').write(
        '\n'.join(f"{c['id']}\t{c['title']}" for c in missing) + '\n')
    return lines


def refresh(yt):
    out_path = os.path.join(DATA, 'videos.json')
    current = json.load(open(out_path))
    ids = [v['youtubeId'] for vs in current['videos'].values() for v in vs]
    ok = details(yt, ids, strict=True)
    dropped = 0
    for cid in list(current['videos']):
        keep = []
        for v in current['videos'][cid]:
            d = ok.get(v['youtubeId'])
            if not d:
                dropped += 1
                continue
            v.update(title=d['title'], channel=d['channel'] or v.get('channel'), minutes=d['minutes'])
            keep.append(v)
        if keep:
            current['videos'][cid] = keep
        else:
            del current['videos'][cid]
    json.dump(current, open(out_path, 'w'), ensure_ascii=False, indent=1)
    return [f'Videos checked: {len(ids)}', f'Removed (gone, private or no longer embeddable): {dropped}',
            f'YouTube allowance used: {yt.units} units']


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--refresh', action='store_true', help='recheck saved videos only')
    ap.add_argument('--replace', action='store_true', help='pick again for chapters that already have videos')
    ap.add_argument('--no-cache', action='store_true')
    ap.add_argument('--fixture', help='offline test data instead of YouTube')
    ap.add_argument('--search', type=int, default=0,
                    help='search YouTube for up to this many chapters still without videos (100 units each)')
    ap.add_argument('--max-units', type=int, default=7500,
                    help='stop reading new playlists past this much of the 10,000-unit daily allowance')
    args = ap.parse_args()
    fixture = json.load(open(args.fixture)) if args.fixture else None
    key = os.environ.get('YOUTUBE_API_KEY', '')
    if not key and fixture is None:
        raise SystemExit('Set YOUTUBE_API_KEY (a YouTube Data API v3 key) first.')
    yt = YouTube(key, fixture)
    lines = refresh(yt) if args.refresh else pick(args, yt)
    text = '\n'.join(lines)
    print(text)
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        open(summary, 'a').write('## Chapter videos\n\n' + text.replace('\n', '\n\n') + '\n')


if __name__ == '__main__':
    sys.exit(main())
