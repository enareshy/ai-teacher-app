import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/catalogue.dart';
import '../openstax/openstax_loader.dart';
import '../services/app_state.dart';
import '../services/pdf_loader.dart';
import '../services/teacher_api.dart';
import 'answer_store.dart';
import 'offline_paths.dart';

/// What a download pack covers: one subject of a class, or the whole class.
class PackPlan {
  PackPlan({
    required this.curriculum,
    required this.classNo,
    required this.subject,
    required this.chapters,
  });
  final Curriculum curriculum;
  final int classNo;

  /// The subject's name, or null for every subject of the class.
  final String? subject;
  final List<ChapterRef> chapters;

  String get id => '${curriculum.key}-$classNo-${subject ?? 'all'}';
  String get title =>
      '${curriculum.levelWord} $classNo · ${subject ?? 'All subjects'}${curriculum == Curriculum.us ? ' (US)' : ''}';
  bool get hasPictures => chapters.any((c) => c.chapter.sections.any((s) => s.pictures > 0));
}

/// The download size of a pack, in bytes.
class PackSize {
  PackSize({required this.book, required this.pictures, required this.teacher, required this.exact});
  final int book;
  final int pictures;
  final int teacher;

  /// False when some parts are estimates.
  final bool exact;

  int total({bool withPictures = true}) => book + teacher + (withPictures ? pictures : 0);
}

class PackProgress {
  PackProgress(this.done, this.total, this.current);
  final int done;
  final int total;
  final String current;
}

/// A pack that is on the phone.
class InstalledPack {
  InstalledPack({
    required this.id,
    required this.title,
    required this.chapterIds,
    required this.bytes,
    required this.at,
    required this.pictures,
    this.failed = const [],
    this.teacherMissing = 0,
    this.mock = false,
  });
  final String id;
  final String title;
  final List<String> chapterIds;
  final int bytes;
  final int at;
  final bool pictures;

  /// Chapters whose book could not be downloaded (try again later).
  final List<String> failed;

  /// Chapters without ready-made answers from the teacher server.
  final int teacherMissing;

  /// The teacher server was in mock mode, so its answers are placeholders.
  final bool mock;

  bool get complete => failed.isEmpty;

  factory InstalledPack.fromJson(Map<String, dynamic> j) => InstalledPack(
        id: j['id'] as String,
        title: j['title'] as String,
        chapterIds: [for (final c in j['chapters'] as List) c as String],
        bytes: j['bytes'] as int,
        at: j['at'] as int,
        pictures: j['pictures'] == true,
        failed: [for (final c in (j['failed'] as List? ?? const [])) c as String],
        teacherMissing: (j['teacherMissing'] as int?) ?? 0,
        mock: j['mock'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'chapters': chapterIds,
        'bytes': bytes,
        'at': at,
        'pictures': pictures,
        'failed': failed,
        'teacherMissing': teacherMissing,
        'mock': mock,
      };
}

/// Download packs: a class's or subject's book pages, pictures and teacher
/// content (notes, practice questions, ready-made answers), kept on the phone
/// so the app works without the internet. YouTube videos are not included:
/// YouTube does not allow saving them outside its own app.
class PackService extends ChangeNotifier {
  PackService({
    required this.api,
    required this.state,
    required this.answers,
    required this.catalogue,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final TeacherApi api;
  final AppState state;
  final AnswerStore answers;
  final Catalogue catalogue;
  final DateTime Function() _clock;
  late SharedPreferences _p;
  final List<InstalledPack> installed = [];

  PackPlan? active;
  PackProgress? progress;
  bool _cancel = false;

  /// Rough sizes used when the real size can't be checked first.
  static const pdfEstimate = 1500000;
  static const pictureEstimate = 60000;
  static const teacherPerChapter = 30000;

  /// Downloads need a folder on the phone, which the web version doesn't have.
  bool get canDownload => OfflinePaths.root != null;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    await OfflinePaths.init();
    try {
      for (final j in jsonDecode(_p.getString('packs.installed') ?? '[]') as List) {
        installed.add(InstalledPack.fromJson(j as Map<String, dynamic>));
      }
    } catch (_) {
      installed.clear();
    }
  }

  Future<void> _save() =>
      _p.setString('packs.installed', jsonEncode([for (final x in installed) x.toJson()]));

  int get totalBytes => installed.fold(0, (s, x) => s + x.bytes);

  InstalledPack? installedFor(String planId) {
    for (final x in installed) {
      if (x.id == planId) return x;
    }
    return null;
  }

  /// True when a download pack holds this chapter.
  bool chapterSaved(String chapterId) =>
      installed.any((x) => x.chapterIds.contains(chapterId) && !x.failed.contains(chapterId));

  /// One plan per subject of the class, then one for the whole class.
  List<PackPlan> plansFor(Curriculum cur, int classNo) {
    final cl = catalogue.classLevel(classNo, cur);
    if (cl == null) return const [];
    List<ChapterRef> refs(Iterable<Subject> subjects) => [
          for (final s in subjects)
            for (final b in s.books)
              for (final c in b.chapters) ?catalogue.chapterById(c.id)
        ];
    return [
      for (final s in cl.subjects)
        PackPlan(curriculum: cur, classNo: classNo, subject: s.name, chapters: refs([s])),
      PackPlan(curriculum: cur, classNo: classNo, subject: null, chapters: refs(cl.subjects)),
    ];
  }

  /// Works out the download size before anything is downloaded. NCERT gives
  /// each PDF's exact size; open-textbook pages are measured in advance; the
  /// pictures and teacher content are estimates.
  Future<PackSize> measure(PackPlan plan, {bool checkOnline = true}) async {
    var book = 0, pictures = 0, exact = true;
    final pdfs = <String>[];
    for (final r in plan.chapters) {
      final pdf = r.chapter.pdf;
      if (pdf != null) pdfs.add(pdf);
      for (final s in r.chapter.sections) {
        book += s.bytes;
        pictures += s.pictures * pictureEstimate;
      }
    }
    // Ask NCERT for the PDF sizes, a few at a time.
    final sizes = <int?>[];
    final queue = [...pdfs];
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final url = queue.removeLast();
        if (PdfLoader.isSaved(url)) {
          sizes.add(await PdfLoader.savedSize(url));
        } else {
          sizes.add(checkOnline && canDownload ? await PdfLoader.remoteSize(url) : null);
        }
      }
    }
    await Future.wait([for (var i = 0; i < 6; i++) worker()]);
    for (final s in sizes) {
      if (s == null) exact = false;
      book += s ?? pdfEstimate;
    }
    return PackSize(
      book: book,
      pictures: pictures,
      teacher: plan.chapters.length * teacherPerChapter,
      exact: exact && pictures == 0,
    );
  }

