import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'services_screen.dart' show adminEmail;
import 'growth_screens.dart' show OrderAppsCard, OwnAiCard, PlanGate;

/// One account a client connects so Meghna Marketing can run their marketing.
class ConnectPlatform {
  final String id;
  final String name;
  final IconData icon;
  final String why;
  final String url;
  final String button;
  final List<String> steps;
  /// Direct links to the exact access page inside each app.
  final List<(String, String)> links;
  const ConnectPlatform(this.id, this.name, this.icon, this.why, this.url,
      this.button, this.steps, {this.links = const []});
}

/// Our partner IDs. Leave empty until the business account exists;
/// the app then says "we send it on WhatsApp".
const metaPartnerId = '';
const tiktokPartnerId = '';

const connectPlatforms = <ConnectPlatform>[
  ConnectPlatform(
    'google',
    'Google Business Profile',
    Icons.storefront_outlined,
    'So we can post updates, reply to reviews and track your Google Maps ranking.',
    'https://business.google.com/locations',
    'Log in to Google',
    [
      'Tap "Log in to Google" and sign in with the Google account that owns your business.',
      'Open your business, then Menu > Business Profile settings > Managers.',
      'Tap Add, enter $adminEmail and choose "Manager".',
      'Come back here and tap "I\'ve done this".',
    ],
  ),
  ConnectPlatform(
    'meta',
    'Facebook and Instagram',
    Icons.photo_camera_outlined,
    'So we can schedule posts and Reels and answer comments.',
    'https://business.facebook.com/latest/settings/partners',
    'Log in to Facebook',
    [
      'Tap "Log in to Facebook" and sign in with the account that runs your Page.',
      'Make sure your Instagram is linked to your Facebook Page (Settings > Linked accounts).',
      'In Settings > Partners, tap "Add partner" and enter the Business ID we send you on WhatsApp.',
      'Give access to your Page and Instagram account, then tap "I\'ve done this".',
    ],
    links: [
      ('Add us as partner (Meta Business)', 'https://business.facebook.com/latest/settings/partners'),
      ('Page access (no Business account)', 'https://www.facebook.com/settings/?tab=profile_access'),
      ('Link Instagram to your Page', 'https://accountscenter.facebook.com/accounts'),
    ],
  ),
  ConnectPlatform(
    'tiktok',
    'TikTok',
    Icons.music_note_outlined,
    'So we can plan and post short videos.',
    'https://business.tiktok.com/',
    'Log in to TikTok',
    [
      'Tap "Log in to TikTok" and sign in with your business TikTok account.',
      'Go to Users > Partners and add Meghna Marketing using the ID we send you.',
      'Tap "I\'ve done this". Skip this one if you don\'t use TikTok.',
    ],
    links: [
      ('Add us as partner (TikTok Business Center)', 'https://business.tiktok.com/manage/partner'),
    ],
  ),
  ConnectPlatform(
    'linkedin',
    'LinkedIn Page',
    Icons.work_outline,
    'So we can post company news and job updates.',
    'https://www.linkedin.com/company/admin/',
    'Log in to LinkedIn',
    [
      'Tap "Log in to LinkedIn" and open your company Page as admin.',
      'Go to Settings > Manage admins > Add admin.',
      'Search for Yuvaraj Shanmugam (Meghna Marketing), choose "Content admin", then tap "I\'ve done this".',
    ],
  ),
  ConnectPlatform(
    'youtube',
    'YouTube',
    Icons.smart_display_outlined,
    'So we can upload Shorts and fix titles and thumbnails.',
    'https://studio.youtube.com/',
    'Log in to YouTube Studio',
    [
      'Tap "Log in to YouTube Studio".',
      'Go to Settings > Permissions > Invite.',
      'Enter $adminEmail, choose "Editor", then tap "I\'ve done this".',
    ],
  ),
  ConnectPlatform(
    'delivery',
    'Delivery apps',
    Icons.delivery_dining_outlined,
    'So we can improve your menu photos, offers and ratings on Uber Eats, Deliveroo and Just Eat.',
    'https://merchants.ubereats.com/',
    'Log in to Uber Eats',
    [
      'Uber Eats Manager: Settings > Users > Add user > $adminEmail.',
      'Deliveroo Partner Hub: Settings > Users > Invite > $adminEmail.',
      'Just Eat Partner Centre: Account > Users > Add > $adminEmail.',
      'Do the ones you use, then tap "I\'ve done this".',
    ],
  ),
  ConnectPlatform(
    'website',
    'Website',
    Icons.language_outlined,
    'So we can check your Google search results and fix website problems.',
    'https://search.google.com/search-console/users',
    'Log in to Search Console',
    [
      'Tap "Log in to Search Console" with the Google account that manages your website.',
      'Tap "Add user", enter $adminEmail and choose "Full".',
      'No website or not sure? Just tap "I\'ve done this" and tell us on WhatsApp.',
    ],
  ),
];

