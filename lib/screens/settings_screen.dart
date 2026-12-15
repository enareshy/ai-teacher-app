import 'dart:convert';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../layout.dart';
import '../models/catalogue.dart';
import '../offline/offline_paths.dart';
import '../services/ai_link_service.dart';
import '../services/app_state.dart';
import '../services/auth_service.dart';
import '../services/consent_service.dart';
import '../services/progress_service.dart';
import '../services/teacher_api.dart';
import 'consent_screens.dart';
import 'packs_screen.dart';

/// The pictures a student can pick for their profile.
const avatars = ['🦁', '🐯', '🐘', '🦉', '🐬', '🚀', '🌻', '⭐', '📚', '🧪'];

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) {
    final i = context.watch<AppState>().avatar.clamp(0, avatars.length - 1);
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      child: Text(avatars[i], style: TextStyle(fontSize: size * 0.5)),
    );
  }
}

/// A page that keeps a comfortable width on tablets and laptops.
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Readable(
          maxWidth: 640,
          child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: children),
        ),
      );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}

void _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

// ---------------------------------------------------------------------------
// Profile
// ---------------------------------------------------------------------------

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final _name = TextEditingController(text: context.read<AppState>().name);
  late final _school = TextEditingController(text: context.read<AppState>().school);

  @override
  void dispose() {
    _name.dispose();
    _school.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = context.read<AppState>();
    await s.setName(_name.text);
    await s.setSchool(_school.text);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final consent = context.watch<ConsentService>();
    final phone = context.watch<AuthService>().phone ?? '';
    final t = Theme.of(context);
    final levels = List.generate(12, (i) => i + 1);
    return _Page(title: 'Profile', children: [
      const SizedBox(height: 8),
      const Center(child: ProfileAvatar(size: 88)),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          for (var i = 0; i < avatars.length; i++)
            ChoiceChip(
              label: Text(avatars[i], style: const TextStyle(fontSize: 20)),
              selected: s.avatar == i,
              onSelected: (_) => s.setAvatar(i),
            ),
        ]),
      ),
      const _Heading('About you'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name'),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _school,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'School (optional)'),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerRight, child: FilledButton(onPressed: _save, child: const Text('Save'))),
        ]),
      ),
      const _Heading('Studies'),
      ListTile(
        leading: const Icon(Icons.account_balance_outlined),
        title: const Text('Board and syllabus'),
        subtitle: Text(s.curriculum == Curriculum.us ? 'US STEM (OpenStax books)' : 'CBSE and state boards using NCERT books'),
        trailing: SegmentedButton<Curriculum>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: Curriculum.ncert, label: Text('NCERT')),
            ButtonSegment(value: Curriculum.us, label: Text('US')),
          ],
          selected: {s.curriculum},
          onSelectionChanged: (v) => s.setCurriculum(v.first),
        ),
      ),
      ListTile(
        leading: const Icon(Icons.school_outlined),
        title: Text(s.curriculum.levelWord),
        trailing: DropdownButton<int>(
          value: s.classNo,
          hint: const Text('Choose'),
          items: [for (final c in levels) DropdownMenuItem(value: c, child: Text('$c'))],
          onChanged: (v) => v == null ? null : s.setClass(v),
        ),
      ),
      const _Heading('Account'),
      ListTile(
        leading: const Icon(Icons.phone_iphone_outlined),
        title: const Text('Mobile number'),
        subtitle: Text(phone.isEmpty ? 'Not signed in' : phone),
      ),
      ListTile(
        leading: const Icon(Icons.family_restroom_outlined),
        title: const Text('Parent'),
        subtitle: Text(switch (consent.age) {
          AgeGroup.adult => 'Not needed: you said you are 18 or older',
          _ when consent.status == ConsentStatus.given => 'Linked: ${consent.parent ?? 'parent'} agreed to backups',
          _ => 'Not linked yet. A parent confirms with a code on their phone.',
        }),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _push(context, const ParentConsentScreen()),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text('Your profile stays on this phone. Only progress backups go to the teacher server, and only with a parent\'s consent.',
            style: t.textTheme.bodySmall),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Settings
// ---------------------------------------------------------------------------

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final link = context.watch<AiLinkService>();
    return _Page(title: 'Settings', children: [
      ListTile(
        leading: const ProfileAvatar(),
        title: Text(s.name.isEmpty ? 'Your profile' : s.name),
        subtitle: Text(s.classNo == null ? 'Choose your class' : '${s.curriculum.levelWord} ${s.classNo} · ${s.curriculum.label}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _push(context, const ProfileScreen()),
      ),
      const _Heading('Learning'),
      ListTile(
        leading: const Icon(Icons.translate),
        title: const Text('Teacher\'s language'),
        subtitle: const Text('The language the teacher answers in'),
        trailing: DropdownButton<String>(
          value: s.language,
          items: const [
            DropdownMenuItem(value: 'en', child: Text('English')),
            DropdownMenuItem(value: 'hi', child: Text('हिन्दी Hindi')),
          ],
          onChanged: (v) => v == null ? null : s.setLanguage(v),
        ),
      ),
      SwitchListTile(
        secondary: const Icon(Icons.record_voice_over_outlined),
        title: const Text('Read answers aloud'),
        value: s.speakAnswers,
        onChanged: s.setSpeakAnswers,
      ),
      ListTile(
        leading: const Icon(Icons.download_for_offline_outlined),
        title: const Text('Offline downloads'),
        subtitle: const Text('Save a class to learn without the internet'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _push(context, const PacksScreen()),
      ),
      const _Heading('Your AI accounts'),
      ListTile(
        leading: const Icon(Icons.hub_outlined),
        title: const Text('Link Claude, ChatGPT, Gemini or Grok'),
        subtitle: Text(link.active == null
            ? 'The free teacher answers now'
            : '${link.active!.label} answers in Ask'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _push(context, const AiAccountsScreen()),
      ),
      const _Heading('Privacy'),
      ListTile(
        leading: const Icon(Icons.family_restroom_outlined),
        title: const Text('Parent consent'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _push(context, const ParentConsentScreen()),
      ),
      ListTile(
        leading: const Icon(Icons.privacy_tip_outlined),
        title: const Text('How your data is kept'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _push(context, const PrivacyScreen()),
      ),
      ListTile(
        leading: const Icon(Icons.file_download_outlined),
        title: const Text('Download my data'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _push(context, const MyDataScreen()),
      ),
      ListTile(
        leading: Icon(Icons.delete_forever_outlined, color: Theme.of(context).colorScheme.error),
        title: Text('Delete my account', style: TextStyle(color: Theme.of(context).colorScheme.error)),
        onTap: () => deleteAccount(context),
      ),
      const Divider(height: 32),
      ListTile(
        leading: const Icon(Icons.logout),
        title: const Text('Sign out'),
        onTap: () async {
          Navigator.of(context).popUntil((r) => r.isFirst);
          await context.read<AuthService>().signOut();
        },
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text('${AppConfig.appName} · Notifications and reminders come in a later version.',
            style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
      ),
    ]);
  }
}

/// Asks, then deletes everything: the server's copy, the phone's copy and the sign-in.
Future<void> deleteAccount(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Delete your account?'),
      content: const Text(
          'This deletes your progress backup and parent consent from the teacher server, and clears your profile, '
          'scores, downloads and linked AI accounts from this device. It cannot be undone.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep my account')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final api = context.read<TeacherApi>();
  final consent = context.read<ConsentService>();
  final link = context.read<AiLinkService>();
  final auth = context.read<AuthService>();
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  if (!await api.deleteMyData(consent.deviceId)) {
    messenger.showSnackBar(const SnackBar(
        content: Text('The teacher server could not be reached, so nothing was deleted. Check the internet and try again.')));
    return;
  }
  await link.forgetAll();
  await OfflinePaths.deleteAll();
  final p = await SharedPreferences.getInstance();
  await p.clear();
  nav.popUntil((r) => r.isFirst);
  await auth.deleteAccount();
  messenger.showSnackBar(const SnackBar(content: Text('Your account and data were deleted.')));
}

// ---------------------------------------------------------------------------
// Linked AI accounts
// ---------------------------------------------------------------------------

class AiAccountsScreen extends StatelessWidget {
  const AiAccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final link = context.watch<AiLinkService>();
    final t = Theme.of(context);
    return _Page(title: 'Your AI accounts', children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Text(
            'The teacher is free. If you have your own AI account, you can use it in two ways. '
            'Either way, your own account pays for the AI.',
            style: t.textTheme.bodyMedium),
      ),
      const _Heading('1. Use AI Teacher inside your AI app'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Add this connector address in Claude, ChatGPT, Gemini or Grok. Your AI app then gets every chapter\'s notes, practice questions, ready answers and class plans.'),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: SelectableText(AppConfig.mcpUrl, style: t.textTheme.titleSmall)),
                IconButton(
                  tooltip: 'Copy',
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: AppConfig.mcpUrl));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Address copied')));
                  },
                ),
              ]),
              for (final p in link.offered)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('${p.label}: ${p.connectorSteps}', style: t.textTheme.bodySmall),
                ),
            ]),
          ),
        ),
      ),
      const _Heading('2. Answer in this app with your own key'),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
            'Paste an API key from the company\'s developer site. It is billed by them, separately from a chat app subscription. '
            'The key stays in this device\'s secure storage and goes only to that company.',
            style: t.textTheme.bodySmall),
      ),
      RadioGroup<AiProvider?>(
        groupValue: link.active,
        onChanged: link.setActive,
        child: Column(children: [
          const RadioListTile<AiProvider?>(
            value: null,
            title: Text('Free AI Teacher'),
            subtitle: Text('Answers from your book, made by AI Teacher'),
          ),
          for (final p in link.offered)
            link.linked.contains(p)
                ? RadioListTile<AiProvider?>(
                    value: p,
                    title: Text(p.label),
                    subtitle: Text('Linked · ${link.models[p] ?? ''}'),
                    secondary: IconButton(
                      tooltip: 'Remove ${p.label}',
                      icon: const Icon(Icons.link_off),
                      onPressed: () => link.unlink(p),
                    ),
                  )
                : ListTile(
                    leading: const Icon(Icons.add_link),
                    title: Text('Link ${p.label}'),
                    subtitle: Text('Key from ${p.keySite}'),
                    onTap: () => showDialog<void>(context: context, builder: (_) => _LinkDialog(provider: p)),
                  ),
        ]),
      ),
    ]);
  }
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog({required this.provider});
  final AiProvider provider;
  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  final _key = TextEditingController();
  List<String>? _models;
  String? _model;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final m = await context.read<AiLinkService>().checkKey(widget.provider, _key.text);
      setState(() {
        _models = m;
        _model = m.firstOrNull;
        if (m.isEmpty) _error = 'This key has no models it can use.';
      });
    } on AiLinkException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.provider;
    return AlertDialog(
      title: Text('Link ${p.label}'),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Make an API key at ${p.keySite}, then paste it here.'),
          const SizedBox(height: 12),
          TextField(
            controller: _key,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(labelText: '${p.company} API key'),
            onSubmitted: (_) => _check(),
          ),
          if (_models != null && _models!.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _model,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Model'),
              items: [for (final m in _models!.take(40)) DropdownMenuItem(value: m, child: Text(m, overflow: TextOverflow.ellipsis))],
              onChanged: (v) => setState(() => _model = v),
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        if (_models == null || _models!.isEmpty)
          FilledButton(onPressed: _busy ? null : _check, child: Text(_busy ? 'Checking…' : 'Check key'))
        else
          FilledButton(
            onPressed: _model == null
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    await context.read<AiLinkService>().link(p, _key.text, _model!);
                    nav.pop();
                  },
            child: const Text('Link'),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Privacy and my data
// ---------------------------------------------------------------------------

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const sections = [
    ('On this device', 'Your name, school, class, reading progress, practice scores, downloads and settings. Delete my account clears all of it.'),
    ('On the teacher server', 'Your mobile number signs you in. A progress backup is kept only when you are 18 or older, or a parent agreed with a code sent to their phone. The parent\'s number is kept with the consent record.'),
    ('Questions you ask', 'They go to the AI to be answered and are not stored with your name. Answers you report as wrong are kept without your name so a teacher can check them.'),
    ('No adverts, no tracking', 'AI Teacher shows no adverts of its own and does no tracking or profiling for adverts. Videos play from YouTube in privacy-enhanced mode; the video owner may show YouTube\'s own adverts.'),
    ('Your own AI account', 'A linked key stays in this device\'s secure storage and is sent only to that company to answer your questions.'),
    ('Your choices', 'Download or delete your data any time in Settings. A parent can withdraw consent in Parent consent, which deletes the backup.'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return _Page(title: 'How your data is kept', children: [
      for (final (h, b) in sections)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(h, style: t.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(b),
          ]),
        ),
      if (AppConfig.backendConfigured)
        Padding(
          padding: const EdgeInsets.all(16),
          child: SelectableText('Full policy: ${AppConfig.privacyUrl}', style: t.textTheme.bodySmall),
        ),
    ]);
  }
}

