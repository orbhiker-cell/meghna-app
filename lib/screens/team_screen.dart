import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/team.dart';

CollectionReference<Map<String, dynamic>> get teamCol =>
    FirebaseFirestore.instance.collection('team');

/// Owner screen: add team members, choose their role, switch them off.
class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  final _email = TextEditingController();
  final _name = TextEditingController();
  String _role = 'staff';
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    super.dispose();
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _add() async {
    final email = _email.text.trim().toLowerCase();
    final name = _name.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _toast('Enter a valid email address.');
      return;
    }
    if (email == TeamService.myEmail) {
      _toast('That is your own owner account.');
      return;
    }
    setState(() => _busy = true);
    try {
      await teamCol.doc(email).set({
        'email': email,
        'name': name.isEmpty ? email.split('@').first : name,
        'role': _role,
        'active': true,
        'addedAt': FieldValue.serverTimestamp(),
      });
      _email.clear();
      _name.clear();
      _toast('Added. Ask them to sign up in the app with $email.');
    } catch (e) {
      _toast('Could not add: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!TeamService.instance.isOwner) {
      return const Center(child: Text('Only the owner can manage the team.'));
    }
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Your team', style: t.headlineSmall),
        const SizedBox(height: 6),
        const Text(
            'Each person signs up in the app with their own email and password '
            '(or Google). Add their email here first.\n'
            '• Manager: sees and works on every client.\n'
            '• Staff: sees only the clients you assign to them (in Customers).\n'
            'Team members never see your GitHub key, Meghna Grill data or this screen.\n'
            'All work (tasks, notes, reports, settings) is saved in your main '
            'account under each company. When someone leaves, switch them off '
            'or remove them: their access ends and all their work stays.'),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Add a team member', style: t.titleMedium),
                const SizedBox(height: 12),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                      labelText: 'Name', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                      labelText: 'Email they will log in with',
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'staff', label: Text('Staff')),
                    ButtonSegment(value: 'manager', label: Text('Manager')),
                  ],
                  selected: {_role},
                  onSelectionChanged: (s) => setState(() => _role = s.first),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _add,
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Add to team'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: teamCol.snapshots(),
          builder: (context, snap) {
            if (snap.hasError) return Text('Could not load team: ${snap.error}');
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final docs = snap.data!.docs;
            if (docs.isEmpty) return const Text('No team members yet.');
            return Column(children: [
              for (final d in docs)
                Card(
                  child: ListTile(
                    leading: Icon(d.data()['role'] == 'manager'
                        ? Icons.admin_panel_settings_outlined
                        : Icons.badge_outlined),
                    title: Text('${d.data()['name'] ?? d.id}'),
                    subtitle: Text(
                        '${d.id} · ${d.data()['role'] == 'manager' ? 'Manager' : 'Staff'}'
                        '${d.data()['active'] == true ? '' : ' · switched off'}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Switch(
                        value: d.data()['active'] == true,
                        onChanged: (v) =>
                            d.reference.update({'active': v}),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('Remove from team?'),
                              content: Text(
                                  '${d.id} will lose access to your clients straight away.'),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(c, false),
                                    child: const Text('Cancel')),
                                FilledButton(
                                    onPressed: () => Navigator.pop(c, true),
                                    child: const Text('Remove')),
                              ],
                            ),
                          );
                          if (ok == true) await d.reference.delete();
                        },
                      ),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      ],
    );
  }
}
