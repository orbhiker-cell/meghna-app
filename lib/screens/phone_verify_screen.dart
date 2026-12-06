import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'countries.dart';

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

  Country _country = countryByIso('GB');

  @override
  void initState() {
    super.initState();
    // Already confirmed on this device (number shared with another account).
    SharedPreferences.getInstance().then((p) {
      if (p.getBool(_okKey) == true && mounted) widget.onSkip();
    }).catchError((_) {});
    // If the saved number already has a country code, pick that country.
    final t = _phone.text.replaceAll(RegExp(r'[^\d+]'), '');
    if (t.startsWith('+')) {
      final digits = t.substring(1);
      Country? best;
      for (final c in countries) {
        if (digits.startsWith(c.dial) &&
            (best == null || c.dial.length > best.dial.length)) {
          best = c;
        }
      }
      if (best != null) {
        _country = best;
        _phone.text = digits.substring(best.dial.length);
        _picked = true;
      }
    }
    // Otherwise pick the country from where the person is.
    if (!_picked) {
      guessCountryIso().then((iso) {
        if (iso != null && !_picked && mounted) {
          setState(() => _country = countryByIso(iso));
        }
      });
    }
  }

  bool _picked = false;

  /// The number in international form, e.g. +447429993888.
  String _fullNumber() {
    var d = _phone.text.replaceAll(RegExp(r'[^\d+]'), '');
    if (d.startsWith('+')) return d;
    if (d.startsWith('00')) return '+${d.substring(2)}';
    d = d.replaceFirst(RegExp(r'^0+'), '');
    return '+${_country.dial}$d';
  }

  Future<void> _chooseCountry() async {
    final c = await showCountryPicker(context);
    if (c != null && mounted) setState(() { _country = c; _picked = true; });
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
              'Marketing. Please try again later. (${e.code})';
        case 'quota-exceeded':
          return 'Text-message limit reached for today. Please try tomorrow.';
      }
      return '${e.message ?? 'Something went wrong.'} (${e.code})';
    }
    return '$e';
  }

  String get _okKey => 'phoneOk_${FirebaseAuth.instance.currentUser?.uid ?? ''}';

  Future<void> _rememberOk() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_okKey, true);
    } catch (_) {}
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
      final r = await user.linkWithPhoneNumber(_fullNumber());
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
    } on FirebaseAuthException catch (e) {
      // The code was right, but this number already belongs to another of
      // the person's accounts (one number can sit on one account only).
      // They proved it's their phone, so let them carry on.
      if (e.code == 'credential-already-in-use' ||
          e.code == 'account-exists-with-different-credential') {
        await _rememberOk();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Number confirmed. It is also on your other account, which is fine.')));
          widget.onSkip();
        }
        return;
      }
      if (mounted) setState(() => _error = _friendly(e));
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
                          '${_fullNumber()}.'
                      : 'Choose your country, then enter your mobile number. '
                          'We\'ll text you a 6-digit code.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                if (!codeSent)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      height: 56,
                      child: OutlinedButton(
                        onPressed: _busy ? null : _chooseCountry,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(_country.flag,
                              style: const TextStyle(fontSize: 20)),
                          const SizedBox(width: 6),
                          Text('+${_country.dial}'),
                          const Icon(Icons.arrow_drop_down),
                        ]),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        autofillHints: const [AutofillHints.telephoneNumber],
                        decoration: const InputDecoration(
                          labelText: 'Mobile number',
                          hintText: '7123 456789',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ])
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
