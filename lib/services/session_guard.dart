import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps logins safe:
/// - "Remember me" ticked: stay signed in for up to 30 days, then sign in again.
/// - Not ticked: signed out when the browser closes, or after 30 minutes
///   without using the app.
class SessionGuard with WidgetsBindingObserver {
  SessionGuard._();
  static final SessionGuard instance = SessionGuard._();

  static const rememberFor = Duration(days: 30);
  static const idleLimit = Duration(minutes: 30);

  static const _kAt = 'session_login_at';
  static const _kRemember = 'session_remember';
  static const _kLast = 'session_last_active';

  /// The choice on the login screen (ticked by default).
  bool remember = true;

  Timer? _timer;
  DateTime _lastTouch = DateTime.fromMillisecondsSinceEpoch(0);

  /// Call just before signing in, so the browser keeps (or forgets) the login.
  Future<void> beforeSignIn() async {
    if (kIsWeb) {
      await FirebaseAuth.instance
          .setPersistence(remember ? Persistence.LOCAL : Persistence.SESSION);
    }
  }

  /// Call right after a successful sign-in or sign-up.
  Future<void> afterSignIn() async {
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    await p.setInt(_kAt, now);
    await p.setInt(_kLast, now);
    await p.setBool(_kRemember, remember);
  }

  /// Start watching. Signs out straight away if the login is too old.
  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    await _check();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _check());
  }

  /// Call when the person uses the app (taps, scrolls, types).
  void touch() {
    final now = DateTime.now();
    if (now.difference(_lastTouch) < const Duration(seconds: 30)) return;
    _lastTouch = now;
    SharedPreferences.getInstance()
        .then((p) => p.setInt(_kLast, now.millisecondsSinceEpoch));
  }

  Future<void> _check() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final at = p.getInt(_kAt);
    if (at == null) {
      // Signed in before this protection existed: start the 30 days now.
      await p.setInt(_kAt, now.millisecondsSinceEpoch);
      await p.setInt(_kLast, now.millisecondsSinceEpoch);
      await p.setBool(_kRemember, true);
      return;
    }
    final rememberMe = p.getBool(_kRemember) ?? true;
    final last = p.getInt(_kLast) ?? at;
    final tooOld = now.difference(DateTime.fromMillisecondsSinceEpoch(at)) >
        rememberFor;
    final idle = !rememberMe &&
        now.difference(DateTime.fromMillisecondsSinceEpoch(last)) > idleLimit;
    if (tooOld || idle) await signOut();
  }

  Future<void> signOut() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kAt);
    await p.remove(_kLast);
    await FirebaseAuth.instance.signOut();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }
}
