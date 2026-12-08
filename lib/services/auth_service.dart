import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// A signed-in person's profile, stored in Firestore at users/{uid}.
class UserProfile {
  const UserProfile({
    required this.name,
    required this.email,
    required this.phone,
  });

  final String name;
  final String email;
  final String phone;

  bool get isComplete =>
      name.trim().isNotEmpty && email.trim().isNotEmpty && phone.trim().isNotEmpty;

  factory UserProfile.fromMap(Map<String, dynamic> m) => UserProfile(
        name: (m['name'] as String?) ?? '',
        email: (m['email'] as String?) ?? '',
        phone: (m['phone'] as String?) ?? '',
      );

  Map<String, dynamic> toMap() => {
        'name': name.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

/// Sign-up, sign-in, email confirmation and profile storage.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  User? get user => _auth.currentUser;

  /// Fires on sign-in, sign-out and when the user record changes
  /// (for example after the email is confirmed and reloaded).
  Stream<User?> get changes => _auth.userChanges();

  /// Google accounts are already confirmed; email/password ones must click
  /// the link we send.
  bool needsEmailConfirmation(User u) {
    final usesPassword = u.providerData.any((p) => p.providerId == 'password');
    return usesPassword && !u.emailVerified;
  }

  /// Google blocks its sign-in inside app browsers (WhatsApp, Facebook,
  /// Instagram links) and in iPhone home-screen apps: tapping does nothing.
  /// Returns a reason to show, or '' when Google sign-in should work here.
  String googleBlockedReason() {
    if (!kIsWeb) return '';
    try {
      final nav = globalContext.getProperty<JSObject>('navigator'.toJS);
      final ua = (nav.getProperty<JSString?>('userAgent'.toJS)?.toDart ?? '');
      if (RegExp(r'FBAN|FBAV|FB_IAB|Instagram|WhatsApp|Line/|LinkedInApp|Snapchat|TikTok|; wv\)|GSA/').hasMatch(ua)) {
        return 'in-app';
      }
      final standalone = nav.getProperty<JSBoolean?>('standalone'.toJS)?.toDart ?? false;
      final mm = globalContext.callMethod<JSObject>('matchMedia'.toJS, '(display-mode: standalone)'.toJS);
      final pwa = mm.getProperty<JSBoolean?>('matches'.toJS)?.toDart ?? false;
      final ios = RegExp(r'iPhone|iPad|iPod').hasMatch(ua);
      if (ios && (standalone || pwa)) return 'home-screen';
    } catch (_) {}
    return '';
  }

  bool _isPhone() {
    try {
      final nav = globalContext.getProperty<JSObject>('navigator'.toJS);
      final ua = nav.getProperty<JSString?>('userAgent'.toJS)?.toDart ?? '';
      return RegExp(r'iPhone|iPad|iPod|Android').hasMatch(ua);
    } catch (_) {
      return false;
    }
  }

  Future<void> signInWithGoogle() async {
    final provider = GoogleAuthProvider()..addScope('email');
    if (kIsWeb) {
      // Phones: sign in on a full page (more reliable than a pop-up), but only
      // where sign-in runs on the app's own address so the login is kept.
      if (_isPhone() && Firebase.app().options.authDomain == Uri.base.host) {
        await _auth.signInWithRedirect(provider);
        return;
      }
      try {
        await _auth.signInWithPopup(provider);
      } on FirebaseAuthException catch (e) {
        // Some browsers block the pop-up: sign in on a full page instead.
        if (e.code == 'popup-blocked' || e.code == 'operation-not-supported-in-this-environment') {
          await _auth.signInWithRedirect(provider);
          return;
        }
        rethrow;
      }
    } else {
      await _auth.signInWithProvider(provider);
    }
  }

  Future<void> createAccount(String email, String password) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await cred.user?.sendEmailVerification();
  }

  Future<void> signIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  Future<void> resendConfirmation() async =>
      _auth.currentUser?.sendEmailVerification();

  /// Re-checks whether the email link has been clicked.
  Future<bool> checkConfirmed() async {
    await _auth.currentUser?.reload();
    return _auth.currentUser?.emailVerified ?? false;
  }

  Future<void> signOut() => _auth.signOut();

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _db.collection('users').doc(uid);

  Future<UserProfile?> loadProfile() async {
    final u = user;
    if (u == null) return null;
    final snap = await _doc(u.uid).get();
    final data = snap.data();
    return data == null ? null : UserProfile.fromMap(data);
  }

  Future<void> saveProfile(UserProfile p) async {
    final u = user;
    if (u == null) throw StateError('Not signed in');
    // Right after the email is confirmed, the login pass still says
    // "not confirmed". Refresh it so the database lets the save through.
    try {
      await u.reload();
      await u.getIdToken(true);
    } catch (_) {}
    // The saved email is always the login email (the database checks this).
    await _doc(u.uid).set({...p.toMap(), 'email': (u.email ?? p.email).trim().toLowerCase()}, SetOptions(merge: true));
    if (p.name.trim().isNotEmpty && u.displayName != p.name.trim()) {
      await u.updateDisplayName(p.name.trim());
    }
  }
}

/// Turns Firebase error codes into plain English.
String friendlyAuthError(Object e) {
  if (e is FirebaseAuthException) {
    switch (e.code) {
      case 'invalid-email':
        return 'That email address doesn\'t look right.';
      case 'email-already-in-use':
        return 'An account with this email already exists. Try signing in.';
      case 'weak-password':
      case 'password-does-not-meet-requirements':
        return 'Please use a stronger password: at least 10 characters, '
            'with a capital letter, a small letter and a number.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email or password is not correct.';
      case 'too-many-requests':
        return 'Too many tries. Please wait a few minutes.';
      case 'network-request-failed':
        return 'No internet connection.';
      case 'web-context-cancelled':
      case 'web-context-canceled':
      case 'popup-closed-by-user':
      case 'canceled':
        return 'Sign-in was cancelled.';
      case 'popup-blocked':
        return 'Your browser blocked the Google window. Allow pop-ups for this site and try again.';
      case 'unauthorized-domain':
        return 'Google sign-in is not set up for this web address yet. Please use email and password.';
      case 'account-exists-with-different-credential':
        return 'This email is already used with a different sign-in method.';
      default:
        return e.message ?? 'Sign-in failed (${e.code}).';
    }
  }
  if (e is FirebaseException) {
    return e.message ?? 'Something went wrong (${e.code}).';
  }
  return '$e';
}