class MyDataScreen extends StatefulWidget {
  const MyDataScreen({super.key});
  @override
  State<MyDataScreen> createState() => _MyDataScreenState();
}

class _MyDataScreenState extends State<MyDataScreen> {
  String? _json;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final local = <String, Object?>{
      for (final k in p.getKeys().toList()..sort())
        // Leave out cached chapter content (not personal data) and the sign-in.
        if (!k.startsWith('notes.') && !k.startsWith('quiz.') && !k.startsWith('answers.') && !k.startsWith('pack.')) k: p.get(k),
    };
    if (!mounted) return;
    final server = await context.read<TeacherApi>().myData(context.read<ConsentService>().deviceId);
    if (!mounted) return;
    final scores = context.read<ProgressService>();
    setState(() => _json = const JsonEncoder.withIndent('  ').convert({
          'onThisDevice': local,
          'progress': scores.snapshot(),
          'onTheTeacherServer': server ?? 'The teacher server could not be reached just now.',
        }));
  }

  @override
  Widget build(BuildContext context) {
    return _Page(title: 'Download my data', children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Text('Everything AI Teacher keeps about you, on this device and on the teacher server. Copy it to save it.'),
      ),
      if (_json == null)
        const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
      else ...[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              icon: const Icon(Icons.copy),
              label: const Text('Copy all'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _json!));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SelectableText(_json!, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
        ),
      ],
    ]);
  }
}
