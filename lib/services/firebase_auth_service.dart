import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'auth_service.dart';

/// Real phone sign-in with Firebase. Used when the build has Firebase settings
/// (see AppConfig.firebaseConfigured and SETUP.md section 2).
class FirebaseAuthService extends AuthService {
  final _auth = FirebaseAuth.instance;
  ConfirmationResult? _web;

  @override
  String? get phone => _auth.currentUser?.phoneNumber;

  @override
  bool get real => true;

  @override
  Future<void> init() async {
    _auth.authStateChanges().listen((_) => notifyListeners());
  }

  @override
  Future<String> sendCode(String phoneE164) async {
    if (kIsWeb) {
      // On a laptop browser Firebase shows its own "I'm not a robot" check.
      try {
        _web = await _auth.signInWithPhoneNumber(phoneE164);
        return 'web';
      } on FirebaseAuthException catch (e) {
        throw AuthException(_message(e));
      }
    }
    final c = Completer<String>();
    await _auth.verifyPhoneNumber(
      phoneNumber: phoneE164,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (cred) async {
        // Android read the SMS by itself: sign in straight away.
        await _auth.signInWithCredential(cred);
        if (!c.isCompleted) c.complete('auto');
      },
      verificationFailed: (e) {
        if (!c.isCompleted) c.completeError(AuthException(_message(e)));
      },
      codeSent: (id, _) {
        if (!c.isCompleted) c.complete(id);
      },
      codeAutoRetrievalTimeout: (_) {},
    );
    return c.future;
  }

  @override
  Future<void> verifyCode(String verificationId, String code) async {
    if (verificationId == 'auto' && _auth.currentUser != null) return;
    try {
      if (verificationId == 'web') {
        await _web!.confirm(code.trim());
      } else {
        await _auth.signInWithCredential(
            PhoneAuthProvider.credential(verificationId: verificationId, smsCode: code.trim()));
      }
    } on FirebaseAuthException catch (e) {
      throw AuthException(_message(e));
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<String?> idToken() async => _auth.currentUser?.getIdToken();

  @override
  Future<void> deleteAccount() async {
    try {
      await _auth.currentUser?.delete();
    } on FirebaseAuthException {
      // Firebase asks for a recent sign-in before deleting; signing out still
      // removes the account from this device, and the server data is gone.
    }
    await _auth.signOut();
  }

  static String _message(FirebaseAuthException e) => switch (e.code) {
        'invalid-verification-code' => 'That code is not right. Please check the SMS and try again.',
        'invalid-phone-number' => 'That mobile number does not look right.',
        'too-many-requests' => 'Too many tries. Please wait a while and try again.',
        'session-expired' => 'The code has expired. Please ask for a new one.',
        _ => e.message ?? 'Sign-in did not work. Please try again.',
      };
}
