import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/language.dart';
import '../services/team.dart';
import 'services_screen.dart' show adminEmail, isAdmin, serviceCatalog, focusCustomer;
import 'local_seo_screen.dart' show SeoHeatmap;
import 'countries.dart' show countryByIso, guessCountryIso, showCountryPicker;
import 'package:file_picker/file_picker.dart';

part 'marketing_screens.dart';
part 'world_screens.dart';
part 'growth_tools.dart';
part 'growth_more.dart';

const _api = 'https://europe-west2-meghna-marketing.cloudfunctions.net';

/// Your WhatsApp number (UK format without the leading 0).
const ownerWhatsApp = '447429993888';

/// Public link to the free Health Check page for new leads.
const healthCheckLink = 'https://orbhiker-cell.github.io/meghna-app/check.html';

String _me() => (FirebaseAuth.instance.currentUser?.uid ?? '');
String _myEmail() =>
    (FirebaseAuth.instance.currentUser?.email ?? '').toLowerCase();
String _myName() {
  final u = FirebaseAuth.instance.currentUser;
  final t = TeamService.instance.name;
  if (t.isNotEmpty) return t;
  if ((u?.displayName ?? '').isNotEmpty) return u!.displayName!;
  return _myEmail();
}

DocumentReference<Map<String, dynamic>> _user(String uid) =>
    FirebaseFirestore.instance.collection('users').doc(uid);

bool get _isStaffSide => isAdmin() || TeamService.instance.isTeam;

/// Adds a line to the client's activity log (team only; never blocks work).
Future<void> logActivity(String uid, String text) async {
  if (!_isStaffSide) return;
  try {
    await _user(uid).collection('activity').add({
      'text': text.length > 300 ? text.substring(0, 300) : text,
      'by': _myEmail(),
      'byName': _myName(),
      'at': FieldValue.serverTimestamp(),
    });
  } catch (_) {}
}

// ============================================================ Auto replies

const autoReplyMessage =
    'Thanks for your message! Our team has got it and is working on it in the background. We will reply here soon.';
const autoReplyUpdate =
    'Thanks, we have received your update. Our team is updating everything for you in the background. No need to do anything else.';

/// Posts an automatic reply in the client's chat (at most once per 2 hours
/// for the same text, so the chat doesn't fill up).
final Map<String, DateTime> _autoSent = {};

Future<void> sendAutoReply(String uid, String text) async {
  final key = '$uid|${text.hashCode}';
  final last = _autoSent[key];
  if (last != null && DateTime.now().difference(last).inHours < 2) return;
  _autoSent[key] = DateTime.now();
  try {
    final recent = await _user(uid)
        .collection('messages')
        .orderBy('at', descending: true)
        .limit(10)
        .get();
    final cutoff = DateTime.now().subtract(const Duration(hours: 2));
    final already = recent.docs.any((d) {
      final m = d.data();
      final at = m['at'];
      return m['auto'] == true &&
          m['text'] == text &&
          at is Timestamp &&
          at.toDate().isAfter(cutoff);
    });
    if (already) return;
    await _user(uid).collection('messages').add({
      'text': text,
      'by': 'auto',
      'byName': 'Meghna Marketing',
      'fromTeam': true,
      'auto': true,
      'at': FieldValue.serverTimestamp(),
    });
  } catch (_) {}
}

/// Watches a client's own record. When they change their services,
/// connected accounts or business details, an automatic reply is posted.
class _UpdateWatcher {
  static final Map<String, String> _seen = {};

  static void check(String uid, Map<String, dynamic>? m) {
    if (m == null) return;
    String stamp(String k) {
      final v = m[k];
      return v is Timestamp ? '${v.millisecondsSinceEpoch}' : '';
    }

    final now = [
      stamp('servicesUpdated'),
      stamp('connectionsUpdated'),
      stamp('seoRequested'),
    ].join('|');
    final before = _seen[uid];
    _seen[uid] = now;
    // First look after opening the app just remembers the current state.
    if (before != null && before != now && now.replaceAll('|', '').isNotEmpty) {
      sendAutoReply(uid, autoReplyUpdate);
    }
  }
}

void _toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

String _when(dynamic ts) {
  if (ts is! Timestamp) return '';
  return LanguageController.instance.formatDateTime(ts.toDate());
}

Future<void> openWhatsApp([String text = '']) async {
  final uri = Uri.parse(
      'https://wa.me/$ownerWhatsApp${text.isEmpty ? '' : '?text=${Uri.encodeComponent(text)}'}');
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Opens a screen full-page (used from the Customers cards).
void openPage(BuildContext context, String title, Widget child) {
  Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(appBar: AppBar(title: Text(title)), body: child)));
}

// ===================================================================== Plans

const planNames = {
  'none': 'No plan',
  'basic': 'Basic',
  'growth': 'Growth',
  'pro': 'Pro',
};

const planDetails = {
  'basic': 'Google profile care, review replies, monthly report',
  'growth': 'Basic + weekly posts, map ranking tracking, review QR cards',
  'pro': 'Growth + social media every week, competitor watch, priority chat',
};

/// Blocks a paused client's screens and shows how to get back in touch.
class PausedGate extends StatelessWidget {
  const PausedGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final uid = _me();
    if (uid.isEmpty) return child;
    return ListenableBuilder(
      listenable: TeamService.instance,
      builder: (context, _) {
        if (_isStaffSide) return child;
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _user(uid).snapshots(),
          builder: (context, snap) {
            _UpdateWatcher.check(uid, snap.data?.data());
            final paused = snap.data?.data()?['paused'] == true;
            final d = snap.data?.data();
            if (!paused && d != null && trialOf(d).ended) {
              return TrialEndedScreen(data: d);
            }
            if (!paused && needsOnboarding(d)) {
              return GoogleOnboardScreen(data: d!);
            }
            if (!paused) return child;
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.pause_circle_outline, size: 64),
                    const SizedBox(height: 12),
                    Text('Your account is paused',
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    const Text(
                      'Your marketing work is on hold. Please contact us to '
                      'settle your plan and we will switch everything back on.',
                      textAlign: TextAlign.center,
                    ),
                    if ('${d?['pausedReason'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text('Reason: ${d!['pausedReason']}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => openWhatsApp(
                          'Hi, my Meghna Marketing account is paused.'),
                      icon: const Icon(Icons.chat),
                      label: const Text('Message us on WhatsApp'),
                    ),
                    TextButton(
                      onPressed: () => FirebaseAuth.instance.signOut(),
                      child: const Text('Sign out'),
                    ),
                  ]),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ============================================================ Customer tools

/// Extra tools on each customer card: plan, pause, alerts, quick links.
class ClientToolsRow extends StatelessWidget {
  const ClientToolsRow({super.key, required this.uid, required this.data});
  final String uid;
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final name = '${data['seoBusiness'] ?? data['name'] ?? 'Client'}';
    final plan = planNames.containsKey(data['plan']) ? '${data['plan']}' : 'none';
    final paused = data['paused'] == true;
    final alerts = (data['seoAlerts'] as List?)?.cast<dynamic>() ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 24),
        Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
          Text('Plan', style: t.titleSmall),
          if (isAdmin())
            DropdownButton<String>(
              value: plan,
              items: [
                for (final e in planNames.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) async {
                if (v == null) return;
                try {
                  await _user(uid).update({'plan': v});
                  await logActivity(uid, 'Plan changed to ${planNames[v]}.');
                } catch (e) {
                  if (context.mounted) _toast(context, 'Could not save: $e');
                }
              },
            )
          else
            Chip(label: Text(planNames[plan]!)),
          if (plan != 'none')
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance.collection('pricing').doc('plans').snapshots(),
              builder: (context, ps) {
                final iso = '${data['seoCountry'] ?? 'GB'}';
                final pp = planPrice(ps.data?.data(), iso, plan) ?? planPrice(ps.data?.data(), 'GB', plan);
                if (pp == null) return const SizedBox.shrink();
                return Text('${pp.symbol}${pp.price}/month', style: t.bodySmall);
              },
            ),
          if (isAdmin()) ...[
            Text(paused ? 'Frozen' : 'Active',
                style: TextStyle(color: paused ? Colors.red : Colors.green)),
            Switch(
              value: !paused,
              onChanged: (on) async {
                String reason = '';
                if (!on) {
                  final c = TextEditingController();
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text('Freeze $name?'),
                      content: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text('Their app locks straight away and all automatic work stops '
                            '(posts, SEO checks, reports, messages). Nothing is deleted. '
                            'Switch it back on any time.'),
                        TextField(
                          controller: c,
                          maxLength: 200,
                          decoration: const InputDecoration(
                              labelText: 'Reason the client sees (optional)',
                              hintText: 'e.g. Payment for December is overdue'),
                        ),
                      ]),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: Colors.red),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Freeze account'),
                        ),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  reason = c.text.trim();
                }
                try {
                  await _user(uid).update({'paused': !on, 'pausedReason': reason});
                  await logActivity(
                      uid, on ? 'Account switched back on.' : 'Account frozen${reason.isEmpty ? '' : ': $reason'}.');
                } catch (e) {
                  if (context.mounted) _toast(context, 'Could not save: $e');
                }
              },
            ),
          ],
        ]),
        TrialAdminRow(uid: uid, data: data),
        if (isAdmin()) CaseStudyRow(uid: uid, data: data),
        if (alerts.isNotEmpty) SeoAlertsCard(alerts: alerts),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ActionChip(
            avatar: const Icon(Icons.chat_bubble_outline, size: 18),
            label: const Text('Chat'),
            onPressed: () =>
                openPage(context, 'Chat · $name', ChatScreen(uid: uid)),
          ),
          ActionChip(
            avatar: const Icon(Icons.calendar_month_outlined, size: 18),
            label: const Text('Posts'),
            onPressed: () => openPage(
                context, 'Content Calendar · $name', ContentCalendarScreen(uid: uid)),
          ),
          ActionChip(
            avatar: const Icon(Icons.summarize_outlined, size: 18),
            label: const Text('Monthly report'),
            onPressed: () => openPage(
                context, 'Monthly Report · $name', MonthlyReportScreen(uid: uid)),
          ),
          ActionChip(
            avatar: const Icon(Icons.qr_code_2, size: 18),
            label: const Text('Review QR card'),
            onPressed: () => openPage(
                context, 'Review QR Card · $name', ReviewCardScreen(uid: uid)),
          ),
          ActionChip(
            avatar: const Icon(Icons.list_alt, size: 18),
            label: const Text('Listings'),
            onPressed: () =>
                openPage(context, 'Listings · $name', ListingsScreen(uid: uid)),
          ),
          ActionChip(
            avatar: const Icon(Icons.history, size: 18),
            label: const Text('Activity'),
            onPressed: () =>
                openPage(context, 'Activity · $name', ActivityScreen(uid: uid)),
          ),
          for (final x in <(String, IconData, Widget)>[
            ('Profile editor', Icons.edit_note, ProfileEditorScreen(uid: uid)),
            ('Action plan', Icons.flag_circle_outlined, Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [ActionPlanCard(uid: uid)]))),
            ('Feedback', Icons.sentiment_satisfied_alt, FeedbackScreen(uid: uid)),
            ('Website tools', Icons.web_outlined, WebsiteToolsScreen(uid: uid)),
            ('Online orders', Icons.delivery_dining_outlined, OnlineOrdersScreen(uid: uid)),
            ('Reviews', Icons.reviews_outlined, ReviewsScreen(uid: uid)),
            ('Customers & offers', Icons.local_offer_outlined, CustomerListScreen(uid: uid)),
            ('Seasonal', Icons.celebration_outlined, SeasonalCampaignsScreen(uid: uid)),
            ('Map grid', Icons.grid_on, MapGridScreen(uid: uid)),
            ('AI search', Icons.auto_awesome, AiSearchScreen(uid: uid)),
            ('Search Console', Icons.query_stats, Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [SearchConsoleCard(uid: uid)]))),
            ('Website visitors', Icons.bar_chart, Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [Ga4Card(uid: uid)]))),
            ('Proof of work', Icons.insights, ProofScreen(uid: uid)),
            ('Tracked links', Icons.add_link, ResultsLinksScreen(uid: uid)),
            ('Sales report', Icons.point_of_sale, OnlineOrdersScreen(uid: uid)),
            ('Social report', Icons.insights, SocialReportScreen(uid: uid)),
            ('Make a report', Icons.description_outlined, ReportBuilderScreen(uid: uid)),
            ('AI PR', Icons.campaign_outlined, AiPrScreen(uid: uid)),
            ('Keywords', Icons.key, ListView(padding: const EdgeInsets.all(16), children: [KeywordsEditor(uid: uid)])),
            ('Competitors', Icons.leaderboard_outlined, CompetitorWatchScreen(uid: uid)),
          ])
            ActionChip(
              avatar: Icon(x.$2, size: 18),
              label: Text(x.$1),
              onPressed: () => openPage(context, '${x.$1} · $name', x.$3),
            ),
          if (isAdmin())
            ActionChip(
              avatar: const Icon(Icons.code, size: 18),
              label: const Text('GitHub schedule'),
              onPressed: () => showGithubSetup(context, uid, name),
            ),
          if (isAdmin())
            ActionChip(
              avatar: const Icon(Icons.store_mall_directory_outlined, size: 18),
              label: Text('${data['group'] ?? ''}'.isEmpty ? 'Group' : 'Group: ${data['group']}'),
              onPressed: () => setClientGroup(context, uid, '${data['group'] ?? ''}'),
            ),
        ]),
      ],
    );
  }
}

