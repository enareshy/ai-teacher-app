/// App-wide settings, set at build time and never written in the code:
///   flutter build appbundle --dart-define-from-file=config.json
/// Copy config.example.json to config.json (which git ignores) and fill it in.
class AppConfig {
  /// Address of the AI teacher backend (see /backend in this repository).
  /// 10.0.2.2 is the Android emulator's address for the computer it runs on.
  /// True when the build names a teacher server. Demo builds without one accept the
  /// demo code for parent consent on the phone only.
  static const backendConfigured = bool.hasEnvironment('BACKEND_URL');

  static const backendUrl =
      String.fromEnvironment('BACKEND_URL', defaultValue: 'http://10.0.2.2:8080');

  /// Optional address of a small video-search service (tool/video_search_apps_script.gs)
  /// for builds without the full teacher server. It keeps the YouTube key off the device.
  static const videoSearchUrl = String.fromEnvironment('VIDEO_SEARCH_URL');

  /// Optional shared token the backend checks (APP_TOKEN in backend/.env).
  /// Replace with the Firebase ID token once real sign-in is connected.
  static const appToken = String.fromEnvironment('APP_TOKEN', defaultValue: '');

  /// Demo sign-in: any 10-digit number works with this code.
  /// Remove once Firebase phone sign-in is connected (see SETUP.md).
  static const demoOtp = '123456';

  /// Back up progress and practice scores to the teacher server when online.
  /// Build with --dart-define=BACKUP_PROGRESS=false to keep them on the phone only
  /// (for example until a parent-consent step is added, see SETUP.md).
  static const backupProgress = bool.fromEnvironment('BACKUP_PROGRESS', defaultValue: true);

  static const appName = 'AI Teacher';

  // ---- Firebase phone sign-in (SETUP.md, section 2) -------------------------
  // Values from Firebase console, Project settings, Your apps. With these set,
  // the app signs in with a real SMS code instead of the demo code.
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const firebaseWebAppId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const firebaseConfigured =
      firebaseApiKey != '' && firebaseAppId != '' && firebaseProjectId != '';

  // ---- Students' own AI accounts ------------------------------------------
  /// Which AI services a student can link, in order. Change without code with
  /// --dart-define=AI_PROVIDERS=claude,chatgpt,gemini,grok
  static const aiProviders =
      String.fromEnvironment('AI_PROVIDERS', defaultValue: 'claude,chatgpt,gemini,grok');

  /// The teacher's connector address for Claude, ChatGPT, Gemini and Grok apps.
  static String get mcpUrl => '$backendUrl/mcp';

  /// Public pages Google Play asks for.
  static String get privacyUrl => '$backendUrl/privacy';
  static String get deleteAccountUrl => '$backendUrl/delete-account';
}
