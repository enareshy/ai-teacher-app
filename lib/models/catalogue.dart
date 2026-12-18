import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../offline/answer_matcher.dart';
import 'practice.dart';

/// Which syllabus a class, book or chapter belongs to.
enum Curriculum { ncert, us }

extension CurriculumText on Curriculum {
  String get label => this == Curriculum.ncert ? 'India (NCERT)' : 'US STEM';

  /// "Class" in India, "Grade" in the US.
  String get levelWord => this == Curriculum.ncert ? 'Class' : 'Grade';
  String get key => name;

  static Curriculum parse(String? v) => v == 'us' ? Curriculum.us : Curriculum.ncert;
}

/// One section (page) of an OpenStax chapter: its module id and title.
class BookSection {
  const BookSection({required this.module, required this.title, this.bytes = 0, this.pictures = 0});
  final String module;
  final String title;

  /// Size of the page's text, and how many pictures it has (for download sizes).
  final int bytes;
  final int pictures;
}

class Chapter {
  Chapter({
    required this.id,
    required this.no,
    required this.title,
    this.pdf,
    this.sections = const [],
  });
  final String id;
  final int no;
  final String title;
  final String? pdf;

  /// Open-textbook sections (US STEM chapters only).
  final List<BookSection> sections;

  factory Chapter.fromJson(Map<String, dynamic> j) => Chapter(
        id: j['id'] as String,
        no: j['no'] as int,
        title: j['title'] as String,
        pdf: j['pdf'] as String?,
        sections: [
          for (final s in (j['sections'] as List? ?? const []))
            BookSection(
              module: s['m'] as String,
              title: s['t'] as String,
              bytes: (s['s'] as num?)?.toInt() ?? 0,
              pictures: (s['i'] as num?)?.toInt() ?? 0,
            )
        ],
      );
}

class Book {
  Book({
    required this.id,
    required this.title,
    this.code,
    this.bookPage,
    required this.chapterCount,
    required this.chapters,
    this.curriculum = Curriculum.ncert,
    this.repo,
    this.license,
    this.source,
  });
  final String id;
  final String title;
  final String? code;
  final String? bookPage;
  final int chapterCount;
  final List<Chapter> chapters;
  final Curriculum curriculum;

  /// OpenStax GitHub repository (osbooks-...), or null for teacher-led topics.
  final String? repo;
  final String? license;
  final String? source;

  bool get isOpenStax => repo != null;

  /// Plain-text credit that the open licence asks for.
  String get credit => isOpenStax
      ? 'From $title by OpenStax (Rice University), licensed $license. '
          'Free to read at openstax.org/details/books/$code'
      : '';

  factory Book.fromJson(Map<String, dynamic> j, [Curriculum cur = Curriculum.ncert]) => Book(
        id: j['id'] as String,
        title: j['title'] as String,
        code: j['code'] as String?,
        bookPage: j['bookPage'] as String?,
        curriculum: cur,
        repo: j['repo'] as String?,
        license: j['license'] as String?,
        source: j['source'] as String?,
        chapterCount: (j['chapterCount'] as num?)?.toInt() ?? 0,
        chapters: [
          for (final c in (j['chapters'] as List)) Chapter.fromJson(c as Map<String, dynamic>)
        ],
      );
}

class Subject {
  Subject({required this.name, required this.books});
  final String name;
  final List<Book> books;

  int get chapterCount => books.fold(0, (n, b) => n + b.chapters.length);

  factory Subject.fromJson(Map<String, dynamic> j, [Curriculum cur = Curriculum.ncert]) =>
      Subject(
        name: j['name'] as String,
        books: [
          for (final b in (j['books'] as List)) Book.fromJson(b as Map<String, dynamic>, cur)
        ],
      );
}

class ClassLevel {
  ClassLevel({required this.number, required this.subjects, this.curriculum = Curriculum.ncert});
  final int number;
  final List<Subject> subjects;
  final Curriculum curriculum;

  String get label => '${curriculum.levelWord} $number';

  factory ClassLevel.fromJson(Map<String, dynamic> j, [Curriculum cur = Curriculum.ncert]) =>
      ClassLevel(
        number: j['class'] as int,
        curriculum: cur,
        subjects: [
          for (final s in (j['subjects'] as List))
            Subject.fromJson(s as Map<String, dynamic>, cur)
        ],
      );
}

class VideoItem {
  VideoItem({required this.youtubeId, required this.title, this.channel, this.minutes, this.idea});
  final String youtubeId;
  final String title;
  final String? channel;

  /// Length in whole minutes, when known.
  final int? minutes;

  /// Index of the chapter idea (in its notes) that this video explains, if any.
  final int? idea;

  factory VideoItem.fromJson(Map<String, dynamic> j) => VideoItem(
        youtubeId: j['youtubeId'] as String,
        title: j['title'] as String,
        channel: j['channel'] as String?,
        minutes: (j['minutes'] as num?)?.toInt(),
        idea: (j['idea'] as num?)?.toInt(),
      );
}

class StudyNotes {
  StudyNotes({
    required this.summary,
    required this.ideas,
    required this.quiz,
    this.labels = const [],
    this.visuals = const [],
    this.hiSummary,
    this.hiIdeas = const [],
  });
  final String summary;
  final List<String> ideas;
  final List<String> quiz;

  /// Two or three words per idea, for the mind map. May be empty.
  final List<String> labels;

  /// A worked example or picture-in-words per idea, shown big on its card.
  /// May be empty, or have empty entries.
  final List<String> visuals;

  /// The same notes in Hindi, when they have been written.
  final String? hiSummary;
  final List<String> hiIdeas;

  bool get hasHindi => hiSummary != null && hiIdeas.length == ideas.length;

