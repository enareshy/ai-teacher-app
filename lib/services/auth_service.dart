import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

/// Sign-in by phone number with a one-time code.
///
/// The app ships with [MockAuthService] so it runs without any keys.
/// To switch to real Firebase phone sign-in, follow SETUP.md section 2:
/// add `firebase_core` and `firebase_auth`, create `FirebaseAuthService`
/// (a sketch is at the bottom of this file) and use it in main.dart.
abstract class AuthService extends ChangeNotifier {
  String? get phone;
  bool get signedIn => phone != null;

  Future<void> init();

  /// Sends a one-time code by SMS. Returns an id to pass to [verifyCode].
  Future<String> sendCode(String phoneE164);

  /// Checks the code. Throws [AuthException] when it is wrong.
  Future<void> verifyCode(String verificationId, String code);

  Future<void> signOut();

  /// Token the backend can check. Mock sign-in returns null.
  Future<String?> idToken();
}

class AuthException implements Exception {
  AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Stand-in sign-in that works offline. Any 10-digit number, code 123456.
class MockAuthService extends AuthService {
  String? _phone;
  String? _pending;

  @override
  String? get phone => _phone;

  @override
  Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    _phone = p.getString('auth.phone');
    notifyListeners();
  }

  @override
  Future<String> sendCode(String phoneE164) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    _pending = phoneE164;
    return 'mock-${DateTime.now().millisecondsSinceEpoch}';
  }

  @override
  Future<void> verifyCode(String verificationId, String code) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (code.trim() != AppConfig.demoOtp || _pending == null) {
      throw AuthException('That code is not right. In demo mode the code is ${AppConfig.demoOtp}.');
    }
    _phone = _pending;
    final p = await SharedPreferences.getInstance();
    await p.setString('auth.phone', _phone!);
    notifyListeners();
  }

  @override
  Future<void> signOut() async {
    _phone = null;
    final p = await SharedPreferences.getInstance();
    await p.remove('auth.phone');
    notifyListeners();
  }

  @override
  Future<String?> idToken() async => null;
}

/*
// ---- FirebaseAuthService sketch (enable after adding Firebase, see SETUP.md) ----
// import 'dart:async';
// import 'package:firebase_auth/firebase_auth.dart';
//
// class FirebaseAuthService extends AuthService {
//   final _auth = FirebaseAuth.instance;
//   @override String? get phone => _auth.currentUser?.phoneNumber;
//   @override Future<void> init() async {
//     _auth.authStateChanges().listen((_) => notifyListeners());
//   }
//   @override Future<String> sendCode(String phoneE164) {
//     final c = Completer<String>();
//     _auth.verifyPhoneNumber(
//       phoneNumber: phoneE164,
//       verificationCompleted: (cred) async { await _auth.signInWithCredential(cred); },
//       verificationFailed: (e) => c.completeError(AuthException(e.message ?? 'Could not send the code')),
//       codeSent: (id, _) => c.complete(id),
//       codeAutoRetrievalTimeout: (_) {},
//     );
//     return c.future;
//   }
//   @override Future<void> verifyCode(String id, String code) async {
//     try {
//       await _auth.signInWithCredential(
//           PhoneAuthProvider.credential(verificationId: id, smsCode: code));
//     } on FirebaseAuthException catch (e) {
//       throw AuthException(e.message ?? 'That code is not right.');
//     }
//   }
//   @override Future<void> signOut() => _auth.signOut();
//   @override Future<String?> idToken() async => _auth.currentUser?.getIdToken();
// }
*/
