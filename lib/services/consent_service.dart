import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'teacher_api.dart';

/// Whether the student said they are under 18 (India's DPDP Act calls them a child).
enum AgeGroup { unknown, child, adult }

enum ConsentStatus { none, given, withdrawn }

/// Parent consent before a child's progress leaves the phone (India's DPDP Act).
///
/// The student says at the start whether they are under 18. For a student under
/// 18, progress and practice scores stay on the phone until a parent confirms
/// their own phone number with a one-time code and agrees to [notice]. The
/// parent can withdraw later, which also deletes the backup on the server.
class ConsentService extends ChangeNotifier {
  ConsentService(this.api);

  final TeacherApi api;
  late SharedPreferences _p;

  /// Change this when the notice's words change, so a new consent is asked for.
  static const noticeVersion = '2026-12-21';

  /// What the parent agrees to. Plain words; see SETUP.md for what a lawyer should check.
  static const notice = [
    'Your child\'s learning progress is backed up to the AI Teacher server, so it is not lost '
        'if the phone is lost or changed.',
    'The backup holds which chapters were read, practice answers, revision dates, study time '
        'per chapter, videos watched, stars, classes finished and a summary for each subject. '
        'It is kept under a random number for this phone, not your child\'s name.',
    'You can see the summary for each subject on your own phone, on the teacher server\'s '
        'parent page, with this mobile number and a code sent to it.',
    'It is used only to keep your child\'s learning safe and to help the teacher explain '
        'better. It is not sold, and not used for adverts.',
    'You can withdraw at any time from the menu (Parent consent). Withdrawing deletes the '
        'backup from the server. Learning on the phone keeps working.',
  ];

  AgeGroup age = AgeGroup.unknown;
  ConsentStatus status = ConsentStatus.none;

  /// The parent's number with most digits hidden, once consent is given.
  String? parent;
  int? at;
  bool demo = false;

  /// The random id the backup is kept under (shared with the sync service).
  String deviceId = '';

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    deviceId = deviceIdFrom(_p);
    age = AgeGroup.values.asNameMap()[_p.getString('consent.age')] ?? AgeGroup.unknown;
    status = ConsentStatus.values.asNameMap()[_p.getString('consent.status')] ?? ConsentStatus.none;
    // A consent given to an older notice no longer counts.
    if (status == ConsentStatus.given && _p.getString('consent.version') != noticeVersion) {
      status = ConsentStatus.none;
    }
    parent = _p.getString('consent.parent');
    at = _p.getInt('consent.at');
    demo = _p.getBool('consent.demo') ?? false;
    notifyListeners();
  }

  bool get needsAgeCheck => age == AgeGroup.unknown;

  /// Progress may leave the phone: an adult, or a child whose parent agreed.
  bool get canBackup =>
      age == AgeGroup.adult || (age == AgeGroup.child && status == ConsentStatus.given);

  Future<void> setAge(AgeGroup a) async {
    age = a;
    await _p.setString('consent.age', a.name);
    notifyListeners();
  }

  /// Sends the parent a code. Returns an error message, or null when sent.
  Future<String?> sendCode(String parentE164, {required bool withdraw}) async {
    final r = await api.consentStart(deviceId, parentE164, withdraw ? 'withdraw' : 'give');
    return r.ok ? null : r.message;
  }

  /// Checks the parent's code and records consent. Returns an error message, or null.
  Future<String?> give(String parentE164, String code) async {
    final r = await api.consentVerify(deviceId, parentE164, code, 'give', noticeVersion);
    if (!r.ok) return r.message;
    status = ConsentStatus.given;
    parent = r.parent ?? maskPhone(parentE164);
    at = r.at ?? DateTime.now().millisecondsSinceEpoch;
    demo = r.demo;
    await Future.wait([
      _p.setString('consent.status', status.name),
      _p.setString('consent.version', noticeVersion),
      _p.setString('consent.parent', parent!),
      _p.setInt('consent.at', at!),
      _p.setBool('consent.demo', demo),
    ]);
    notifyListeners();
    return null;
  }

  /// Checks the parent's code, withdraws consent and has the server delete the
  /// backup. Returns an error message, or null.
  Future<String?> withdraw(String parentE164, String code) async {
    final r = await api.consentVerify(deviceId, parentE164, code, 'withdraw', noticeVersion);
    if (!r.ok) return r.message;
    status = ConsentStatus.withdrawn;
    at = r.at ?? DateTime.now().millisecondsSinceEpoch;
    await Future.wait([
      _p.setString('consent.status', status.name),
      _p.setInt('consent.at', at!),
    ]);
    notifyListeners();
    return null;
  }
}

/// This phone's random backup id, made once and kept.
String deviceIdFrom(SharedPreferences p) {
  var id = p.getString('device.id');
  if (id == null || id.isEmpty) {
    final r = Random.secure();
    id = List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
    p.setString('device.id', id);
  }
  return id;
}
