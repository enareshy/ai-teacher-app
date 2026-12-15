import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

/// The AI services a paid student can link their own account from.
enum AiProvider { claude, chatgpt, gemini, grok }

extension AiProviderInfo on AiProvider {
  String get label => switch (this) {
        AiProvider.claude => 'Claude',
        AiProvider.chatgpt => 'ChatGPT',
        AiProvider.gemini => 'Gemini',
        AiProvider.grok => 'Grok',
      };

  String get company => switch (this) {
        AiProvider.claude => 'Anthropic',
        AiProvider.chatgpt => 'OpenAI',
        AiProvider.gemini => 'Google',
        AiProvider.grok => 'xAI',
      };

  /// Where a parent makes an API key, shown as text for them to visit.
  String get keySite => switch (this) {
        AiProvider.claude => 'platform.claude.com',
        AiProvider.chatgpt => 'platform.openai.com',
        AiProvider.gemini => 'aistudio.google.com',
        AiProvider.grok => 'console.x.ai',
      };

  /// How to add the AI Teacher connector inside that company's own app.
  String get connectorSteps => switch (this) {
        AiProvider.claude => 'In Claude, open Settings, Connectors, Add custom connector, and paste the address.',
        AiProvider.chatgpt =>
          'In ChatGPT on the web, turn on Developer mode in Settings, then add a custom app (connector) with the address.',
        AiProvider.gemini =>
          'In Gemini on the web, open Settings, Connected services (apps), choose Custom, and paste the address.',
        AiProvider.grok => 'In Grok on the web, open grok.com/connectors, add a custom connector and paste the address.',
      };

  static AiProvider? parse(String? s) => AiProvider.values.where((p) => p.name == s).firstOrNull;
}

/// A turn in a conversation sent to the student's own AI.
class AiTurn {
  const AiTurn(this.fromStudent, this.text);
  final bool fromStudent;
  final String text;
}

class AiLinkException implements Exception {
  AiLinkException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A paid student's own AI account, used for the Ask tab instead of the
/// teacher server. The key is kept in the phone's secure storage (Android
/// Keystore), is never sent to the teacher server, and goes only to the
/// company it belongs to.
class AiLinkService extends ChangeNotifier {
  AiLinkService({FlutterSecureStorage? storage}) : _store = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _store;
  late SharedPreferences _p;

  /// Services this build offers, from AppConfig.aiProviders.
  final List<AiProvider> offered = [
    for (final s in AppConfig.aiProviders.split(','))
      if (AiProviderInfo.parse(s.trim()) != null) AiProviderInfo.parse(s.trim())!,
  ];

  final Set<AiProvider> linked = {};
  final Map<AiProvider, String> models = {};
  AiProvider? active;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    for (final p in offered) {
      try {
        if ((await _store.read(key: _key(p))) != null) linked.add(p);
      } catch (_) {
        // Secure storage unavailable (for example in tests): nothing linked.
      }
      final m = _p.getString('ai.model.${p.name}');
      if (m != null) models[p] = m;
    }
    final a = AiProviderInfo.parse(_p.getString('ai.active'));
    active = a != null && linked.contains(a) ? a : null;
  }

  String _key(AiProvider p) => 'ai.key.${p.name}';

  /// Checks the key with the company and returns the models it can use,
  /// best guess first.
  Future<List<String>> checkKey(AiProvider p, String key) async {
    final k = key.trim();
    if (k.length < 10) throw AiLinkException('That key looks too short.');
    final http.Response res;
    try {
      res = await switch (p) {
        AiProvider.claude => http.get(Uri.parse('https://api.anthropic.com/v1/models?limit=100'), headers: _claudeHeaders(k)),
        AiProvider.chatgpt => http.get(Uri.parse('https://api.openai.com/v1/models'), headers: {'Authorization': 'Bearer $k'}),
        AiProvider.grok => http.get(Uri.parse('https://api.x.ai/v1/models'), headers: {'Authorization': 'Bearer $k'}),
        AiProvider.gemini => http.get(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models?pageSize=200'),
            headers: {'x-goog-api-key': k}),
      }
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      throw AiLinkException('Could not reach ${p.company}. Check the internet connection.');
    }
    if (res.statusCode == 401 || res.statusCode == 403 || res.statusCode == 400) {
      throw AiLinkException('${p.company} did not accept this key.');
    }
    if (res.statusCode != 200) throw AiLinkException('${p.company} had a problem (${res.statusCode}). Try again later.');
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final ids = <String>[
      if (p == AiProvider.gemini)
        for (final m in (j['models'] as List? ?? const []))
          if ((m['supportedGenerationMethods'] as List? ?? const []).contains('generateContent'))
            (m['name'] as String).replaceFirst('models/', '')
      else
        for (final m in (j['data'] as List? ?? const [])) m['id'] as String,
    ];
    return _rank(p, ids);
  }

