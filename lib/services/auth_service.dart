import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

/// Sign-in by phone number with a one-time code.
///
/// Builds without Firebase settings use [MockAuthService], so the app runs
/// without any keys. With them, main.dart uses FirebaseAuthService.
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

  /// True when sign-in sends a real SMS (not the demo code).
  bool get real => false;

  /// Removes the sign-in account, then signs out.
  Future<void> deleteAccount() => signOut();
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
