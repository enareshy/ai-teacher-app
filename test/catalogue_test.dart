import 'package:flutter_test/flutter_test.dart';
import 'package:ncert_learn/models/catalogue.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('catalogue loads all 12 classes with unique chapter ids', () async {
    final cat = await Catalogue.load();
    expect(cat.classes.length, 12);
    expect([for (final c in cat.classes) c.number], List.generate(12, (i) => i + 1));
    final ids = <String>{};
    var chapters = 0;
    for (final c in cat.classes) {
      expect(c.subjects, isNotEmpty, reason: 'class ${c.number}');
      for (final s in c.subjects) {
        for (final b in s.books) {
          for (final ch in b.chapters) {
            chapters++;
            expect(ids.add(ch.id), isTrue, reason: 'duplicate ${ch.id}');
            if (ch.pdf != null) {
              expect(ch.pdf, startsWith('https://ncert.nic.in/textbook/pdf/'));
            }
          }
        }
      }
    }
    expect(chapters, greaterThan(1400));
    for (final id in cat.videos.keys) {
      expect(cat.chapterById(id), isNotNull, reason: 'video key $id');
    }
    expect(cat.search('photosynthesis'), isNotEmpty);
  });

  test('every Class 10 Maths, Science and Social Science chapter has notes and 5 checked questions', () async {
    final cat = await Catalogue.load();
    final ten = cat.classes.firstWhere((c) => c.number == 10);
    var covered = 0;
    for (final s in ten.subjects.where((s) => const ['Mathematics', 'Science', 'Social Science'].contains(s.name))) {
      for (final b in s.books) {
        for (final ch in b.chapters) {
          final n = cat.notes[ch.id];
          expect(n, isNotNull, reason: 'notes for ${ch.id}');
          expect(n!.summary, isNotEmpty, reason: ch.id);
          expect(n.ideas.length, greaterThanOrEqualTo(4), reason: ch.id);
          final qs = cat.questions[ch.id];
          expect(qs, isNotNull, reason: 'questions for ${ch.id}');
          expect(qs!.length, greaterThanOrEqualTo(5), reason: ch.id);
          for (final q in qs) {
            expect(q.options.toSet().length, 4, reason: q.id);
            expect(q.answer, inInclusiveRange(0, 3), reason: q.id);
          }
          covered++;
        }
      }
    }
    expect(covered, 49);
  });

  test('every Class 11 and 12 Physics, Chemistry, Maths and Biology chapter has notes and 5 checked questions', () async {
    final cat = await Catalogue.load();
    var covered = 0;
    for (final cl in cat.classes.where((c) => c.number == 11 || c.number == 12)) {
      for (final s in cl.subjects) {
        for (final b in s.books.where((b) => RegExp(r'^1[12]-(ke|le)(ph|ch|mh|bo)[12]$').hasMatch(b.id))) {
          for (final ch in b.chapters) {
            expect(cat.notes[ch.id], isNotNull, reason: 'notes for ${ch.id}');
            expect(cat.notes[ch.id]!.ideas.length, 4, reason: ch.id);
            final qs = cat.questions[ch.id];
            expect(qs?.where((q) => !q.id.contains('.x')).length, 5, reason: 'questions for ${ch.id}');
            for (final q in qs!) {
              expect(q.options.toSet().length, 4, reason: q.id);
            }
            covered++;
          }
        }
      }
    }
    expect(covered, 106);
  });

  test('US STEM has grades 1 to 12, with OpenStax books credited', () async {
    final cat = await Catalogue.load();
    expect([for (final c in cat.usClasses) c.number], List.generate(12, (i) => i + 1));
    var openBooks = 0;
    for (final c in cat.usClasses) {
      expect(c.curriculum, Curriculum.us);
      expect(c.label, 'Grade ${c.number}');
      for (final s in c.subjects) {
        for (final b in s.books) {
          if (b.isOpenStax) {
            openBooks++;
            expect(b.repo, startsWith('osbooks-'));
            expect(b.license, anyOf('CC BY 4.0', 'CC BY-NC-SA 4.0'));
            expect(b.credit, contains('OpenStax'));
            for (final ch in b.chapters) {
              expect(ch.sections, isNotEmpty, reason: ch.id);
            }
          }
          for (final ch in b.chapters) {
            expect(ch.id, startsWith('us-'));
            expect(cat.chapterById(ch.id)?.curriculum, Curriculum.us);
          }
        }
      }
    }
    expect(openBooks, 13);
    expect(cat.chapterById('us-phys-2')!.levelLabel, 'Grade 11');
    expect(cat.search('displacement', curriculum: Curriculum.ncert)
        .every((r) => r.curriculum == Curriculum.ncert), isTrue);
    expect(cat.search('motion in one', curriculum: Curriculum.us), isNotEmpty);
    expect(cat.questions['us-phys-2'], hasLength(5));
    expect(cat.notes['us-prealg-1'], isNotNull);
  });
}