  /// Puts chat models first, newest-looking names first.
  static List<String> _rank(AiProvider p, List<String> ids) {
    bool chat(String id) => switch (p) {
          AiProvider.claude => id.startsWith('claude'),
          AiProvider.chatgpt => id.startsWith('gpt') && !RegExp(r'audio|realtime|image|tts|transcribe|search').hasMatch(id),
          AiProvider.gemini => id.startsWith('gemini') && !RegExp(r'embedding|image|tts|live|audio').hasMatch(id),
          AiProvider.grok => id.startsWith('grok') && !id.contains('image'),
        };
    final good = ids.where(chat).toList()..sort((a, b) => b.compareTo(a));
    if (p == AiProvider.claude) {
      // Anthropic's own recommended default first when the key can use it.
      good.sort((a, b) => (b == 'claude-opus-5-5' ? 1 : 0) - (a == 'claude-opus-5-5' ? 1 : 0));
    }
    final rest = ids.where((i) => !chat(i)).toList();
    return [...good, ...rest];
  }

  Future<void> link(AiProvider p, String key, String model) async {
    await _store.write(key: _key(p), value: key.trim());
    linked.add(p);
    models[p] = model;
    await _p.setString('ai.model.${p.name}', model);
    await setActive(p);
  }

  Future<void> unlink(AiProvider p) async {
    await _store.delete(key: _key(p));
    linked.remove(p);
    if (active == p) await setActive(null);
    notifyListeners();
  }

  /// Which linked account answers in the Ask tab; null means the free teacher.
  Future<void> setActive(AiProvider? p) async {
    active = p;
    if (p == null) {
      await _p.remove('ai.active');
    } else {
      await _p.setString('ai.active', p.name);
    }
    notifyListeners();
  }

  Future<void> forgetAll() async {
    for (final p in AiProvider.values) {
      try {
        await _store.delete(key: _key(p));
      } catch (_) {}
    }
    linked.clear();
    active = null;
    notifyListeners();
  }

  Map<String, String> _claudeHeaders(String key) => {
        'x-api-key': key,
        'anthropic-version': '2023-06-01',
        'content-type': 'application/json',
        // Needed when the key is used straight from a browser (laptop version).
        if (kIsWeb) 'anthropic-dangerous-direct-browser-access': 'true',
      };

  /// Asks the active account. [history] is oldest first and ends with the question.
  Future<String> ask({required String system, required List<AiTurn> history}) async {
    final p = active;
    if (p == null) throw AiLinkException('No AI account is linked.');
    final key = await _store.read(key: _key(p));
    if (key == null) throw AiLinkException('The ${p.label} key is missing. Link it again in Settings.');
    final model = models[p] ?? '';
    final http.Response res;
    try {
      res = await switch (p) {
        AiProvider.claude => http.post(Uri.parse('https://api.anthropic.com/v1/messages'),
            headers: _claudeHeaders(key),
            body: jsonEncode({
              'model': model,
              'max_tokens': 4000,
              'system': system,
              'messages': [
                for (final t in history) {'role': t.fromStudent ? 'user' : 'assistant', 'content': t.text}
              ],
            })),
        AiProvider.chatgpt || AiProvider.grok => http.post(
            Uri.parse(p == AiProvider.grok
                ? 'https://api.x.ai/v1/chat/completions'
                : 'https://api.openai.com/v1/chat/completions'),
            headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': model,
              'messages': [
                {'role': 'system', 'content': system},
                for (final t in history) {'role': t.fromStudent ? 'user' : 'assistant', 'content': t.text}
              ],
            })),
        AiProvider.gemini => http.post(
            Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/${Uri.encodeComponent(model)}:generateContent'),
            headers: {'x-goog-api-key': key, 'Content-Type': 'application/json'},
            body: jsonEncode({
              'systemInstruction': {
                'parts': [
                  {'text': system}
                ]
              },
              'contents': [
                for (final t in history)
                  {
                    'role': t.fromStudent ? 'user' : 'model',
                    'parts': [
                      {'text': t.text}
                    ]
                  }
              ],
            })),
      }
          .timeout(const Duration(seconds: 120));
    } catch (_) {
      throw AiLinkException('Could not reach ${p.label}. Check the internet connection.');
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw AiLinkException('${p.company} did not accept the key. Link ${p.label} again in Settings.');
    }
    if (res.statusCode == 429) throw AiLinkException('${p.label} says the account has reached its limit for now.');
    if (res.statusCode != 200) throw AiLinkException('${p.label} had a problem (${res.statusCode}). Try again later.');
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final text = switch (p) {
      AiProvider.claude => [
          for (final b in (j['content'] as List? ?? const []))
            if (b['type'] == 'text') b['text'] as String
        ].join('\n'),
      AiProvider.chatgpt || AiProvider.grok =>
        ((j['choices'] as List?)?.firstOrNull?['message']?['content'] as String?) ?? '',
      AiProvider.gemini => [
          for (final part in ((j['candidates'] as List?)?.firstOrNull?['content']?['parts'] as List? ?? const []))
            if (part['text'] is String) part['text'] as String
        ].join(),
    };
    if (j['stop_reason'] == 'refusal' || text.trim().isEmpty) {
      throw AiLinkException('${p.label} did not give an answer to that. Try asking in another way.');
    }
    return text.trim();
  }
}
