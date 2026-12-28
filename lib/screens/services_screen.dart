import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'connect_screen.dart' show connectPlatforms, coreConnectPlatforms;
import 'local_seo_screen.dart' show runLocalSeoFor, SeoHeatmap;
import '../services/team.dart';
import 'my_tasks_screen.dart' show setTaskDone;
import 'growth_screens.dart' show ClientToolsRow, logActivity, ServiceReports, ActionPlanCard, UpcomingPostsCard, TrialCard, SalesReportCard, MyReportsCard, WorldSettingsCard, MiniSiteCard, BrandKitCard, VouchersCard;

/// The email that can see every customer's chosen services.
const adminEmail = 'orbhiker@gmail.com';

bool isAdmin() {
  try {
    final u = FirebaseAuth.instance.currentUser;
    return u != null &&
        u.emailVerified &&
        u.email?.toLowerCase() == adminEmail;
  } catch (_) {
    return false; // Login not set up.
  }
}

class ServiceItem {
  const ServiceItem(this.id, this.name, this.description, this.icon);
  final String id;
  final String name;
  final String description;
  final IconData icon;
}

/// Kinds of business the app works for.
const businessTypes = [
  'Restaurant / cafe',
  'Takeaway',
  'Hair / beauty salon',
  'Barber',
  'Dentist / clinic',
  'Gym / fitness',
  'Shop / retail',
  'Hotel / B&B',
  'Builder / trades',
  'Plumber / electrician',
  'Cleaning service',
  'Car garage',
  'Estate agent',
  'Accountant / lawyer',
  'School / tutor',
  'Other local business',
];

/// What Meghna Marketing offers. Edit this list to change the services.
const serviceCatalog = [
  ServiceItem('google_profile', 'Google Business Profile',
      'Hours, photos, menu, order links and weekly posts kept up to date.',
      Icons.storefront_outlined),
  ServiceItem('review_replies', 'Review replies',
      'Every Google review answered quickly and professionally.',
      Icons.reviews_outlined),
  ServiceItem('more_reviews', 'More Google reviews',
      'Table cards, QR stickers and follow-ups that bring in new reviews.',
      Icons.star_outline),
  ServiceItem('maps_ranking', 'Google Maps ranking',
      'Weekly rank tracking and local SEO to show up in the top 3.',
      Icons.map_outlined),
  ServiceItem('social_posting', 'Social media posting',
      'Instagram, Facebook, TikTok and Google posts, planned and posted for you.',
      Icons.photo_camera_outlined),
  ServiceItem('reels_video', 'Reels and short videos',
      'Short videos of your business for Instagram, TikTok and YouTube Shorts.',
      Icons.movie_outlined),
  ServiceItem('delivery_apps', 'Online orders and bookings',
      'Delivery apps, booking pages and online shop listings kept up to date.',
      Icons.delivery_dining_outlined),
  ServiceItem('website_seo', 'Website and SEO',
      'Website updates and search fixes so customers find you online.',
      Icons.language_outlined),
  ServiceItem('whatsapp_orders', 'WhatsApp for business',
      'Customers book, order or ask questions on WhatsApp, answered fast.',
      Icons.chat_outlined),
  ServiceItem('virtual_tour', '360° Google virtual tour',
      'A walk-through of your business on Google Maps.',
      Icons.threesixty),
  ServiceItem('paid_ads', 'Paid ads',
      'Google, Meta and delivery-app ads set up and watched for results.',
      Icons.campaign_outlined),
  ServiceItem('press_creators', 'Local creators and press',
      'Invite local creators, influencers and journalists to feature you.',
      Icons.mic_none_outlined),
];

DocumentReference<Map<String, dynamic>>? _myDoc() {
  final u = FirebaseAuth.instance.currentUser;
  if (u == null) return null;
  return FirebaseFirestore.instance.collection('users').doc(u.uid);
}

// ------------------------------------------------------------ My services

class MyServicesScreen extends StatefulWidget {
  const MyServicesScreen({super.key});

  @override
  State<MyServicesScreen> createState() => _MyServicesScreenState();
}

