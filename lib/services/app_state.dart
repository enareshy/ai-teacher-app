import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/catalogue.dart';

/// Small per-device preferences: name, syllabus, chosen class, recent chapters, voice.
class AppState extends ChangeNotifier {
  String name = '';
  Curriculum curriculum = Curriculum.ncert;
  int? _ncertClass;
  int? _usGrade;

  /// The class (India) or grade (US) chosen for the current syllabus.
  int? get classNo => curriculum == Curriculum.us ? _usGrade : _ncertClass;
  List<String> recent = [];
  bool speakAnswers = true;

  /// Profile details the student can change in Profile.
  String school = '';
  int avatar = 0;

  /// The language for the teacher's answers: "en" (English) or "hi" (Hindi).
  String language = 'en';
  late SharedPreferences _p;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    name = _p.getString('profile.name') ?? '';
    curriculum = CurriculumText.parse(_p.getString('profile.curriculum'));
    _ncertClass = _p.getInt('profile.class');
    _usGrade = _p.getInt('profile.usGrade');
    recent = _p.getStringList('recent') ?? [];
    speakAnswers = _p.getBool('voice.speak') ?? true;
    school = _p.getString('profile.school') ?? '';
    avatar = _p.getInt('profile.avatar') ?? 0;
    language = _p.getString('profile.language') ?? 'en';
  }

  Future<void> setSchool(String v) async {
    school = v.trim();
    await _p.setString('profile.school', school);
    notifyListeners();
  }

  Future<void> setAvatar(int v) async {
    avatar = v;
    await _p.setInt('profile.avatar', v);
    notifyListeners();
  }

  Future<void> setLanguage(String v) async {
    language = v;
    await _p.setString('profile.language', v);
    notifyListeners();
  }

  Future<void> setName(String v) async {
    name = v.trim();
    await _p.setString('profile.name', name);
    notifyListeners();
  }

  Future<void> setCurriculum(Curriculum c) async {
    curriculum = c;
    await _p.setString('profile.curriculum', c.key);
    notifyListeners();
  }

  Future<void> setClass(int v) async {
    if (curriculum == Curriculum.us) {
      _usGrade = v;
      await _p.setInt('profile.usGrade', v);
    } else {
      _ncertClass = v;
      await _p.setInt('profile.class', v);
    }
    notifyListeners();
  }

  Future<void> openedChapter(String id) async {
    recent = [id, ...recent.where((r) => r != id)].take(6).toList();
    await _p.setStringList('recent', recent);
    notifyListeners();
  }

  Future<void> setSpeakAnswers(bool v) async {
    speakAnswers = v;
    await _p.setBool('voice.speak', v);
    notifyListeners();
  }

  String? cachedNotes(String chapterId) => _p.getString('notes.$chapterId');
  Future<void> saveNotes(String chapterId, String json) => _p.setString('notes.$chapterId', json);

  /// Practice questions the teacher server made, kept so they work offline.
  String? cachedQuiz(String chapterId) => _p.getString('quiz.$chapterId');
  Future<void> saveQuiz(String chapterId, String json) => _p.setString('quiz.$chapterId', json);
}
