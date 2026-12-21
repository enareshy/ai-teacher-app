/**
 * Video search for the AI Teacher app, as a free Google Apps Script web app.
 *
 * Why: the app must never carry the YouTube key. This small script holds the key
 * in its own settings and answers the app's search box. It needs no server, no
 * card and no Google Cloud billing. Steps are in SETUP.md, section 4.
 *
 * What it does for each search:
 *  - joins the student's words to the chapter's topic, so results stay on the chapter;
 *  - asks YouTube with strict safe search, embeddable videos only, no live streams or Shorts;
 *  - remembers each answer for 6 hours, so repeat searches cost nothing;
 *  - stops after DAILY_LIMIT new searches a day, so the free YouTube allowance
 *    (10,000 units a day, 100 per search) is never used up.
 *
 * The app sends: ?q=<student's words>&topic=<class, subject and chapter>&chapter=<id>
 * It gets back: {"videos":[{"youtubeId","title","channel"}], "reason": optional}
 */

// New YouTube searches allowed each day. The chapter-video picker on GitHub also uses
// the same key's allowance, up to about 8,000 units a day while it is still searching
// chapters, so keep this at 15 until that finishes, then raise it to about 80.
var DAILY_LIMIT = 15;

function doGet(e) {
  var p = (e && e.parameter) || {};
  var q = clean_(p.q).slice(0, 60);
  var topic = clean_(p.topic).slice(0, 120);
  if (!q) return out_({ videos: [], reason: 'error' });

  var props = PropertiesService.getScriptProperties();
  var key = props.getProperty('YOUTUBE_API_KEY');
  if (!key) return out_({ videos: [], reason: 'no-key' });

  var cache = CacheService.getScriptCache();
  var digest = Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, topic + '|' + q.toLowerCase(),
                                       Utilities.Charset.UTF_8);
  var cacheKey = 's' + Utilities.base64EncodeWebSafe(digest);
  var hit = cache.get(cacheKey);
  if (hit) return ContentService.createTextOutput(hit).setMimeType(ContentService.MimeType.JSON);

  // Count today's searches (YouTube's day starts at midnight Pacific time).
  var lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    var today = 'used-' + Utilities.formatDate(new Date(), 'America/Los_Angeles', 'yyyy-MM-dd');
    var used = Number(props.getProperty(today) || 0);
    if (used >= DAILY_LIMIT) return out_({ videos: [], reason: 'busy' });
    var all = props.getProperties();
    for (var k in all) if (k.indexOf('used-') === 0 && k !== today) props.deleteProperty(k);
    props.setProperty(today, String(used + 1));
  } finally {
    lock.releaseLock();
  }

  var params = {
    part: 'snippet', type: 'video', safeSearch: 'strict', videoEmbeddable: 'true',
    videoSyndicated: 'true', maxResults: '25', q: (topic + ' ' + q).trim(), key: key
  };
  var query = Object.keys(params).map(function (k) {
    return encodeURIComponent(k) + '=' + encodeURIComponent(params[k]);
  }).join('&');
  var res = UrlFetchApp.fetch('https://www.googleapis.com/youtube/v3/search?' + query, { muteHttpExceptions: true });
  if (res.getResponseCode() !== 200) {
    var busy = res.getContentText().indexOf('quotaExceeded') >= 0;
    return out_({ videos: [], reason: busy ? 'busy' : 'error' });
  }
  var items = JSON.parse(res.getContentText()).items || [];
  var videos = [];
  for (var i = 0; i < items.length && videos.length < 12; i++) {
    var it = items[i], sn = it.snippet || {}, id = (it.id || {}).videoId;
    var title = decode_(sn.title || '');
    if (!id || (sn.liveBroadcastContent && sn.liveBroadcastContent !== 'none')) continue;
    if (/#shorts?\b/i.test(title)) continue;
    videos.push({ youtubeId: id, title: title, channel: decode_(sn.channelTitle || '') });
  }
  var body = JSON.stringify({ videos: videos });
  cache.put(cacheKey, body, 21600);
  return ContentService.createTextOutput(body).setMimeType(ContentService.MimeType.JSON);
}

function clean_(s) {
  return String(s || '').replace(/[^\p{L}\p{N}\p{M}\s'-]/gu, ' ').replace(/\s+/g, ' ').trim();
}

function decode_(s) {
  return s.replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#39;/g, "'")
          .replace(/&lt;/g, '<').replace(/&gt;/g, '>');
}

function out_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj)).setMimeType(ContentService.MimeType.JSON);
}
