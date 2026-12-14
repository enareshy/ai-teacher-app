import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../services/consent_service.dart';
import '../widgets/teacher_avatar.dart';
import '../layout.dart';

/// Asked once after sign-in: is the student under 18?
class AgeCheckScreen extends StatelessWidget {
  const AgeCheckScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final consent = context.read<ConsentService>();
    return Scaffold(
      body: Readable(maxWidth: 520, child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: TeacherAvatar(size: 96, mood: AvatarMood.idle),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'How old are you?',
                    textAlign: TextAlign.center,
                    style: t.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'If you are under 18, a parent or guardian is asked before your progress '
                    'is saved anywhere but this phone.',
                    textAlign: TextAlign.center,
                    style: t.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () async {
                      await consent.setAge(AgeGroup.child);
                      if (!context.mounted) return;
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const ParentConsentScreen(firstTime: true),
                        ),
                      );
                    },
                    child: const Text('I am under 18'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => consent.setAge(AgeGroup.adult),
                    child: const Text('I am 18 or older'),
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

/// A parent confirms their phone number with a code, then gives or withdraws consent.
/// Also shows where consent stands, from the menu.
class ParentConsentScreen extends StatefulWidget {
  const ParentConsentScreen({super.key, this.firstTime = false});

  /// Shown straight after the age question; "Not now" goes on to the app.
  final bool firstTime;

  @override
  State<ParentConsentScreen> createState() => _ParentConsentScreenState();
}

class _ParentConsentScreenState extends State<ParentConsentScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _withdraw = false;
  bool _codeSent = false;
  bool _agreed = false;
  bool _busy = false;
  String? _error;
  String? _done;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  String get _e164 => '+91${_phone.text.replaceAll(RegExp(r'\D'), '')}';

  Future<void> _send() async {
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(_phone.text.replaceAll(RegExp(r'\D'), ''))) {
      setState(
        () => _error = "Please enter the parent's 10-digit Indian mobile number.",
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await context.read<ConsentService>().sendCode(
      _e164,
      withdraw: _withdraw,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
      _codeSent = err == null;
    });
  }

  Future<void> _confirm() async {
    if (!_withdraw && !_agreed) {
      setState(() => _error = 'Please tick the box to agree first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final consent = context.read<ConsentService>();
    final err = _withdraw
        ? await consent.withdraw(_e164, _code.text)
        : await consent.give(_e164, _code.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
      if (err == null) {
        _done = _withdraw
            ? 'Consent withdrawn. The backup on the server has been deleted, and progress '
                  'now stays on this phone only.'
            : 'Thank you. Progress will now be backed up to the server.';
        _codeSent = false;
        _code.clear();
        _phone.clear();
        _agreed = false;
      }
    });
  }

  void _startOver({required bool withdraw}) => setState(() {
    _withdraw = withdraw;
    _codeSent = false;
    _done = null;
    _error = null;
    _code.clear();
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final consent = context.watch<ConsentService>();
    final given = consent.status == ConsentStatus.given;
    final asking = _done == null && (_withdraw || !given);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Parent consent'),
        automaticallyImplyLeading: !widget.firstTime,
      ),
      body: Readable(child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (consent.age == AgeGroup.adult)
              Text(
                'You said you are 18 or older, so no parent consent is needed.',
                style: t.textTheme.bodyLarge,
              )
            else ...[
              _StatusCard(consent: consent),
              const SizedBox(height: 16),
              if (_done != null) ...[
                Text(_done!, style: t.textTheme.bodyLarge),
                const SizedBox(height: 16),
                if (widget.firstTime)
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Start learning'),
                  ),
              ] else if (asking) ...[
                Text(
                  _withdraw
                      ? 'Parent or guardian: to withdraw consent and delete the backup, confirm '
                            'your phone number with a code.'
                      : 'Parent or guardian: please read this, then confirm your phone number '
                            'with a code.',
                  style: t.textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                if (!_withdraw)
                  for (final line in ConsentService.notice)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('•  '),
                          Expanded(
                            child: Text(line, style: t.textTheme.bodyMedium),
                          ),
                        ],
                      ),
                    ),
                const SizedBox(height: 8),
                if (!_codeSent) ...[
                  TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                    decoration: const InputDecoration(
                      labelText: "Parent's mobile number",
                      prefixText: '+91 ',
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _busy ? null : _send,
                    child: Text(_busy ? 'Sending…' : 'Send code to parent'),
                  ),
                ] else ...[
                  Text(
                    'Enter the 6-digit code sent to +91 ${_phone.text}',
                    style: t.textTheme.bodyLarge,
                  ),
                  if (!AppConfig.backendConfigured || consent.demo)
                    Text(
                      'Demo mode: the code is ${AppConfig.demoOtp}.',
                      style: t.textTheme.bodySmall,
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    decoration: const InputDecoration(labelText: 'Code'),
                  ),
                  if (!_withdraw)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _agreed,
                      onChanged: (v) => setState(() => _agreed = v ?? false),
                      title: const Text(
                        "I am this student's parent or guardian, and I agree to the backup "
                        'described above.',
                      ),
                    ),
                  const SizedBox(height: 8),
                  FilledButton(
                    style: _withdraw
                        ? FilledButton.styleFrom(
                            backgroundColor: t.colorScheme.error,
                          )
                        : null,
                    onPressed: _busy ? null : _confirm,
                    child: Text(
                      _busy
                          ? 'Checking…'
                          : _withdraw
                          ? 'Withdraw and delete backup'
                          : 'Give consent',
                    ),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() => _codeSent = false),
                    child: const Text('Change number'),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: TextStyle(color: t.colorScheme.error)),
                ],
                if (_withdraw)
                  TextButton(
                    onPressed: () => _startOver(withdraw: false),
                    child: const Text('Cancel'),
                  ),
                if (widget.firstTime && !_withdraw) ...[
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Not now (progress stays on this phone)'),
                  ),
                ],
              ] else ...[
                OutlinedButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _startOver(withdraw: true),
                  label: const Text('Withdraw consent and delete backup'),
                ),
              ],
            ],
          ],
        ),
      )),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.consent});
  final ConsentService consent;

  @override
  Widget build(BuildContext context) {
    final when = consent.at == null
        ? ''
        : MaterialLocalizations.of(
            context,
          ).formatMediumDate(DateTime.fromMillisecondsSinceEpoch(consent.at!));
    final (icon, text) = switch (consent.status) {
      ConsentStatus.given => (
        Icons.verified_user_outlined,
        'A parent (${consent.parent ?? 'phone confirmed'}) gave consent on $when. '
            'Progress is backed up to the server.'
            '${consent.demo ? ' (Demo: nothing was sent to a server.)' : ''}',
      ),
      ConsentStatus.withdrawn => (
        Icons.phonelink_lock_outlined,
        'Consent was withdrawn on $when. Progress stays on this phone only.',
      ),
      ConsentStatus.none => (
        Icons.phonelink_lock_outlined,
        'No parent consent yet. Progress and practice scores stay on this phone only.',
      ),
    };
    return Card(
      child: ListTile(leading: Icon(icon), title: Text(text)),
    );
  }
}