  /// The short name of idea [i] for the mind map.
  String label(int i) {
    if (i < labels.length && labels[i].trim().isNotEmpty) return labels[i];
    final words = ideas[i].replaceAll(RegExp(r'[^\w\s\-²³√×÷=+]'), ' ').split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words.take(3).join(' ');
  }

  String? visual(int i) => i < visuals.length && visuals[i].trim().isNotEmpty ? visuals[i] : null;

  static List<String> _list(Object? x) => [for (final i in (x as List? ?? const [])) i.toString()];

  factory StudyNotes.fromJson(Map<String, dynamic> j) {
    final hi = j['hi'] as Map<String, dynamic>?;
    return StudyNotes(
      summary: (j['summary'] ?? '') as String,
      ideas: _list(j['ideas']),
      quiz: _list(j['quiz']),
      labels: _list(j['labels']),
      visuals: _list(j['visuals']),
      hiSummary: hi?['summary'] as String?,
      hiIdeas: _list(hi?['ideas']),
    );
  }

  Map<String, dynamic> toJson() => {
        'summary': summary,
        'ideas': ideas,
        'quiz': quiz,
        if (labels.isNotEmpty) 'labels': labels,
        if (visuals.isNotEmpty) 'visuals': visuals,
        if (hiSummary != null) 'hi': {'summary': hiSummary, 'ideas': hiIdeas},
      };
}

/// Everything needed to talk about one chapter.
class ChapterRef {
  ChapterRef({
    required this.classNo,
    required this.subject,
    required this.book,
    required this.chapter,
  });
  final int classNo;
  final Subject subject;
  final Book book;
  final Chapter chapter;

  Curriculum get curriculum => book.curriculum;
  String get levelLabel => '${curriculum.levelWord} $classNo';
  String get label => '$levelLabel · ${subject.name} · ${book.title}';
}

class Catalogue {
  Catalogue({
    required this.classes,
    required this.videos,
    required this.notes,
    this.questions = const {},
    this.usClasses = const [],
    this.answers = const {},
  });

  /// India (NCERT) classes 1 to 12.
  final List<ClassLevel> classes;

  /// US STEM grades 1 to 12.
  final List<ClassLevel> usClasses;

  List<ClassLevel> classesFor(Curriculum c) => c == Curriculum.us ? usClasses : classes;
  final Map<String, List<VideoItem>> videos;
  final Map<String, StudyNotes> notes;

  /// Bundled practice questions, by chapter id.
  final Map<String, List<PracticeQuestion>> questions;

  /// Bundled ready-made teacher answers (samples), by chapter id. Download
  /// packs add more for every chapter.
  final Map<String, List<ReadyAnswer>> answers;
  final Map<String, ChapterRef> _byId = {};

  ClassLevel? classLevel(int n, [Curriculum cur = Curriculum.ncert]) {
    for (final c in classesFor(cur)) {
      if (c.number == n) return c;
    }
    return null;
  }

  ChapterRef? chapterById(String id) => _byId[id];

  List<ChapterRef> search(String query, {int limit = 60, Curriculum? curriculum}) {
    final q = query.trim().toLowerCase();
    if (q.length < 2) return const [];
    final out = <ChapterRef>[];
    for (final r in _byId.values) {
      if (curriculum != null && r.curriculum != curriculum) continue;
      if (r.chapter.title.toLowerCase().contains(q) ||
          r.book.title.toLowerCase().contains(q)) {
        out.add(r);
        if (out.length >= limit) break;
      }
    }
    return out;
  }

  static Future<Catalogue> load() async {
    final cat = jsonDecode(await rootBundle.loadString('assets/data/catalogue.json'))
        as Map<String, dynamic>;
    final vid = jsonDecode(await rootBundle.loadString('assets/data/videos.json'))
        as Map<String, dynamic>;
    final notes = jsonDecode(await rootBundle.loadString('assets/data/notes.json'))
        as Map<String, dynamic>;
    final qs = jsonDecode(await rootBundle.loadString('assets/data/questions.json'))
        as Map<String, dynamic>;
    final us = jsonDecode(await rootBundle.loadString('assets/data/us_catalogue.json'))
        as Map<String, dynamic>;
    final ans = jsonDecode(await rootBundle.loadString('assets/data/answers.json'))
        as Map<String, dynamic>;
    final c = Catalogue(
      classes: [
        for (final x in (cat['classes'] as List)) ClassLevel.fromJson(x as Map<String, dynamic>)
      ],
      usClasses: [
        for (final x in (us['classes'] as List))
          ClassLevel.fromJson(x as Map<String, dynamic>, Curriculum.us)
      ],
      videos: {
        for (final e in (vid['videos'] as Map<String, dynamic>).entries)
          e.key: [
            for (final v in (e.value as List)) VideoItem.fromJson(v as Map<String, dynamic>)
          ]
      },
      notes: {
        for (final e in notes.entries)
          e.key: StudyNotes.fromJson(e.value as Map<String, dynamic>)
      },
      questions: {
        for (final e in qs.entries)
          e.key: [
            for (final q in (e.value as List))
              ?PracticeQuestion.tryParse(q as Map<String, dynamic>, e.key)
          ]
      },
      answers: {
        for (final e in ans.entries)
          e.key: [for (final a in (e.value as List)) ?ReadyAnswer.tryParse(a)]
      },
    );
    for (final cl in [...c.classes, ...c.usClasses]) {
      for (final s in cl.subjects) {
        for (final b in s.books) {
          for (final ch in b.chapters) {
            c._byId[ch.id] =
                ChapterRef(classNo: cl.number, subject: s, book: b, chapter: ch);
          }
        }
      }
    }
    return c;
  }
}