/// Competitor watch alerts from the weekly check.
class SeoAlertsCard extends StatelessWidget {
  const SeoAlertsCard({super.key, required this.alerts});
  final List<dynamic> alerts;

  @override
  Widget build(BuildContext context) {
    if (alerts.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.campaign_outlined, color: scheme.onTertiaryContainer),
              const SizedBox(width: 8),
              Text('Competitor watch',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: scheme.onTertiaryContainer)),
            ]),
            const SizedBox(height: 6),
            for (final a in alerts)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('• $a',
                    style: TextStyle(color: scheme.onTertiaryContainer)),
              ),
          ],
        ),
      ),
    );
  }
}

// ================================================================ Activity

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context) {
    final q = _user(uid)
        .collection('activity')
        .orderBy('at', descending: true)
        .limit(100);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: q.snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Could not load: ${snap.error}'));
        }
        final docs = snap.data?.docs ?? const [];
        if (docs.isEmpty) {
          return const Center(child: Text('No activity yet.'));
        }
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (_, i) {
            final m = docs[i].data();
            return ListTile(
              leading: const Icon(Icons.history),
              title: Text('${m['text'] ?? ''}'),
              subtitle: Text('${m['byName'] ?? m['by'] ?? ''} · ${_when(m['at'])}'),
            );
          },
        );
      },
    );
  }
}

// ==================================================================== Chat

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.uid});

  /// Client whose chat this is. Empty = the signed-in client.
  final String? uid;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  bool _sending = false;

  String get _uid => widget.uid ?? _me();
  bool get _iAmClient => _uid == _me();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await _user(_uid).collection('messages').add({
        'text': text.length > 2000 ? text.substring(0, 2000) : text,
        'by': _myEmail(),
        'byName': _myName(),
        'fromTeam': !_iAmClient,
        'at': FieldValue.serverTimestamp(),
      });
      _text.clear();
      if (_iAmClient) {
        await sendAutoReply(_uid, autoReplyMessage);
      } else {
        await logActivity(_uid, 'Replied in chat.');
      }
    } catch (e) {
      if (mounted) _toast(context, 'Could not send: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final q = _user(_uid)
        .collection('messages')
        .orderBy('at', descending: true)
        .limit(200);
    return Column(children: [
      if (_iAmClient)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Card(
            child: ListTile(
              leading: const Icon(Icons.support_agent),
              title: const Text('Talk to your marketing team'),
              subtitle: const Text('We usually reply the same day.'),
              trailing: OutlinedButton.icon(
                onPressed: () => openWhatsApp(),
                icon: const Icon(Icons.chat, size: 18),
                label: const Text('WhatsApp'),
              ),
            ),
          ),
        ),
      DailyUpdateSwitch(uid: _uid),
      Expanded(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: q.snapshots(),
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text('Could not load: ${snap.error}'));
            }
            final docs = snap.data?.docs ?? const [];
            if (docs.isEmpty) {
              return const Center(child: Text('No messages yet. Say hello!'));
            }
            return ListView.builder(
              reverse: true,
              padding: const EdgeInsets.all(12),
              itemCount: docs.length,
              itemBuilder: (_, i) {
                final m = docs[i].data();
                final mine = '${m['by']}' == _myEmail();
                return Align(
                  alignment:
                      mine ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 420),
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: mine
                          ? scheme.primaryContainer
                          : scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            m['auto'] == true
                                ? 'Meghna Marketing (automatic reply)'
                                : '${m['byName'] ?? ''}${m['fromTeam'] == true ? ' (team)' : ''}',
                            style: Theme.of(context).textTheme.labelSmall),
                        const SizedBox(height: 2),
                        Text('${m['text'] ?? ''}'),
                        const SizedBox(height: 2),
                        Text(_when(m['at']),
                            style: Theme.of(context).textTheme.labelSmall),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _text,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: const InputDecoration(
                    hintText: 'Write a message',
                    border: OutlineInputBorder()),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _sending ? null : _send,
              icon: const Icon(Icons.send),
            ),
          ]),
        ),
      ),
    ]);
  }
}

// ========================================================= Content calendar

const _statusText = {
  'draft': 'Draft',
  'review': 'Waiting for approval',
  'approved': 'Approved',
  'changes': 'Changes asked',
  'posted': 'Posted',
};

Color _statusColor(String s) => switch (s) {
      'approved' => Colors.green,
      'posted' => Colors.blue,
      'changes' => Colors.orange,
      'review' => Colors.purple,
      _ => Colors.grey,
    };

class ContentCalendarScreen extends StatelessWidget {
  const ContentCalendarScreen({super.key, this.uid});
  final String? uid;

  String get _uid => uid ?? _me();

  @override
  Widget build(BuildContext context) {
    final q = _user(_uid).collection('posts').orderBy('date').limit(120);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editPost(context, _uid, null, null),
        icon: const Icon(Icons.add),
        label: const Text('New post'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: q.snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Could not load: ${snap.error}'));
          }
          final docs = snap.data?.docs ?? const [];
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            children: [
              Card(
                child: ListTile(
                  leading: const Icon(Icons.auto_awesome),
                  title: const Text('Plan your posts'),
                  subtitle: Text(_isStaffSide
                      ? 'Write what each post is about. AI writes the caption, '
                          'then send it to the client to approve.'
                      : 'Your team plans posts here. Tap a post to approve it '
                          'or ask for changes. You can also suggest a post.'),
                ),
              ),
              UpcomingPostsCard(uid: _uid),
              PhotoLibraryCard(uid: _uid),
              _AiPlanCard(uid: _uid),
              if (docs.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('No posts planned yet.')),
                ),
              for (final d in docs)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          _statusColor('${d.data()['status']}').withOpacity(0.15),
                      child: Text(
                          '${d.data()['date']}'.length == 10
                              ? '${d.data()['date']}'.substring(8)
                              : '?',
                          style: TextStyle(
                              color: _statusColor('${d.data()['status']}'),
                              fontWeight: FontWeight.bold)),
                    ),
                    title: Text(
                        '${d.data()['photoUrl'] != null ? '📷 ' : ''}${d.data()['createdBy'] == 'ai' ? '✨ ' : ''}${d.data()['topic'] ?? ''}',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                        '${postWhen(d.data())} · ${_statusText[d.data()['status']] ?? ''}\n'
                        '${d.data()['caption'] ?? ''}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis),
                    isThreeLine: true,
                    onTap: () => const ['github', 'repo'].contains(d.data()['source'])
                        ? _toast(context, 'This post comes from the GitHub posting schedule. Change it there.')
                        : _editPost(context, _uid, d.id, d.data()),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

Future<String> _aiCaption(String uid, String topic, String tone) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw Exception('Please sign in again.');
  final res = await http
      .post(Uri.parse('$_api/aiCaption'),
          headers: {
            'Authorization': 'Bearer ${await user.getIdToken()}',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'uid': uid, 'topic': topic, 'tone': tone}))
      .timeout(const Duration(seconds: 60));
  final j = jsonDecode(res.body);
  if (res.statusCode != 200) {
    throw Exception(j is Map ? j['error'] : 'Failed (${res.statusCode})');
  }
  return '${j['caption']}';
}

Future<void> _editPost(BuildContext context, String uid, String? id,
    Map<String, dynamic>? m) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: _PostEditor(uid: uid, id: id, data: m),
    ),
  );
}

class _PostEditor extends StatefulWidget {
  const _PostEditor({required this.uid, this.id, this.data});
  final String uid;
  final String? id;
  final Map<String, dynamic>? data;

  @override
  State<_PostEditor> createState() => _PostEditorState();
}

class _PostEditorState extends State<_PostEditor> {
  late final _topic = TextEditingController(text: '${widget.data?['topic'] ?? ''}');
  late final _caption =
      TextEditingController(text: '${widget.data?['caption'] ?? ''}');
  late final _note =
      TextEditingController(text: '${widget.data?['clientNote'] ?? ''}');
  late String _date = '${widget.data?['date'] ?? ''}'.length == 10
      ? '${widget.data!['date']}'
      : DateTime.now().add(const Duration(days: 1)).toIso8601String().substring(0, 10);
  String _tone = 'friendly';
  bool _busy = false;
  late String _photo = '${widget.data?['photoUrl'] ?? ''}';
  late String _time = RegExp(r'^\d\d:\d\d$').hasMatch('${widget.data?['time'] ?? ''}')
      ? '${widget.data!['time']}'
      : '18:00';
  late final Set<String> _channels = {
    ...((widget.data?['channels'] as List?) ?? const ['google']).map((e) => '$e')
  };

