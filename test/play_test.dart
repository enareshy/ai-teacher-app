import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncert_learn/play/chem.dart';
import 'package:ncert_learn/play/games.dart';
import 'package:ncert_learn/play/narrator.dart';
import 'package:ncert_learn/play/play_models.dart';
import 'package:ncert_learn/play/play_screens.dart';
import 'package:ncert_learn/play/scene_player.dart';
import 'package:ncert_learn/play/scene_visuals.dart';
import 'package:shared_preferences/shared_preferences.dart';

PlayLesson _read(String id) =>
    PlayLesson.fromJson(jsonDecode(File('assets/play/$id.json').readAsStringSync()) as Map<String, dynamic>);

int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);

/// Smallest whole-number coefficients (1..9) that balance an equation.
List<int>? _solve(List<String> left, List<String> right) {
  final n = left.length + right.length;
  final c = List.filled(n, 1);
  bool step(int i) {
    if (i == n) {
      if (c.reduce(_gcd) != 1) return false;
      final l = Chem.side(left, c.sublist(0, left.length));
      final r = Chem.side(right, c.sublist(left.length));
      return {...l.keys, ...r.keys}.every((e) => l[e] == r[e]);
    }
    for (var v = 1; v <= 9; v++) {
      c[i] = v;
      if (step(i + 1)) return true;
    }
    return false;
  }

  return step(0) ? c : null;
}

void main() {
  test('formulas count atoms and show subscripts', () {
    expect(Chem.atoms('Ca(OH)2'), {'Ca': 1, 'O': 2, 'H': 2});
    expect(Chem.atoms('Al2(SO4)3'), {'Al': 2, 'S': 3, 'O': 12});
    expect(Chem.atoms('Fe3O4(s)'), {'Fe': 3, 'O': 4});
    expect(Chem.pretty('2H2O'), '2H₂O');
    expect(Chem.pretty('C6H12O6'), 'C₆H₁₂O₆');
    expect(Chem.pretty('Ca(OH)2'), 'Ca(OH)₂');
  });

  test('factor trees match the book', () {
    expect(FactorTree.powers(32760), '2³ × 3² × 5 × 7 × 13');
    expect(FactorTree.powers(3825), '3² × 5² × 17');
    expect(FactorTree.powers(7429), '17 × 19 × 23');
  });

  for (final id in PlayLibrary.ids) {
    test('play lesson $id is complete and every game can be won', () {
      final l = _read(id);
      expect(l.id, id);
      expect(l.levels.length, greaterThanOrEqualTo(5));
      expect(l.levels.last.boss, isTrue);
      final ids = <String>{};
      for (final lv in l.levels) {
        expect(ids.add(lv.id), isTrue, reason: 'level ids are unique');
        expect(lv.video, isNotEmpty, reason: '${lv.id} has a video');
        for (final s in lv.video) {
          expect(s.say, isNotEmpty, reason: '${lv.id}: ${s.title}');
          expect(SceneVisual.parts(s.visual), greaterThan(0));
        }
        final g = lv.game;
        switch (lv.gameType) {
          case 'quiz':
            for (final q in g['qs'] as List) {
              final opts = q['opts'] as List;
              expect((q['a'] as int) < opts.length, isTrue, reason: '${lv.id}: ${q['q']}');
            }
          case 'sort':
            final bins = (g['bins'] as List).length;
            for (final it in g['items'] as List) {
              expect((it['bin'] as int) < bins, isTrue, reason: '${it['t']}');
            }
          case 'order':
            expect((g['steps'] as List).length, greaterThan(2));
          case 'tree':
            for (final n in g['numbers'] as List) {
              expect(FactorTree.steps(n as int), isNotEmpty, reason: '$n is composite');
            }
          case 'balance':
            for (final e in g['eqs'] as List) {
              final left = [for (final f in e['left'] as List) '$f'];
              final right = [for (final f in e['right'] as List) '$f'];
              expect(_solve(left, right), isNotNull, reason: '$left -> $right can be balanced');
            }
          case 'input':
            expect((g['qs'] as List), isNotEmpty);
          default:
            fail('unknown game ${lv.gameType}');
        }
      }
    });
  }

  test('balancing answers are the ones in the book', () {
    expect(_solve(['Fe', 'H2O'], ['Fe3O4', 'H2']), [3, 4, 1, 4]);
    expect(_solve(['BaCl2', 'Al2(SO4)3'], ['BaSO4', 'AlCl3']), [3, 1, 3, 2]);
  });

  testWidgets('a level plays its video, then the factor tree game is won', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final l = _read('10-jemh1-1');
    final voice = Narrator()..muted = true;
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: LevelScreen(lesson: l, index: 0, narrator: voice)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ScenePlayer), findsOneWidget);
    expect(find.text('Every number has a secret code'), findsWidgets);
    // Let a couple of lines play.
    await tester.pump(const Duration(seconds: 10));
    await tester.tap(find.textContaining('Play the factor tree game'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(TreeGame), findsOneWidget);
    // 140 = 2 × 2 × 5 × 7. A wrong prime first costs a heart.
    Future<void> tapPrime(int p) async {
      await tester.tap(find.widgetWithText(ActionChip, '$p'));
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tapPrime(3);
    expect(find.text('❤️❤️🤍'), findsOneWidget);
    await tapPrime(2);
    await tapPrime(2);
    await tapPrime(5);
    expect(find.textContaining('Cracked it!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('balancing game checks atoms', (tester) async {
    var wins = 0;
    var mistakes = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: buildGame(GameProps(
            game: const {
              'type': 'balance',
              'eqs': [
                {'left': ['Mg', 'O2'], 'right': ['MgO']}
              ]
            },
            onMistake: () => mistakes++,
            onWin: () => wins++,
            colour: Colors.teal,
          )),
        ),
      ),
    ));
    await tester.tap(find.text('Check balance'));
    await tester.pump();
    expect(mistakes, 1);
    await tester.tap(find.byTooltip('More Mg'));
    await tester.tap(find.byTooltip('More MgO'));
    await tester.pump();
    await tester.tap(find.text('Check balance'));
    await tester.pump();
    expect(mistakes, 1);
    await tester.tap(find.text('Finish'));
    expect(wins, 1);
  });

  testWidgets('the play map lists every level', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final l = await PlayLibrary.load('10-jess2-1');
    expect(l.levels.length, 7);
    await tester.binding.setSurfaceSize(const Size(500, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: PlayTab(chapterId: '10-jess2-1')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Mission Development'), findsOneWidget);
    expect(find.textContaining('Level 1: Different people'), findsOneWidget);
    expect(find.textContaining('Final challenge: The Council decides'), findsOneWidget);
    expect(find.text('Start the game'), findsOneWidget);
  });
}