class _MyServicesScreenState extends State<MyServicesScreen> {
  final Set<String> _chosen = {};
  final _note = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  DateTime? _savedAt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final snap = await _myDoc()?.get();
      final d = snap?.data();
      if (d != null) {
        _chosen.addAll(((d['services'] as List?) ?? const []).cast<String>());
        _note.text = (d['servicesNote'] as String?) ?? '';
        final ts = d['servicesUpdated'];
        if (ts is Timestamp) _savedAt = ts.toDate();
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final doc = _myDoc();
    if (doc == null) return;
    setState(() => _saving = true);
    try {
      await doc.set({
        'services': _chosen.toList(),
        'servicesNote': _note.text.trim(),
        'servicesUpdated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (!mounted) return;
      setState(() => _savedAt = DateTime.now());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Saved. We\'ll be in touch about your services.')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Choose your services', style: t.headlineSmall),
        const SizedBox(height: 4),
        Text('Tick everything you\'d like help with. You can change this '
            'any time.'),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth > 900 ? 3 : c.maxWidth > 560 ? 2 : 1;
          final w = (c.maxWidth - (cols - 1) * 12) / cols;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final s in serviceCatalog)
                SizedBox(
                  width: w,
                  child: Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: _chosen.contains(s.id)
                            ? scheme.primary
                            : scheme.outlineVariant,
                        width: _chosen.contains(s.id) ? 1.6 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: CheckboxListTile(
                      value: _chosen.contains(s.id),
                      onChanged: (v) => setState(() => v == true
                          ? _chosen.add(s.id)
                          : _chosen.remove(s.id)),
                      secondary: Icon(s.icon, color: scheme.primary),
                      title: Text(s.name, style: t.titleMedium),
                      subtitle: Text(s.description),
                      controlAffinity: ListTileControlAffinity.trailing,
                    ),
                  ),
                ),
            ],
          );
        }),
        const SizedBox(height: 16),
        TextField(
          controller: _note,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Anything else we should know? (optional)',
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.check),
          label: Text(_saving
              ? 'Saving…'
              : 'Save my services (${_chosen.length} chosen)'),
        ),
        if (_savedAt != null) ...[
          const SizedBox(height: 8),
          Text('Last saved ${_fmt(_savedAt!)}',
              textAlign: TextAlign.center, style: t.bodySmall),
        ],
        const SizedBox(height: 24),
        // A separate live report for each chosen service.
        const TrialCard(),
        const SalesReportCard(),
        const MyReportsCard(),
        const UpcomingPostsCard(),
        const SizedBox(height: 8),
        const ActionPlanCard(),
        const SizedBox(height: 8),
        const ServiceReports(),
        if (FirebaseAuth.instance.currentUser != null) ...[
          const SizedBox(height: 8),
          MiniSiteCard(uid: FirebaseAuth.instance.currentUser!.uid),
          const SizedBox(height: 8),
          BrandKitCard(uid: FirebaseAuth.instance.currentUser!.uid),
          const SizedBox(height: 8),
          VouchersCard(uid: FirebaseAuth.instance.currentUser!.uid),
          const SizedBox(height: 8),
          WorldSettingsCard(uid: FirebaseAuth.instance.currentUser!.uid),
        ],
      ],
    );
  }
}

