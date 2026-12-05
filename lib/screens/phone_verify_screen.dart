import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// Second step after email confirmation: confirm the mobile number with a
/// 6-digit code sent by text message (Firebase phone verification).
class PhoneVerifyScreen extends StatefulWidget {
  const PhoneVerifyScreen({
    super.key,
    required this.initialPhone,
    required this.onVerified,
    required this.onSkip,
  });

  final String initialPhone;
  final VoidCallback onVerified;
  final VoidCallback onSkip;

  @override
  State<PhoneVerifyScreen> createState() => _PhoneVerifyScreenState();
}

class _PhoneVerifyScreenState extends State<PhoneVerifyScreen> {
  late final TextEditingController _phone =
      TextEditingController(text: widget.initialPhone);
  final _code = TextEditingController();
  ConfirmationResult? _sent;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Turns UK numbers like 07429 993888 into +447429993888.
  static String toE164(String raw) {
    var d = raw.replaceAll(RegExp(r'[^\d+]'), '');
    if (d.startsWith('+')) return d;
    if (d.startsWith('00')) return '+${d.substring(2)}';
    if (d.startsWith('0')) return '+44${d.substring(1)}';
    if (d.startsWith('44')) return '+$d';
    return '+$d';
  }

  String _friendly(Object e) {
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'invalid-phone-number':
          return 'That phone number doesn\'t look right. Check it and try again.';
        case 'invalid-verification-code':
          return 'That code is wrong. Check the text message and try again.';
        case 'code-expired':
        case 'session-expired':
          return 'That code has expired. Send a new one.';
        case 'too-many-requests':
          return 'Too many tries. Please wait a while and try again.';
        case 'credential-already-in-use':
        case 'account-exists-with-different-credential':
          return 'This number is already used by another account.';
        case 'provider-already-linked':
          return 'A phone number is already confirmed on this account.';
        case 'billing-not-enabled':
        case 'operation-not-allowed':
          return 'Text-message codes aren\'t switched on yet for Meghna '
              'Marketing. Please try again later.';
        case 'quota-exceeded':
          return 'Text-message limit reached for today. Please try tomorrow.';
      }
      return e.message ?? e.code;
    }
    return '$e';
  }

  Future<void> _send() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    if (!kIsWeb) {
      setState(() => _error =
          'Mobile confirmation works in the web version for now.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await user.linkWithPhoneNumber(toE164(_phone.text));
      if (!mounted) return;
      setState(() => _sent = r);
    } catch (e) {
      if (mounted) setState(() => _error = _friendly(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final sent = _sent;
    if (sent == null) return;
    final code = _code.text.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6) {
      setState(() => _error = 'Enter the 6-digit code from the text message.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await sent.confirm(code);
      await FirebaseAuth.instance.currentUser?.reload();
      if (mounted) widget.onVerified();
    } catch (e) {
      if (mounted) setState(() => _error = _friendly(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final codeSent = _sent != null;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.sms_outlined, size: 48),
                const SizedBox(height: 12),
                Text('Confirm your mobile number',
                    textAlign: TextAlign.center, style: t.headlineSmall),
                const SizedBox(height: 8),
                Text(
                  codeSent
                      ? 'We\'ve sent a 6-digit code by text to '
                          '${toE164(_phone.text)}.'
                      : 'We\'ll text you a 6-digit code to make sure this '
                          'number is yours.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                if (!codeSent)
                  TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    decoration: const InputDecoration(
                      labelText: 'Mobile number',
                      hintText: '07123 456789',
                      prefixIcon: Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(),
                    ),
                  )
                else
                  TextField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    maxLength: 6,
                    textAlign: TextAlign.center,
                    style: t.headlineSmall?.copyWith(letterSpacing: 8),
                    decoration: const InputDecoration(
                      labelText: '6-digit code',
                      counterText: '',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _confirm(),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : (codeSent ? _confirm : _send),
                  child: _busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(codeSent ? 'Confirm' : 'Send code'),
                ),
                if (codeSent)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                              _sent = null;
                              _code.clear();
                              _error = null;
                            }),
                    child: const Text('Change number or send again'),
                  ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _busy ? null : widget.onSkip,
                  child: const Text('Do this later'),
                ),
                TextButton(
                  onPressed: _busy ? null : FirebaseAuth.instance.signOut,
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