  /// Picks a photo and uploads it to private storage for this post.
  Future<void> _pickPhoto() async {
    try {
      final f = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: liteMode.value ? 1080 : 1600,
          imageQuality: liteMode.value ? 60 : 85);
      if (f == null) return;
      setState(() => _busy = true);
      final bytes = await f.readAsBytes();
      final ref = FirebaseStorage.instance.ref(
          'posts/${widget.uid}/${DateTime.now().millisecondsSinceEpoch}.jpg');
      await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      final url = await ref.getDownloadURL();
      setState(() => _photo = url);
    } catch (e) {
      if (mounted) _toast(context, 'Could not add photo: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _status => '${widget.data?['status'] ?? 'draft'}';
  bool get _clientView => !_isStaffSide;
  bool get _canEditText => _isStaffSide || widget.id == null;

  @override
  void dispose() {
    _topic.dispose();
    _caption.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _write() async {
    setState(() => _busy = true);
    try {
      _caption.text = await _aiCaption(widget.uid, _topic.text.trim(), _tone);
    } catch (e) {
      if (mounted) _toast(context, '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(String status) async {
    if (_topic.text.trim().isEmpty) {
      _toast(context, 'Write what the post is about.');
      return;
    }
    setState(() => _busy = true);
    final col = _user(widget.uid).collection('posts');
    try {
      if (widget.id == null) {
        await col.add({
          'topic': _topic.text.trim(),
          'caption': _caption.text.trim(),
          'date': _date,
          'time': _time,
          'channels': _channels.toList(),
          'status': status,
          if (_photo.isNotEmpty) 'photoUrl': _photo,
          'createdBy': _myEmail(),
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else if (_clientView) {
        await col.doc(widget.id).update({
          'status': status,
          'clientNote': _note.text.trim(),
          if (_photo.isNotEmpty) 'photoUrl': _photo,
          'updatedAt': FieldValue.serverTimestamp(),
          if (status == 'approved') 'approvedAt': FieldValue.serverTimestamp(),
        });
      } else {
        await col.doc(widget.id).update({
          'topic': _topic.text.trim(),
          'caption': _caption.text.trim(),
          'date': _date,
          'time': _time,
          'channels': _channels.toList(),
          'status': status,
          if (_photo.isNotEmpty) 'photoUrl': _photo,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await logActivity(widget.uid,
          'Post "${_topic.text.trim()}" set to ${_statusText[status]}.');
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    try {
      await _user(widget.uid).collection('posts').doc(widget.id).delete();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) _toast(context, 'Could not delete: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.id == null ? 'New post' : 'Post',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _topic,
            enabled: _canEditText,
            maxLength: 300,
            decoration: const InputDecoration(
                labelText: 'What is the post about?',
                hintText: 'e.g. New lamb biryani, Sunday family offer',
                border: OutlineInputBorder()),
          ),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: !_canEditText
                    ? null
                    : () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: DateTime.tryParse(_date) ?? DateTime.now(),
                          firstDate: DateTime.now()
                              .subtract(const Duration(days: 60)),
                          lastDate:
                              DateTime.now().add(const Duration(days: 365)),
                        );
                        if (d != null) {
                          setState(() => _date =
                              d.toIso8601String().substring(0, 10));
                        }
                      },
                icon: const Icon(Icons.event),
                label: Text('Post on ${postDayLabel(_date)}'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: !_canEditText
                  ? null
                  : () async {
                      final p = _time.split(':');
                      final t = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])));
                      if (t != null) {
                        setState(() => _time =
                            '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
                      }
                    },
              icon: const Icon(Icons.schedule),
              label: Text(postTimeLabel(_time)),
            ),
          ]),
          const SizedBox(height: 8),
          Text('Where it goes', style: Theme.of(context).textTheme.labelLarge),
          Wrap(spacing: 6, children: [
            for (final c in postChannels.entries)
              FilterChip(
                label: Text(c.value),
                selected: _channels.contains(c.key),
                onSelected: !_canEditText
                    ? null
                    : (v) => setState(() => v ? _channels.add(c.key) : _channels.remove(c.key)),
              ),
          ]),
          if (_canEditText)
            Text('Approved posts go to the Google profile automatically at this time (UK time). '
                'Other places are posted by the team.',
                style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          if (_canEditText)
            Row(children: [
              DropdownButton<String>(
                value: _tone,
                items: const [
                  DropdownMenuItem(value: 'friendly', child: Text('Friendly')),
                  DropdownMenuItem(value: 'exciting', child: Text('Exciting')),
                  DropdownMenuItem(value: 'premium', child: Text('Premium')),
                  DropdownMenuItem(value: 'funny', child: Text('Funny')),
                ],
                onChanged: (v) => setState(() => _tone = v ?? 'friendly'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _busy ? null : _write,
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Write caption with AI'),
                ),
              ),
            ]),
          const SizedBox(height: 12),
          // Photo for the post (shown on Google and social).
          if (_photo.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(_photo, height: 180, fit: BoxFit.cover),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : _pickPhoto,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(_photo.isEmpty ? 'Add photo' : 'Change photo'),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _caption,
            enabled: _canEditText,
            minLines: 4,
            maxLines: 10,
            maxLength: 2200,
            decoration: const InputDecoration(
                labelText: 'Caption', border: OutlineInputBorder()),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _caption,
            builder: (_, v, __) => _PostCheck(
                uid: widget.uid, caption: v.text, hasPhoto: _photo.isNotEmpty, channels: _channels),
          ),
          const SizedBox(height: 8),
          if (widget.id != null && _clientView) ...[
            TextField(
              controller: _note,
              maxLength: 500,
              decoration: const InputDecoration(
                  labelText: 'Note for the team (optional)',
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _save('changes'),
                  child: const Text('Ask for changes'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _save('approved'),
                  icon: const Icon(Icons.check),
                  label: const Text('Approve'),
                ),
              ),
            ]),
          ] else if (widget.id == null && _clientView) ...[
            FilledButton(
              onPressed: _busy ? null : () => _save('draft'),
              child: const Text('Suggest this post to the team'),
            ),
          ] else ...[
            if ('${widget.data?['clientNote'] ?? ''}'.isNotEmpty)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.comment_outlined),
                  title: const Text('Client note'),
                  subtitle: Text('${widget.data!['clientNote']}'),
                ),
              ),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton(
                onPressed: _busy ? null : () => _save('draft'),
                child: const Text('Save draft'),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : () => _save('review'),
                icon: const Icon(Icons.send),
                label: const Text('Send to client'),
              ),
              if (_status == 'approved')
                FilledButton.tonal(
                  onPressed: _busy ? null : () => _save('posted'),
                  child: const Text('Mark as posted'),
                ),
              if (widget.id != null)
                TextButton(
                    onPressed: _busy ? null : _delete,
                    child: const Text('Delete')),
            ]),
          ],
        ],
      ),
    );
  }
}

// =========================================================== Monthly report

class MonthlyReportScreen extends StatefulWidget {
  const MonthlyReportScreen({super.key, this.uid});
  final String? uid;

  @override
  State<MonthlyReportScreen> createState() => _MonthlyReportScreenState();
}

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July',
  'August', 'September', 'October', 'November', 'December'
];

String _monthLabel(String key) {
  final p = key.split('-');
  if (p.length < 2) return key;
  final m = int.tryParse(p[1]) ?? 1;
  return '${_monthNames[(m - 1).clamp(0, 11)]} ${p[0]}';
}

String _monthShortLabel(String key) {
  final p = key.split('-');
  if (p.length < 2) return key;
  final m = int.tryParse(p[1]) ?? 1;
  return '${_monthNames[(m - 1).clamp(0, 11)].substring(0, 3)} ${p[0].substring(2)}';
}

class _MonthlyReportScreenState extends State<MonthlyReportScreen> {
  String? _month; // yyyy-MM chosen; null = latest

  String get _uid => widget.uid ?? _me();

  /// Builds the report for one month from the weekly history.
  _Report _build(Map<String, dynamic> u, List<QueryDocumentSnapshot<Map<String, dynamic>>> hist,
      List<QueryDocumentSnapshot<Map<String, dynamic>>> posts, String month, List<String> months,
      Map<String, Map<String, dynamic>> lastOf) {
    final i = months.indexOf(month);
    final prev = i > 0 ? months[i - 1] : null;
    final inMonth = hist.where((d) => d.id.startsWith(month)).toList();
    final last = lastOf[month];
    final first = prev != null
        ? lastOf[prev]
        : (inMonth.isNotEmpty ? inMonth.first.data() : null);
    final mPosts = posts.where((d) => '${d.data()['date']}'.startsWith(month)).toList();
    final done = mPosts
        .where((d) => ['approved', 'posted'].contains(d.data()['status']))
        .length;
    final isLatest = i == months.length - 1;
    return _Report(
      business: '${u['seoBusiness'] ?? u['name'] ?? 'Your business'}',
      area: '${u['seoArea'] ?? ''}',
      plan: planNames['${u['plan'] ?? 'none'}'] ?? 'No plan',
      monthKey: month,
      first: first,
      last: last,
      postsPlanned: mPosts.length,
      postsDone: done,
      alerts: isLatest
          ? ((u['seoAlerts'] as List?) ?? const []).map((e) => '$e').toList()
          : [
              for (final d in inMonth)
                ...((d.data()['alerts'] as List?) ?? const []).map((e) => '$e')
            ].toSet().toList(),
      competitors: ((u['seoData'] as Map?)?['competitors'] as List?) ?? const [],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(_uid).snapshots(),
      builder: (context, uSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _user(_uid).collection('seoHistory').orderBy('at').limitToLast(200).snapshots(),
        builder: (context, hSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _user(_uid).collection('posts').limit(500).snapshots(),
          builder: (context, pSnap) {
            final err = uSnap.error ?? hSnap.error ?? pSnap.error;
            if (err != null) return Center(child: Text('Could not load: $err'));
            if (!uSnap.hasData || !hSnap.hasData || !pSnap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final u = uSnap.data!.data() ?? {};
            final hist = hSnap.data!.docs.where((d) => d.id.length >= 7).toList()
              ..sort((a, b) => a.id.compareTo(b.id));
            final posts = pSnap.data!.docs;
            final lastOf = <String, Map<String, dynamic>>{};
            for (final d in hist) {
              lastOf[d.id.substring(0, 7)] = d.data();
            }
            final now = DateTime.now();
            final thisMonth =
                '${now.year}-${now.month.toString().padLeft(2, '0')}';
            final months = {...lastOf.keys, thisMonth}.toList()..sort();
            final month = (_month != null && months.contains(_month)) ? _month! : months.last;
            final r = _build(u, hist, posts, month, months, lastOf);

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(r.business, style: t.headlineSmall),
                Text('${r.area} · ${r.month}', style: t.bodyMedium),
                const SizedBox(height: 4),
                Row(children: [
                  const Icon(Icons.circle, size: 10, color: Colors.green),
                  const SizedBox(width: 6),
                  Text('Live: updates automatically after every weekly check',
                      style: t.bodySmall),
                ]),
                const SizedBox(height: 12),
                // Month picker.
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final m in months.reversed)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(_monthShortLabel(m)),
                          selected: m == month,
                          onSelected: (_) => setState(() => _month = m),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () async {
                    try {
                      final bytes = await r.pdf();
                      await Printing.sharePdf(
                          bytes: bytes,
                          filename: 'Monthly report ${r.business} ${r.monthShort}.pdf'
                              .replaceAll(RegExp(r'[^A-Za-z0-9 ._-]'), ''));
                    } catch (e) {
                      if (context.mounted) _toast(context, 'Could not make PDF: $e');
                    }
                  },
                  icon: const Icon(Icons.picture_as_pdf),
                  label: Text('Download ${_monthShortLabel(month)} PDF'),
                ),
                const SizedBox(height: 16),
                Text('${r.month} compared with the month before',
                    style: t.titleMedium),
                const SizedBox(height: 8),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final s in r.stats) _ReportTile(stat: s),
                ]),
                const SizedBox(height: 16),
                if (r.alerts.isNotEmpty) SeoAlertsCard(alerts: r.alerts),
                if (r.last == null)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('No ranking data for this month yet'),
                      subtitle: Text(
                          'Rankings are checked automatically every Monday.'),
                    ),
                  ),
                const SizedBox(height: 8),
                Text('Summary', style: t.titleMedium),
                const SizedBox(height: 6),
                for (final line in r.summary)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('• $line'),
                  ),
                const Divider(height: 32),
                Text('Month by month', style: t.titleMedium),
                const SizedBox(height: 8),
                _MonthChart(months: months, lastOf: lastOf, selected: month,
                    onTap: (m) => setState(() => _month = m)),
                const SizedBox(height: 12),
                _MonthTable(months: months, lastOf: lastOf),
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.visibility_outlined),
                    title: const Text('Profile views, calls and direction requests'),
                    subtitle: const Text(
                        'Coming soon: these come straight from Google once your '
                        'Business Profile is connected and Google approves access.'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({required this.stat});
  final (String, String, String) stat;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = stat;
    return Container(
      width: 160,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.$2, style: t.headlineSmall),
          Text(s.$1),
          if (s.$3.isNotEmpty)
            Text(s.$3,
                style: TextStyle(
                    color: s.$3.startsWith('+')
                        ? Colors.green
                        : s.$3.startsWith('-')
                            ? Colors.red
                            : null)),
        ],
      ),
    );
  }
}