String _fmt(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

// --------------------------------------------------- Customers (admin only)

/// Set by Client Health so Customers opens on just that client.
final focusCustomer = ValueNotifier<String?>(null);

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  late Future<QuerySnapshot<Map<String, dynamic>>> _f = _load();
  Map<String, String> _team = {}; // email -> name

  @override
  void initState() {
    super.initState();
    focusCustomer.addListener(_refocus);
  }

  @override
  void dispose() {
    focusCustomer.removeListener(_refocus);
    focusCustomer.value = null; // next visit shows everyone again
    super.dispose();
  }

  void _refocus() {
    if (mounted) setState(() {});
  }

  Future<QuerySnapshot<Map<String, dynamic>>> _load() async {
    final team = TeamService.instance;
    final users = FirebaseFirestore.instance.collection('users');
    if (team.isOwner || team.isManager) {
      try {
        final t = await FirebaseFirestore.instance.collection('team').get();
        _team = {
          for (final d in t.docs) d.id: '${d.data()['name'] ?? d.id}'
        };
      } catch (_) {}
      return users.get();
    }
    // Staff: only the clients assigned to them.
    return users.where('assignedTo', isEqualTo: TeamService.myEmail).get();
  }

  @override
  Widget build(BuildContext context) {
    if (!TeamService.instance.canSeeCustomers) {
      return const Center(child: Text('Only the owner and team can see this.'));
    }
    final names = {for (final s in serviceCatalog) s.id: s.name};
    return FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Could not load customers: ${snap.error}',
                    textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(
                    onPressed: () => setState(() => _f = _load()),
                    child: const Text('Try again')),
              ]),
            ),
          );
        }
        final me = TeamService.myEmail;
        final docs = snap.data!.docs
            .where((d) =>
                !_team.containsKey('${d.data()['email'] ?? ''}'.toLowerCase()) &&
                '${d.data()['email'] ?? ''}'.toLowerCase() != me &&
                d.data()['demo'] != true)
            .toList()
          ..sort((a, b) {
            final ta = a.data()['servicesUpdated'];
            final tb = b.data()['servicesUpdated'];
            final da = ta is Timestamp ? ta.toDate() : DateTime(2000);
            final db = tb is Timestamp ? tb.toDate() : DateTime(2000);
            return db.compareTo(da);
          });
        final focus = focusCustomer.value;
        final shown = focus == null ? docs : docs.where((d) => d.id == focus).toList();
        final t = Theme.of(context).textTheme;
        return RefreshIndicator(
          onRefresh: () async => setState(() => _f = _load()),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(children: [
                Expanded(
                  child: Text('${docs.length} ${TeamService.instance.isStaff ? 'clients assigned to you' : 'customer accounts'}',
                      style: t.titleMedium),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: () => setState(() => _f = _load()),
                  icon: const Icon(Icons.refresh),
                ),
              ]),
              if (isAdmin())
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () async {
                      final added = await showDialog<bool>(
                          context: context,
                          builder: (_) => const _AddClientDialog());
                      if (added == true) setState(() => _f = _load());
                    },
                    icon: const Icon(Icons.add_business),
                    label: const Text('Add client profile'),
                  ),
                ),
              const SizedBox(height: 8),
              if (focus != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    const Expanded(child: Text('Showing the client you opened from Client Health.')),
                    TextButton.icon(
                      onPressed: () => focusCustomer.value = null,
                      icon: const Icon(Icons.groups_outlined),
                      label: const Text('Show all'),
                    ),
                  ]),
                ),
              for (final d in shown)
                Builder(builder: (context) {
                  final m = d.data();
                  final chosen =
                      ((m['services'] as List?) ?? const []).cast<String>();
                  final ts = m['servicesUpdated'];
                  final note = (m['servicesNote'] as String?) ?? '';
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text((m['name'] as String?)?.isNotEmpty == true
                              ? m['name'] as String
                              : '(no name)',
                              style: t.titleLarge),
                          const SizedBox(height: 4),
                          SelectableText(
                              '${m['email'] ?? ''}   ${m['phone'] ?? ''}'),
                          if (ts is Timestamp)
                            Text('Services updated ${_fmt(ts.toDate())}',
                                style: t.bodySmall),
                          const SizedBox(height: 10),
                          if (chosen.isEmpty)
                            const Text('No services chosen yet.')
                          else
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              for (final id in chosen)
                                Chip(label: Text(names[id] ?? id)),
                            ]),
                          if (note.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text('Note: $note'),
                          ],
                          const SizedBox(height: 10),
                          Builder(builder: (_) {
                            final c = (m['connections'] as Map?) ?? const {};
                            final n = coreConnectPlatforms
                                .where((p) => c[p.id] == true)
                                .length;
                            final shownP = connectPlatforms
                                .where((p) => p.core || c[p.id] == true);
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    'Main accounts connected: $n of ${coreConnectPlatforms.length}',
                                    style: t.titleSmall),
                                const SizedBox(height: 6),
                                Wrap(spacing: 8, runSpacing: 8, children: [
                                  for (final p in shownP)
                                    Chip(
                                      avatar: Icon(
                                          c[p.id] == true
                                              ? Icons.check_circle
                                              : Icons.radio_button_unchecked,
                                          size: 18,
                                          color: c[p.id] == true
                                              ? Colors.green
                                              : null),
                                      label: Text(p.name),
                                    ),
                                ]),
                              ],
                            );
                          }),
                          if ((m['seoBusiness'] as String?)?.isNotEmpty == true)
                            _SeoRow(uid: d.id, data: m),
                          _AssignRow(
                              uid: d.id,
                              current: '${m['assignedTo'] ?? ''}',
                              team: _team),
                          _TasksBox(
                              uid: d.id,
                              clientName: '${m['seoBusiness'] ?? m['name'] ?? ''}',
                              team: _team),
                          _NotesBox(uid: d.id),
                          ClientToolsRow(uid: d.id, data: m),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}


