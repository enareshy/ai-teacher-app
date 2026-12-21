import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/catalogue.dart';
import '../models/practice.dart';
import '../offline/answer_matcher.dart';
import '../offline/lesson_plan.dart';
import 'ai_link_service.dart';
import 'auth_service.dart';

class ChatTurn {
  ChatTurn(this.fromStudent, this.text,
      {this.demo = false, this.image, this.badge, this.suggestions = const []});
  final bool fromStudent;
  final String text;
  final bool demo;

  /// A photo the student sent with this turn, if any.
  final Uint8List? image;

  /// A small label under a teacher turn, like "Ready answer, offline".
  final String? badge;

  /// Questions the student can tap to ask next.
  final List<String> suggestions;
}

/// A practice mistake passed to the teacher so answers can address it.
class Mistake {
  Mistake({required this.question, required this.given, required this.correct});
  final String question;
  final String given;
  final String correct;

  Map<String, String> toJson() => {'question': question, 'given': given, 'correct': correct};
}

class QuizResult {
  QuizResult(this.questions, {this.demo = false, this.message});
  final List<PracticeQuestion> questions;
  final bool demo;
  final String? message;
}

enum Verdict { correct, partly, notYet, unknown }

class CheckResult {
  CheckResult(this.verdict, this.feedback, {this.modelAnswer = '', this.demo = false});
  final Verdict verdict;
  final String feedback;
  final String modelAnswer;
  final bool demo;
}

class TeacherReply {
  TeacherReply(this.text, {this.demo = false, this.offline = false, this.failed = false, this.noServer = false});
  final String text;
  final bool demo;

  /// This build has no teacher server set up at all (a test build), as
  /// opposed to a server that can't be reached right now.
  final bool noServer;

  /// The teacher server could not be reached (no internet, or not running).
  final bool offline;

  /// The server answered with an error; [text] says what went wrong.
  final bool failed;
}

/// The server's answer to a parent-consent step.
class ConsentReply {
  ConsentReply({required this.ok, this.message = '', this.demo = false, this.parent, this.at});
  final bool ok;

  /// What went wrong, in words the student or parent can read.
  final String message;

  /// The code was a demo code (no text message was sent).
  final bool demo;

  /// The parent's number with most digits hidden, as the server recorded it.
  final String? parent;
  final int? at;
}

/// Teacher content for one chapter in a download pack.
class PackContent {
  PackContent({this.notes, this.questions = const [], this.answers = const [], this.mock = false});
  final StudyNotes? notes;
  final List<PracticeQuestion> questions;
  final List<ReadyAnswer> answers;
  final bool mock;
}

/// Talks to the AI teacher backend. The backend holds the AI key and reads
/// the chapter's own book (NCERT's PDF, or the OpenStax pages for US STEM),
/// so answers come from the book.
///
/// When the backend can't be reached, a short demo answer is returned so the
/// app can still be tried without a server.
class TeacherApi {
  TeacherApi(this.auth, {this.link});
  final AuthService auth;

  /// A paid student's own AI account. When one is active, the Ask tab uses it.
  final AiLinkService? link;

  /// The language chosen in Settings for the teacher's answers ("en" or "hi").
  String language = 'en';

  Map<String, dynamic> _chapterJson(ChapterRef r) => {
        'chapterId': r.chapter.id,
        'classNo': r.classNo,
        'subject': r.subject.name,
        'book': r.book.title,
        'chapterNo': r.chapter.no,
        'chapterTitle': r.chapter.title,
        'pdfUrl': r.chapter.pdf,
        'curriculum': r.curriculum.key,
        if (language != 'en') 'language': language,
        if (r.book.isOpenStax && r.chapter.sections.isNotEmpty)
          'openstax': {
            'repo': r.book.repo,
            'license': r.book.license,
            'modules': [for (final s in r.chapter.sections.take(12)) s.module],
          },
      };

