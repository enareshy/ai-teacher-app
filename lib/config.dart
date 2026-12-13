/// App-wide settings. Values can be set at build time, for example:
///   flutter build apk --dart-define=BACKEND_URL=https://teacher.example.com
class AppConfig {
  /// Address of the AI teacher backend (see /backend in this repository).
  /// 10.0.2.2 is the Android emulator's address for the computer it runs on.
  /// True when the build names a teacher server. Demo builds without one accept the
  /// demo code for parent consent on the phone only.
  static const backendConfigured = bool.hasEnvironment('BACKEND_URL');

  static const backendUrl =
      String.fromEnvironment('BACKEND_URL', defaultValue: 'http://10.0.2.2:8080');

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
}
