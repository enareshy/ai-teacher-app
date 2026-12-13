import 'dart:io' show Platform;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// The printed or handwritten Latin-script text in a photo, read on the
/// phone. Returns null when nothing could be read or the reader isn't there.
Future<String?> readTextFromPhoto(String path) async {
  if (!(Platform.isAndroid || Platform.isIOS)) return null;
  final reader = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await reader.processImage(InputImage.fromFilePath(path));
    final text = result.text.replaceAll(RegExp(r'[ \t]+'), ' ').trim();
    return text.isEmpty ? null : text;
  } catch (_) {
    return null;
  } finally {
    await reader.close().catchError((Object _) {});
  }
}
