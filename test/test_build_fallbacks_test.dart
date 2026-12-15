import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ncert_learn/offline/answer_matcher.dart';
import 'package:ncert_learn/offline/net_status.dart';
import 'package:ncert_learn/widgets/notes_tab.dart';

class _NoNetwork implements Connectivity {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [ConnectivityResult.none];
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('notes are made from ready answers when there is no teacher server', () {
    final n = notesFromReadyAnswers([
      for (var i = 0; i < 10; i++)
        ReadyAnswer(q: 'Question $i?', a: 'Answer $i is short. More detail follows here.'),
    ]);
    expect(n.summary, startsWith('These notes come from the ready answers'));
    expect(n.ideas, hasLength(8));
    expect(n.ideas.first, 'Question 0? Answer 0 is short.');
    expect(n.quiz, ['Question 8?', 'Question 9?']);
  });

  test('a "no network" report is checked with a real request before going offline', () async {
    final saved = NetStatus.probe;
    try {
      NetStatus.probe = () async => true;
      final on = NetStatus(connectivity: _NoNetwork());
      await on.init();
      expect(on.online, isTrue);

      NetStatus.probe = () async => false;
      final off = NetStatus(connectivity: _NoNetwork());
      await off.init();
      expect(off.online, isFalse);
    } finally {
      NetStatus.probe = saved;
    }
  });
}
