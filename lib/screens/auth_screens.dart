import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/session_guard.dart';

import '../services/auth_service.dart';
import 'phone_verify_screen.dart';

void _toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

/// Decides which screen to show:
/// signed out → Login; email not confirmed → Confirm email;
/// profile missing → Profile form; otherwise → the app.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.signedIn});

  /// The app's main screen, shown once everything is done.
  final Widget signedIn;

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    return StreamBuilder<User?>(
      stream: auth.changes,
      initialData: auth.user,
      builder: (context, snap) {
        final user = snap.data;
        if (user == null) return const LoginScreen();
        if (user.isAnonymous) {
          return DemoFrame(key: ValueKey(user.uid), child: signedIn);
        }
        if (auth.needsEmailConfirmation(user)) {
          return ConfirmEmailScreen(email: user.email ?? '');
        }
        return _ProfileGate(
          key: ValueKey(user.uid),
          user: user,
          signedIn: signedIn,
        );
      },
    );
  }
}

/// Demo visitors: fills a made-up business, then shows the client app with a banner.
/// Nothing can be saved or run (the database rules and the server refuse demo logins).
class DemoFrame extends StatefulWidget {
  const DemoFrame({super.key, required this.child});
  final Widget child;
  @override
  State<DemoFrame> createState() => _DemoFrameState();
}

class _DemoFrameState extends State<DemoFrame> {
  late Future<void> _ready = _start();

  Future<void> _start() async {
    final u = FirebaseAuth.instance.currentUser!;
    final res = await http.post(
      Uri.parse('https://europe-west2-meghna-marketing.cloudfunctions.net/demoStart'),
      headers: {'Authorization': 'Bearer ${await u.getIdToken()}', 'Content-Type': 'application/json'},
      body: '{}',
    );
    if (res.statusCode != 200) {
      String msg = 'The demo could not start. Please try again later.';
      try {
        final j = jsonDecode(res.body);
        if (j is Map && j['error'] is String) msg = j['error'] as String;
      } catch (_) {}
      throw Exception(msg);
    }
  }

  Future<void> _leave() async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Setting up the demo business...'),
              ]),
            ),
          );
        }
        if (snap.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${snap.error}'.replaceFirst('Exception: ', ''), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: () => setState(() => _ready = _start()), child: const Text('Try again')),
                  TextButton(onPressed: _leave, child: const Text('Back to sign in')),
                ]),
              ),
            ),
          );
        }
        final scheme = Theme.of(context).colorScheme;
        return Column(children: [
          Material(
            color: scheme.tertiaryContainer,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                child: Row(children: [
                  Icon(Icons.visibility_outlined, size: 18, color: scheme.onTertiaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Demo: "Spice Garden" is a made-up business. Look around freely; nothing is saved.',
                        style: TextStyle(color: scheme.onTertiaryContainer, fontSize: 13)),
                  ),
                  FilledButton(onPressed: _leave, child: const Text('Sign up free')),
                ]),
              ),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(context: context, removeTop: true, child: widget.child),
          ),
        ]);
      },
    );
  }
}

class _ProfileGate extends StatefulWidget {
  const _ProfileGate(
      {super.key, required this.user, required this.signedIn});
  final User user;
  final Widget signedIn;

  @override
  State<_ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<_ProfileGate> {
  late Future<UserProfile?> _profile = AuthService.instance.loadProfile();
  bool _skipPhone = false;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UserProfile?>(
      future: _profile,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        if (snap.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(friendlyAuthError(snap.error!),
                      textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => setState(() {
                      _profile = AuthService.instance.loadProfile();
                    }),
                    child: const Text('Try again'),
                  ),
                  TextButton(
                    onPressed: AuthService.instance.signOut,
                    child: const Text('Sign out'),
                  ),
                ]),
              ),
            ),
          );
        }
        final profile = snap.data;
        if (profile == null || !profile.isComplete) {
          return ProfileScreen(
            firstTime: true,
            initial: profile,
            onSaved: () => setState(() {
                      _profile = AuthService.instance.loadProfile();
                    }),
          );
        }
        final current = FirebaseAuth.instance.currentUser;
        final phoneConfirmed =
            (current?.phoneNumber ?? '').trim().isNotEmpty;
        if (!phoneConfirmed && !_skipPhone) {
          return PhoneVerifyScreen(
            initialPhone: profile.phone,
            onVerified: () => setState(() {}),
            onSkip: () => setState(() => _skipPhone = true),
          );
        }
        return widget.signedIn;
      },
    );
  }
}

