import 'dart:ui' show PointerDeviceKind;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app_services.dart';
import 'config.dart';
import 'screens/consent_screens.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/auth_service.dart';
import 'services/firebase_auth_service.dart';
import 'services/consent_service.dart';
import 'theme.dart';
import 'widgets/celebrations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Real SMS sign-in when the build has Firebase settings (SETUP.md section 2);
  // otherwise the demo sign-in, so the app runs without any keys.
  AuthService auth = MockAuthService();
  // Firebase has no phone sign-in on Windows, so the Windows test app keeps the
  // demo sign-in.
  final windows = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  if (AppConfig.firebaseConfigured && !windows) {
    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: AppConfig.firebaseApiKey,
        appId: kIsWeb && AppConfig.firebaseWebAppId != '' ? AppConfig.firebaseWebAppId : AppConfig.firebaseAppId,
        messagingSenderId: AppConfig.firebaseSenderId,
        projectId: AppConfig.firebaseProjectId,
        authDomain: '${AppConfig.firebaseProjectId}.firebaseapp.com',
      ),
    );
    auth = FirebaseAuthService();
  }
  runApp(MultiProvider(
    providers: await startServices(auth: auth),
    child: const AiTeacherApp(),
  ));
}

class AiTeacherApp extends StatelessWidget {
  const AiTeacherApp({super.key});

  @override
  Widget build(BuildContext context) {
    final signedIn = context.watch<AuthService>().signedIn;
    final askAge = context.watch<ConsentService>().needsAgeCheck;
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      // On a laptop, lists can be dragged with the mouse or trackpad as well as
      // scrolled with the wheel, the same as with a finger on a phone.
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: PointerDeviceKind.values.toSet(),
      ),
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      // Badges, new levels and the daily goal pop up over any screen.
      builder: (context, child) => CelebrationHost(child: child ?? const SizedBox.shrink()),
      home: !signedIn
          ? const LoginScreen()
          : askAge
              ? const AgeCheckScreen()
              : const HomeScreen(),
    );
  }
}