/// Owner's one-click button on a customer card: run their Local SEO check
/// and send the report into their app.
class _SeoRow extends StatefulWidget {
  const _SeoRow({required this.uid, required this.data});
  final String uid;
  final Map<String, dynamic> data;

  @override
  State<_SeoRow> createState() => _SeoRowState();
}

class _SeoRowState extends State<_SeoRow> {
  String? _busy;
  String? _done;

  Future<void> _run() async {
    try {
      await runLocalSeoFor(
        uid: widget.uid,
        progress: (s) {
          if (mounted) setState(() => _busy = s);
        },
      );
      if (mounted) setState(() => _done = 'Report sent to the customer\'s app.');
    } catch (e) {
      if (mounted) setState(() => _done = '$e'.replaceFirst('Exception: ', ''));
    }
    if (mounted) setState(() => _busy = null);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.data;
    final t = Theme.of(context).textTheme;
    final status = '${m['seoStatus'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Local SEO: ${m['seoBusiness']}, ${m['seoArea']}',
              style: t.titleSmall),
          Text(
              status == 'ready'
                  ? 'Report ready in their app.'
                  : status == 'running'
                      ? 'Check running…'
                      : 'Customer asked for a check.',
              style: t.bodySmall),
          const SizedBox(height: 6),
          FilledButton.tonalIcon(
            onPressed: _busy != null ? null : _run,
            icon: const Icon(Icons.travel_explore),
            label: Text(_busy ??
                (status == 'ready' ? 'Run again & send' : 'Run check & send')),
          ),
          if (_done != null) ...[
            const SizedBox(height: 4),
            Text(_done!, style: t.bodySmall),
          ],
          if (m['seoData'] is Map) ...[
            const SizedBox(height: 8),
            SeoHeatmap(data: Map<String, dynamic>.from(m['seoData'] as Map)),
          ],
        ],
      ),
    );
  }
}


/// Who works on this client. The owner can change it; others just see it.
class _AssignRow extends StatelessWidget {
  const _AssignRow(
      {required this.uid, required this.current, required this.team});
  final String uid;
  final String current;
  final Map<String, String> team;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final owner = TeamService.instance.isOwner;
    final label = current.isEmpty ? 'Not assigned' : (team[current] ?? current);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(children: [
        const Icon(Icons.assignment_ind_outlined, size: 18),
        const SizedBox(width: 8),
        if (!owner)
          Text('Assigned to: $label', style: t.bodyMedium)
        else
          Expanded(
            child: DropdownButtonFormField<String>(
              value: team.containsKey(current) ? current : '',
              isDense: true,
              decoration: const InputDecoration(
                  labelText: 'Assigned to', border: OutlineInputBorder()),
              items: [
                const DropdownMenuItem(value: '', child: Text('Not assigned')),
                for (final e in team.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) async {
                final ref =
                    FirebaseFirestore.instance.collection('users').doc(uid);
                try {
                  await ref.update({
                    'assignedTo':
                        (v == null || v.isEmpty) ? FieldValue.delete() : v
                  });
                  await logActivity(uid,
                      (v == null || v.isEmpty) ? 'Unassigned.' : 'Assigned to $v.');
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Assignment saved.')));
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Could not save: $e')));
                  }
                }
              },
            ),
          ),
      ]),
    );
  }
}

