import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../screens/services_screen.dart' show isAdmin;

/// Who is signed in: the owner, a team member, or a client.
/// - owner: everything (verified orbhiker@gmail.com)
/// - manager: sees and works on every client
/// - staff: sees and works only on clients assigned to them
/// - client: only their own screens
/// The database rules enforce the same thing, so hiding in the app is not
/// the only protection.
class TeamService extends ChangeNotifier {
  TeamService._();
  static final TeamService instance = TeamService._();

  String role = 'client';
  String name = '';

  bool get isOwner => role == 'owner';
  bool get isManager => role == 'manager';
  bool get isStaff => role == 'staff';
  bool get isTeam => isManager || isStaff;
  bool get canSeeCustomers => isOwner || isTeam;

  static String get myEmail =>
      (FirebaseAuth.instance.currentUser?.email ?? '').toLowerCase();

  Future<void> load() async {
    final u = FirebaseAuth.instance.currentUser;
    var r = 'client', n = '';
    if (u == null) {
      r = 'client';
    } else if (isAdmin()) {
      r = 'owner';
    } else if (u.emailVerified && myEmail.isNotEmpty) {
      try {
        final d = await FirebaseFirestore.instance
            .collection('team')
            .doc(myEmail)
            .get();
        final m = d.data();
        if (m != null && m['active'] == true) {
          r = m['role'] == 'manager' ? 'manager' : 'staff';
          n = '${m['name'] ?? ''}';
        }
      } catch (_) {}
    }
    if (r != role || n != name) {
      role = r;
      name = n;
      notifyListeners();
    }
  }

  void clear() {
    role = 'client';
    name = '';
    notifyListeners();
  }
}
