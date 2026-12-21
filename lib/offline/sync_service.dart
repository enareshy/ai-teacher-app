import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../models/catalogue.dart';
import '../services/consent_service.dart';
import '../services/app_state.dart';
import '../services/progress_service.dart';
import '../services/rewards_service.dart';
import '../services/subject_progress.dart';
import '../services/teacher_api.dart';
import 'net_status.dart';
import 'offline_paths.dart';

/// A question asked while the teacher couldn't be reached, kept on the phone
/// until it can be sent.
class QueuedDoubt {
  QueuedDoubt({
    required this.id,
    required this.chapterId,
    required this.chapterTitle,
    required this.question,
    required this.at,
    this.mediaType,
    this.imageB64,
    this.answer,
    this.seen = false,
    this.tries = 0,
  });
  final String id;
  final String chapterId;
  final String chapterTitle;
  final String question;
  final int at;

  /// For a photo doubt: the picture's type. The picture itself is a file on
  /// the phone, or [imageB64] on the web.
  final String? mediaType;
  final String? imageB64;
  String? answer;
  bool seen;
  int tries;

  bool get hasPhoto => mediaType != null;
  bool get answered => answer != null;

  factory QueuedDoubt.fromJson(Map<String, dynamic> j) => QueuedDoubt(
        id: j['id'] as String,
        chapterId: j['c'] as String,
        chapterTitle: (j['ct'] ?? '') as String,
        question: j['q'] as String,
        at: j['at'] as int,
        mediaType: j['mt'] as String?,
        imageB64: j['img'] as String?,
        answer: j['ans'] as String?,
        seen: j['seen'] == true,
        tries: (j['tries'] as int?) ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'c': chapterId,
        'ct': chapterTitle,
        'q': question,
        'at': at,
        'mt': ?mediaType,
        'img': ?imageB64,
        'ans': ?answer,
        'seen': seen,
        'tries': tries,
      };
}

