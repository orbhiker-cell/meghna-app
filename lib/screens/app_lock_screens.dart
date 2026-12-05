import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_lock.dart';
import '../services/session_guard.dart';

/// Shows the lock screen when the app opens (or comes back after 2 minutes
/// in the background) if this person turned on App Lock on this device.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  bool _unlocked = false;
  DateTime? _awayAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppLock.instance.addListener(_changed);
    AppLock.instance.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppLock.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _awayAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final away = _awayAt;
      _awayAt = null;
      if (away != null &&
          DateTime.now().difference(away) > const Duration(minutes: 2)) {
        setState(() => _unlocked = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = AppLock.instance;
    if (!lock.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!lock.enabled || _unlocked) return widget.child;
    return LockScreen(onUnlocked: () => setState(() => _unlocked = true));
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});
  final VoidCallback onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pin = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _tryPin(String v) async {
    if (v.length != 6 || _busy) return;
    setState(() => _busy = true);
    final ok = await AppLock.instance.checkPin(v);
    if (!mounted) return;
    if (ok) {
      widget.onUnlocked();
    } else {
      _pin.clear();
      setState(() {
        _busy = false;
        _error = AppLock.instance.triesLeft > 0
            ? 'Wrong PIN. ${AppLock.instance.triesLeft} tries left.'
            : 'Too many wrong PINs. Please sign in again.';
      });
    }
  }

  Future<void> _tryBio() async {
    setState(() => _busy = true);
    final ok = await AppLock.instance.checkBio();
    if (!mounted) return;
    if (ok) {
      widget.onUnlocked();
    } else {
      setState(() {
        _busy = false;
        _error = 'Face ID / fingerprint didn\'t work. Use your PIN.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.lock_outline, size: 48, color: scheme.primary),
                  const SizedBox(height: 12),
                  Text('Meghna Marketing is locked',
                      textAlign: TextAlign.center, style: t.titleLarge),
                  const SizedBox(height: 4),
                  const Text('Enter your 6-digit PIN',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _pin,
                    autofocus: true,
                    obscureText: true,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    enabled: !_busy,
                    style: t.headlineSmall?.copyWith(letterSpacing: 12),
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      counterText: '',
                    ),
                    onChanged: _tryPin,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(_error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.error)),
                  ],
                  if (AppLock.instance.hasBio) ...[
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _busy ? null : _tryBio,
                      icon: const Icon(Icons.fingerprint),
                      label: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Use Face ID / fingerprint'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () async {
                      await AppLock.instance.turnOff();
                      await SessionGuard.instance.signOut();
                    },
                    child: const Text('Forgot PIN? Sign out and log in again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Menu screen: turn App Lock on/off, change PIN, add Face ID / fingerprint.
class AppLockSettingsScreen extends StatefulWidget {
  const AppLockSettingsScreen({super.key});

  @override
  State<AppLockSettingsScreen> createState() => _AppLockSettingsScreenState();
}

class _AppLockSettingsScreenState extends State<AppLockSettingsScreen> {
  bool? _bioOk;

  @override
  void initState() {
    super.initState();
    AppLock.instance.addListener(_changed);
    AppLock.instance.bioAvailable().then((v) {
      if (mounted) setState(() => _bioOk = v);
    });
  }

  @override
  void dispose() {
    AppLock.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<String?> _askPin(String title) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(hintText: '6 digits'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('OK')),
        ],
      ),
    );
  }

  static bool _tooSimple(String p) =>
      RegExp(r'^(\d)\1{5}$').hasMatch(p) ||
      '0123456789'.contains(p) ||
      '9876543210'.contains(p);

  Future<void> _setPin() async {
    final lock = AppLock.instance;
    if (lock.hasPin) {
      final old = await _askPin('Enter your current PIN');
      if (old == null) return;
      if (!await lock.checkPin(old)) {
        _toast('Wrong PIN.');
        return;
      }
    }
    final a = await _askPin('Choose a 6-digit PIN');
    if (a == null) return;
    if (!AppLock.validPin(a)) {
      _toast('The PIN must be exactly 6 numbers.');
      return;
    }
    if (_tooSimple(a)) {
      _toast('Too easy to guess. Avoid 111111 or 123456.');
      return;
    }
    final b = await _askPin('Type the same PIN again');
    if (b != a) {
      _toast('The two PINs didn\'t match. Try again.');
      return;
    }
    await lock.setPin(a);
    _toast('App Lock is on.');
  }

  Future<void> _turnOff() async {
    final p = await _askPin('Enter your PIN to turn off App Lock');
    if (p == null) return;
    if (await AppLock.instance.checkPin(p)) {
      await AppLock.instance.turnOff();
      _toast('App Lock is off on this device.');
    } else {
      _toast('Wrong PIN.');
    }
  }

  Future<void> _toggleBio(bool on) async {
    if (on) {
      final ok = await AppLock.instance.addBio();
      _toast(ok
          ? 'Face ID / fingerprint added.'
          : 'Could not add it. Check that Face ID, fingerprint or Touch ID is set up on this device.');
    } else {
      await AppLock.instance.removeBio();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = AppLock.instance;
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('App Lock', style: t.headlineSmall),
        const SizedBox(height: 6),
        const Text(
            'Lock the app on this phone or laptop. When you open it, unlock '
            'with your 6-digit PIN or Face ID / fingerprint / Touch ID. '
            'Set it up on each device you use. 5 wrong PINs signs you out.'),
        const SizedBox(height: 16),
        Card(
          child: Column(children: [
            ListTile(
              leading: Icon(lock.hasPin ? Icons.lock : Icons.lock_open),
              title: Text(lock.hasPin ? 'App Lock is on' : 'App Lock is off'),
              subtitle: Text(lock.hasPin
                  ? 'Locks when you open the app or come back after 2 minutes.'
                  : 'Set a PIN to turn it on.'),
            ),
            ListTile(
              leading: const Icon(Icons.pin_outlined),
              title: Text(lock.hasPin ? 'Change PIN' : 'Set a 6-digit PIN'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _setPin,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.fingerprint),
              title: const Text('Face ID / fingerprint / Touch ID'),
              subtitle: Text(_bioOk == false
                  ? 'Not available on this device or browser.'
                  : !lock.hasPin
                      ? 'Set a PIN first.'
                      : 'Unlock with your face or finger.'),
              value: lock.hasBio,
              onChanged: (_bioOk == true && lock.hasPin) ? _toggleBio : null,
            ),
            if (lock.hasPin)
              ListTile(
                leading: const Icon(Icons.no_encryption_outlined),
                title: const Text('Turn off App Lock'),
                onTap: _turnOff,
              ),
          ]),
        ),
        const SizedBox(height: 16),
        Text('Put the app on your Home Screen', style: t.titleMedium),
        const SizedBox(height: 6),
        const Text(
            'iPhone (Safari): tap Share, then "Add to Home Screen".\n'
            'Android (Chrome): tap the ⋮ menu, then "Add to Home screen" or "Install app".\n'
            'Laptop (Chrome or Edge): click the install icon in the address bar.'),
      ],
    );
  }
}
