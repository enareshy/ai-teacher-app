// Reads the words in a photo on the phone itself (no internet), using
// Google's ML Kit text recognition on Android. The web version has no
// on-device reader, so it returns null there.
export 'ocr_stub.dart' if (dart.library.io) 'ocr_mlkit.dart';