/// Team-only work log for a client (the client never sees these notes).
class _NotesBox extends StatefulWidget {
  const _NotesBox({required this.uid});
  final String uid;

  @override
  State<_NotesBox> createState() => _NotesBoxState();
}

class _NotesBoxState extends State<_NotesBox> {
  final _c = TextEditingController();
  bool _busy = false;

  CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore
      .instance
      .collection('users')
      .doc(widget.uid)
      .collection('notes');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final text = _c.text.trim();
    if (text.isEmpty) return;
    setState(() => _busy = true);
    try {
      await _col.add({
        'text': text.length > 2000 ? text.substring(0, 2000) : text,
        'by': TeamService.myEmail,
        'byName': TeamService.instance.isOwner
            ? 'Owner'
            : (TeamService.instance.name.isEmpty
                ? TeamService.myEmail
                : TeamService.instance.name),
        'at': FieldValue.serverTimestamp(),
      });
      await logActivity(widget.uid, 'Added a work note.');
      _c.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save note: $e')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        leading: const Icon(Icons.sticky_note_2_outlined),
        title: const Text('Team work notes'),
        subtitle: const Text('Only your team sees these'),
        children: [
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _col.orderBy('at', descending: true).limit(30).snapshots(),
            builder: (context, snap) {
              if (snap.hasError) return Text('Could not load notes: ${snap.error}');
              final docs = snap.data?.docs ?? const [];
              if (docs.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('No notes yet.'),
                );
              }
              return Column(children: [
                for (final d in docs)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${d.data()['text'] ?? ''}'),
                    subtitle: Text(
                        '${d.data()['byName'] ?? d.data()['by'] ?? ''}'
                        '${d.data()['at'] is Timestamp ? ' · ${(d.data()['at'] as Timestamp).toDate().toLocal().toString().substring(0, 16)}' : ''}',
                        style: t.bodySmall),
                  ),
              ]);
            },
          ),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _c,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                    hintText: 'What did you do for this client?',
                    border: OutlineInputBorder(),
                    isDense: true),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _busy ? null : _add,
              icon: const Icon(Icons.send),
            ),
          ]),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}


/// Work given to team members for this company. Saved in the company's
/// record (the owner's account), so it stays when someone leaves.
class _TasksBox extends StatefulWidget {
  const _TasksBox(
      {required this.uid, required this.clientName, required this.team});
  final String uid;
  final String clientName;
  final Map<String, String> team;

  @override
  State<_TasksBox> createState() => _TasksBoxState();
}

class _TasksBoxState extends State<_TasksBox> {
  final _title = TextEditingController();
  final _details = TextEditingController();
  String? _who;
  bool _busy = false;

  CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore
      .instance
      .collection('users')
      .doc(widget.uid)
      .collection('tasks');