/// Bar chart of map visibility for each month.
class _MonthChart extends StatelessWidget {
  const _MonthChart(
      {required this.months, required this.lastOf, required this.selected, required this.onTap});
  final List<String> months;
  final Map<String, Map<String, dynamic>> lastOf;
  final String selected;
  final void Function(String) onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shown = months.length > 12 ? months.sublist(months.length - 12) : months;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Map visibility (out of 100)',
                style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            SizedBox(
              height: 140,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final m in shown)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => onTap(m),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text('${lastOf[m]?['mapScore'] ?? '-'}',
                                style: Theme.of(context).textTheme.labelSmall),
                            const SizedBox(height: 2),
                            Container(
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              height: (((lastOf[m]?['mapScore'] as num?) ?? 0)
                                          .toDouble()
                                          .clamp(0, 100) /
                                      100 *
                                      100) +
                                  4,
                              decoration: BoxDecoration(
                                color: m == selected
                                    ? scheme.primary
                                    : scheme.primary.withOpacity(0.35),
                                borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(6)),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(_monthShortLabel(m).split(' ').first,
                                style: Theme.of(context).textTheme.labelSmall),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Table of every month with the change from the month before.
class _MonthTable extends StatelessWidget {
  const _MonthTable({required this.months, required this.lastOf});
  final List<String> months;
  final Map<String, Map<String, dynamic>> lastOf;

  String _cell(Map<String, dynamic>? m, Map<String, dynamic>? prev, String k) {
    final v = m?[k];
    if (v is! num) return '-';
    final p = prev?[k];
    final txt = v is double ? v.toStringAsFixed(1) : '$v';
    if (p is! num) return txt;
    final d = v - p;
    if (d == 0) return txt;
    final ds = d is double ? d.toStringAsFixed(1) : '$d';
    return '$txt (${d > 0 ? '+' : ''}$ds)';
  }

  @override
  Widget build(BuildContext context) {
    final rows = <DataRow>[];
    for (var i = months.length - 1; i >= 0; i--) {
      final m = lastOf[months[i]];
      final prev = i > 0 ? lastOf[months[i - 1]] : null;
      rows.add(DataRow(cells: [
        DataCell(Text(_monthShortLabel(months[i]))),
        DataCell(Text(_cell(m, prev, 'mapScore'))),
        DataCell(Text(_cell(m, prev, 'profileScore'))),
        DataCell(Text(_cell(m, prev, 'rating'))),
        DataCell(Text(_cell(m, prev, 'reviews'))),
        DataCell(Text(_cell(m, prev, 'top3'))),
      ]));
    }
    return Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 20,
          columns: const [
            DataColumn(label: Text('Month')),
            DataColumn(label: Text('Map')),
            DataColumn(label: Text('Profile')),
            DataColumn(label: Text('Rating')),
            DataColumn(label: Text('Reviews')),
            DataColumn(label: Text('Top-3 spots')),
          ],
          rows: rows,
        ),
      ),
    );
  }
}

class _Report {
  _Report({
    required this.business,
    required this.area,
    required this.plan,
    required this.monthKey,
    required this.first,
    required this.last,
    required this.postsPlanned,
    required this.postsDone,
    required this.alerts,
    required this.competitors,
  });

  final String business, area, plan, monthKey;
  final Map<String, dynamic>? first, last;
  final int postsPlanned, postsDone;
  final List<String> alerts;
  final List<dynamic> competitors;

  String get month => _monthLabel(monthKey);
  String get monthShort => monthKey;

  num? _v(Map<String, dynamic>? m, String k) =>
      m == null ? null : (m[k] is num ? m[k] as num : null);

  String _chg(String k) {
    final a = _v(first, k), b = _v(last, k);
    if (a == null || b == null || identical(first, last)) return '';
    final d = b - a;
    if (d == 0) return 'no change';
    final s = d is double ? d.toStringAsFixed(1) : '$d';
    return d > 0 ? '+$s' : s;
  }

  String _val(String k, [String suffix = '']) {
    final b = _v(last, k);
    return b == null ? '-' : '$b$suffix';
  }

  List<(String, String, String)> get stats => [
        ('Map visibility', _val('mapScore', '/100'), _chg('mapScore')),
        ('Google profile', _val('profileScore', '/100'), _chg('profileScore')),
        ('Google rating', _val('rating'), _chg('rating')),
        ('Reviews', _val('reviews'), _chg('reviews')),
        ('Posts approved', '$postsDone', postsPlanned > 0 ? 'of $postsPlanned planned' : ''),
      ];

  List<String> get summary {
    final out = <String>[];
    final m = _chg('mapScore');
    if (m.startsWith('+')) {
      out.add('You are showing up in the Google Maps top 3 in more places ($m points).');
    } else if (m.startsWith('-')) {
      out.add('Map visibility dipped ($m points). We are adding more posts and reviews to push it back up.');
    } else if (last != null) {
      out.add('Map visibility is steady at ${_val('mapScore', '/100')}.');
    }
    final rv = _chg('reviews');
    if (rv.startsWith('+')) out.add('You gained $rv new Google reviews.');
    if (postsDone > 0) out.add('$postsDone posts were approved or published this month.');
    final rivals = competitors
        .whereType<Map>()
        .where((c) => c['you'] != true)
        .take(3)
        .map((c) => '${c['name']}')
        .toList();
    if (rivals.isNotEmpty) out.add('Main nearby rivals: ${rivals.join(', ')}.');
    if (out.isEmpty) out.add('Your first full report will appear after the next weekly check.');
    out.add('Plan: $plan.');
    return out;
  }

  String _ascii(String s) => s.replaceAll(RegExp(r'[^\x20-\x7E]'), '');

  Future<Uint8List> pdf() async {
    final doc = pw.Document();
    final brand = PdfColor.fromInt(0xFF7A2E0E);
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(16),
            color: brand,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Monthly marketing report',
                    style: pw.TextStyle(color: PdfColors.white, fontSize: 12)),
                pw.Text(_ascii(business),
                    style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold)),
                pw.Text(_ascii('$area  |  $month'),
                    style: pw.TextStyle(color: PdfColors.white, fontSize: 11)),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Wrap(spacing: 10, runSpacing: 10, children: [
            for (final s in stats)
              pw.Container(
                width: 150,
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey400),
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(_ascii(s.$2),
                        style: pw.TextStyle(
                            fontSize: 18, fontWeight: pw.FontWeight.bold)),
                    pw.Text(_ascii(s.$1), style: const pw.TextStyle(fontSize: 10)),
                    if (s.$3.isNotEmpty)
                      pw.Text(_ascii(s.$3),
                          style: const pw.TextStyle(
                              fontSize: 10, color: PdfColors.grey700)),
                  ],
                ),
              ),
          ]),
          pw.SizedBox(height: 18),
          pw.Text('Summary',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          for (final l in summary) pw.Bullet(text: _ascii(l)),
          if (alerts.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('Competitor watch',
                style:
                    pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            for (final a in alerts) pw.Bullet(text: _ascii(a)),
          ],
          pw.Spacer(),
          pw.Text('Meghna Marketing',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
        ],
      ),
    ));
    return doc.save();
  }
}

// =========================================================== Review QR card

class ReviewCardScreen extends StatelessWidget {
  const ReviewCardScreen({super.key, this.uid});
  final String? uid;

  String get _uid => uid ?? _me();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(_uid).snapshots(),
      builder: (context, snap) {
        final u = snap.data?.data() ?? {};
        final data = (u['seoData'] as Map?) ?? const {};
        final placeId = '${data['placeId'] ?? ''}';
        final name = '${data['name'] ?? u['seoBusiness'] ?? ''}';
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (placeId.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Run a Local SEO check first. The QR code needs to know '
                'which Google listing is yours.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final link =
            'https://search.google.com/local/writereview?placeid=$placeId';
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: Container(
                width: 320,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(blurRadius: 12, color: Colors.black26)
                  ],
                ),
                child: Column(children: [
                  Text(name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.black,
                          fontSize: 22,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  const Text('Enjoyed your visit?',
                      style: TextStyle(color: Colors.black87, fontSize: 16)),
                  const SizedBox(height: 4),
                  const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.star, color: Colors.amber),
                        Icon(Icons.star, color: Colors.amber),
                        Icon(Icons.star, color: Colors.amber),
                        Icon(Icons.star, color: Colors.amber),
                        Icon(Icons.star, color: Colors.amber),
                      ]),
                  const SizedBox(height: 12),
                  QrImageView(
                      data: link,
                      size: 200,
                      backgroundColor: Colors.white),
                  const SizedBox(height: 8),
                  const Text('Scan to leave us a Google review',
                      style: TextStyle(color: Colors.black87)),
                  const Text('Thank you!',
                      style: TextStyle(
                          color: Colors.black54, fontStyle: FontStyle.italic)),
                ]),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () async {
                try {
                  await Printing.sharePdf(
                      bytes: await _cardPdf(name, link),
                      filename: 'Review QR cards.pdf');
                } catch (e) {
                  if (context.mounted) _toast(context, 'Could not make PDF: $e');
                }
              },
              icon: const Icon(Icons.print),
              label: const Text('Download printable cards (4 per page)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => launchUrl(Uri.parse(link),
                  mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Test the review link'),
            ),
            const SizedBox(height: 12),
            const Text(
              'Tip: put a card at the counter, on tables or in waiting areas, '
              'and on receipts or bags. Ask happy customers to scan it before they leave.',
              textAlign: TextAlign.center,
            ),
          ],
        );
      },
    );
  }
}

Future<Uint8List> _cardPdf(String name, String link) async {
  final doc = pw.Document();
  final clean = name.replaceAll(RegExp(r'[^\x20-\x7E]'), '');
  pw.Widget card() => pw.Container(
        margin: const pw.EdgeInsets.all(8),
        padding: const pw.EdgeInsets.all(14),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey500, width: 0.8),
          borderRadius: pw.BorderRadius.circular(12),
        ),
        child: pw.Column(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: [
            pw.Text(clean,
                textAlign: pw.TextAlign.center,
                style:
                    pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.Text('Enjoyed your visit?', style: const pw.TextStyle(fontSize: 12)),
            pw.SizedBox(height: 8),
            pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(), data: link, width: 130, height: 130),
            pw.SizedBox(height: 8),
            pw.Text('Scan to leave us a Google review',
                style: const pw.TextStyle(fontSize: 11)),
            pw.Text('Thank you!',
                style: pw.TextStyle(fontSize: 10, fontStyle: pw.FontStyle.italic)),
          ],
        ),
      );
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(20),
    build: (_) => pw.Column(children: [
      pw.Expanded(
          child: pw.Row(children: [
        pw.Expanded(child: card()),
        pw.Expanded(child: card()),
      ])),
      pw.Expanded(
          child: pw.Row(children: [
        pw.Expanded(child: card()),
        pw.Expanded(child: card()),
      ])),
    ]),
  ));
  return doc.save();
}

