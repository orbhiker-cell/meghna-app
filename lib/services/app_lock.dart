import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'session_guard.dart';

/// Quick unlock on this device: a 6-digit PIN and/or Face ID, fingerprint,
/// Touch ID or Windows Hello. The PIN is never stored, only a salted hash.
/// 5 wrong PINs = signed out, so a full login (password or Google) is needed.
class AppLock extends ChangeNotifier {
  AppLock._();
  static final AppLock instance = AppLock._();

  static const maxTries = 5;

  String _uid = '';
  String? _pinHash;
  String? _salt;
  String? _bioId;
  int _fails = 0;
  bool loaded = false;

  bool get hasPin => _pinHash != null;
  bool get hasBio => _bioId != null;
  bool get enabled => hasPin;
  int get triesLeft => maxTries - _fails;

  String _k(String name) => 'lock_${name}_$_uid';

  Future<void> load() async {
    _uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final p = await SharedPreferences.getInstance();
    _pinHash = p.getString(_k('pin'));
    _salt = p.getString(_k('salt'));
    _bioId = p.getString(_k('bio'));
    _fails = p.getInt(_k('fails')) ?? 0;
    loaded = true;
    notifyListeners();
  }

  static String _hash(String pin, String salt) {
    List<int> bytes = utf8.encode('$salt|$pin');
    final s = utf8.encode(salt);
    for (var i = 0; i < 5000; i++) {
      bytes = sha256.convert([...bytes, ...s]).bytes;
    }
    return base64Url.encode(bytes);
  }

  static bool validPin(String pin) => RegExp(r'^\d{6}$').hasMatch(pin);

  Future<void> setPin(String pin) async {
    final r = Random.secure();
    final salt =
        base64Url.encode(List<int>.generate(16, (_) => r.nextInt(256)));
    final p = await SharedPreferences.getInstance();
    _salt = salt;
    _pinHash = _hash(pin, salt);
    _fails = 0;
    await p.setString(_k('salt'), salt);
    await p.setString(_k('pin'), _pinHash!);
    await p.setInt(_k('fails'), 0);
    notifyListeners();
  }

  /// Returns true if right. After 5 wrong tries, signs the person out.
  Future<bool> checkPin(String pin) async {
    if (_pinHash == null || _salt == null) return false;
    final p = await SharedPreferences.getInstance();
    if (_hash(pin, _salt!) == _pinHash) {
      _fails = 0;
      await p.setInt(_k('fails'), 0);
      notifyListeners();
      return true;
    }
    _fails++;
    await p.setInt(_k('fails'), _fails);
    notifyListeners();
    if (_fails >= maxTries) {
      await turnOff();
      await SessionGuard.instance.signOut();
    }
    return false;
  }

  Future<void> turnOff() async {
    final p = await SharedPreferences.getInstance();
    for (final n in ['pin', 'salt', 'bio', 'fails']) {
      await p.remove(_k(n));
    }
    _pinHash = _salt = _bioId = null;
    _fails = 0;
    notifyListeners();
  }

  // ---- Face ID / fingerprint (through the browser's WebAuthn) ----

  JSObject? get _js =>
      kIsWeb ? globalContext.getProperty<JSObject?>('mmLock'.toJS) : null;

  Future<bool> bioAvailable() async {
    final js = _js;
    if (js == null) return false;
    try {
      final r = await js
          .callMethod<JSPromise<JSBoolean>>('available'.toJS)
          .toDart;
      return r.toDart;
    } catch (_) {
      return false;
    }
  }

  Future<bool> addBio() async {
    final js = _js;
    if (js == null) return false;
    final u = FirebaseAuth.instance.currentUser;
    try {
      final id = (await js
              .callMethod<JSPromise<JSString>>('register'.toJS,
                  (u?.uid ?? 'user').toJS, (u?.email ?? 'Meghna user').toJS)
              .toDart)
          .toDart;
      if (id.isEmpty) return false;
      final p = await SharedPreferences.getInstance();
      _bioId = id;
      await p.setString(_k('bio'), id);
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> removeBio() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_k('bio'));
    _bioId = null;
    notifyListeners();
  }

  Future<bool> checkBio() async {
    final js = _js;
    if (js == null || _bioId == null) return false;
    try {
      final ok = await js
          .callMethod<JSPromise<JSBoolean>>('verify'.toJS, _bioId!.toJS)
          .toDart;
      if (ok.toDart) {
        final p = await SharedPreferences.getInstance();
        _fails = 0;
        await p.setInt(_k('fails'), 0);
      }
      return ok.toDart;
    } catch (_) {
      return false;
    }
  }
}
