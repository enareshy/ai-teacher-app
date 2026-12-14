import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../services/app_state.dart';
import '../services/auth_service.dart';
import '../widgets/teacher_avatar.dart';
import '../layout.dart';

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
    return Scaffold(
      body: Readable(maxWidth: 480, child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: TeacherAvatar(size: 120, mood: AvatarMood.idle)),
                  const SizedBox(height: 16),
                  Text(AppConfig.appName,
                      textAlign: TextAlign.center, style: t.textTheme.headlineMedium),
                  const SizedBox(height: 6),
                  Text('Learn your NCERT or US STEM books, Classes 1 to 12, for free.',
                      textAlign: TextAlign.center, style: t.textTheme.bodyLarge),
                  const SizedBox(height: 28),
                  if (!codeSent) ...[
                    TextField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Your name (optional)'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10)
                      ],
                      decoration: const InputDecoration(
                          labelText: 'Mobile number', prefixText: '+91 '),
                      onSubmitted: (_) => _send(),
                    ),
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
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6)
                      ],
                      decoration: const InputDecoration(labelText: 'Code'),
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
                  const SizedBox(height: 24),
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
              ),
            ),
          ),
        ),
      )),
    );
  }
}