// ==================================================================== Leads

class LeadsScreen extends StatelessWidget {
  const LeadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final q = FirebaseFirestore.instance
        .collection('leads')
        .orderBy('at', descending: true)
        .limit(200);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.link),
            title: const Text('Your free Health Check link'),
            subtitle: const Text(
                'Share it with any local business. They get a free score, '
                'then leave their details to book a call. They appear below.'),
            trailing: IconButton(
              tooltip: 'Open',
              icon: const Icon(Icons.open_in_new),
              onPressed: () => launchUrl(Uri.parse(healthCheckLink),
                  mode: LaunchMode.externalApplication),
            ),
          ),
        ),
        SelectableText(healthCheckLink, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: q.snapshots(),
          builder: (context, snap) {
            if (snap.hasError) {
              return Text('Could not load: ${snap.error}');
            }
            final docs = snap.data?.docs ?? const [];
            if (docs.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('No leads yet.')),
              );
            }
            return Column(children: [
              for (final d in docs) _LeadCard(id: d.id, m: d.data()),
            ]);
          },
        ),
      ],
    );
  }
}

class _LeadCard extends StatelessWidget {
  const _LeadCard({required this.id, required this.m});
  final String id;
  final Map<String, dynamic> m;

  @override
  Widget build(BuildContext context) {
    final status = '${m['status'] ?? 'new'}';
    final phone = '${m['phone'] ?? ''}';
    final email = '${m['email'] ?? ''}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text('${m['business'] ?? ''}',
                    style: Theme.of(context).textTheme.titleMedium),
              ),
              if (m['score'] != null) Chip(label: Text('${m['score']}/100')),
            ]),
            Text('${m['area'] ?? ''} · ${_when(m['at'])}'),
            Text('${m['name'] ?? ''}  $phone  $email'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              DropdownButton<String>(
                value: const ['new', 'contacted', 'won', 'lost'].contains(status)
                    ? status
                    : 'new',
                items: const [
                  DropdownMenuItem(value: 'new', child: Text('New')),
                  DropdownMenuItem(value: 'contacted', child: Text('Contacted')),
                  DropdownMenuItem(value: 'won', child: Text('Won')),
                  DropdownMenuItem(value: 'lost', child: Text('Lost')),
                ],
                onChanged: (v) => FirebaseFirestore.instance
                    .collection('leads')
                    .doc(id)
                    .update({'status': v}),
              ),
              if (phone.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => launchUrl(Uri.parse('tel:$phone')),
                  icon: const Icon(Icons.call, size: 18),
                  label: const Text('Call'),
                ),
              if (phone.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () {
                    var n = phone.replaceAll(RegExp(r'[^0-9]'), '');
                    if (n.startsWith('0')) n = '44${n.substring(1)}';
                    launchUrl(Uri.parse('https://wa.me/$n'),
                        mode: LaunchMode.externalApplication);
                  },
                  icon: const Icon(Icons.chat, size: 18),
                  label: const Text('WhatsApp'),
                ),
              if (email.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => launchUrl(Uri.parse('mailto:$email')),
                  icon: const Icon(Icons.email_outlined, size: 18),
                  label: const Text('Email'),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}


// ========================================================= Current report

/// Live summary of the business's latest results (shown under My Services).
class CurrentReportCard extends StatelessWidget {
  const CurrentReportCard({super.key, this.uid});
  final String? uid;

  @override
  Widget build(BuildContext context) {
    final id = uid ?? _me();
    if (id.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(id).snapshots(),
      builder: (context, snap) {
        final u = snap.data?.data() ?? {};
        final data = (u['seoData'] as Map?)?.cast<String, dynamic>();
        final at = u['seoReportAt'];
        Widget stat(String label, String value, IconData icon) => Container(
              width: 150,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                Icon(icon, color: scheme.onPrimaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value,
                          style: t.titleLarge
                              ?.copyWith(color: scheme.onPrimaryContainer)),
                      Text(label,
                          style: t.bodySmall
                              ?.copyWith(color: scheme.onPrimaryContainer)),
                    ],
                  ),
                ),
              ]),
            );
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.insights),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Your current report', style: t.titleMedium)),
                  const Icon(Icons.circle, size: 10, color: Colors.green),
                  const SizedBox(width: 4),
                  Text('Live', style: t.bodySmall),
                ]),
                if (at is Timestamp)
                  Text('Last checked ${_when(at)}', style: t.bodySmall),
                const SizedBox(height: 12),
                if (data == null)
                  const Text(
                      'Your first report appears after the Local SEO check. '
                      'Add your business under Local SEO, or wait for the '
                      'automatic Monday check.')
                else ...[
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    stat('Map visibility', '${data['mapScore'] ?? '-'}/100', Icons.map_outlined),
                    stat('Google profile', '${data['profileScore'] ?? '-'}/100', Icons.storefront_outlined),
                    stat('Rating', '${data['rating'] ?? '-'}', Icons.star_outline),
                    stat('Reviews', '${data['reviews'] ?? 0}', Icons.reviews_outlined),
                  ]),
                  const SizedBox(height: 12),
                  if (((u['seoAlerts'] as List?) ?? const []).isNotEmpty)
                    SeoAlertsCard(alerts: (u['seoAlerts'] as List)),
                  SeoHeatmap(data: data),
                ],
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                    onPressed: () => openPage(
                        context, 'Monthly Report', MonthlyReportScreen(uid: uid)),
                    icon: const Icon(Icons.summarize_outlined),
                    label: const Text('Full monthly report'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => openPage(
                        context, 'Review QR Card', ReviewCardScreen(uid: uid)),
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text('Review QR card'),
                  ),
                ]),
              ],
            ),
          ),
        );
      },
    );
  }
}


// ======================================================= Service reports

/// A separate live report for each service the client chose.
class ServiceReports extends StatelessWidget {
  const ServiceReports({super.key, this.uid});
  final String? uid;

  @override
  Widget build(BuildContext context) {
    final id = uid ?? _me();
    if (id.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(id).snapshots(),
      builder: (context, uSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _user(id).collection('seoHistory').orderBy('at').limitToLast(12).snapshots(),
        builder: (context, hSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _user(id).collection('posts').limit(300).snapshots(),
          builder: (context, pSnap) {
            final u = uSnap.data?.data() ?? {};
            final chosen = ((u['services'] as List?) ?? const []).map((e) => '$e').toList();
            final hist = (hSnap.data?.docs ?? const []).map((d) => d.data()).toList();
            final posts = (pSnap.data?.docs ?? const []).map((d) => d.data()).toList();
            final data = (u['seoData'] as Map?)?.cast<String, dynamic>();
            final cur = hist.isNotEmpty ? hist.last : null;
            final prev = hist.length > 1 ? hist[hist.length - 2] : null;
            String chg(String k) {
              final a = prev?[k], b = cur?[k];
              if (a is! num || b is! num) return '';
              final d = b - a;
              if (d == 0) return 'no change';
              final s = d is double ? d.toStringAsFixed(1) : '$d';
              return d > 0 ? '+$s' : s;
            }

            final now = DateTime.now();
            final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
            final mPosts = posts.where((p) => '${p['date']}'.startsWith(month)).toList();
            final approved = mPosts.where((p) => ['approved', 'posted'].contains(p['status'])).length;
            final posted = mPosts.where((p) => p['status'] == 'posted').length;
            final upcoming = posts
                .where((p) => '${p['date']}'.compareTo(now.toIso8601String().substring(0, 10)) >= 0)
                .map((p) => '${p['date']}')
                .toList()
              ..sort();
            final videos = mPosts.where((p) {
              final x = '${p['topic']}'.toLowerCase();
              return x.contains('reel') || x.contains('video') || x.contains('short');
            }).length;
            final connected = ((u['connections'] as Map?) ?? const {});
            final at = u['seoReportAt'];
            final checked = at is Timestamp ? 'Checked ${_when(at)}' : 'Waiting for the first check';

            Widget open(String label, IconData icon, Widget page) => OutlinedButton.icon(
                  onPressed: () => openPage(context, label, page),
                  icon: Icon(icon, size: 18),
                  label: Text(label),
                );

            List<Widget> body(String sid) {
              switch (sid) {
                case 'google_profile':
                  return [
                    _Metrics([
                      ('Profile score', '${data?['profileScore'] ?? '-'}/100', chg('profileScore')),
                      ('Rating', '${data?['rating'] ?? '-'}', chg('rating')),
                      ('Reviews', '${data?['reviews'] ?? '-'}', chg('reviews')),
                    ]),
                    _Note(checked),
                    _Note('Views, calls and directions appear here once Google is connected.'),
                    open('Monthly report', Icons.summarize_outlined, MonthlyReportScreen(uid: uid)),
                    const SizedBox(height: 6),
                    open('AI profile editor', Icons.edit_note, ProfileEditorScreen(uid: uid)),
                  ];
                case 'review_replies':
                  return [
                    _Metrics([
                      ('Rating', '${data?['rating'] ?? '-'}', chg('rating')),
                      ('Total reviews', '${data?['reviews'] ?? '-'}', chg('reviews')),
                    ]),
                    _Note(connected['google'] == true
                        ? 'Replies are written and posted by your team.'
                        : 'Connect Google so every reply can be posted for you.'),
                    open('Reviews and AI replies', Icons.reviews_outlined, ReviewsScreen(uid: uid)),
                  ];
                case 'more_reviews':
                  return [
                    _Metrics([
                      ('Reviews now', '${data?['reviews'] ?? '-'}', ''),
                      ('New since last check', chg('reviews').isEmpty ? '-' : chg('reviews'), ''),
                    ]),
                    open('Review QR card', Icons.qr_code_2, ReviewCardScreen(uid: uid)),
                    const SizedBox(height: 6),
                    open('Send review requests', Icons.send, ReviewsScreen(uid: uid)),
                  ];
                case 'maps_ranking':
                  return [
                    _Metrics([
                      ('Map visibility', '${data?['mapScore'] ?? '-'}/100', chg('mapScore')),
                      ('Top-3 spots', '${data?['top3'] ?? '-'} of ${data?['total'] ?? '-'}', chg('top3')),
                    ]),
                    if (((u['seoAlerts'] as List?) ?? const []).isNotEmpty)
                      SeoAlertsCard(alerts: (u['seoAlerts'] as List)),
                    if (data != null) SeoHeatmap(data: data),
                    _Note(checked),
                    open('Competitor watch', Icons.leaderboard_outlined, CompetitorWatchScreen(uid: uid)),
                    const SizedBox(height: 6),
                    open('AI search check', Icons.auto_awesome, AiSearchScreen(uid: uid)),
                  ];
                case 'social_posting':
                  return [
                    _Metrics([
                      ('Planned this month', '${mPosts.length}', ''),
                      ('Approved', '$approved', ''),
                      ('Posted', '$posted', ''),
                    ]),
                    _Note(upcoming.isEmpty ? 'No upcoming posts yet.' : 'Next post: ${upcoming.first}'),
                    SocialSummaryCard(uid: id),
                    open('Content calendar', Icons.calendar_month_outlined, ContentCalendarScreen(uid: uid)),
                    const SizedBox(height: 6),
                    open('Seasonal campaigns', Icons.celebration_outlined, SeasonalCampaignsScreen(uid: uid)),
                  ];
                case 'reels_video':
                  return [
                    _Metrics([('Videos this month', '$videos', '')]),
                    open('Content calendar', Icons.calendar_month_outlined, ContentCalendarScreen(uid: uid)),
                  ];
                case 'website_seo':
                  return [
                    SearchConsoleCard(uid: id),
                    const SizedBox(height: 12),
                    Ga4Card(uid: id),
                    const SizedBox(height: 8),
                    ServiceResultsBlock(uid: id, sid: sid),
                    open('What our work changed', Icons.insights, ProofScreen(uid: uid)),
                    open('AI search check', Icons.auto_awesome, AiSearchScreen(uid: uid)),
                  ];
                case 'whatsapp_orders':
                  return [
                    _WhatsAppResults(uid: id),
                    open('Customers & offers', Icons.local_offer_outlined, CustomerListScreen(uid: uid)),
                  ];
                case 'delivery_apps':
                  return [
                    OrdersSummaryCard(uid: id),
                    OrderAppsCard(uid: id),
                    open('Online orders', Icons.delivery_dining_outlined, OnlineOrdersScreen(uid: uid)),
                  ];
                default:
                  return [
                    ServiceResultsBlock(uid: id, sid: sid),
                  ];
              }
            }

            if (chosen.isEmpty) {
              return const CurrentReportCard();
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(child: Text('Your service reports', style: t.titleMedium)),
                  const Icon(Icons.circle, size: 10, color: Colors.green),
                  const SizedBox(width: 4),
                  Text('Live', style: t.bodySmall),
                ]),
                const SizedBox(height: 8),
                for (final sid in chosen)
                  Builder(builder: (context) {
                    final item = serviceCatalog.where((s) => s.id == sid).toList();
                    if (item.isEmpty) return const SizedBox.shrink();
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: ExpansionTile(
                        initiallyExpanded: chosen.indexOf(sid) < 2,
                        leading: Icon(item.first.icon),
                        title: Text(item.first.name),
                        subtitle: const Text('Tap to see the report'),
                        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final w in body(sid)) ...[w, const SizedBox(height: 8)],
                        ],
                      ),
                    );
                  }),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Metrics extends StatelessWidget {
  const _Metrics(this.items);
  final List<(String, String, String)> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final m in items)
        Container(
          width: 140,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.$2, style: t.titleLarge?.copyWith(color: scheme.onPrimaryContainer)),
            Text(m.$1, style: t.bodySmall?.copyWith(color: scheme.onPrimaryContainer)),
            if (m.$3.isNotEmpty)
              Text(m.$3,
                  style: TextStyle(
                      fontSize: 12,
                      color: m.$3.startsWith('+')
                          ? Colors.green
                          : m.$3.startsWith('-')
                              ? Colors.red
                              : scheme.onPrimaryContainer)),
          ]),
        ),
    ]);
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: Theme.of(context).textTheme.bodySmall);
}


