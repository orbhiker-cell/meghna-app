import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/team.dart';

/// Marks a task done or open again. Records who did it and when.
Future<void> setTaskDone(DocumentReference<Map<String, dynamic>> ref, bool done) =>
    ref.update({
      'status': done ? 'done' : 'open',
      'doneBy': done ? TeamService.myEmail : FieldValue.delete(),
      'doneAt': done ? FieldValue.serverTimestamp() : FieldValue.delete(),
    });

/// Team screen: every task assigned to me, across all companies.
/// Tasks live inside each company's record in the owner's account, so if
/// someone leaves, the tasks and their history stay.
class MyTasksScreen extends StatefulWidget {
  const MyTasksScreen({super.key});

  @override
  State<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends State<MyTasksScreen> {
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final q = FirebaseFirestore.instance
        .collectionGroup('tasks')
        .where('assignedTo', isEqualTo: TeamService.myEmail);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: q.snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
              child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not load your tasks: ${snap.error}',
                textAlign: TextAlign.center),
          ));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final all = snap.data!.docs.toList()
          ..sort((a, b) {
            final x = a.data()['createdAt'], y = b.data()['createdAt'];
            final dx = x is Timestamp ? x.toDate() : DateTime(2000);
            final dy = y is Timestamp ? y.toDate() : DateTime(2000);
            return dy.compareTo(dx);
          });
        final open = all.where((d) => d.data()['status'] != 'done').toList();
        final done = all.where((d) => d.data()['status'] == 'done').toList();
        final list = _showDone ? done : open;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('My tasks', style: t.headlineSmall),
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text('To do (${open.length})')),
                ButtonSegment(value: true, label: Text('Done (${done.length})')),
              ],
              selected: {_showDone},
              onSelectionChanged: (s) => setState(() => _showDone = s.first),
            ),
            const SizedBox(height: 12),
            if (list.isEmpty)
              Text(_showDone ? 'Nothing finished yet.' : 'No tasks right now.'),
            for (final d in list)
              Card(
                child: CheckboxListTile(
                  value: d.data()['status'] == 'done',
                  onChanged: (v) => setTaskDone(d.reference, v ?? false),
                  title: Text('${d.data()['title'] ?? ''}'),
                  subtitle: Text([
                    '${d.data()['clientName'] ?? ''}',
                    if ('${d.data()['details'] ?? ''}'.isNotEmpty)
                      '${d.data()['details']}',
                  ].join('\n')),
                ),
              ),
          ],
        );
      },
    );
  }
}