/// Client screen: connect each account by logging in themselves (no passwords shared).
class ConnectAccountsScreen extends StatefulWidget {
  const ConnectAccountsScreen({super.key});

  @override
  State<ConnectAccountsScreen> createState() => _ConnectAccountsScreenState();
}

class _ConnectAccountsScreenState extends State<ConnectAccountsScreen> {
  Map<String, bool> _done = {};
  bool _loading = true;
  String? _error;

  DocumentReference<Map<String, dynamic>>? get _doc {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid == null
        ? null
        : FirebaseFirestore.instance.collection('users').doc(uid);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final snap = await _doc?.get();
      final m = (snap?.data()?['connections'] as Map?) ?? {};
      setState(() {
        _done = {for (final e in m.entries) '${e.key}': e.value == true};
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _set(String id, bool v) async {
    setState(() => _done[id] = v);
    try {
      await _doc?.set({
        'connections': _done,
        'connectionsUpdated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save. Please try again. ($e)')));
      }
    }
  }

  Future<void> _open(String url) async {
    final ok = await launchUrl(Uri.parse(url),
        mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank');
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Open this link: $url')));
    }
  }

  bool _connecting = false;

  /// One click: opens Google's own sign-in, then comes back to the app.
  Future<void> _connectGoogle() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    setState(() => _connecting = true);
    try {
      final res = await http.post(
          Uri.parse('https://europe-west2-meghna-marketing.cloudfunctions.net/googleConnectStart'),
          headers: {
            'Authorization': 'Bearer ${await user.getIdToken()}',
            'Content-Type': 'application/json',
          },
          body: '{}');
      final j = jsonDecode(res.body);
      if (res.statusCode != 200) throw Exception(j is Map ? j['error'] : 'Failed');
      await launchUrl(Uri.parse('${j['url']}'), webOnlyWindowName: '_self');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$e'.replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  bool _connectingMeta = false;

  /// One click: Facebook login, pick the business Page (and its Instagram).
  Future<void> _connectMeta() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    setState(() => _connectingMeta = true);
    try {
      final res = await http.post(
          Uri.parse('https://europe-west2-meghna-marketing.cloudfunctions.net/metaConnectStart'),
          headers: {
            'Authorization': 'Bearer ${await user.getIdToken()}',
            'Content-Type': 'application/json',
          },
          body: '{}');
      final j = jsonDecode(res.body);
      if (res.statusCode != 200) throw Exception(j is Map ? j['error'] : 'Failed');
      await launchUrl(Uri.parse('${j['url']}'), webOnlyWindowName: '_self');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$e'.replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _connectingMeta = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final count = connectPlatforms.where((p) => _done[p.id] == true).length;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Connect your accounts', style: t.headlineSmall),
        const SizedBox(height: 6),
        const Text(
            'You log in to each account yourself and add us as a manager. '
            'You never share your password and you stay the owner. '
            'You can remove our access at any time.'),
        const SizedBox(height: 12),
        LinearProgressIndicator(
            value: count / connectPlatforms.length, minHeight: 6),
        const SizedBox(height: 6),
        Text('$count of ${connectPlatforms.length} connected',
            style: t.bodySmall),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text('Could not load your progress: $_error',
              style: TextStyle(color: scheme.error)),
        ],
        const SizedBox(height: 12),
        Card(
          color: scheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.bolt, color: scheme.onPrimaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Connect Google in one click',
                        style: t.titleMedium
                            ?.copyWith(color: scheme.onPrimaryContainer)),
                  ),
                  if (_done['google'] == true)
                    const Icon(Icons.check_circle, color: Colors.green),
                ]),
                const SizedBox(height: 6),
                Text(
                    'Sign in with the Google account that owns your business and tap Allow. '
                    'We get access to your Business Profile and Search Console. '
                    'We never see your password and you can remove access any time.',
                    style: TextStyle(color: scheme.onPrimaryContainer)),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _connecting ? null : _connectGoogle,
                  icon: const Icon(Icons.login),
                  label: Text(_done['google'] == true
                      ? 'Reconnect Google'
                      : 'Connect with Google'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          color: scheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.facebook),
                const SizedBox(width: 8),
                Expanded(child: Text('Connect Facebook and Instagram', style: t.titleMedium)),
                if (_done['facebook'] == true) const Icon(Icons.check_circle, color: Colors.green),
              ]),
              const SizedBox(height: 6),
              const Text('Log in with Facebook and tick your business Page (and its Instagram account). '
                  'We can then post for you and show your real followers, reach and engagement. '
                  'Your Instagram must be a business or creator account linked to the Page.'),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _connectingMeta ? null : _connectMeta,
                icon: const Icon(Icons.login),
                label: Text(_done['facebook'] == true ? 'Reconnect Facebook' : 'Connect with Facebook'),
              ),
            ]),
          ),
        ),
        if (FirebaseAuth.instance.currentUser != null) ...[
          const SizedBox(height: 8),
          OrderAppsCard(uid: FirebaseAuth.instance.currentUser!.uid),
          const SizedBox(height: 8),
          PlanGate(feature: 'ownAi', compact: true, child: OwnAiCard(uid: FirebaseAuth.instance.currentUser!.uid)),
        ],
        const SizedBox(height: 4),
        Text('Or connect each account by hand:', style: t.bodySmall),
        const SizedBox(height: 8),
        for (final p in connectPlatforms)
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              leading: Icon(
                  _done[p.id] == true ? Icons.check_circle : p.icon,
                  color: _done[p.id] == true ? Colors.green : scheme.primary),
              title: Text(p.name),
              subtitle: Text(_done[p.id] == true ? 'Connected' : p.why),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < p.steps.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${i + 1}.  ', style: t.titleSmall),
                        Expanded(child: Text(p.steps[i])),
                      ],
                    ),
                  ),
                if (p.id == 'meta' || p.id == 'tiktok') ...[
                  const SizedBox(height: 8),
                  _IdChip(
                      label: 'Our partner ID',
                      value: p.id == 'meta' ? metaPartnerId : tiktokPartnerId),
                ],
                const SizedBox(height: 8),
                _IdChip(label: 'Our email', value: adminEmail),
                for (final l in p.links)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _open(l.$2),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: Text(l.$1),
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => _open(p.url),
                  icon: const Icon(Icons.login),
                  label: Text(p.button),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _set(p.id, !(_done[p.id] == true)),
                  icon: Icon(_done[p.id] == true
                      ? Icons.undo
                      : Icons.check_circle_outline),
                  label: Text(_done[p.id] == true
                      ? 'Mark as not done'
                      : 'I\'ve done this'),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text('Stuck? Call or WhatsApp 07429 993888 and we\'ll walk you through it.',
            style: t.bodySmall?.copyWith(color: scheme.primary)),
      ],
    );
  }
}

/// Shows a value the client must paste in the other app, with a copy button.
class _IdChip extends StatelessWidget {
  final String label;
  final String value;
  const _IdChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final empty = value.isEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        Expanded(
          child: Text(empty ? '$label: we send it on WhatsApp' : '$label: $value'),
        ),
        if (!empty)
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy, size: 18),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: value));
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Copied')));
            },
          ),
      ]),
    );
  }
}