// ======================================================= AI posting agent

class _AiPlanCard extends StatefulWidget {
  const _AiPlanCard({required this.uid});
  final String uid;

  @override
  State<_AiPlanCard> createState() => _AiPlanCardState();
}

class _AiPlanCardState extends State<_AiPlanCard> {
  int _every = 3;
  bool _busy = false;
  final _notes = TextEditingController();

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _plan() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    setState(() => _busy = true);
    try {
      final res = await http
          .post(Uri.parse('$_api/aiPlan'),
              headers: {
                'Authorization': 'Bearer ${await user.getIdToken()}',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'uid': widget.uid,
                'every': _every,
                'days': 30,
                'notes': _notes.text.trim(),
              }))
          .timeout(const Duration(minutes: 2));
      final j = jsonDecode(res.body);
      if (res.statusCode != 200) throw Exception(j is Map ? j['error'] : 'Failed');
      if (mounted) {
        _toast(
            context,
            j['created'] == 0
                ? 'Your next 30 days already have posts.'
                : '${j['created']} posts planned. Check them below and approve.');
      }
    } catch (e) {
      if (mounted) _toast(context, '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Card(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.auto_awesome, color: scheme.onSecondaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text('AI posting agent',
                    style: t.titleMedium?.copyWith(color: scheme.onSecondaryContainer)),
              ),
            ]),
            const SizedBox(height: 6),
            Text(
                'Plans the next 30 days of Google and social posts with captions, '
                'and puts one of your library photos on every post. Approve them, '
                'and approved posts go out on their date once Google is connected.',
                style: TextStyle(color: scheme.onSecondaryContainer)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('Post every', style: TextStyle(color: scheme.onSecondaryContainer)),
              ChoiceChip(
                  label: const Text('2 days'),
                  selected: _every == 2,
                  onSelected: (_) => setState(() => _every = 2)),
              ChoiceChip(
                  label: const Text('3 days'),
                  selected: _every == 3,
                  onSelected: (_) => setState(() => _every = 3)),
            ]),
            const SizedBox(height: 8),
            TextField(
              controller: _notes,
              maxLength: 300,
              decoration: const InputDecoration(
                  labelText: 'Anything to mention? (optional)',
                  hintText: 'e.g. new winter menu, Christmas bookings open',
                  border: OutlineInputBorder(),
                  filled: true),
            ),
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _user(widget.uid).collection('photos').limit(300).snapshots(),
              builder: (context, ps) {
                final n = ps.data?.size ?? 0;
                if (n >= minLibraryPhotos) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('Upload ${minLibraryPhotos - n} more photo${minLibraryPhotos - n == 1 ? '' : 's'} to the photo library above to unlock the plan ($n of $minLibraryPhotos).',
                      style: TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600)),
                );
              },
            ),
            FilledButton.icon(
              onPressed: _busy ? null : _plan,
              icon: _busy
                  ? const SizedBox(
                      width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.event_repeat),
              label: Text(_busy ? 'Planning…' : 'Plan next 30 days'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================== Listings

/// Directories everywhere, then the main ones in each country (by ISO code).
/// (id, name, domain, restaurantsOnly, sign-up link).
const _globalDirs = <(String, String, String, bool, String)>[
  ('google', 'Google Business Profile', 'google.com/maps', false, 'https://business.google.com/create'),
  ('apple', 'Apple Business Connect (Apple Maps)', 'maps.apple.com', false, 'https://businessconnect.apple.com/'),
  ('bing', 'Bing Places', 'bing.com/maps', false, 'https://www.bingplaces.com/'),
  ('facebook', 'Facebook', 'facebook.com', false, 'https://www.facebook.com/pages/create'),
  ('instagram', 'Instagram', 'instagram.com', false, 'https://business.instagram.com/getting-started'),
  ('tripadvisor', 'Tripadvisor', 'tripadvisor.com', true, 'https://www.tripadvisor.com/Owners'),
  ('foursquare', 'Foursquare', 'foursquare.com', false, 'https://business.foursquare.com/'),
  ('trustpilot', 'Trustpilot', 'trustpilot.com', false, 'https://business.trustpilot.com/signup'),
];
const _countryDirs = <String, List<(String, String, String, bool, String)>>{
  'GB': [('yelp', 'Yelp', 'yelp.co.uk', false, 'https://biz.yelp.co.uk/'), ('yell', 'Yell', 'yell.com', false, 'https://www.yell.com/free-listing/'), ('thomson', 'Thomson Local', 'thomsonlocal.com', false, 'https://www.thomsonlocal.com/'), ('nextdoor', 'Nextdoor', 'nextdoor.co.uk', false, 'https://business.nextdoor.com/'), ('cylex', 'Cylex UK', 'cylex-uk.co.uk', false, 'https://www.cylex-uk.co.uk/'), ('hotfrog', 'Hotfrog', 'hotfrog.co.uk', false, 'https://www.hotfrog.co.uk/'), ('freeindex', 'FreeIndex', 'freeindex.co.uk', false, 'https://www.freeindex.co.uk/'), ('scoot', 'Scoot', 'scoot.co.uk', false, 'https://www.scoot.co.uk/'), ('192', '192.com', '192.com', false, 'https://www.192.com/'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/gb/en/'), ('deliveroo', 'Deliveroo', 'deliveroo.co.uk', true, 'https://restaurants.deliveroo.com/en-gb/'), ('justeat', 'Just Eat', 'just-eat.co.uk', true, 'https://restaurants.just-eat.co.uk/')],
  'IE': [('yelp', 'Yelp', 'yelp.ie', false, 'https://biz.yelp.ie/'), ('goldenpages', 'Golden Pages', 'goldenpages.ie', false, 'https://www.goldenpages.ie/'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/ie/en/'), ('deliveroo', 'Deliveroo', 'deliveroo.ie', true, 'https://restaurants.deliveroo.com/en-ie/'), ('justeat', 'Just Eat', 'just-eat.ie', true, 'https://restaurants.just-eat.ie/')],
  'IN': [('justdial', 'Justdial', 'justdial.com', false, 'https://www.justdial.com/Free-Listing'), ('sulekha', 'Sulekha', 'sulekha.com', false, 'https://www.sulekha.com/'), ('indiamart', 'IndiaMART', 'indiamart.com', false, 'https://seller.indiamart.com/'), ('magicpin', 'magicpin', 'magicpin.in', false, 'https://www.magicpin.in/'), ('zomato', 'Zomato', 'zomato.com', true, 'https://www.zomato.com/partner-with-us'), ('swiggy', 'Swiggy', 'swiggy.com', true, 'https://partner.swiggy.com/'), ('ondc', 'ONDC (Paytm, Magicpin and more)', 'ondc.org', false, 'https://ondc.org/'), ('amazonin', 'Amazon India', 'amazon.in', false, 'https://sell.amazon.in/'), ('flipkart', 'Flipkart', 'flipkart.com', false, 'https://seller.flipkart.com/')],
  'US': [('yelp', 'Yelp', 'yelp.com', false, 'https://biz.yelp.com/'), ('bbb', 'Better Business Bureau', 'bbb.org', false, 'https://www.bbb.org/get-accredited'), ('yellowpages', 'Yellow Pages', 'yellowpages.com', false, 'https://www.yellowpages.com/'), ('nextdoor', 'Nextdoor', 'nextdoor.com', false, 'https://business.nextdoor.com/'), ('opentable', 'OpenTable', 'opentable.com', true, 'https://restaurant.opentable.com/'), ('doordash', 'DoorDash', 'doordash.com', true, 'https://get.doordash.com/'), ('grubhub', 'Grubhub', 'grubhub.com', true, 'https://get.grubhub.com/'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/us/en/')],
  'CA': [('yelp', 'Yelp', 'yelp.ca', false, 'https://biz.yelp.ca/'), ('yellowpages', 'Yellow Pages Canada', 'yellowpages.ca', false, 'https://www.yellowpages.ca/'), ('bbb', 'Better Business Bureau', 'bbb.org', false, 'https://www.bbb.org/get-accredited'), ('doordash', 'DoorDash', 'doordash.com', true, 'https://get.doordash.com/en-ca'), ('skip', 'SkipTheDishes', 'skipthedishes.com', true, 'https://www.skipthedishes.com/'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/ca/en/')],
  'AU': [('yelp', 'Yelp', 'yelp.com.au', false, 'https://biz.yelp.com.au/'), ('yellowpages', 'Yellow (Australia)', 'yellowpages.com.au', false, 'https://www.yellow.com.au/'), ('truelocal', 'True Local', 'truelocal.com.au', false, 'https://www.truelocal.com.au/'), ('menulog', 'Menulog', 'menulog.com.au', true, 'https://www.menulog.com.au/'), ('doordash', 'DoorDash', 'doordash.com', true, 'https://get.doordash.com/en-au'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/au/en/')],
  'NZ': [('yellownz', 'Yellow NZ', 'yellow.co.nz', false, 'https://yellow.co.nz/'), ('finda', 'Finda', 'finda.co.nz', false, 'https://www.finda.co.nz/'), ('doordash', 'DoorDash', 'doordash.com', true, 'https://get.doordash.com/en-nz'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/nz/en/')],
  'AE': [('yellowpagesae', 'Yellow Pages UAE', 'yellowpages-uae.com', false, 'https://www.yellowpages-uae.com/'), ('talabat', 'talabat', 'talabat.com', true, 'https://www.talabat.com/'), ('deliveroo', 'Deliveroo', 'deliveroo.ae', true, 'https://restaurants.deliveroo.com/en-ae/')],
  'SG': [('grabfood', 'GrabFood', 'food.grab.com', true, 'https://www.grab.com/sg/merchant/'), ('foodpanda', 'foodpanda', 'foodpanda.sg', true, 'https://www.foodpanda.sg/'), ('shopee', 'Shopee', 'shopee.sg', false, 'https://seller.shopee.com/')],
  'MY': [('grabfood', 'GrabFood', 'food.grab.com', true, 'https://www.grab.com/my/merchant/'), ('foodpanda', 'foodpanda', 'foodpanda.my', true, 'https://www.foodpanda.my/'), ('shopee', 'Shopee', 'shopee.com.my', false, 'https://seller.shopee.com/'), ('lazada', 'Lazada', 'lazada.com.my', false, 'https://sellercenter.lazada.com.my/')],
  'LK': [('pickme', 'PickMe Food', 'pickme.lk', true, 'https://pickme.lk/'), ('daraz', 'Daraz', 'daraz.lk', false, 'https://sellercenter.daraz.com/')],
  'ZA': [('mrd', 'Mr D', 'mrdfood.com', true, 'https://www.mrdfood.com/'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/za/en/')],
  'DE': [('yelp', 'Yelp', 'yelp.de', false, 'https://biz.yelp.de/'), ('lieferando', 'Lieferando', 'lieferando.de', true, 'https://www.lieferando.de/'), ('wolt', 'Wolt', 'wolt.com', true, 'https://wolt.com/merchant'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/de/en/')],
  'AT': [('lieferando', 'Lieferando', 'lieferando.at', true, 'https://www.lieferando.at/'), ('wolt', 'Wolt', 'wolt.com', true, 'https://wolt.com/merchant')],
  'NL': [('thuisbezorgd', 'Thuisbezorgd', 'thuisbezorgd.nl', true, 'https://www.thuisbezorgd.nl/'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/nl/en/')],
  'FR': [('pagesjaunes', 'PagesJaunes', 'pagesjaunes.fr', false, 'https://www.solocal.com/'), ('deliveroo', 'Deliveroo', 'deliveroo.fr', true, 'https://restaurants.deliveroo.com/fr/'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/fr/en/')],
  'ES': [('glovo', 'Glovo', 'glovoapp.com', true, 'https://glovoapp.com/'), ('justeat', 'Just Eat', 'just-eat.es', true, 'https://www.just-eat.es/'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/es/en/')],
  'IT': [('glovo', 'Glovo', 'glovoapp.com', true, 'https://glovoapp.com/'), ('justeat', 'Just Eat', 'justeat.it', true, 'https://www.justeat.it/'), ('deliveroo', 'Deliveroo', 'deliveroo.it', true, 'https://restaurants.deliveroo.com/it/'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/it/en/')],
  'PT': [('glovo', 'Glovo', 'glovoapp.com', true, 'https://glovoapp.com/'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/pt/en/')],
  'BE': [('deliveroo', 'Deliveroo', 'deliveroo.be', true, 'https://restaurants.deliveroo.com/'), ('takeaway', 'Takeaway.com', 'takeaway.com', true, 'https://www.takeaway.com/'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/be/en/')],
  '_': [('yelp', 'Yelp', 'yelp.com', false, 'https://biz.yelp.com/')],
  'PK': [('daraz', 'Daraz', 'daraz.pk', false, 'https://sellercenter.daraz.com/'), ('foodpanda', 'foodpanda', 'foodpanda.pk', true, 'https://www.foodpanda.com/'), ('olx', 'OLX', 'olx.com.pk', false, 'https://www.olx.com.pk/')],
  'BD': [('daraz', 'Daraz', 'daraz.com.bd', false, 'https://sellercenter.daraz.com/'), ('foodpanda', 'foodpanda', 'foodpanda.com.bd', true, 'https://www.foodpanda.com/'), ('pathao', 'Pathao Food', 'pathao.com', true, 'https://pathao.com/')],
  'NP': [('daraz', 'Daraz', 'daraz.com.np', false, 'https://sellercenter.daraz.com/'), ('foodmandu', 'Foodmandu', 'foodmandu.com', true, 'https://foodmandu.com/')],
  'KE': [('jumia', 'Jumia', 'jumia.co.ke', false, 'https://vendor.jumia.com/'), ('glovo', 'Glovo', 'glovoapp.com', true, 'https://glovoapp.com/'), ('boltfood', 'Bolt Food', 'food.bolt.eu', true, 'https://bolt.eu/en/food/partners/'), ('ubereats', 'Uber Eats', 'ubereats.com', true, 'https://merchants.ubereats.com/ke/en/'), ('yellowke', 'Yellow Pages Kenya', 'yellowpageskenya.com', false, 'https://www.yellowpageskenya.com/')],
  'NG': [('jumia', 'Jumia', 'jumia.com.ng', false, 'https://vendor.jumia.com/'), ('glovo', 'Glovo', 'glovoapp.com', true, 'https://glovoapp.com/'), ('boltfood', 'Bolt Food', 'food.bolt.eu', true, 'https://bolt.eu/en/food/partners/'), ('chowdeck', 'Chowdeck', 'chowdeck.com', true, 'https://chowdeck.com/'), ('vconnect', 'VConnect', 'vconnect.com', false, 'https://www.vconnect.com/')],
  'GH': [('jumia', 'Jumia', 'jumia.com.gh', false, 'https://vendor.jumia.com/'), ('glovo', 'Glovo', 'glovoapp.com', true, 'https://glovoapp.com/'), ('boltfood', 'Bolt Food', 'food.bolt.eu', true, 'https://bolt.eu/en/food/partners/')],
  'UG': [('jumia', 'Jumia', 'jumia.ug', false, 'https://vendor.jumia.com/'), ('glovo', 'Glovo', 'glovoapp.com', true, 'https://glovoapp.com/')],
  'EG': [('jumia', 'Jumia', 'jumia.com.eg', false, 'https://vendor.jumia.com/'), ('talabat', 'talabat', 'talabat.com', true, 'https://www.talabat.com/'), ('elmenus', 'elmenus', 'elmenus.com', true, 'https://www.elmenus.com/')],
  'MA': [('jumia', 'Jumia', 'jumia.ma', false, 'https://vendor.jumia.com/'), ('glovo', 'Glovo', 'glovoapp.com', true, 'https://glovoapp.com/')],
  'PH': [('shopee', 'Shopee', 'shopee.ph', false, 'https://seller.shopee.com/'), ('grabfood', 'GrabFood', 'food.grab.com', true, 'https://www.grab.com/ph/merchant/'), ('foodpanda', 'foodpanda', 'foodpanda.ph', true, 'https://www.foodpanda.com/'), ('lazada', 'Lazada', 'lazada.com.ph', false, 'https://sellercenter.lazada.com.ph/')],
  'ID': [('shopee', 'Shopee', 'shopee.co.id', false, 'https://seller.shopee.com/'), ('grabfood', 'GrabFood', 'food.grab.com', true, 'https://www.grab.com/id/merchant/'), ('tokopedia', 'Tokopedia', 'tokopedia.com', false, 'https://seller.tokopedia.com/'), ('gofood', 'GoFood', 'gojek.com', true, 'https://www.gojek.com/gobiz/')],
  'VN': [('shopee', 'Shopee', 'shopee.vn', false, 'https://seller.shopee.com/'), ('grabfood', 'GrabFood', 'food.grab.com', true, 'https://www.grab.com/vn/merchant/'), ('lazada', 'Lazada', 'lazada.vn', false, 'https://sellercenter.lazada.vn/')],
  'TH': [('shopee', 'Shopee', 'shopee.co.th', false, 'https://seller.shopee.com/'), ('grabfood', 'GrabFood', 'food.grab.com', true, 'https://www.grab.com/th/merchant/'), ('lineman', 'LINE MAN', 'lineman.line.me', true, 'https://lineman.line.me/')],
};

List<(String, String, String, bool, String)> _directoriesFor(String iso) =>
    [..._globalDirs, ...(_countryDirs[iso.toUpperCase()] ?? _countryDirs['_']!)];

/// Business details as a code for the Chrome autofill helper.
String _autofillCode(Map<String, dynamic> u) {
  final data = (u['seoData'] as Map?) ?? const {};
  final address = '${data['address'] ?? u['seoArea'] ?? ''}';
  final pc = RegExp(r'[A-Z]{1,2}\d[A-Z\d]? ?\d[A-Z]{2}', caseSensitive: false)
          .firstMatch(address)
          ?.group(0) ??
      '';
  final parts = address
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty && e.toUpperCase() != 'UK' && e != 'United Kingdom')
      .toList();
  final street = parts.isNotEmpty ? parts.first : '';
  var town = parts.length > 1 ? parts[1].replaceAll(pc, '').trim() : '';
  if (town.isEmpty && parts.length > 2) town = parts[2].replaceAll(pc, '').trim();
  return jsonEncode({
    'name': '${u['seoBusiness'] ?? u['name'] ?? ''}',
    'street': street,
    'town': town,
    'postcode': pc.toUpperCase(),
    'phone': '${u['bizPhone'] ?? data['phone'] ?? u['phone'] ?? ''}',
    'website': '${data['website'] ?? ''}',
    'email': '${u['email'] ?? ''}',
    'category': '${u['businessType'] ?? data['kind'] ?? ''}',
    'about': '${data['about'] ?? ''}',
    'hours': ((data['hours'] as List?) ?? const []).map((e) => '$e').toList(),
  });
}

/// Directories that can copy details straight from Google.
const _importTips = {
  'bing': 'Tip: on Bing Places choose "Import from Google Business Profile" and sign in with Google. Done in 2 minutes.',
  'apple': 'Tip: search for the business on Apple Business Connect and claim it; most details are already there.',
  'facebook': 'Tip: create the Page, then use the autofill helper for the About section.',
};

/// Free business sign-up page for each directory.

const _listingStatus = {
  'listed': ('Listed', Colors.green, Icons.check_circle),
  'fix': ('Needs update', Colors.orange, Icons.error_outline),
  'missing': ('Not listed', Colors.red, Icons.cancel_outlined),
  'unknown': ('Not checked', Colors.grey, Icons.help_outline),
};

class ListingsScreen extends StatelessWidget {
  const ListingsScreen({super.key, this.uid});
  final String? uid;

  @override
  Widget build(BuildContext context) {
    final id = uid ?? _me();
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(id).snapshots(),
      builder: (context, uSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _user(id).collection('listings').snapshots(),
        builder: (context, lSnap) {
          final u = uSnap.data?.data() ?? {};
          final name = '${u['seoBusiness'] ?? u['name'] ?? ''}';
          final area = '${u['seoArea'] ?? ''}';
          final bizPhone = '${u['bizPhone'] ?? (u['seoData'] as Map?)?['phone'] ?? u['phone'] ?? ''}';
          final type = '${u['businessType'] ?? (u['seoData'] as Map?)?['kind'] ?? ''}'.toLowerCase();
          final food = type.contains('restaurant') || type.contains('takeaway') ||
              type.contains('cafe') || type.contains('food');
          final st = {
            for (final d in lSnap.data?.docs ?? const []) d.id: d.data()
          };
          final iso = '${u['seoCountry'] ?? 'GB'}'.toUpperCase();
          final dirs = _directoriesFor(iso).where((d) => !d.$4 || food).toList();
          String status(String did) {
            if (did == 'google' && (u['seoData'] as Map?)?['placeId'] != null &&
                st['google'] == null) {
              return 'listed'; // found automatically by the Local SEO check
            }
            return '${st[did]?['status'] ?? 'unknown'}';
          }

          final listed = dirs.where((d) => status(d.$1) == 'listed').length;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Business listings', style: t.headlineSmall),
              Text('Sites used in your country ($iso). Change the country in Local SEO.', style: t.bodySmall),
              Text(
                  'Your name, address and phone should be the same on every site. '
                  'Matching listings help you rank higher on Google Maps and in AI answers.'),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Use exactly these details everywhere',
                          style: t.titleSmall),
                      const SizedBox(height: 6),
                      SelectableText(
                          '$name\n${(u['seoData'] as Map?)?['address'] ?? area}\n$bizPhone'),
                      const SizedBox(height: 6),
                      Wrap(spacing: 8, runSpacing: 4, children: [
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(
                                text: '$name\n${(u['seoData'] as Map?)?['address'] ?? area}\n$bizPhone'));
                            _toast(context, 'Copied. Paste it on each sign-up page.');
                          },
                          icon: const Icon(Icons.copy, size: 18),
                          label: const Text('Copy details'),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            final c = TextEditingController(text: bizPhone);
                            final v = await showDialog<String>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Business phone for listings'),
                                content: TextField(
                                  controller: c,
                                  keyboardType: TextInputType.phone,
                                  decoration: const InputDecoration(
                                      helperText: 'The number customers call. Used on every listing check.'),
                                ),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                                  FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
                                ],
                              ),
                            );
                            if (v == null || v.isEmpty) return;
                            try {
                              await _user(id).update({'bizPhone': v.length > 30 ? v.substring(0, 30) : v});
                              await logActivity(id, 'Business phone for listings set to $v.');
                              if (context.mounted) _toast(context, 'Saved. Run the listings check again to compare.');
                            } catch (e) {
                              if (context.mounted) _toast(context, _err(e));
                            }
                          },
                          icon: const Icon(Icons.phone_outlined, size: 18),
                          label: const Text('Change phone'),
                        ),
                        if (_isStaffSide)
                          TextButton.icon(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: _autofillCode(u)));
                              _toast(context, 'Code copied. Paste it into the Chrome autofill helper.');
                            },
                            icon: const Icon(Icons.auto_fix_high, size: 18),
                            label: const Text('Copy for autofill helper'),
                          ),
                        if (_isStaffSide)
                          TextButton.icon(
                            onPressed: () => launchUrl(
                                Uri.parse('https://orbhiker-cell.github.io/meghna-app/meghna-autofill.zip'),
                                mode: LaunchMode.externalApplication),
                            icon: const Icon(Icons.extension_outlined, size: 18),
                            label: const Text('Get Chrome helper'),
                          ),
                      ]),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _ListingsScanButton(uid: id, scan: u['listingsScan'] as Map?),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                  value: dirs.isEmpty ? 0 : listed / dirs.length, minHeight: 8),
              const SizedBox(height: 6),
              Text('$listed of ${dirs.length} listed', style: t.bodySmall),
              const SizedBox(height: 12),
              for (final d in dirs)
                Card(
                  child: ListTile(
                    leading: Icon(_listingStatus[status(d.$1)]!.$3,
                        color: _listingStatus[status(d.$1)]!.$2),
                    title: Text(d.$2),
                    subtitle: Text(_listingStatus[status(d.$1)]!.$1 +
                        ((st[d.$1]?['at'] is Timestamp)
                            ? ' · ${_when(st[d.$1]!['at'])}'
                            : '') +
                        ('${st[d.$1]?['issue'] ?? ''}'.isNotEmpty ? '\n${st[d.$1]!['issue']}' : '') +
                        (status(d.$1) != 'listed' && _importTips[d.$1] != null
                            ? '\n${_importTips[d.$1]}'
                            : '')),
                    trailing: Wrap(spacing: 0, children: [
                      if ('${st[d.$1]?['url'] ?? ''}'.startsWith('https://'))
                        IconButton(
                          tooltip: 'Open listing',
                          icon: const Icon(Icons.open_in_new),
                          onPressed: () => launchUrl(Uri.parse('${st[d.$1]!['url']}'),
                              mode: LaunchMode.externalApplication),
                        ),
                      if (status(d.$1) != 'listed' && d.$5.isNotEmpty)
                        IconButton(
                          tooltip: 'Register',
                          icon: const Icon(Icons.add_business_outlined),
                          onPressed: () => launchUrl(Uri.parse(d.$5),
                              mode: LaunchMode.externalApplication),
                        ),
                      IconButton(
                        tooltip: 'Check',
                        icon: const Icon(Icons.search),
                        onPressed: () => launchUrl(
                            Uri.parse('https://www.google.com/search?q=${Uri.encodeComponent('"$name" $area site:${d.$3.split('/').first}')}'),
                            mode: LaunchMode.externalApplication),
                      ),
                      if (_isStaffSide)
                        PopupMenuButton<String>(
                          tooltip: 'Set status',
                          onSelected: (v) => _user(id).collection('listings').doc(d.$1).set({
                            'status': v,
                            'by': _myEmail(),
                            'at': FieldValue.serverTimestamp(),
                          }),
                          itemBuilder: (_) => [
                            for (final e in _listingStatus.entries)
                              PopupMenuItem(value: e.key, child: Text(e.value.$1)),
                          ],
                        ),
                    ]),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}


/// Runs the automatic listings check (finds each listing online and
/// compares its name, address and phone with Google).
class _ListingsScanButton extends StatefulWidget {
  const _ListingsScanButton({required this.uid, this.scan});
  final String uid;
  final Map? scan;
  @override
  State<_ListingsScanButton> createState() => _ListingsScanButtonState();
}

class _ListingsScanButtonState extends State<_ListingsScanButton> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) {
    final s = widget.scan;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Automatic check', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(s == null
              ? 'We search each site for your business and compare its name, address and phone with Google. Runs every month.'
              : 'Last check: ${s['ok'] ?? 0} correct · ${s['fix'] ?? 0} need fixing · ${s['missing'] ?? 0} not found'
                  '${s['at'] is Timestamp ? ' · ${_when(s['at'])}' : ''}'),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    try {
                      final r = await _callApi('listingsScan', {'uid': widget.uid});
                      if (context.mounted) _toast(context, 'Done: ${r['ok']} correct, ${r['fix']} to fix, ${r['missing']} not found.');
                    } catch (e) {
                      if (context.mounted) _toast(context, '$e'.replaceFirst('Exception: ', ''));
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            icon: _busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.manage_search),
            label: Text(_busy ? 'Checking every site (about a minute)…' : 'Check all listings now'),
          ),
        ]),
      ),
    );
  }
}

/// Quick quality check for a post before it is approved: hook, call to action,
/// local search words, photo, length and hashtags. Shows a score out of 100.
class _PostCheck extends StatelessWidget {
  const _PostCheck({required this.uid, required this.caption, required this.hasPhoto, required this.channels});
  final String uid;
  final String caption;
  final bool hasPhoto;
  final Set<String> channels;

  static final _cta = RegExp(
      r'\b(order|book|call|visit|reserve|tap|link in bio|click|save|share|comment|dm|message|try|join|get yours|grab|come)\b',
      caseSensitive: false);

  @override
  Widget build(BuildContext context) {
    final text = caption.trim();
    if (text.isEmpty) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(uid).snapshots(),
      builder: (context, snap) {
        final u = snap.data?.data() ?? const {};
        final area = '${u['seoArea'] ?? ''}'.trim();
        final type = '${u['businessType'] ?? ''}'.trim();
        final lower = text.toLowerCase();
        final firstLine = text.split('\n').first.trim();
        final tags = RegExp(r'#\w+').allMatches(text).length;
        final social = channels.any((c) => const {'instagram', 'facebook', 'tiktok'}.contains(c));
        final words = [
          ...area.toLowerCase().split(RegExp(r'[,\s]+')).where((w) => w.length > 3),
          ...type.toLowerCase().split(RegExp(r'[,\s]+')).where((w) => w.length > 3),
        ];
        // (passed?, label, tip if not passed)
        final checks = <(bool, String, String)>[
          (firstLine.length >= 10 && firstLine.length <= 90, 'Strong first line',
              'Start with a short hook (10–90 characters) — only the first line shows before "more".'),
          (_cta.hasMatch(text), 'Clear call to action',
              'Tell people what to do: order, book, call, visit, save or share.'),
          (words.isEmpty || words.any(lower.contains), 'Local search words',
              'Mention the area or what you sell (e.g. "${area.isEmpty ? 'your town' : area}") so people searching find it.'),
          (hasPhoto, 'Photo or video added', 'Posts with a real photo get far more views. Add one.'),
          (text.length >= 40 && text.length <= 1500, 'Good length',
              text.length < 40 ? 'A bit short — add one detail people care about.' : 'Keep it under 1,500 characters (Google cuts longer posts).'),
          if (social) (tags >= 1 && tags <= 6, 'Hashtags (1–6)',
              tags == 0 ? 'Add 3–5 hashtags people search, e.g. #${(area.isEmpty ? 'local' : area.split(RegExp(r'[,\s]')).first).toLowerCase()}food.' : 'Too many hashtags look like spam. Keep 3–5.'),
        ];
        final passed = checks.where((c) => c.$1).length;
        final score = (passed * 100 / checks.length).round();
        final colour = score >= 80 ? Colors.green : (score >= 50 ? Colors.orange : Colors.red);
        return Card(
          margin: const EdgeInsets.only(top: 4),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.fact_check_outlined, color: colour),
                const SizedBox(width: 8),
                Expanded(child: Text('Post check: $score/100', style: Theme.of(context).textTheme.titleSmall)),
                Text(score >= 80 ? 'Ready' : (score >= 50 ? 'Could be better' : 'Needs work'),
                    style: TextStyle(color: colour, fontWeight: FontWeight.w600)),
              ]),
              const SizedBox(height: 4),
              for (final c in checks)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(c.$1 ? Icons.check_circle : Icons.info_outline, size: 18, color: c.$1 ? Colors.green : Colors.orange),
                    const SizedBox(width: 6),
                    Expanded(child: Text(c.$1 ? c.$2 : c.$3, style: Theme.of(context).textTheme.bodySmall)),
                  ]),
                ),
              if (channels.contains('instagram') || channels.contains('tiktok'))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Size tip: 4:5 for the feed, 9:16 for Reels, Stories and TikTok.',
                      style: Theme.of(context).textTheme.bodySmall),
                ),
            ]),
          ),
        );
      },
    );
  }
}