/// Keeps new doubts and a backup of progress on the phone while offline, and
/// sends them when the internet is back. Answers that come back are shown in
/// the chapter's teacher chat and on the home screen.
class SyncService extends ChangeNotifier {
  SyncService({
    required this.api,
    required this.catalogue,
    required this.progress,
    required this.net,
    this.consent,
    this.rewards,
    this.state,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Stars, classes and streak, backed up with the progress when given.
  final RewardsService? rewards;

  /// The student's syllabus and class, for the subject report.
  final AppState? state;

  final TeacherApi api;
  final Catalogue catalogue;
  final ProgressService progress;
  final NetStatus net;

  /// Progress is backed up only when this allows it (adult, or a parent agreed).
  final ConsentService? consent;
  final DateTime Function() _clock;
  late SharedPreferences _p;
  final List<QueuedDoubt> _queue = [];
  bool _progressDirty = false;
  bool syncing = false;
  int? lastSync;
  String deviceId = '';
  Timer? _debounce;

  static const maxTries = 5;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    deviceId = deviceIdFrom(_p);
    _progressDirty = _p.getBool('sync.progressDirty') ?? false;
    lastSync = _p.getInt('sync.last');
    try {
      for (final d in jsonDecode(_p.getString('sync.doubts') ?? '[]') as List) {
        _queue.add(QueuedDoubt.fromJson(d as Map<String, dynamic>));
      }
    } catch (_) {
      _queue.clear();
    }
    progress.addListener(_onProgress);
    rewards?.addListener(_onProgress);
    net.addListener(_onNet);
    _couldBackup = backupAllowed;
    consent?.addListener(_onConsent);
    if (net.online) unawaited(syncNow());
  }

  void _onProgress() {
    _progressDirty = true;
    _p.setBool('sync.progressDirty', true);
    _debounce?.cancel();
    if (!net.online) return; // sent when the connection comes back
    _debounce = Timer(const Duration(seconds: 20), () {
      if (net.online) syncNow();
    });
  }

  bool _couldBackup = false;

  void _onConsent() {
    final can = backupAllowed;
    if (can && !_couldBackup) {
      // Consent was just given: back up everything kept on the phone so far.
      _progressDirty = true;
      _p.setBool('sync.progressDirty', true);
      if (net.online) syncNow();
    }
    _couldBackup = can;
    notifyListeners();
  }

  /// Whether progress may leave the phone now.
  bool get backupAllowed => AppConfig.backupProgress && (consent?.canBackup ?? true);

  void _onNet() {
    if (net.online) syncNow();
    notifyListeners();
  }

  Future<void> _save() =>
      _p.setString('sync.doubts', jsonEncode([for (final d in _queue) d.toJson()]));

  /// Questions still waiting to be sent.
  List<QueuedDoubt> get pending => [for (final d in _queue) if (!d.answered) d];

  /// Answers that came back and haven't been read yet, newest first.
  List<QueuedDoubt> get unseenAnswers =>
      [for (final d in _queue.reversed) if (d.answered && !d.seen) d];

  bool get progressWaiting => _progressDirty && backupAllowed;

  List<QueuedDoubt> forChapter(String chapterId) =>
      [for (final d in _queue) if (d.chapterId == chapterId) d];

  String _shortId() {
    final r = Random.secure();
    return List.generate(6, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  /// Saves a question to send to the full teacher later.
  Future<QueuedDoubt> queue(ChapterRef r, String question,
      {Uint8List? image, String? mediaType}) async {
    final id = '${_clock().millisecondsSinceEpoch}-${_shortId()}';
    String? b64;
    if (image != null) {
      final path = OfflinePaths.outbox(id);
      if (path != null) {
        await OfflinePaths.writeBytes(path, image);
      } else {
        b64 = base64Encode(image);
      }
    }
    final d = QueuedDoubt(
      id: id,
      chapterId: r.chapter.id,
      chapterTitle: r.chapter.title,
      question: question,
      at: _clock().millisecondsSinceEpoch,
      mediaType: image == null ? null : mediaType,
      imageB64: b64,
    );
    _queue.add(d);
    // Keep the list small: drop the oldest answers already read.
    while (_queue.length > 60) {
      final old = _queue.indexWhere((x) => x.answered && x.seen);
      if (old < 0) break;
      await _dropPhoto(_queue.removeAt(old));
    }
    await _save();
    notifyListeners();
    return d;
  }

  Future<void> _dropPhoto(QueuedDoubt d) => OfflinePaths.delete(OfflinePaths.outbox(d.id));

  Future<Uint8List?> _photo(QueuedDoubt d) async {
    if (d.imageB64 != null) return base64Decode(d.imageB64!);
    final f = OfflinePaths.existing(OfflinePaths.outbox(d.id));
    return f == null ? null : File(f.path).readAsBytes();
  }

  Future<void> markSeen(Iterable<QueuedDoubt> items) async {
    var changed = false;
    for (final d in items) {
      if (d.answered && !d.seen) {
        d.seen = true;
        changed = true;
      }
    }
    if (changed) {
      await _save();
      notifyListeners();
    }
  }

  Future<void> remove(QueuedDoubt d) async {
    _queue.remove(d);
    await _dropPhoto(d);
    await _save();
    notifyListeners();
  }

  /// What the progress backup holds: practice and study time, plus stars and
  /// classes and the subject report when those services are given.
  Map<String, dynamic> backup() {
    final out = progress.snapshot();
    final r = rewards;
    if (r != null) {
      out['rewards'] = r.snapshot();
      final st = state;
      out['report'] = SubjectTracker(catalogue: catalogue, progress: progress, rewards: r, clock: _clock).report(
        curriculum: st?.curriculum ?? Curriculum.ncert,
        current: st?.classNo,
      );
    }
    return out;
  }

  /// Sends waiting doubts and the progress backup. Stops quietly if the
  /// teacher can't be reached; it runs again when the connection comes back.
  Future<void> syncNow() async {
    if (syncing) return;
    syncing = true;
    notifyListeners();
    try {
      for (final d in pending) {
        if (d.tries >= maxTries) continue;
        final r = catalogue.chapterById(d.chapterId);
        if (r == null) continue;
        final TeacherReply reply;
        if (d.hasPhoto) {
          final bytes = await _photo(d);
          if (bytes == null) {
            d.answer = 'This photo could not be found on the phone any more, so it was not sent.';
            continue;
          }
          reply = await api.doubt(r, bytes, d.mediaType!, d.question);
        } else {
          reply = await api.ask(r, d.question, const []);
        }
        if (reply.offline) break; // still offline: try again later
        if (reply.failed) {
          d.tries += 1;
          continue;
        }
        d.answer = reply.text;
        await _dropPhoto(d);
        await _save();
        notifyListeners();
      }
      // Without consent, progress stays on the phone (and is sent once a parent agrees).
      if (_progressDirty && backupAllowed) {
        if (await api.syncProgress(deviceId, backup(), adult: consent?.age == AgeGroup.adult)) {
          _progressDirty = false;
          await _p.setBool('sync.progressDirty', false);
        }
      }
      if (pending.isEmpty && (!_progressDirty || !backupAllowed)) {
        lastSync = _clock().millisecondsSinceEpoch;
        await _p.setInt('sync.last', lastSync!);
      }
      await _save();
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    progress.removeListener(_onProgress);
    rewards?.removeListener(_onProgress);
    net.removeListener(_onNet);
    consent?.removeListener(_onConsent);
    super.dispose();
  }
}