// ------------------------------------------------------------------ Login

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _creating = false;
  bool _busy = false;
  bool _hide = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await SessionGuard.instance.beforeSignIn();
      await action();
      if (FirebaseAuth.instance.currentUser != null) {
        await SessionGuard.instance.afterSignIn();
      }
    } catch (e) {
      if (mounted) _toast(context, friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Google sign-in opens its window straight from the tap (no waiting first),
  /// so browsers don't treat it as an unwanted pop-up.
  Future<void> _google() async {
    final why = AuthService.instance.googleBlockedReason();
    if (why.isNotEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Open in Safari or Chrome'),
          content: Text(why == 'in-app'
              ? 'Google does not allow sign-in inside apps like WhatsApp, Facebook or Instagram. '
                  'Copy the link, open Safari or Chrome, paste it and sign in with Google there. '
                  'Or sign in with your email and password below.'
              : 'Google sign-in does not work from the home-screen icon on iPhone. '
                  'Open meghna-marketing.web.app in Safari and sign in there once, '
                  'or sign in with your email and password below.'),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(const ClipboardData(text: 'https://meghna-marketing.web.app'));
                Navigator.pop(ctx);
                _toast(context, 'Link copied. Paste it in Safari or Chrome.');
              },
              child: const Text('Copy link'),
            ),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      // Open the Google window first, in the same tap, then do the rest.
      final signIn = AuthService.instance.signInWithGoogle();
      final prep = SessionGuard.instance.beforeSignIn();
      final stamp = SessionGuard.instance.afterSignIn(); // also covers the full-page fallback
      await Future.wait([signIn, prep, stamp]);
      if (FirebaseAuth.instance.currentUser != null) {
        await SessionGuard.instance.afterSignIn();
      }
    } catch (e) {
      if (mounted) _toast(context, friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() {
    if (!(_form.currentState?.validate() ?? false)) return;
    final auth = AuthService.instance;
    _run(() => _creating
        ? auth.createAccount(_email.text, _password.text)
        : auth.signIn(_email.text, _password.text));
  }

  void _forgot() {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      _toast(context, 'Type your email above first.');
      return;
    }
    _run(() async {
      await AuthService.instance.sendPasswordReset(email);
      if (mounted) _toast(context, 'Password reset email sent to $email');
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: scheme.primary,
                      child: Text('M',
                          style: text.headlineMedium
                              ?.copyWith(color: scheme.onPrimary)),
                    ),
                    const SizedBox(height: 16),
                    Text('Meghna Marketing',
                        textAlign: TextAlign.center,
                        style: text.headlineSmall),
                    const SizedBox(height: 4),
                    Text(
                      _creating ? 'Create your account' : 'Sign in',
                      textAlign: TextAlign.center,
                      style: text.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    const _GettingStartedCard(),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () =>
                              _google(),
                      icon: const Text('G',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 18)),
                      label: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Continue with Google (Gmail)'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _run(() => FirebaseAuth.instance.signInAnonymously()),
                      icon: const Icon(Icons.play_circle_outline),
                      label: const Text('Just looking? Try the demo (no sign-up)'),
                    ),
                    const SizedBox(height: 20),
                    const Row(children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text('or use email'),
                      ),
                      Expanded(child: Divider()),
                    ]),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null ||
                              !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                  .hasMatch(v.trim()))
                          ? 'Enter a valid email'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      obscureText: _hide,
                      autofillHints: [
                        _creating
                            ? AutofillHints.newPassword
                            : AutofillHints.password
                      ],
                      decoration: InputDecoration(
                        labelText: 'Password',
                        helperText: _creating
                            ? '10+ characters, with A-Z, a-z and 0-9'
                            : null,
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(
                              _hide ? Icons.visibility : Icons.visibility_off),
                          onPressed: () => setState(() => _hide = !_hide),
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.isEmpty) return 'Enter your password';
                        if (!_creating) return null;
                        if (v.length < 10) return 'At least 10 characters';
                        if (!RegExp(r'[A-Z]').hasMatch(v)) {
                          return 'Add a capital letter (A-Z)';
                        }
                        if (!RegExp(r'[a-z]').hasMatch(v)) {
                          return 'Add a small letter (a-z)';
                        }
                        if (!RegExp(r'[0-9]').hasMatch(v)) {
                          return 'Add a number (0-9)';
                        }
                        return null;
                      },
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      value: SessionGuard.instance.remember,
                      onChanged: (v) => setState(
                          () => SessionGuard.instance.remember = v ?? true),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('Remember me for 30 days'),
                      subtitle: const Text(
                          'Untick on a shared computer: you\'ll be signed out '
                          'when you close the browser or after 30 minutes idle.'),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: _busy
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2))
                            : Text(_creating ? 'Create account' : 'Sign in'),
                      ),
                    ),
                    if (!_creating)
                      TextButton(
                          onPressed: _busy ? null : _forgot,
                          child: const Text('Forgot password?')),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() => _creating = !_creating),
                      child: Text(_creating
                          ? 'Already have an account? Sign in'
                          : 'New here? Create an account'),
                    ),
                    const SizedBox(height: 8),
                    if (_creating)
                      Text('By creating an account you agree to our Terms and Privacy Policy.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      TextButton(
                          onPressed: () => launchUrl(Uri.parse(
                              'https://orbhiker-cell.github.io/meghna-app/privacy.html')),
                          child: const Text('Privacy')),
                      const Text('·'),
                      TextButton(
                          onPressed: () => launchUrl(Uri.parse(
                              'https://orbhiker-cell.github.io/meghna-app/terms.html')),
                          child: const Text('Terms')),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- Confirm email