  bool get _canCreate =>
      TeamService.instance.isOwner || TeamService.instance.isManager;

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final title = _title.text.trim();
    if (title.isEmpty || _who == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Write the task and choose who will do it.')));
      return;
    }
    setState(() => _busy = true);
    try {
      await _col.add({
        'title': title.length > 200 ? title.substring(0, 200) : title,
        'details': _details.text.trim().length > 2000
            ? _details.text.trim().substring(0, 2000)
            : _details.text.trim(),
        'assignedTo': _who,
        'clientName': widget.clientName.length > 100
            ? widget.clientName.substring(0, 100)
            : widget.clientName,
        'status': 'open',
        'createdBy': TeamService.myEmail,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await logActivity(widget.uid, 'Task "$title" given to $_who.');
      _title.clear();
      _details.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save task: $e')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        leading: const Icon(Icons.task_alt),
        title: const Text('Tasks'),
        subtitle: const Text('Work given to your team for this company'),
        children: [
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _col.orderBy('createdAt', descending: true).limit(50).snapshots(),
            builder: (context, snap) {
              if (snap.hasError) return Text('Could not load tasks: ${snap.error}');
              final docs = snap.data?.docs ?? const [];
              if (docs.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('No tasks yet.'),
                );
              }
              return Column(children: [
                for (final d in docs)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: d.data()['status'] == 'done',
                    onChanged: (v) => setTaskDone(d.reference, v ?? false),
                    title: Text('${d.data()['title'] ?? ''}'),
                    subtitle: Text(() {
                      final who = '${d.data()['assignedTo'] ?? ''}';
                      final name = widget.team[who] ??
                          (who.isEmpty ? 'nobody' : '$who (no longer in team)');
                      final doneBy = '${d.data()['doneBy'] ?? ''}';
                      return 'For: $name'
                          '${doneBy.isNotEmpty ? ' · done by ${widget.team[doneBy] ?? doneBy}' : ''}';
                    }(), style: t.bodySmall),
                  ),
              ]);
            },
          ),
          if (_canCreate) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _title,
              decoration: const InputDecoration(
                  labelText: 'New task, e.g. Post Christmas offer on Google',
                  border: OutlineInputBorder(),
                  isDense: true),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _details,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                  labelText: 'Details (optional)',
                  border: OutlineInputBorder(),
                  isDense: true),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _who,
                  isDense: true,
                  decoration: const InputDecoration(
                      labelText: 'Who does it', border: OutlineInputBorder()),
                  items: [
                    for (final e in widget.team.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => _who = v),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy ? null : _add,
                child: const Text('Add task'),
              ),
            ]),
            if (widget.team.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Add people under Team first.', style: t.bodySmall),
              ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}


/// Owner adds a client profile without the client needing a login
/// (e.g. your own business). The client can still get a login later.
class _AddClientDialog extends StatefulWidget {
  const _AddClientDialog();

  @override
  State<_AddClientDialog> createState() => _AddClientDialogState();
}

class _AddClientDialogState extends State<_AddClientDialog> {
  final _name = TextEditingController();
  final _area = TextEditingController();
  final _keywords = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  String _type = 'Restaurant / cafe';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _area, _keywords, _email, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  String _cut(String v, int n) => v.length > n ? v.substring(0, n) : v;

  Future<void> _save() async {
    final name = _name.text.trim();
    final area = _area.text.trim();
    if (name.length < 2 || area.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Add the business name and area.')));
      return;
    }
    setState(() => _busy = true);
    try {
      final ref = FirebaseFirestore.instance.collection('users').doc();
      await ref.set({
        'name': _cut(name, 100),
        'email': _cut(_email.text.trim().toLowerCase(), 200),
        'phone': _cut(_phone.text.trim(), 30),
        'seoBusiness': _cut(name, 100),
        'seoArea': _cut(area, 120),
        'seoKeywords': _cut(_keywords.text.trim(), 200),
        'businessType': _type,
        'managed': true,
        'plan': 'none',
        'updatedAt': FieldValue.serverTimestamp(),
        'servicesUpdated': FieldValue.serverTimestamp(),
      });
      await logActivity(ref.id, 'Client profile added by the owner.');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not add: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration d(String l, [String? h]) => InputDecoration(
        labelText: l, hintText: h, border: const OutlineInputBorder());
    return AlertDialog(
      title: const Text('Add client profile'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _name, decoration: d('Business name')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _type,
            isExpanded: true,
            decoration: d('Type of business'),
            items: [
              for (final t in businessTypes)
                DropdownMenuItem(value: t, child: Text(t)),
            ],
            onChanged: (v) => setState(() => _type = v ?? _type),
          ),
          const SizedBox(height: 10),
          TextField(
              controller: _area,
              decoration: d('Area or postcode', "e.g. St John's Wood, London")),
          const SizedBox(height: 10),
          TextField(
              controller: _keywords,
              decoration: d('Search words (optional)',
                  'e.g. hair salon near me, dentist nw8')),
          const SizedBox(height: 10),
          TextField(controller: _email, decoration: d('Contact email (optional)')),
          const SizedBox(height: 10),
          TextField(controller: _phone, decoration: d('Phone (optional)')),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: _busy ? null : _save, child: const Text('Add client')),
      ],
    );
  }
}
