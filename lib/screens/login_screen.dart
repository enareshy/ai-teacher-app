import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../services/app_state.dart';
import '../services/auth_service.dart';
import '../widgets/teacher_avatar.dart';
import '../layout.dart';
import 'settings_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _name = TextEditingController();
  String? _verificationId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) {
      setState(() => _error = 'Please enter your 10-digit mobile number.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await context.read<AuthService>().sendCode('+91$digits');
      setState(() => _verificationId = id);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final state = context.read<AppState>();
    try {
      if (_name.text.trim().isNotEmpty) await state.setName(_name.text);
      if (!mounted) return;
      await context.read<AuthService>().verifyCode(_verificationId!, _code.text);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final codeSent = _verificationId != null;
    final realSms = context.read<AuthService>().real;
    final wide = Layout.width(context) >= Layout.expanded;
    final brand = Column(
      crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
      children: [
        Center(child: TeacherAvatar(size: wide ? 160 : 120, mood: AvatarMood.idle)),
        const SizedBox(height: 16),
        Text(AppConfig.appName,
            textAlign: wide ? TextAlign.start : TextAlign.center,
            style: wide ? t.textTheme.displaySmall : t.textTheme.headlineMedium),
        const SizedBox(height: 6),
        Text('Learn your NCERT or US STEM books, Classes 1 to 12, for free.',
            textAlign: wide ? TextAlign.start : TextAlign.center, style: t.textTheme.bodyLarge),
        if (wide) ...[
          const SizedBox(height: 24),
          for (final (icon, text) in const [
            (Icons.menu_book_outlined, 'Every chapter of your school books, with notes and practice'),
            (Icons.co_present_outlined, 'A friendly AI teacher who explains step by step'),
            (Icons.download_for_offline_outlined, 'Works offline once a class is downloaded'),
          ])
            ListTile(contentPadding: EdgeInsets.zero, leading: Icon(icon, color: t.colorScheme.primary), title: Text(text)),
        ],
      ],
    );
    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(codeSent ? 'Check your phone' : 'Sign in or create your account', style: t.textTheme.titleLarge),
        const SizedBox(height: 16),
        if (!codeSent) ...[
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            decoration: const InputDecoration(labelText: 'Your name (optional)', prefixIcon: Icon(Icons.person_outline)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumberNational],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10)
            ],
            decoration: const InputDecoration(
                labelText: 'Mobile number', prefixText: '+91 ', prefixIcon: Icon(Icons.phone_iphone_outlined)),
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 8),
          Text('Students under 18: use a parent\'s number or your own. A parent confirms before any progress is backed up.',
              style: t.textTheme.bodySmall),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _send,
            child: Text(_busy ? 'Sending…' : 'Send code'),
          ),
        ] else ...[
          Text('Enter the 6-digit code sent to +91 ${_phone.text}',
              style: t.textTheme.bodyLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6)
            ],
            decoration: const InputDecoration(labelText: 'Code', prefixIcon: Icon(Icons.password)),
            onSubmitted: (_) => _verify(),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _verify,
            child: Text(_busy ? 'Checking…' : 'Verify and start'),
          ),
          TextButton(
            onPressed: _busy ? null : () => setState(() => _verificationId = null),
            child: const Text('Change number'),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: t.colorScheme.error)),
        ],
        const SizedBox(height: 16),
        TextButton.icon(
          icon: const Icon(Icons.privacy_tip_outlined, size: 18),
          label: const Text('How we keep your data private'),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PrivacyScreen())),
        ),
        if (!realSms)
          Card(
            color: t.colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Demo mode: no SMS is sent yet. Use any 10-digit number and the code ${AppConfig.demoOtp}.',
                style: t.textTheme.bodySmall,
              ),
            ),
          ),
      ],
    );
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: AutofillGroup(
              child: wide
                  ? ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                        Expanded(child: Padding(padding: const EdgeInsets.only(right: 48), child: brand)),
                        SizedBox(
                          width: 420,
                          child: Card(child: Padding(padding: const EdgeInsets.all(24), child: form)),
                        ),
                      ]),
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        brand,
                        const SizedBox(height: 28),
                        form,
                      ]),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