class ConfirmEmailScreen extends StatefulWidget {
  const ConfirmEmailScreen({super.key, required this.email});
  final String email;

  @override
  State<ConfirmEmailScreen> createState() => _ConfirmEmailScreenState();
}

class _ConfirmEmailScreenState extends State<ConfirmEmailScreen> {
  bool _busy = false;

  Future<void> _check() async {
    setState(() => _busy = true);
    try {
      final ok = await AuthService.instance.checkConfirmed();
      // If confirmed, the AuthGate moves on by itself.
      if (!ok && mounted) {
        _toast(context, 'Not confirmed yet. Check your inbox and spam.');
      }
    } catch (e) {
      if (mounted) _toast(context, friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      await AuthService.instance.resendConfirmation();
      if (mounted) _toast(context, 'Sent again to ${widget.email}');
    } catch (e) {
      if (mounted) _toast(context, friendlyAuthError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.mark_email_unread_outlined, size: 64),
                  const SizedBox(height: 16),
                  Text('Confirm your email',
                      textAlign: TextAlign.center,
                      style: text.headlineSmall),
                  const SizedBox(height: 12),
                  Text(
                    'We sent a link to ${widget.email}. Open it to confirm '
                    'your email, then come back and tap the button below.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy ? null : _check,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('I\'ve confirmed my email'),
                    ),
                  ),
                  TextButton(
                      onPressed: _resend,
                      child: const Text('Send the email again')),
                  TextButton(
                      onPressed: AuthService.instance.signOut,
                      child: const Text('Use a different account')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Profile

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    this.firstTime = false,
    this.initial,
    this.onSaved,
  });

