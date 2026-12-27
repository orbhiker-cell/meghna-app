import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'services_screen.dart' show adminEmail;
import 'growth_screens.dart' show OrderAppsCard, OwnAiCard, PlanGate, ToolKeysCard;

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
  /// The main accounts every client connects. Others are "connect the ones you use".
  final bool core;
  /// Group heading for the optional tools.
  final String group;
  const ConnectPlatform(this.id, this.name, this.icon, this.why, this.url,
      this.button, this.steps, {this.links = const [], this.core = true, this.group = ''});
}

/// The main accounts (counted in "X of Y connected").
List<ConnectPlatform> get coreConnectPlatforms => connectPlatforms.where((p) => p.core).toList();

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
  // ---------------- Optional tools: connect the ones the business uses ----------------
  ConnectPlatform('pos_square', 'Square (till / POS)', Icons.point_of_sale, 'So we can see daily sales and best sellers, and show which marketing brought sales.',
    'https://app.squareup.com/dashboard/team/team-members', 'Log in to Square', [
      'Tap "Log in to Square", then Staff > Team members > Add team member.',
      'Enter $adminEmail and give a role that can see Reports only.',
      'Tap "I\'ve done this". Skip if you don\'t use Square.',
    ], core: false, group: 'Sales and till (POS)'),
  ConnectPlatform('pos_sumup', 'SumUp', Icons.point_of_sale, 'So we can see daily sales and link them to your marketing.',
    'https://me.sumup.com/', 'Log in to SumUp', [
      'Tap "Log in to SumUp", then Account > Team (or Employees) > Add.',
      'Enter $adminEmail with sales-report access only.',
      'Tap "I\'ve done this". Skip if you don\'t use SumUp.',
    ], core: false, group: 'Sales and till (POS)'),
  ConnectPlatform('pos_toast', 'Toast', Icons.point_of_sale, 'So we can see sales, covers per table and online orders.',
    'https://www.toasttab.com/restaurants/admin/home', 'Log in to Toast', [
      'Tap "Log in to Toast", then Employees > Add employee.',
      'Enter $adminEmail and give a "Manager - Reports" style access (no payroll).',
      'Tap "I\'ve done this". Skip if you don\'t use Toast.',
    ], core: false, group: 'Sales and till (POS)'),
  ConnectPlatform('pos_other', 'Other till (Lightspeed, Epos Now, Clover, Shopify POS)', Icons.point_of_sale,
    'So we can see sales from any other till system.', 'https://www.google.com/search?q=add+user+to+my+POS', 'How to add a user', [
      'In your till back office, open Users or Staff and add $adminEmail with reports access only.',
      'Tap "I\'ve done this" and tell us on WhatsApp which system it is.',
    ], core: false, group: 'Sales and till (POS)'),
  ConnectPlatform('ads_google', 'Google Ads', Icons.ads_click, 'So we can run and improve your Google search and Maps ads.',
    'https://ads.google.com/aw/accountaccess/users', 'Log in to Google Ads', [
      'Tap "Log in to Google Ads", then Admin > Access and security > Users > +.',
      'Enter $adminEmail and choose "Standard".',
      'No Google Ads account yet? Tap "I\'ve done this" and we will set one up with you.',
    ], core: false, group: 'Ads'),
  ConnectPlatform('ads_meta', 'Meta ads account (Facebook & Instagram ads)', Icons.campaign_outlined,
    'So we can run ads that reach hungry or nearby customers while they scroll.',
    'https://business.facebook.com/latest/settings/ad_accounts', 'Log in to Meta', [
      'Tap "Log in to Meta", then Settings > Accounts > Ad accounts.',
      'Pick your ad account > Assign partner, and enter the Business ID we send you.',
      'Give "Manage campaigns", then tap "I\'ve done this". You keep the payment card.',
    ], core: false, group: 'Ads'),
  ConnectPlatform('analytics', 'Google Analytics', Icons.bar_chart, 'So we can see website visitors and which pages bring orders or calls.',
    'https://analytics.google.com/analytics/web/#/admin', 'Log in to Analytics', [
      'Tap "Log in to Analytics", then Admin > Property access management > +.',
      'Enter $adminEmail and choose "Editor".',
      'Tap "I\'ve done this". Skip if you don\'t have Analytics.',
    ], core: false, group: 'Website'),
  ConnectPlatform('bookings', 'Bookings (OpenTable, ResDiary, SevenRooms, Fresha, Mindbody, Booksy)', Icons.event_available,
    'So we can see bookings and no-shows and fill quiet times.', 'https://www.google.com/search?q=add+user+to+my+booking+system', 'How to add a user', [
      'In your booking system, open Settings > Users (or Staff) and add $adminEmail with reports access.',
      'Tap "I\'ve done this" and tell us on WhatsApp which system it is.',
    ], core: false, group: 'Bookings'),
  ConnectPlatform('email_tool', 'Email list (Mailchimp, Klaviyo, Brevo)', Icons.mark_email_read_outlined,
    'So we can send offers, birthday and "we miss you" emails to your customers.', 'https://login.mailchimp.com/', 'Log in to Mailchimp', [
      'Mailchimp: Account > Settings > Users > Invite a user > $adminEmail (Manager).',
      'Klaviyo: Settings > Users > Add new user > $adminEmail (Manager).',
      'Tap "I\'ve done this". Skip if you don\'t have an email list yet.',
    ], core: false, group: 'Customer messages'),
  ConnectPlatform('whatsapp', 'WhatsApp Business', Icons.chat_outlined,
    'So customers can order, book and get offers on WhatsApp.', 'https://business.facebook.com/latest/whatsapp_manager', 'Log in to Meta', [
      'Make sure your business number uses the WhatsApp Business app or platform.',
      'In Meta Business Settings > Accounts > WhatsApp accounts, assign our partner Business ID.',
      'Tap "I\'ve done this". We will finish the setup with you on a call.',
    ], core: false, group: 'Customer messages'),
  ConnectPlatform('reviews_more', 'More review sites (Tripadvisor, Trustpilot, Yelp)', Icons.reviews_outlined,
    'So every review comes into one inbox and gets a reply.', 'https://www.tripadvisor.co.uk/Owners', 'Log in to Tripadvisor', [
      'Tripadvisor: Management Center > Manage users > Add user > $adminEmail.',
      'Trustpilot: Settings > Users > Invite user > $adminEmail.',
      'Yelp for Business: Account settings > Users > Invite > $adminEmail.',
      'Do the ones you use, then tap "I\'ve done this".',
    ], core: false, group: 'Reviews'),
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
    final count = coreConnectPlatforms.where((p) => _done[p.id] == true).length;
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
            value: count / coreConnectPlatforms.length, minHeight: 6),
        const SizedBox(height: 6),
        Text('$count of ${coreConnectPlatforms.length} main accounts connected',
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
          const SizedBox(height: 8),
          ToolKeysCard(uid: FirebaseAuth.instance.currentUser!.uid),
        ],
        const SizedBox(height: 4),
        Text('Or connect each account by hand:', style: t.bodySmall),
        const SizedBox(height: 8),
        for (final p in connectPlatforms) ...[
          if (!p.core && (connectPlatforms.indexOf(p) == 0 || connectPlatforms[connectPlatforms.indexOf(p) - 1].group != p.group))
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Text(
                  connectPlatforms.indexWhere((x) => !x.core) == connectPlatforms.indexOf(p)
                      ? 'More tools — connect the ones you use\n${p.group}'
                      : p.group,
                  style: t.titleSmall),
            ),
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
        ],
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