  void cancel() => _cancel = true;

  /// Downloads a pack. Chapters already on the phone are skipped, so running
  /// it again finishes a pack that stopped part way.
  Future<InstalledPack?> download(PackPlan plan, {bool pictures = true}) async {
    if (active != null || !canDownload) return null;
    active = plan;
    _cancel = false;
    final failed = <String>[];
    var teacherMissing = 0;
    var mock = false;
    var bytes = 0;
    final done = <String>[];
    try {
      for (var i = 0; i < plan.chapters.length; i++) {
        if (_cancel) break;
        final r = plan.chapters[i];
        progress = PackProgress(i, plan.chapters.length, r.chapter.title);
        notifyListeners();
        try {
          bytes += await _bookFiles(r, pictures);
        } catch (_) {
          failed.add(r.chapter.id);
        }
        final t = await _teacher(r);
        if (t == null) {
          teacherMissing++;
        } else {
          mock = mock || t.mock;
          bytes += await answers.sizeOf(r.chapter.id);
        }
        done.add(r.chapter.id);
      }
      if (_cancel) {
        failed.addAll(plan.chapters.map((c) => c.chapter.id).where((id) => !done.contains(id)));
      }
      final pack = InstalledPack(
        id: plan.id,
        title: plan.title,
        chapterIds: [for (final c in plan.chapters) c.chapter.id],
        bytes: bytes,
        at: _clock().millisecondsSinceEpoch,
        pictures: pictures,
        failed: failed,
        teacherMissing: teacherMissing,
        mock: mock,
      );
      installed.removeWhere((x) => x.id == plan.id);
      installed.add(pack);
      await _save();
      return pack;
    } finally {
      active = null;
      progress = null;
      notifyListeners();
    }
  }

  Future<int> _bookFiles(ChapterRef r, bool pictures) async {
    final pdf = r.chapter.pdf;
    if (pdf != null) {
      await PdfLoader.load(pdf);
      return PdfLoader.savedSize(pdf);
    }
    var n = 0;
    final repo = r.book.repo;
    if (repo == null) return 0; // teacher-led topic: no book pages
    for (final s in r.chapter.sections) {
      if (_cancel) throw StateError('cancelled');
      final page = await OpenStaxLoader.page(r.book, s.module);
      n += await OfflinePaths.sizeOf(OfflinePaths.staxPage(repo, s.module));
      if (pictures) {
        final urls = [...OpenStaxLoader.pictures(page)];
        Future<void> worker() async {
          while (urls.isNotEmpty && !_cancel) {
            final u = urls.removeLast();
            try {
              n += await OpenStaxLoader.savePicture(u);
            } catch (_) {
              // A missing picture shouldn't stop the pack; its text stays.
            }
          }
        }
        await Future.wait([for (var i = 0; i < 4; i++) worker()]);
      }
    }
    return n;
  }

  /// Saves the chapter's teacher content. Returns null when the server
  /// couldn't give any (offline, or not running).
  Future<PackContent?> _teacher(ChapterRef r) async {
    final id = r.chapter.id;
    final c = await api.pack(r);
    if (c == null) return null;
    if (!c.mock) {
      final n = c.notes;
      if (n != null && catalogue.notes[id] == null && state.cachedNotes(id) == null) {
        await state.saveNotes(id, jsonEncode(n.toJson()));
      }
      if (c.questions.isNotEmpty && state.cachedQuiz(id) == null) {
        await state.saveQuiz(id, jsonEncode([for (final q in c.questions) q.toJson()]));
      }
    }
    if (c.answers.isNotEmpty) await answers.save(id, c.answers, mock: c.mock);
    return c;
  }

  /// Removes a pack's files, except those another pack still needs.
  Future<void> delete(InstalledPack pack) async {
    installed.remove(pack);
    final keep = {for (final x in installed) ...x.chapterIds};
    for (final id in pack.chapterIds) {
      if (keep.contains(id)) continue;
      final r = catalogue.chapterById(id);
      if (r == null) continue;
      final pdf = r.chapter.pdf;
      if (pdf != null) await OfflinePaths.delete(OfflinePaths.pdf(pdf));
      final repo = r.book.repo;
      if (repo != null) {
        for (final s in r.chapter.sections) {
          final path = OfflinePaths.staxPage(repo, s.module);
          final f = OfflinePaths.existing(path);
          if (f != null) {
            try {
              final page = await OpenStaxLoader.page(r.book, s.module);
              for (final u in OpenStaxLoader.pictures(page)) {
                await OfflinePaths.delete(OfflinePaths.staxMedia(u));
              }
            } catch (_) {}
            await File(f.path).delete().catchError((Object _) => File(f.path));
          }
        }
      }
      await answers.delete(id);
    }
    await _save();
    notifyListeners();
  }
}