  Future<Map<String, String>> _headers() async {
    final token = await auth.idToken();
    return {
      'Content-Type': 'application/json',
      if (AppConfig.appToken.isNotEmpty) 'X-App-Token': AppConfig.appToken,
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  // When the server was last seen up or down, so a missing server costs one
  // short check and not a long wait on every tap.
  static DateTime? _upUntil;
  static DateTime? _downAt;

  /// Throws [NoServerException] at once when this build names no teacher
  /// server, or quickly (within about 10 seconds) when the server can't be reached.
  Future<void> _ensureServer() async {
    if (!AppConfig.backendConfigured) throw const NoServerException();
    final now = DateTime.now();
    if (_upUntil != null && now.isBefore(_upUntil!)) return;
    if (_downAt != null && now.difference(_downAt!) < const Duration(seconds: 30)) {
      throw const NoServerException();
    }
    try {
      final res = await http
          .get(Uri.parse('${AppConfig.backendUrl}/health'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        _upUntil = now.add(const Duration(minutes: 2));
        _downAt = null;
        return;
      }
    } catch (_) {}
    _downAt = now;
    throw const NoServerException();
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    await _ensureServer();
    final res = await http
        .post(Uri.parse('${AppConfig.backendUrl}$path'),
            headers: await _headers(), body: jsonEncode(body))
        .timeout(const Duration(seconds: 120));
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw TeacherApiException(
          (data['error'] as String?) ?? 'The teacher server had a problem (${res.statusCode}).');
    }
    return data;
  }

  /// Picked YouTube videos for a chapter from the teacher server, or an empty
  /// list when there is no server or it has none for this chapter.
  Future<List<VideoItem>> videos(ChapterRef r) async {
    try {
      await _ensureServer();
      final q = r.curriculum == Curriculum.us ? videoTopic(r) : 'NCERT ${videoTopic(r)}';
      final uri = Uri.parse('${AppConfig.backendUrl}/api/videos/${Uri.encodeComponent(r.chapter.id)}')
          .replace(queryParameters: {'q': q});
      final res = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return const [];
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      return [
        for (final v in (data['videos'] as List? ?? const []))
          if (v is Map<String, dynamic> && v['youtubeId'] is String && v['title'] is String)
            VideoItem.fromJson(v),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// The words a video search is joined to, so results stay on the chapter.
  static String videoTopic(ChapterRef r) => r.curriculum == Curriculum.us
      ? 'Grade ${r.classNo} ${r.subject.name} ${r.chapter.title}'
      : 'Class ${r.classNo} ${r.subject.name} ${r.chapter.title}';

  /// Searches YouTube through the teacher server, within this chapter's topic,
  /// with strict safe search. [VideoSearch.reason] says why nothing came back.
  Future<VideoSearch> searchVideos(ChapterRef r, String words) async {
    Uri uri;
    Map<String, String> headers = const {};
    if (!AppConfig.backendConfigured && AppConfig.videoSearchUrl.isNotEmpty) {
      // The small video-search service, for builds without the teacher server.
      uri = Uri.parse(AppConfig.videoSearchUrl)
          .replace(queryParameters: {'q': words, 'topic': videoTopic(r), 'chapter': r.chapter.id});
    } else {
      try {
        await _ensureServer();
      } on NoServerException {
        return const VideoSearch([], reason: VideoSearchReason.noServer);
      }
      uri = Uri.parse('${AppConfig.backendUrl}/api/videos/${Uri.encodeComponent(r.chapter.id)}/search')
          .replace(queryParameters: {'q': words, 'topic': videoTopic(r)});
      headers = await _headers();
    }
    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return const VideoSearch([], reason: VideoSearchReason.error);
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final list = [
        for (final v in (data['videos'] as List? ?? const []))
          if (v is Map<String, dynamic> && v['youtubeId'] is String && v['title'] is String)
            VideoItem.fromJson(v),
      ];
      final reason = switch (data['reason']) {
        'no-key' => VideoSearchReason.noKey,
        'busy' => VideoSearchReason.busy,
        'error' => VideoSearchReason.error,
        _ => null,
      };
      return VideoSearch(list, reason: reason);
    } catch (_) {
      return const VideoSearch([], reason: VideoSearchReason.error);
    }
  }

  Future<TeacherReply> ask(ChapterRef r, String question, List<ChatTurn> history,
      {List<Mistake> mistakes = const []}) async {
    if (link?.active != null) return _askOwn(r, question, history, mistakes);
    try {
      final data = await _post('/api/ask', {
        ..._chapterJson(r),
        'question': question,
        'history': _history(history),
        if (mistakes.isNotEmpty) 'mistakes': [for (final m in mistakes.take(5)) m.toJson()],
      });
      return TeacherReply(data['answer'] as String, demo: data['mock'] == true);
    } on TeacherApiException catch (e) {
      return TeacherReply(e.message, demo: true, failed: true);
    } catch (_) {
      return TeacherReply(_demoAnswer(r, question),
          demo: true, offline: true, noServer: !AppConfig.backendConfigured);
    }
  }

  List<Map<String, String>> _history(List<ChatTurn> history) => [
        for (final t in history
            .where((t) => !t.demo && t.image == null && t.badge == null)
            .toList()
            .reversed
            .take(10)
            .toList()
            .reversed)
          {'role': t.fromStudent ? 'user' : 'assistant', 'content': t.text}
      ];

  /// The teacher explains a photographed question or spots the mistake in
  /// the student's working. [mediaType] is image/jpeg, image/png or image/webp.
  Future<TeacherReply> doubt(ChapterRef r, Uint8List image, String mediaType, String note) async {
    try {
      final data = await _post('/api/doubt', {
        ..._chapterJson(r),
        'image': {'mediaType': mediaType, 'data': base64Encode(image)},
        'question': note,
      });
      return TeacherReply(data['answer'] as String, demo: data['mock'] == true);
    } on TeacherApiException catch (e) {
      return TeacherReply(e.message, demo: true, failed: true);
    } catch (_) {
      return TeacherReply(
          offline: true,
          'This is a demo answer, because the teacher server is not connected yet. '
          'Once it is, I will read your photo, explain the question step by step, '
          'and if it shows your working, point out where it went wrong.',
          demo: true);
    }
  }

  /// New practice questions for a chapter, made by the teacher server.
  Future<QuizResult> quiz(ChapterRef r) async {
    try {
      final data = await _post('/api/quiz', _chapterJson(r));
      final qs = [
        for (final q in (data['questions'] as List? ?? const []))
          ?PracticeQuestion.tryParse(q as Map<String, dynamic>, r.chapter.id)
      ];
      return QuizResult(qs, demo: data['mock'] == true);
    } on TeacherApiException catch (e) {
      return QuizResult(const [], demo: true, message: e.message);
    } catch (_) {
      return QuizResult(const [],
          demo: true,
          message: AppConfig.backendConfigured
              ? 'New practice questions come from the teacher server, which can\'t be reached right now. Please try again in a little while.'
              : 'New practice questions are made by the AI teacher, which isn\'t set up in this test app yet.');
    }
  }

  /// Marks a short written answer.
  Future<CheckResult> check(ChapterRef r, String question, String answer) async {
    try {
      final data = await _post('/api/check', {
        ..._chapterJson(r),
        'question': question,
        'answer': answer,
      });
      final v = switch (data['verdict']) {
        'correct' => Verdict.correct,
        'partly' => Verdict.partly,
        'not_yet' => Verdict.notYet,
        _ => Verdict.unknown,
      };
      return CheckResult(v, (data['feedback'] ?? '').toString(),
          modelAnswer: (data['modelAnswer'] ?? '').toString(), demo: data['mock'] == true);
    } on TeacherApiException catch (e) {
      return CheckResult(Verdict.unknown, e.message, demo: true);
    } catch (_) {
      return CheckResult(
          Verdict.unknown,
          'Written answers are marked by the teacher server, which is not connected yet. '
          'For now, compare your answer with the Notes tab.',
          demo: true);
    }
  }

  Future<StudyNotes> notes(ChapterRef r) async {
    try {
      final data = await _post('/api/notes', _chapterJson(r));
      return StudyNotes.fromJson(data['notes'] as Map<String, dynamic>);
    } catch (_) {
      return demoNotes(r);
    }
  }

  /// Notes shown when there is no teacher server. They start with "Demo notes"
  /// so they are never saved as real notes.
  static StudyNotes demoNotes(ChapterRef r) => StudyNotes(
        summary: 'Demo notes. Real notes for "${r.chapter.title}" are written by the AI teacher '
            'from the chapter itself, once the teacher server is set up. This test app has no '
            'server yet, so here is a simple way to study the chapter on your own.',
        ideas: [
          'Open Read and go through the chapter once, slowly. Note down every new word.',
          'Look closely at each picture, table and box: they often carry the main idea.',
          'After each section, close the book and say in your own words what it was about.',
          'Try the questions at the end of the chapter, then check them in Practice.',
        ],
        quiz: [
          'What is the main idea of "${r.chapter.title}"?',
          'Which three new words did you learn, and what do they mean?',
        ],
      );

  /// A guided class for the chapter (warm-up, steps with checks, recap,
  /// homework), made by the teacher server from the chapter itself.
  /// Returns null when the server can't be reached or sends no usable class.
  Future<LessonPlan?> lesson(ChapterRef r) async {
    try {
      final data = await _post('/api/lesson', _chapterJson(r));
      if (data['mock'] == true) return null;
      return LessonPlan.fromJson(data['lesson'] as Map<String, dynamic>, r);
    } catch (_) {
      return null;
    }
  }

  /// The teacher content of one chapter for a download pack: study notes,
  /// practice questions and about 50 ready-made answers to common questions.
  /// Returns null when the server can't be reached or has no pack for it.
  Future<PackContent?> pack(ChapterRef r) async {
    try {
      final data = await _post('/api/pack', _chapterJson(r));
      final n = data['notes'];
      return PackContent(
        notes: n is Map<String, dynamic> ? StudyNotes.fromJson(n) : null,
        questions: [
          for (final q in (data['questions'] as List? ?? const []))
            ?PracticeQuestion.tryParse(q as Map<String, dynamic>, r.chapter.id)
        ],
        answers: [for (final a in (data['answers'] as List? ?? const [])) ?ReadyAnswer.tryParse(a)],
        mock: data['mock'] == true,
      );
    } catch (_) {
      return null;
    }
  }

  /// Sends a parent a one-time code by text message, to give or withdraw consent.
  /// [purpose] is 'give' or 'withdraw'. [phoneE164] is like +919876543210.
  Future<ConsentReply> consentStart(String deviceId, String phoneE164, String purpose) async {
    try {
      final data = await _post('/api/consent/start',
          {'deviceId': deviceId, 'parentPhone': phoneE164, 'purpose': purpose});
      return ConsentReply(ok: true, demo: data['demo'] == true);
    } on TeacherApiException catch (e) {
      return ConsentReply(ok: false, message: e.message);
    } catch (_) {
      if (!AppConfig.backendConfigured) return ConsentReply(ok: true, demo: true);
      return ConsentReply(
          ok: false, message: 'This needs the internet. Please connect and try again.');
    }
  }

  /// Checks the parent's code. For 'give', the server records the consent; for
  /// 'withdraw', it records the withdrawal and deletes this phone's backed-up data.
  Future<ConsentReply> consentVerify(String deviceId, String phoneE164, String code,
      String purpose, String noticeVersion) async {
    try {
      final data = await _post('/api/consent/verify', {
        'deviceId': deviceId,
        'parentPhone': phoneE164,
        'code': code,
        'purpose': purpose,
        'noticeVersion': noticeVersion,
      });
      return ConsentReply(
          ok: true,
          demo: data['demo'] == true,
          parent: data['parent'] as String?,
          at: data['at'] as int?);
    } on TeacherApiException catch (e) {
      return ConsentReply(ok: false, message: e.message);
    } catch (_) {
      // Demo builds without a teacher server: the demo code works on the phone only.
      if (!AppConfig.backendConfigured) {
        if (code.trim() != AppConfig.demoOtp) {
          return ConsentReply(
              ok: false,
              message: 'That code is not right. In demo mode the code is ${AppConfig.demoOtp}.');
        }
        return ConsentReply(
            ok: true,
            demo: true,
            parent: maskPhone(phoneE164),
            at: DateTime.now().millisecondsSinceEpoch);
      }
      return ConsentReply(
          ok: false, message: 'This needs the internet. Please connect and try again.');
    }
  }

  /// Backs up this phone's progress to the teacher server. Returns true when saved.
  /// [adult] says the student told the app they are 18 or older; otherwise the
  /// server keeps the backup only once a parent has given consent.
  Future<bool> syncProgress(String deviceId, Map<String, dynamic> progress,
      {bool adult = false}) async {
    try {
      final data = await _post(
          '/api/sync', {'deviceId': deviceId, 'progress': progress, 'adult': adult});
      return data['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Asks the student's own linked AI account, in the same teacher style.
  Future<TeacherReply> _askOwn(
      ChapterRef r, String question, List<ChatTurn> history, List<Mistake> mistakes) async {
    final system = [
      'You are a kind, patient school teacher for a ${r.levelLabel} student.',
      'They are studying "${r.chapter.title}" (chapter ${r.chapter.no}) from the ${r.subject.name} book "${r.book.title}"'
          '${r.curriculum == Curriculum.ncert ? ' by NCERT, India' : ' (US STEM, OpenStax)'}.',
      'Answer from what that chapter teaches, in simple words for their age, with one everyday example.',
      'Keep answers short. Show working step by step for sums. End with one small question to check they understood.',
      'Stay on school learning. If asked about anything unsafe or unrelated, gently bring them back to the chapter.',
      if (mistakes.isNotEmpty)
        'They recently got these practice questions wrong: '
            '${mistakes.take(5).map((m) => '"${m.question}" (chose ${m.given}, right answer ${m.correct})').join('; ')}. '
            'Clear up those misunderstandings when relevant.',
      if (language == 'hi')
        'Answer in simple Hindi written in Devanagari, keeping science and maths terms in English in brackets the first time.',
    ].join(' ');
    final turns = [
      for (final t in history.where((t) => !t.demo && t.image == null && t.badge == null).toList().reversed.take(10).toList().reversed)
        AiTurn(t.fromStudent, t.text),
      AiTurn(true, question),
    ];
    // Providers expect the conversation to start with the student.
    while (turns.isNotEmpty && !turns.first.fromStudent) {
      turns.removeAt(0);
    }
    try {
      return TeacherReply(await link!.ask(system: system, history: turns));
    } on AiLinkException catch (e) {
      return TeacherReply(e.message, failed: true);
    }
  }

  /// Sends a student's report about a wrong or unsuitable answer.
  /// Returns false when there is no teacher server to send it to.
  Future<bool> reportAnswer(ChapterRef r, String question, String answer, String reason) async {
    try {
      final data = await _post('/api/report', {
        'chapterId': r.chapter.id,
        'question': question,
        'answer': answer,
        'reason': reason,
      });
      return data['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Deletes this phone's backup and consent record on the teacher server.
  /// True when deleted, or when this build has no server (nothing is kept).
  Future<bool> deleteMyData(String deviceId) async {
    if (!AppConfig.backendConfigured) return true;
    try {
      final data = await _post('/api/delete-my-data', {'deviceId': deviceId});
      return data['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  /// What the teacher server keeps for this phone, or null when it can't say.
  Future<Map<String, dynamic>?> myData(String deviceId) async {
    if (!AppConfig.backendConfigured) return {};
    try {
      return await _post('/api/my-data', {'deviceId': deviceId});
    } catch (_) {
      return null;
    }
  }

  String _demoAnswer(ChapterRef r, String q) =>
      'This is a demo answer, because the teacher server is not connected yet. '
      'Once it is, I will answer "$q" using the text of "${r.chapter.title}" from your '
      '${r.levelLabel} ${r.subject.name} book, in simple words, with an example.';
}

/// No teacher server in this build, or it can't be reached right now.
class NoServerException implements Exception {
  const NoServerException();
}

class TeacherApiException implements Exception {
  TeacherApiException(this.message);
  final String message;
}

/// +919876543210 -> +91******3210
String maskPhone(String e164) {
  if (e164.length <= 7) return e164;
  return '${e164.substring(0, 3)}${'*' * (e164.length - 7)}${e164.substring(e164.length - 4)}';
}

enum VideoSearchReason { noServer, noKey, busy, error }

/// What a video search found, and why it found nothing when it didn't.
class VideoSearch {
  const VideoSearch(this.videos, {this.reason});
  final List<VideoItem> videos;
  final VideoSearchReason? reason;
}
