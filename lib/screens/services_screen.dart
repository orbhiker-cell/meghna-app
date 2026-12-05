import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'connect_screen.dart' show connectPlatforms;
import 'local_seo_screen.dart' show runLocalSeoFor;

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
      'Short food videos made for Instagram, TikTok and YouTube Shorts.',
      Icons.movie_outlined),
  ServiceItem('delivery_apps', 'Delivery app growth',
      'Uber Eats, Deliveroo and Just Eat menus, photos, offers and ads.',
      Icons.delivery_dining_outlined),
  ServiceItem('website_seo', 'Website and SEO',
      'Website updates and search fixes so customers find you online.',
      Icons.language_outlined),
  ServiceItem('whatsapp_orders', 'WhatsApp ordering',
      'Customers order on WhatsApp, straight into your till.',
      Icons.chat_outlined),
  ServiceItem('virtual_tour', '360° Google virtual tour',
      'A walk-through of your restaurant on Google Maps.',
      Icons.threesixty),
  ServiceItem('paid_ads', 'Paid ads',
      'Google, Meta and delivery-app ads set up and watched for results.',
      Icons.campaign_outlined),
  ServiceItem('press_creators', 'Food creators and press',
      'Invite local food creators and journalists to review you.',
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
      ],
    );
  }
}

String _fmt(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

// --------------------------------------------------- Customers (admin only)

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  late Future<QuerySnapshot<Map<String, dynamic>>> _f = _load();

  Future<QuerySnapshot<Map<String, dynamic>>> _load() =>
      FirebaseFirestore.instance.collection('users').get();

  @override
  Widget build(BuildContext context) {
    if (!isAdmin()) {
      return const Center(child: Text('Only the account owner can see this.'));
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
        final docs = snap.data!.docs.toList()
          ..sort((a, b) {
            final ta = a.data()['servicesUpdated'];
            final tb = b.data()['servicesUpdated'];
            final da = ta is Timestamp ? ta.toDate() : DateTime(2000);
            final db = tb is Timestamp ? tb.toDate() : DateTime(2000);
            return db.compareTo(da);
          });
        final t = Theme.of(context).textTheme;
        return RefreshIndicator(
          onRefresh: () async => setState(() => _f = _load()),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(children: [
                Expanded(
                  child: Text('${docs.length} customer accounts',
                      style: t.titleMedium),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: () => setState(() => _f = _load()),
                  icon: const Icon(Icons.refresh),
                ),
              ]),
              const SizedBox(height: 8),
              for (final d in docs)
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
                            final n = connectPlatforms
                                .where((p) => c[p.id] == true)
                                .length;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    'Accounts connected: $n of ${connectPlatforms.length}',
                                    style: t.titleSmall),
                                const SizedBox(height: 6),
                                Wrap(spacing: 8, runSpacing: 8, children: [
                                  for (final p in connectPlatforms)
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
    final m = widget.data;
    try {
      await runLocalSeoFor(
        uid: widget.uid,
        business: '${m['seoBusiness'] ?? ''}',
        area: '${m['seoArea'] ?? ''}',
        keywords: '${m['seoKeywords'] ?? ''}',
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
        ],
      ),
    );
  }
}
