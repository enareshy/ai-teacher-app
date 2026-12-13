import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app_services.dart';
import 'config.dart';
import 'screens/consent_screens.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/auth_service.dart';
import 'services/consent_service.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Real sign-in: replace MockAuthService with FirebaseAuthService and call
  // `await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);`
  // here first. See SETUP.md section 2.
  final AuthService auth = MockAuthService();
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
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: !signedIn
          ? const LoginScreen()
          : askAge
              ? const AgeCheckScreen()
              : const HomeScreen(),
    );
  }
}