  final bool firstTime;
  final UserProfile? initial;
  final VoidCallback? onSaved;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final user = AuthService.instance.user;
    final p = widget.initial;
    _name = TextEditingController(
        text: (p?.name.isNotEmpty ?? false) ? p!.name : user?.displayName ?? '');
    _email = TextEditingController(
        text: (p?.email.isNotEmpty ?? false) ? p!.email : user?.email ?? '');
    _phone = TextEditingController(
        text: (p?.phone.isNotEmpty ?? false) ? p!.phone : user?.phoneNumber ?? '');
    if (widget.initial == null && !widget.firstTime) _loadExisting();
  }

  Future<void> _loadExisting() async {
    try {
      final p = await AuthService.instance.loadProfile();
      if (p == null || !mounted) return;
      setState(() {
        if (p.name.isNotEmpty) _name.text = p.name;
        if (p.email.isNotEmpty) _email.text = p.email;
        if (p.phone.isNotEmpty) _phone.text = p.phone;
      });
    } catch (_) {
      // Keep whatever is already shown.
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  String? _validatePhone(String? v) {
    final digits = (v ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return 'Enter a contact number';
    final count = digits.replaceAll('+', '').length;
    if (count < 10 || count > 15) return 'Enter a full phone number';
    return null;
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await AuthService.instance.saveProfile(UserProfile(
        name: _name.text,
        email: _email.text,
        phone: _phone.text,
      ));
      if (!mounted) return;
      _toast(context, 'Profile saved ✓');
      widget.onSaved?.call();
    } catch (e) {
      if (mounted) _toast(context, friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final form = Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.firstTime) ...[
            Text('Your profile',
                textAlign: TextAlign.center, style: text.headlineSmall),
            const SizedBox(height: 8),
            const Text('Just a few details to finish setting up.',
                textAlign: TextAlign.center),
            const SizedBox(height: 24),
          ],
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            decoration: const InputDecoration(
              labelText: 'Full name',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: (v) =>
                (v == null || v.trim().length < 2) ? 'Enter your name' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _email,
            readOnly: true,
            decoration: const InputDecoration(
              labelText: 'Email (confirmed)',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.verified_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            decoration: const InputDecoration(
              labelText: 'Contact number',
              hintText: 'e.g. 07123 456789',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.phone_outlined),
            ),
            validator: _validatePhone,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(widget.firstTime ? 'Save and continue' : 'Save'),
            ),
          ),
          TextButton(
            onPressed: AuthService.instance.signOut,
            child: const Text('Sign out'),
          ),
        ],
      ),
    );

    final body = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: form,
        ),
      ),
    );

    // First time it is a full screen; from the menu it sits inside the app.
    return widget.firstTime ? Scaffold(body: SafeArea(child: body)) : body;
  }
}

/// Step-by-step guide shown on the sign-in screen, before a client logs in.
class _GettingStartedCard extends StatelessWidget {
  const _GettingStartedCard();

  static const _steps = [
    ('Create your account',
        'Tap "Continue with Google", or type your email and a password and tap Create account.'),
    ('Confirm your email',
        'We send you an email. Open it and tap the link, then come back and tap "I\'ve confirmed my email". Google sign-in skips this step.'),
    ('Fill in your profile',
        'Add your name, business name and mobile number.'),
    ('Confirm your mobile',
        'Pick your country, enter your mobile number and tap Send code. Type the 6-digit code from the text message.'),
    ('Choose your services',
        'Open "My Services" and tick what you need: Google profile, reviews, social posts, delivery apps and more. Tap Save.'),
    ('Connect your accounts',
        'Open "Connect Accounts". Log in to Google, Facebook and your other accounts yourself and add us as a manager. You never share a password.'),
    ('Pick your look',
        'Open "Theme" to choose one of 5 styles, or upload your own background photo.'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: false,
        leading: Icon(Icons.help_outline, color: scheme.primary),
        title: const Text('New here? How to get started'),
        subtitle: const Text('7 quick steps, about 10 minutes'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          for (var i = 0; i < _steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: scheme.primary,
                    child: Text('${i + 1}',
                        style: TextStyle(
                            fontSize: 12, color: scheme.onPrimary)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_steps[i].$1, style: text.titleSmall),
                        const SizedBox(height: 2),
                        Text(_steps[i].$2, style: text.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Text('Need help? Call or WhatsApp 07429 993888.',
              style: text.bodySmall?.copyWith(color: scheme.primary)),
        ],
      ),
    );
  }
}
