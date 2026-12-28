part of 'growth_screens.dart';

// ===========================================================================
// Marketing tools: reviews, customer list and offers, referrals, seasonal
// campaigns, map grid, AI search check, competitor watch, monthly results.
// ===========================================================================

/// Join page link for a client's customer list.
String joinLink(String uid, {String ref = ''}) =>
    'https://orbhiker-cell.github.io/meghna-app/join.html?c=$uid${ref.isEmpty ? '' : '&ref=$ref'}';

/// Phone to WhatsApp format: +CC kept, local 0... numbers get the
/// client's country code (07... in the UK -> 447...).
String _dial = '44';
String _waPhone(String p) {
  final plus = p.trim().startsWith('+');
  final d = p.replaceAll(RegExp(r'[^0-9]'), '');
  if (plus) return d;
  if (d.startsWith('00')) return d.substring(2);
  if (d.startsWith('0')) return '$_dial${d.substring(1)}';
  if (d.length <= 10) return '$_dial$d';
  return d;
}

/// Remembers the client's country code for WhatsApp links.
void _useCountry(Map<String, dynamic> u) {
  _dial = countryByIso('${u['seoCountry'] ?? 'GB'}').dial;
}

Future<void> _openUrl(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) _toast(context, 'Could not open $url');
}

Future<void> _sendWhatsApp(BuildContext context, String phone, String text) =>
    _openUrl(context,
        'https://wa.me/${_waPhone(phone)}?text=${Uri.encodeComponent(text)}');

Future<void> _sendSms(BuildContext context, String phone, String text) =>
    _openUrl(context, 'sms:${phone.replaceAll(' ', '')}?body=${Uri.encodeComponent(text)}');

/// Calls one of our server functions with the signed-in user's token.
Future<Map<String, dynamic>> _callApi(String fn, Map<String, dynamic> body) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw Exception('Please sign in again.');
  if (user.isAnonymous) throw Exception(_demoMsg);
  // App Check token: proves the call comes from this real app (checked on the server).
  String? ac;
  try {
    ac = await FirebaseAppCheck.instance.getToken();
  } catch (_) {}
  final res = await http.post(Uri.parse('$_api/$fn'),
      headers: {
        'Authorization': 'Bearer ${await user.getIdToken()}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({...body, if (ac != null) '_ac': ac}));
  final j = jsonDecode(res.body);
  if (res.statusCode != 200) {
    throw Exception(j is Map && j['error'] != null ? j['error'] : 'Something went wrong.');
  }
  return (j as Map).cast<String, dynamic>();
}

const _demoMsg = 'This is the demo, so nothing is saved or sent. Tap "Sign up free" at the top to use it for real.';

String _err(Object e) {
  if (FirebaseAuth.instance.currentUser?.isAnonymous == true) return _demoMsg;
  return '$e'.replaceFirst('Exception: ', '');
}

String _reviewLinkOf(Map<String, dynamic> u) {
  final d = (u['seoData'] as Map?) ?? const {};
  if (d['reviewLink'] != null) return '${d['reviewLink']}';
  if (d['placeId'] != null) {
    return 'https://search.google.com/local/writereview?placeid=${d['placeId']}';
  }
  return '';
}

class _Stars extends StatelessWidget {
  const _Stars(this.n);
  final num n;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          Icon(i <= n ? Icons.star : Icons.star_border, size: 16, color: Colors.amber),
      ]);
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children, {this.icon});
  final String title;
  final IconData? icon;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              if (icon != null) ...[
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
              ],
              Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
            ]),
            const SizedBox(height: 10),
            ...children,
          ]),
        ),
      );
}

/// Shows an AI draft with copy buttons.
Future<void> _showDraft(BuildContext context, String title, String text,
    {List<Widget> extra = const []}) {
  final c = TextEditingController(text: text);
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: c, maxLines: 8, minLines: 4,
              decoration: const InputDecoration(border: OutlineInputBorder())),
          ...extra,
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        FilledButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: c.text));
            _toast(ctx, 'Copied');
          },
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Copy'),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// 1 + 2. Reviews: ask for reviews, see latest reviews, AI replies.
class ReviewsScreen extends StatelessWidget {
  const ReviewsScreen({super.key, this.uid});
  final String? uid;

  @override
  Widget build(BuildContext context) {
    final id = uid ?? _me();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(id).snapshots(),
      builder: (context, snap) {
        final u = snap.data?.data() ?? {};
        final d = (u['seoData'] as Map?) ?? const {};
        final link = _reviewLinkOf(u);
        final reviews = ((d['latestReviews'] as List?) ?? const [])
            .map((e) => (e as Map).cast<String, dynamic>())
            .toList();
        final biz = '${u['seoBusiness'] ?? u['name'] ?? 'us'}';
        _useCountry(u);
        return ListView(padding: const EdgeInsets.all(16), children: [
          _Metrics([
            ('Rating', '${d['rating'] ?? '-'}', ''),
            ('Reviews', '${d['reviews'] ?? '-'}', ''),
            ('Low ratings (latest 5)', '${reviews.where((r) => (r['rating'] ?? 5) <= 2).length}', ''),
          ]),
          const SizedBox(height: 12),
          _Section('Ask for a review', icon: Icons.rate_review_outlined, [
            if (link.isEmpty)
              const Text('Run the Local SEO check first so we can find your Google review link.')
            else ...[
              const Text('Send your customer a one-tap link to leave a Google review. '
                  'Send it on the day of the visit for the best results.'),
              const SizedBox(height: 8),
              SelectableText(link, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: () => _askDialog(context, id, biz, link),
                  icon: const Icon(Icons.send),
                  label: const Text('Send a review request'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: link));
                    _toast(context, 'Review link copied');
                  },
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copy link'),
                ),
                OutlinedButton.icon(
                  onPressed: () => openPage(context, 'Review QR Card', ReviewCardScreen(uid: uid)),
                  icon: const Icon(Icons.qr_code_2, size: 18),
                  label: const Text('QR card'),
                ),
              ]),
            ],
          ]),
          _Section('Latest Google reviews', icon: Icons.reviews_outlined, [
            if (reviews.isEmpty)
              const Text('Reviews show here after the next Local SEO check (every Monday).')
            else
              for (final r in reviews)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: (r['rating'] ?? 5) <= 2
                        ? Colors.red.withOpacity(0.08)
                        : Theme.of(context).colorScheme.surfaceContainerHighest,
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('${r['author']}', style: const TextStyle(fontWeight: FontWeight.w600))),
                      _Stars((r['rating'] ?? 0) as num),
                    ]),
                    if ('${r['when']}'.isNotEmpty)
                      Text('${r['when']}', style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 6),
                    Text('${r['text']}'.isEmpty ? '(No written review)' : '${r['text']}'),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _aiReply(context, id, r),
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        label: const Text('AI reply'),
                      ),
                    ),
                  ]),
                ),
            const Text('Google shows us the 5 most recent reviews. Any new 1 or 2 star review '
                'is flagged in your alerts straight away.'),
          ]),
        ]);
      },
    );
  }

  static Future<void> _aiReply(BuildContext context, String uid, Map<String, dynamic> r) async {
    _toast(context, 'Writing a reply...');
    try {
      final j = await _callApi('aiWrite', {
        'uid': uid,
        'mode': 'reviewReply',
        'rating': r['rating'],
        'author': r['author'],
        'text': r['text'],
      });
      if (!context.mounted) return;
      await _showDraft(context, 'Reply to ${r['author']}', '${j['text']}', extra: [
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _openUrl(context, 'https://business.google.com/reviews'),
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('Open Google reviews to paste it'),
          ),
        ),
      ]);
    } catch (e) {
      if (context.mounted) _toast(context, _err(e));
    }
  }

  static Future<void> _askDialog(BuildContext context, String uid, String biz, String link) async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final msg = TextEditingController(
        text: 'Hi {name}, thank you for choosing $biz today. If you have a minute, '
            'a quick Google review would really help us: {link}');
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Send a review request'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Customer name')),
                TextField(controller: phone, keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Mobile number')),
                const SizedBox(height: 8),
                TextField(controller: msg, maxLines: 5,
                    decoration: const InputDecoration(labelText: 'Message', border: OutlineInputBorder())),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      try {
                        final j = await _callApi('aiWrite', {'uid': uid, 'mode': 'reviewAsk'});
                        setS(() => msg.text = '${j['text']}');
                      } catch (e) {
                        if (ctx.mounted) _toast(ctx, _err(e));
                      }
                    },
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: const Text('Write it with AI'),
                  ),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            OutlinedButton.icon(
              onPressed: () {
                if (phone.text.trim().isEmpty) return _toast(ctx, 'Add a mobile number.');
                final text = msg.text.replaceAll('{name}', name.text.trim().split(' ').first).replaceAll('{link}', link);
                _sendSms(ctx, phone.text.trim(), text);
                logActivity(uid, 'Review request sent by text to ${name.text.trim()}.');
              },
              icon: const Icon(Icons.sms_outlined, size: 18),
              label: const Text('Text'),
            ),
            FilledButton.icon(
              onPressed: () {
                if (phone.text.trim().isEmpty) return _toast(ctx, 'Add a mobile number.');
                final text = msg.text.replaceAll('{name}', name.text.trim().split(' ').first).replaceAll('{link}', link);
                _sendWhatsApp(ctx, phone.text.trim(), text);
                logActivity(uid, 'Review request sent on WhatsApp to ${name.text.trim()}.');
              },
              icon: const Icon(Icons.chat, size: 18),
              label: const Text('WhatsApp'),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3 + 4. Customer list, offers and referrals.
class CustomerListScreen extends StatefulWidget {
  const CustomerListScreen({super.key, this.uid});
  final String? uid;
  @override
  State<CustomerListScreen> createState() => _CustomerListScreenState();
}

class _CustomerListScreenState extends State<CustomerListScreen> {
  final _offer = TextEditingController();
  String _search = '';

  String get _id => widget.uid ?? _me();

  Future<void> _writeOffer() async {
    final idea = await _ask(context, 'What is the offer?', 'e.g. 20% off food every Tuesday in January');
    if (idea == null || idea.trim().length < 3) return;
    try {
      final j = await _callApi('aiWrite', {'uid': _id, 'mode': 'offer', 'idea': idea});
      setState(() => _offer.text = '${j['text']}');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    }
  }

  Future<void> _addCustomer() async {
    final name = TextEditingController(), phone = TextEditingController(), email = TextEditingController();
    var consent = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add a customer'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
            TextField(controller: phone, keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Mobile')),
            TextField(controller: email, keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email (optional)')),
            CheckboxListTile(
              value: consent,
              onChanged: (v) => setS(() => consent = v ?? false),
              contentPadding: EdgeInsets.zero,
              title: const Text('The customer agreed to get offers by WhatsApp, text or email'),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (!consent) return _toast(context, 'Only add customers who agreed to get offers.');
    if (name.text.trim().isEmpty || (phone.text.trim().isEmpty && email.text.trim().isEmpty)) {
      return _toast(context, 'Add a name and a mobile or email.');
    }
    final code = (DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase()).substring(2, 8);
    try {
      await _user(_id).collection('customers').add({
        'name': name.text.trim(),
        'phone': phone.text.trim(),
        'email': email.text.trim().toLowerCase(),
        'key': phone.text.trim().isNotEmpty ? phone.text.trim() : email.text.trim().toLowerCase(),
        'code': code,
        'referredBy': '',
        'referrals': 0,
        'consent': true,
        'source': 'added by ${_myEmail()}',
        'at': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    _user(_id).get().then((s) => _useCountry(s.data() ?? {}));
  }

  @override
  Widget build(BuildContext context) {
    final link = joinLink(_id);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(_id).collection('customers').orderBy('at', descending: true).limit(500).snapshots(),
      builder: (context, snap) {
        final all = snap.data?.docs ?? const [];
        final active = all.where((d) => d.data()['optedOut'] != true).toList();
        final now = DateTime.now();
        final thisMonth = active.where((d) {
          final at = d.data()['at'];
          return at is Timestamp && at.toDate().year == now.year && at.toDate().month == now.month;
        }).length;
        final referred = active.where((d) => '${d.data()['referredBy'] ?? ''}'.isNotEmpty).length;
        final shown = active
            .where((d) => _search.isEmpty ||
                '${d.data()['name']} ${d.data()['phone']}'.toLowerCase().contains(_search))
            .toList();
        final top = [...active]
          ..sort((a, b) => ((b.data()['referrals'] ?? 0) as num).compareTo((a.data()['referrals'] ?? 0) as num));
        return ListView(padding: const EdgeInsets.all(16), children: [
          _Metrics([
            ('Customers on list', '${active.length}', ''),
            ('Joined this month', '$thisMonth', ''),
            ('Came from a friend', '$referred', ''),
          ]),
          const SizedBox(height: 12),
          _Section('Grow your list', icon: Icons.group_add_outlined, [
            const Text('Customers scan this QR code or open the link to join your offers list. '
                'Each one gets a personal code to share with friends.'),
            const SizedBox(height: 10),
            Center(
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(8),
                child: QrImageView(data: link, size: 160),
              ),
            ),
            const SizedBox(height: 8),
            SelectableText(link, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
            Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: link));
                  _toast(context, 'Join link copied');
                },
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copy link'),
              ),
              TextButton.icon(
                onPressed: _addCustomer,
                icon: const Icon(Icons.person_add_alt, size: 18),
                label: const Text('Add by hand'),
              ),
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: customersCsv(all.map((d) => d.data()).toList())));
                  _toast(context, 'Customer list copied as CSV. Paste it into Excel or Google Sheets.');
                },
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Export (CSV)'),
              ),
            ]),
            const Text('Loyalty: tap ⋮ next to a customer and "Add a visit stamp". Every '
                '$loyaltyTarget stamps earns a reward.', textAlign: TextAlign.center),
          ]),
          _Section('Send an offer', icon: Icons.local_offer_outlined, [
            TextField(
              controller: _offer,
              maxLines: 4,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Hi {name}, this Tuesday get 20% off... Reply STOP to opt out.',
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _writeOffer,
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: const Text('Write it with AI'),
              ),
            ),
            const Text('Then tap WhatsApp or Text next to each customer below. '
                '{name} is filled in for you. Always keep "Reply STOP to opt out".'),
          ]),
          if (top.isNotEmpty && ((top.first.data()['referrals'] ?? 0) as num) > 0)
            _Section('Top referrers', icon: Icons.emoji_events_outlined, [
              for (final d in top.take(5).where((d) => ((d.data()['referrals'] ?? 0) as num) > 0))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.star, color: Colors.amber),
                  title: Text('${d.data()['name']}'),
                  trailing: Text('${d.data()['referrals']} friends'),
                ),
              const Text('Give both the customer and their friend a reward, for example a free dessert or 10% off.'),
            ]),
          _Section('Customers (${active.length})', icon: Icons.people_outline, [
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search'),
              onChanged: (v) => setState(() => _search = v.toLowerCase()),
            ),
            if (snap.connectionState == ConnectionState.waiting)
              const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
            else if (shown.isEmpty)
              const Padding(padding: EdgeInsets.all(12), child: Text('No customers yet. Share the join link to start.'))
            else
              for (final d in shown)
                _CustomerTile(uid: _id, doc: d, offer: _offer.text),
          ]),
        ]);
      },
    );
  }
}

/// Visits needed for a loyalty reward.
const loyaltyTarget = 10;

/// Customer list as CSV text (for export or a data request).
String customersCsv(List<Map<String, dynamic>> rows) {
  String q(Object? v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
  final b = StringBuffer('Name,Phone,Email,Birthday,Code,Referred by,Friends referred,Stamps,Opted out,Joined\n');
  for (final c in rows) {
    final at = c['at'] is Timestamp ? (c['at'] as Timestamp).toDate().toIso8601String().substring(0, 10) : '';
    b.writeln([c['name'], c['phone'], c['email'], c['birthday'], c['code'], c['referredBy'], c['referrals'] ?? 0,
      c['stamps'] ?? 0, c['optedOut'] == true ? 'yes' : 'no', at].map(q).join(','));
  }
  return b.toString();
}

class _CustomerTile extends StatelessWidget {
  const _CustomerTile({required this.uid, required this.doc, required this.offer});
  final String uid;
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final String offer;

  @override
  Widget build(BuildContext context) {
    final c = doc.data();
    final phone = '${c['phone'] ?? ''}';
    final first = '${c['name'] ?? ''}'.split(' ').first;
    final text = offer.replaceAll('{name}', first);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('${c['name']}'),
      subtitle: Text([
        if (phone.isNotEmpty) phone,
        if ('${c['email'] ?? ''}'.isNotEmpty) '${c['email']}',
        'Code ${c['code']}',
        if (((c['referrals'] ?? 0) as num) > 0) '${c['referrals']} friends',
        if ('${c['birthday'] ?? ''}'.isNotEmpty) 'Birthday ${c['birthday']}',
        if (((c['stamps'] ?? 0) as num) > 0)
          '☕ ${((c['stamps'] ?? 0) as num).toInt() % loyaltyTarget}/$loyaltyTarget stamps'
          '${((c['stamps'] ?? 0) as num).toInt() ~/ loyaltyTarget > 0 ? ' · ${((c['stamps'] ?? 0) as num).toInt() ~/ loyaltyTarget} rewards' : ''}',
      ].join(' · ')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (phone.isNotEmpty) ...[
          IconButton(
            tooltip: 'WhatsApp',
            icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
            onPressed: offer.trim().isEmpty
                ? () => _toast(context, 'Write the offer first.')
                : () => _sendWhatsApp(context, phone, text),
          ),
          IconButton(
            tooltip: 'Text',
            icon: const Icon(Icons.sms_outlined),
            onPressed: offer.trim().isEmpty
                ? () => _toast(context, 'Write the offer first.')
                : () => _sendSms(context, phone, text),
          ),
        ],
        PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'stamp') {
              final n = ((c['stamps'] ?? 0) as num).toInt() + 1;
              await doc.reference.update({'stamps': n});
              if (context.mounted) {
                _toast(context, n % loyaltyTarget == 0
                    ? '🎉 ${c['name']} earned a reward! Give them their treat.'
                    : 'Stamp added: ${n % loyaltyTarget}/$loyaltyTarget');
              }
            } else if (v == 'share') {
              final l = joinLink(uid, ref: '${c['code']}');
              Clipboard.setData(ClipboardData(text: l));
              _toast(context, 'Friend link copied. Send it to ${c['name']}.');
            } else if (v == 'stop') {
              await doc.reference.update({'optedOut': true});
              await logActivity(uid, '${c['name']} opted out of offers.');
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'stamp', child: Text('Add a visit stamp')),
            PopupMenuItem(value: 'share', child: Text('Copy their friend link')),
            PopupMenuItem(value: 'stop', child: Text('Opted out (STOP)')),
          ],
        ),
      ]),
    );
  }
}

Future<String?> _ask(BuildContext context, String title, String hint) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, maxLines: 3,
          decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('OK')),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// 5. Seasonal campaign calendar.
class _Moment {
  const _Moment(this.date, this.name, this.idea,
      {this.food = false, this.approx = false, this.only = const []});
  final String date;
  final String name;
  final String idea;
  final bool food;
  final bool approx;
  /// Countries this day is for. Empty = everywhere.
  final List<String> only;
}

const _moments = <_Moment>[
  // Dates for 2027. Moon-based festivals can move by a day.
  _Moment('2026-12-25', 'Christmas Day', 'Christmas opening hours, festive menu or gift ideas, and a warm thank-you to customers'),
  _Moment('2026-12-26', 'Boxing Day', 'Boxing Day offer or opening hours', only: ['GB', 'IE', 'AU', 'NZ', 'CA', 'ZA']),
  _Moment('2026-12-31', 'New Year\'s Eve', 'New Year\'s Eve plans, bookings and thank you for the year'),
  _Moment('2027-01-05', 'New Year, new you', 'A fresh start offer for January'),
  _Moment('2027-01-15', 'Pongal and Makar Sankranti', 'Happy Pongal greetings and festive special', only: ['IN', 'LK', 'MY', 'SG']),
  _Moment('2027-01-25', 'Burns Night', 'Burns Night special', food: true, only: ['GB']),
  _Moment('2027-01-26', 'Australia Day', 'Australia Day post', only: ['AU']),
  _Moment('2027-01-26', 'Republic Day (India)', 'Republic Day greetings', only: ['IN']),
  _Moment('2027-02-06', 'Chinese New Year', 'Celebrate Chinese New Year with customers'),
  _Moment('2027-02-08', 'Ramadan begins', 'Ramadan Kareem greetings and opening hours for iftar', approx: true),
  _Moment('2027-02-09', 'Pancake Day', 'Pancake Day treat', food: true, only: ['GB', 'IE', 'AU', 'NZ', 'CA']),
  _Moment('2027-02-14', 'Valentine\'s Day', 'Valentine\'s Day offer for couples, book early'),
  _Moment('2027-03-07', 'Mother\'s Day (UK)', 'Treat Mum: Mother\'s Day offer or gift', only: ['GB', 'IE']),
  _Moment('2027-03-10', 'Eid al-Fitr', 'Eid Mubarak greetings and Eid offer', approx: true),
  _Moment('2027-03-17', 'St Patrick\'s Day', 'St Patrick\'s Day fun post', only: ['GB', 'IE', 'US', 'CA', 'AU']),
  _Moment('2027-03-22', 'Holi', 'Happy Holi, festival of colours', approx: true),
  _Moment('2027-03-28', 'Easter Sunday', 'Easter opening hours and Easter offer'),
  _Moment('2027-04-14', 'Tamil New Year and Vaisakhi', 'New Year greetings and festive special', only: ['IN', 'LK', 'GB', 'MY', 'SG', 'CA']),
  _Moment('2027-05-03', 'Early May bank holiday', 'Bank holiday weekend opening hours and offer', only: ['GB']),
  _Moment('2027-05-09', 'Mother\'s Day', 'Treat Mum: Mother\'s Day offer or gift', only: ['US', 'CA', 'AU', 'NZ', 'IN', 'DE', 'IT', 'JP', 'SG', 'MY', 'ZA']),
  _Moment('2027-05-17', 'Eid al-Adha', 'Eid al-Adha greetings', approx: true),
  _Moment('2027-05-31', 'Spring bank holiday', 'Bank holiday opening hours and offer', only: ['GB']),
  _Moment('2027-05-31', 'Memorial Day', 'Memorial Day weekend hours and offer', only: ['US']),
  _Moment('2027-06-20', 'Father\'s Day', 'Treat Dad: Father\'s Day offer'),
  _Moment('2027-07-01', 'Canada Day', 'Canada Day post', only: ['CA']),
  _Moment('2027-07-04', 'Independence Day (US)', '4th of July post and hours', only: ['US']),
  _Moment('2027-07-23', 'School summer holidays', 'Summer holiday offer for families', only: ['GB']),
  _Moment('2027-08-15', 'Independence Day (India)', 'Independence Day greetings', only: ['IN']),
  _Moment('2027-08-30', 'Summer bank holiday', 'Last summer bank holiday offer', only: ['GB']),
  _Moment('2027-09-06', 'Labor Day', 'Labor Day weekend offer', only: ['US', 'CA']),
  _Moment('2027-09-06', 'Back to school', 'Back to school or back to work offer'),
  _Moment('2027-10-29', 'Diwali', 'Happy Diwali greetings and festive special', approx: true),
  _Moment('2027-10-31', 'Halloween', 'Halloween fun post or spooky special'),
  _Moment('2027-11-05', 'Bonfire Night', 'Bonfire Night post', only: ['GB']),
  _Moment('2027-11-25', 'Thanksgiving', 'Thanksgiving greetings and hours', only: ['US']),
  _Moment('2027-11-26', 'Black Friday', 'Black Friday offer, limited time'),
  _Moment('2027-12-25', 'Christmas Day', 'Christmas opening hours and festive menu or gift ideas'),
];

class SeasonalCampaignsScreen extends StatefulWidget {
  const SeasonalCampaignsScreen({super.key, this.uid});
  final String? uid;
  @override
  State<SeasonalCampaignsScreen> createState() => _SeasonalCampaignsScreenState();
}

class _SeasonalCampaignsScreenState extends State<SeasonalCampaignsScreen> {
  final Set<String> _busy = {};
  String get _id => widget.uid ?? _me();

  Future<void> _make(_Moment m) async {
    setState(() => _busy.add(m.date + m.name));
    try {
      final d = DateTime.parse(m.date).subtract(const Duration(days: 5));
      final today = DateTime.now();
      final when = d.isBefore(today) ? today : d;
      final j = await _callApi('aiCaption', {'uid': _id, 'topic': m.idea, 'tone': 'friendly'});
      await _user(_id).collection('posts').add({
        'topic': '${m.name}: ${m.idea}',
        'caption': '${j['caption']}',
        'date': when.toIso8601String().substring(0, 10),
        'status': _isStaffSide ? 'review' : 'draft',
        'createdBy': _myEmail(),
        'createdAt': FieldValue.serverTimestamp(),
      });
      await logActivity(_id, 'Seasonal post made for ${m.name}.');
      if (mounted) _toast(context, '${m.name} post added to the Content Calendar.');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy.remove(m.date + m.name));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(_id).snapshots(),
      builder: (context, snap) {
        final u = snap.data?.data() ?? {};
        final type = '${u['businessType'] ?? (u['seoData'] as Map?)?['kind'] ?? ''}'.toLowerCase();
        final food = ['restaurant', 'takeaway', 'cafe', 'food', 'bakery', 'bar', 'pub']
            .any(type.contains);
        final today = DateTime.now().toIso8601String().substring(0, 10);
        final cc = '${u['seoCountry'] ?? 'GB'}';
        final list = _moments
            .where((m) => m.date.compareTo(today) >= 0 && (!m.food || food) &&
                (m.only.isEmpty || m.only.contains(cc)))
            .toList();
        return ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Big days coming up. Tap "Make post" and AI writes it and puts it in your '
              'Content Calendar 5 days before, ready to check and approve.'),
          const SizedBox(height: 12),
          for (final m in list)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  child: Text(m.date.substring(8), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                title: Text(m.name),
                subtitle: Text('${_monthName(m.date)}${m.approx ? ' (date may move by a day)' : ''}\n${m.idea}'),
                isThreeLine: true,
                trailing: _busy.contains(m.date + m.name)
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                    : TextButton(onPressed: () => _make(m), child: const Text('Make post')),
              ),
            ),
        ]);
      },
    );
  }
}

String _monthName(String iso) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final d = DateTime.parse(iso);
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

// ---------------------------------------------------------------------------
// 6. Map rank grid.
class MapGridScreen extends StatefulWidget {
  const MapGridScreen({super.key, this.uid});
  final String? uid;
  @override
  State<MapGridScreen> createState() => _MapGridScreenState();
}

class _MapGridScreenState extends State<MapGridScreen> {
  bool _running = false;
  String get _id => widget.uid ?? _me();

  Future<void> _run() async {
    setState(() => _running = true);
    try {
      await _callApi('localSeo', {'uid': _id});
      if (mounted) _toast(context, 'New map check done.');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(_id).snapshots(),
      builder: (context, snap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _user(_id).collection('seoHistory').orderBy('at').limitToLast(8).snapshots(),
        builder: (context, hSnap) {
          final u = snap.data?.data() ?? {};
          final d = (u['seoData'] as Map?)?.cast<String, dynamic>();
          final hist = (hSnap.data?.docs ?? const []).map((x) => (x.id, x.data())).toList();
          return ListView(padding: const EdgeInsets.all(16), children: [
            const Text('We search Google Maps from 25 spots about 1 mile around the business, '
                'like customers do on their phones. Green = top 3, yellow = top 10, '
                'orange = lower, grey = not in the top 20.'),
            const SizedBox(height: 12),
            if (d == null)
              const Text('No map check yet. Add the business name and area in Local SEO, then run it.')
            else ...[
              _Metrics([
                ('Map visibility', '${d['mapScore'] ?? '-'}/100', ''),
                ('Top-3 spots', '${d['top3'] ?? '-'} of ${d['total'] ?? '-'}', ''),
                ('Top-10 spots', '${d['top10'] ?? '-'}', ''),
              ]),
              const SizedBox(height: 12),
              SeoHeatmap(data: d),
            ],
            if (hist.length > 1)
              _Section('Map visibility by week', icon: Icons.show_chart, [
                for (final h in hist.reversed)
                  Row(children: [
                    SizedBox(width: 96, child: Text(h.$1)),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: (((h.$2['mapScore'] ?? 0) as num) / 100).clamp(0, 1).toDouble(),
                        minHeight: 10,
                      ),
                    ),
                    SizedBox(width: 48, child: Text('  ${h.$2['mapScore'] ?? 0}')),
                  ]),
              ]),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _running ? null : _run,
              icon: _running
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh),
              label: Text(_running ? 'Checking 25 spots... about 1 minute' : 'Run a new map check'),
            ),
            const SizedBox(height: 6),
            const Text('It also runs by itself every Monday.', textAlign: TextAlign.center),
          ]);
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 7. AI search check.
class AiSearchScreen extends StatefulWidget {
  const AiSearchScreen({super.key, this.uid});
  final String? uid;
  @override
  State<AiSearchScreen> createState() => _AiSearchScreenState();
}

class _AiSearchScreenState extends State<AiSearchScreen> {
  bool _running = false;
  String get _id => widget.uid ?? _me();

  Future<void> _run() async {
    setState(() => _running = true);
    try {
      await _callApi('aiVisibility', {'uid': _id});
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(_id).snapshots(),
      builder: (context, snap) {
        final v = (snap.data?.data()?['aiVisibility'] as Map?) ?? const {};
        final results = ((v['results'] as List?) ?? const []).map((e) => (e as Map)).toList();
        final tips = ((v['tips'] as List?) ?? const []).map((e) => '$e').toList();
        return ListView(padding: const EdgeInsets.all(16), children: [
          const Text('More people now ask AI tools like ChatGPT, Gemini and Google AI Mode where to go. '
              'We ask Google\'s AI the questions customers ask, and check if it recommends this business.'),
          const SizedBox(height: 12),
          if (results.isNotEmpty) ...[
            _Metrics([
              ('AI visibility', '${v['score'] ?? 0}/100', ''),
              ('Recommended in', '${results.where((r) => r['mentioned'] == true).length} of ${results.length} answers', ''),
            ]),
            if (v['at'] is Timestamp) _Note('Checked ${_when(v['at'])}'),
            const SizedBox(height: 8),
            for (final r in results)
              Card(
                child: ExpansionTile(
                  leading: Icon(r['mentioned'] == true ? Icons.check_circle : Icons.cancel,
                      color: r['mentioned'] == true ? Colors.green : Colors.red),
                  title: Text('${r['q']}'),
                  subtitle: Text(r['mentioned'] == true
                      ? ('${r['line']}'.isEmpty ? 'You were recommended.' : '${r['line']}')
                      : 'Not recommended in this answer.'),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  children: [
                    Text('${r['answer']}'),
                    for (final s in ((r['sources'] as List?) ?? const []))
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => _openUrl(context, '${(s as Map)['uri']}'),
                          child: Text('Source: ${s['title']}'),
                        ),
                      ),
                  ],
                ),
              ),
            if (tips.isNotEmpty)
              _Section('How to get recommended more', icon: Icons.tips_and_updates_outlined, [
                for (var i = 0; i < tips.length; i++) Text('${i + 1}. ${tips[i]}\n'),
              ]),
          ],
          FilledButton.icon(
            onPressed: _running ? null : _run,
            icon: _running
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.auto_awesome),
            label: Text(_running ? 'Asking the AI... about 30 seconds' : 'Run AI search check'),
          ),
          const SizedBox(height: 16),
          _AiFixPack(uid: _id, fix: (snap.data?.data()?['aiFix'] as Map?) ?? const {}),
        ]);
      },
    );
  }
}

/// The "fix pack": FAQs, website code, llms.txt and "best of" pages to get onto.
class _AiFixPack extends StatefulWidget {
  const _AiFixPack({required this.uid, required this.fix});
  final String uid;
  final Map fix;
  @override
  State<_AiFixPack> createState() => _AiFixPackState();
}

class _AiFixPackState extends State<_AiFixPack> {
  bool _busy = false;

  Future<void> _make() async {
    setState(() => _busy = true);
    try {
      await _callApi('aiSearchFix', {'uid': widget.uid});
      if (mounted) _toast(context, 'Fix pack ready.');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _copy(String label, String text, String hint) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.code),
        title: Text(label),
        subtitle: Text(hint),
        trailing: IconButton(
          tooltip: 'Copy',
          icon: const Icon(Icons.copy),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: text));
            _toast(context, '$label copied.');
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final f = widget.fix;
    final faqs = ((f['faqs'] as List?) ?? const []).map((e) => e as Map).toList();
    final targets = ((f['targets'] as List?) ?? const []).map((e) => e as Map).toList();
    return _Section('Fix pack: help AI tools recommend this business', icon: Icons.build_circle_outlined, [
      const Text('Makes true FAQs, website code that AI tools read, an llms.txt file, and the "best of" pages '
          'AI quotes for this area, with how to get on each one.'),
      const SizedBox(height: 8),
      if (f['at'] is Timestamp) _Note('Made ${_when(f['at'])}'),
      if (faqs.isNotEmpty) ...[
        Text('Questions customers ask (${faqs.length})', style: Theme.of(context).textTheme.titleSmall),
        for (final q in faqs)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('${q['q']}'),
            childrenPadding: const EdgeInsets.only(bottom: 8),
            children: [Align(alignment: Alignment.centerLeft, child: SelectableText('${q['a']}'))],
          ),
        const SizedBox(height: 8),
        _copy('FAQ section for the website', '${f['html'] ?? ''}', 'Paste on the home or FAQ page.'),
        _copy('Website code (schema)', '${f['schema'] ?? ''}', 'Paste inside the page <head>, or ask the web person to.'),
        _copy('llms.txt', '${f['llms'] ?? ''}', 'Save as llms.txt at the root of the website.'),
      ],
      if (targets.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('"Best of" pages AI tools read', style: Theme.of(context).textTheme.titleSmall),
        for (final t in targets)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(t['listed'] == true ? Icons.check_circle : Icons.radio_button_unchecked,
                color: t['listed'] == true ? Colors.green : null),
            title: Text('${t['title']}'),
            subtitle: Text(t['listed'] == true ? 'Already listed' : '${t['how']}'),
            trailing: IconButton(
              icon: const Icon(Icons.open_in_new),
              onPressed: () => _openUrl(context, '${t['url']}'),
            ),
          ),
      ],
      const SizedBox(height: 8),
      FilledButton.tonalIcon(
        onPressed: _busy ? null : _make,
        icon: _busy
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.auto_fix_high),
        label: Text(_busy ? 'Making the fix pack... about a minute' : (faqs.isEmpty ? 'Make fix pack' : 'Make it again')),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// 8. Competitor watch.
class CompetitorWatchScreen extends StatelessWidget {
  const CompetitorWatchScreen({super.key, this.uid});
  final String? uid;

  @override
  Widget build(BuildContext context) {
    final id = uid ?? _me();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(id).snapshots(),
      builder: (context, snap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _user(id).collection('seoHistory').orderBy('at').limitToLast(6).snapshots(),
        builder: (context, hSnap) {
          final u = snap.data?.data() ?? {};
          final d = (u['seoData'] as Map?) ?? const {};
          final comps = ((d['competitors'] as List?) ?? const []).map((e) => (e as Map)).toList();
          final alerts = (u['seoAlerts'] as List?) ?? const [];
          final hist = (hSnap.data?.docs ?? const [])
              .map((x) => x.data())
              .where((h) => h['competitors'] is List)
              .toList();
          final base = hist.length > 1 ? hist.first : null;
          final before = {
            for (final c in ((base?['competitors'] as List?) ?? const []))
              '${(c as Map)['name']}': c
          };
          String diff(Map c, String k) {
            final b = before['${c['name']}'];
            if (b == null || b[k] is! num || c[k] is! num) return '';
            final n = (c[k] as num) - (b[k] as num);
            if (n == 0) return '';
            final s = n is double ? n.toStringAsFixed(1) : '$n';
            return n > 0 ? ' (+$s)' : ' ($s)';
          }

          return ListView(padding: const EdgeInsets.all(16), children: [
            const Text('The businesses that show in the top 3 on Google Maps most often near you, '
                'updated every Monday.'),
            const SizedBox(height: 12),
            if (alerts.isNotEmpty) SeoAlertsCard(alerts: alerts),
            CompetitorAdsCard(names: [for (final c in comps) if (c['you'] != true) '${c['name']}'], iso: '${u['seoCountry'] ?? 'GB'}'),
            if (comps.isEmpty)
              const Text('No data yet. It appears after the first Local SEO check.')
            else
              _Section(
                  base == null ? 'Local competitors' : 'Local competitors (change since ${hist.first['at'] is Timestamp ? _when(hist.first['at']) : 'first check'})',
                  icon: Icons.leaderboard_outlined,
                  [
                    for (final c in comps)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: c['you'] == true
                              ? Theme.of(context).colorScheme.primaryContainer
                              : Theme.of(context).colorScheme.surfaceContainerHighest,
                        ),
                        child: Row(children: [
                          Expanded(
                            child: Text(c['you'] == true ? '${c['name']} (you)' : '${c['name']}',
                                style: TextStyle(fontWeight: c['you'] == true ? FontWeight.bold : FontWeight.w500)),
                          ),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text('Top 3 in ${c['spots']} spots${diff(c, 'spots')}'),
                            Text('★ ${c['rating'] ?? '-'}${diff(c, 'rating')} · ${c['reviews'] ?? 0} reviews${diff(c, 'reviews')}',
                                style: Theme.of(context).textTheme.bodySmall),
                          ]),
                        ]),
                      ),
                  ]),
            _Section('How to beat them', icon: Icons.flag_outlined, const [
              Text('1. Get more reviews than the business above you each month (use Reviews and the QR card).'),
              Text('2. Post on Google every 2 to 3 days (Content Calendar does this).'),
              Text('3. Add new photos every week.'),
              Text('4. Keep your details the same on every listing site (Listings).'),
            ]),
          ]);
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Monthly results for services with no automatic data yet.
// The team types the figures; the client sees them with change from last month.
const serviceResultFields = <String, List<String>>{
  'delivery_apps': ['Online orders', 'Table bookings', 'Delivery app rating'],
  'website_seo': ['Website visits', 'Google search clicks', 'Calls from website'],
  'whatsapp_orders': ['Messages sent', 'Orders from WhatsApp'],
  'virtual_tour': ['Tour views', 'Photos added'],
  'paid_ads': ['Ad spend', 'Clicks', 'Leads or bookings'],
  'press_creators': ['Creator visits', 'Articles and mentions', 'People reached'],
};

class ServiceResultsBlock extends StatelessWidget {
  const ServiceResultsBlock({super.key, required this.uid, required this.sid});
  final String uid;
  final String sid;

  static String _month(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final fields = serviceResultFields[sid] ?? const [];
    final now = DateTime.now();
    final m = _month(now), pm = _month(DateTime(now.year, now.month - 1));
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(uid).collection('results').where('sid', isEqualTo: sid).snapshots(),
      builder: (context, snap) {
        final by = {for (final d in snap.data?.docs ?? const []) '${d.data()['month']}': d.data()};
        final cur = (by[m]?['values'] as Map?) ?? const {};
        final prev = (by[pm]?['values'] as Map?) ?? const {};
        final shown = cur.isNotEmpty ? cur : prev;
        final label = cur.isNotEmpty ? 'This month' : (prev.isNotEmpty ? 'Last month' : '');
        String chg(String f) {
          if (cur.isEmpty) return '';
          final a = prev[f], b = cur[f];
          if (a is! num || b is! num) return '';
          final n = b - a;
          if (n == 0) return 'no change';
          final s = n % 1 == 0 ? '${n.toInt()}' : n.toStringAsFixed(1);
          return n > 0 ? '+$s' : s;
        }

        final items = <(String, String, String)>[
          for (final f in fields)
            if (shown[f] is num) (f, _fmt(shown[f] as num), chg(f)),
        ];
        if (sid == 'paid_ads' && shown['Ad spend'] is num && shown['Leads or bookings'] is num &&
            (shown['Leads or bookings'] as num) > 0) {
          items.add(('Cost per lead', '${((shown['Ad spend'] as num) / (shown['Leads or bookings'] as num)).toStringAsFixed(2)}', ''));
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (items.isNotEmpty) ...[
            Text(label, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            _Metrics(items),
            if (by[cur.isNotEmpty ? m : pm]?['note'] != null &&
                '${by[cur.isNotEmpty ? m : pm]!['note']}'.isNotEmpty)
              _Note('${by[cur.isNotEmpty ? m : pm]!['note']}'),
          ] else
            _Note(_isStaffSide
                ? 'No results entered yet. Tap "Update results" to add this month\'s figures.'
                : 'Your team adds this month\'s figures here. Message us any time to ask how it is going.'),
          if (_isStaffSide)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _edit(context, fields, by[m]),
                icon: const Icon(Icons.edit_note),
                label: const Text('Update results'),
              ),
            ),
        ]);
      },
    );
  }

  static String _fmt(num n) => n % 1 == 0 ? '${n.toInt()}' : n.toStringAsFixed(1);

  Future<void> _edit(BuildContext context, List<String> fields, Map<String, dynamic>? cur) async {
    final vals = (cur?['values'] as Map?) ?? const {};
    final ctrls = {
      for (final f in fields)
        f: TextEditingController(text: vals[f] is num ? _fmt(vals[f] as num) : '')
    };
    final note = TextEditingController(text: '${cur?['note'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('This month\'s results'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final f in fields)
              TextField(
                controller: ctrls[f],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: f),
              ),
            TextField(controller: note, maxLines: 2,
                decoration: const InputDecoration(labelText: 'Note for the client (optional)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    final values = <String, num>{};
    for (final f in fields) {
      final n = num.tryParse(ctrls[f]!.text.replaceAll(RegExp(r'[£\$€₹,\s]'), ''));
      if (n != null) values[f] = n;
    }
    final m = _month(DateTime.now());
    try {
      await _user(uid).collection('results').doc('${sid}_$m').set({
        'sid': sid,
        'month': m,
        'values': values,
        'note': note.text.trim(),
        'by': _myEmail(),
        'at': FieldValue.serverTimestamp(),
      });
      await logActivity(uid, 'Monthly results updated for ${serviceCatalog.firstWhere((s) => s.id == sid, orElse: () => serviceCatalog.first).name}.');
    } catch (e) {
      if (context.mounted) _toast(context, 'Could not save: $e');
    }
  }
}

/// WhatsApp card: customer list numbers plus team figures.
class _WhatsAppResults extends StatelessWidget {
  const _WhatsAppResults({required this.uid});
  final String uid;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(uid).collection('customers').limit(1000).snapshots(),
      builder: (context, snap) {
        final docs = (snap.data?.docs ?? const []).where((d) => d.data()['optedOut'] != true).toList();
        final now = DateTime.now();
        final month = docs.where((d) {
          final at = d.data()['at'];
          return at is Timestamp && at.toDate().year == now.year && at.toDate().month == now.month;
        }).length;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Metrics([
            ('Customers on list', '${docs.length}', ''),
            ('Joined this month', '$month', ''),
          ]),
          const SizedBox(height: 8),
          ServiceResultsBlock(uid: uid, sid: 'whatsapp_orders'),
        ]);
      },
    );
  }
}

// ---------------------------------------------------------------------------
// AI Profile Editor: AI suggests improvements to the Google Business Profile.
// For now the client copies each change into Google; when Google approves our
// Business Profile API access, "Apply" will send it straight to Google.
const _profileFields = <String, String>{
  'description': 'Description',
  'categories': 'Categories',
  'services': 'Services and menu',
  'attributes': 'Attributes',
  'photos': 'Photo ideas',
};

const _modeNames = <String, String>{
  'approve': 'AI suggests, I approve each change',
  'auto_small': 'Apply small changes (like holiday hours) by itself',
  'team': 'Let the Meghna team handle it',
};

class ProfileEditorScreen extends StatefulWidget {
  const ProfileEditorScreen({super.key, this.uid});
  final String? uid;
  @override
  State<ProfileEditorScreen> createState() => _ProfileEditorScreenState();
}

class _ProfileEditorScreenState extends State<ProfileEditorScreen> {
  bool _busy = false;
  String get _id => widget.uid ?? _me();
  DocumentReference<Map<String, dynamic>> get _settings =>
      _user(_id).collection('settings').doc('profile');

  Future<void> _saveSettings(String mode, List<String> locked) async {
    try {
      await _settings.set({
        'mode': mode,
        'locked': locked,
        'by': _myEmail(),
        'at': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    }
  }

  Future<void> _suggest(List<String> locked) async {
    setState(() => _busy = true);
    try {
      await _callApi('aiProfile', {'uid': _id, 'locked': locked});
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copied(String field, String before, String after) async {
    Clipboard.setData(ClipboardData(text: after));
    _toast(context, 'Copied. Paste it in your Google profile.');
    try {
      await _user(_id).collection('profileChanges').add({
        'field': field,
        'before': before.length > 3000 ? before.substring(0, 3000) : before,
        'after': after.length > 3000 ? after.substring(0, 3000) : after,
        'status': 'copied',
        'by': _myEmail(),
        'at': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  Widget _suggestion(String title, String field, String before, String after,
      {String? note}) {
    final c = TextEditingController(text: after);
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.auto_awesome, size: 18),
            const SizedBox(width: 6),
            Expanded(child: Text(title, style: t.titleSmall)),
          ]),
          if (before.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Now: $before', style: t.bodySmall, maxLines: 4, overflow: TextOverflow.ellipsis),
          ],
          const SizedBox(height: 8),
          TextField(
            controller: c,
            maxLines: null,
            decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Suggested (you can edit)'),
          ),
          if (note != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(note, style: t.bodySmall)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: () => _copied(field, before, c.text),
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Approve and copy'),
            ),
            OutlinedButton.icon(
              onPressed: () => _openUrl(context, 'https://business.google.com/locations'),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Open Google profile'),
            ),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(_id).snapshots(),
      builder: (context, uSnap) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _settings.snapshots(),
        builder: (context, sSnap) {
          final u = uSnap.data?.data() ?? {};
          final d = (u['seoData'] as Map?) ?? const {};
          final ai = (u['aiProfile'] as Map?) ?? const {};
          final st = sSnap.data?.data() ?? {};
          final mode = _modeNames.containsKey(st['mode']) ? '${st['mode']}' : 'approve';
          final locked = ((st['locked'] as List?) ?? const []).map((e) => '$e').toList();
          final hours = ((d['hours'] as List?) ?? const []).map((e) => '$e').toList();
          final gaps = <String>[
            if ('${d['about'] ?? ''}'.isEmpty) 'No business description on Google',
            if (hours.isEmpty) 'No opening hours on Google',
            if ('${d['website'] ?? ''}'.isEmpty) 'No website link',
            if ('${d['phone'] ?? ''}'.isEmpty) 'No phone number',
            if (((d['profileScore'] ?? 100) as num) < 70) 'Profile score is ${d['profileScore']}/100',
          ];
          final services = ((ai['services'] as List?) ?? const []).map((e) => (e as Map)).toList();
          final teamMode = mode == 'team' && !_isStaffSide;

          return ListView(padding: const EdgeInsets.all(16), children: [
            const Text('AI checks your Google profile and suggests better wording, categories, '
                'services and more. You approve each change, then paste it into Google.'),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text('Coming soon: one-tap "Apply to Google". It switches on as soon as Google '
                  'approves our Business Profile access. Until then, use "Approve and copy".'),
            ),
            const SizedBox(height: 12),
            _Section('Settings', icon: Icons.tune, [
              DropdownButtonFormField<String>(
                value: mode,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'How changes are made'),
                items: [
                  for (final e in _modeNames.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => v == null ? null : _saveSettings(v, locked),
              ),
              const SizedBox(height: 12),
              Text('Lock (AI will not touch these):', style: t.labelLarge),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final e in _profileFields.entries)
                  FilterChip(
                    label: Text(e.value),
                    avatar: Icon(locked.contains(e.key) ? Icons.lock : Icons.lock_open, size: 16),
                    selected: locked.contains(e.key),
                    onSelected: (on) => _saveSettings(mode,
                        on ? [...locked, e.key] : locked.where((x) => x != e.key).toList()),
                  ),
              ]),
            ]),
            _Section('Your Google profile now', icon: Icons.storefront_outlined, [
              if (d.isEmpty)
                const Text('Run the Local SEO check first so we can read your Google profile.')
              else ...[
                Text('${d['name'] ?? ''}', style: t.titleMedium),
                Text('${d['kind'] ?? ''} · ★ ${d['rating'] ?? '-'} (${d['reviews'] ?? 0} reviews)'),
                if ('${d['address'] ?? ''}'.isNotEmpty) Text('${d['address']}', style: t.bodySmall),
                const SizedBox(height: 8),
                if (gaps.isEmpty)
                  const Text('No big gaps found. Nice work.')
                else
                  for (final g in gaps)
                    Row(children: [
                      const Icon(Icons.error_outline, size: 18, color: Colors.orange),
                      const SizedBox(width: 6),
                      Expanded(child: Text(g)),
                    ]),
              ],
            ]),
            Card(
              color: Colors.amber.withOpacity(0.12),
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Name, address and phone are never changed by AI. Changing them can make '
                    'Google suspend or re-check your profile. If they are wrong, message us first.'),
              ),
            ),
            const SizedBox(height: 8),
            if (teamMode)
              const Text('You chose "Let the Meghna team handle it". We will make the changes and they will show in the history below.')
            else
              FilledButton.icon(
                onPressed: _busy || d.isEmpty ? null : () => _suggest(locked),
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.auto_awesome),
                label: Text(_busy ? 'AI is reading your profile...' : (ai.isEmpty ? 'Get AI suggestions' : 'Get new suggestions')),
              ),
            if (ai['at'] is Timestamp)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('Suggestions from ${_when(ai['at'])}', textAlign: TextAlign.center, style: t.bodySmall)),
            const SizedBox(height: 8),
            if (!teamMode && ai.isNotEmpty) ...[
              if (((ai['fixes'] as List?) ?? const []).isNotEmpty)
                _Section('Quick fixes', icon: Icons.build_circle_outlined, [
                  for (final f in (ai['fixes'] as List)) Text('• $f'),
                ]),
              if ('${ai['description'] ?? ''}'.isNotEmpty && !locked.contains('description'))
                _suggestion('Description', 'description', '${d['about'] ?? ''}', '${ai['description']}',
                    note: 'Google allows up to 750 characters. In Google: Edit profile > About > Description.'),
              if ('${ai['primaryCategory'] ?? ''}'.isNotEmpty && !locked.contains('categories'))
                _suggestion('Categories', 'categories', '${d['kind'] ?? ''}',
                    'Main: ${ai['primaryCategory']}\nExtra: ${((ai['extraCategories'] as List?) ?? const []).join(', ')}',
                    note: 'In Google: Edit profile > Business category. Pick the closest names Google offers.'),
              if (services.isNotEmpty && !locked.contains('services'))
                _suggestion('Services and menu', 'services', '',
                    services.map((s) => '${s['name']}: ${s['description']}').join('\n\n'),
                    note: 'In Google: Edit services (or Menu). Add each one with its description.'),
              if (((ai['attributes'] as List?) ?? const []).isNotEmpty && !locked.contains('attributes'))
                _suggestion('Attributes to turn on (only if true)', 'attributes', '',
                    ((ai['attributes'] as List)).join('\n'),
                    note: 'In Google: Edit profile > More. Only switch on what is really true.'),
              if (((ai['photoIdeas'] as List?) ?? const []).isNotEmpty && !locked.contains('photos'))
                _Section('Photo ideas for this month', icon: Icons.photo_camera_outlined, [
                  for (final p in (ai['photoIdeas'] as List)) Text('• $p'),
                  const SizedBox(height: 6),
                  const Text('Upload in Google: Add photos. Real, bright photos work best.'),
                ]),
            ],
            const SizedBox(height: 8),
            _ChangeHistory(uid: _id),
          ]);
        },
      ),
    );
  }
}

class _ChangeHistory extends StatelessWidget {
  const _ChangeHistory({required this.uid});
  final String uid;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(uid).collection('profileChanges').orderBy('at', descending: true).limit(30).snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? const [];
        return _Section('Change history', icon: Icons.history, [
          if (docs.isEmpty)
            const Text('No changes yet.')
          else
            for (final d in docs)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('${_profileFields[d.data()['field']] ?? d.data()['field']} · '
                    '${d.data()['status'] == 'copied' ? 'approved and copied' : d.data()['status']}'),
                subtitle: Text('${d.data()['by']} · ${d.data()['at'] is Timestamp ? _when(d.data()['at']) : ''}'),
                children: [
                  if ('${d.data()['before'] ?? ''}'.isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Before: ${d.data()['before']}', style: Theme.of(context).textTheme.bodySmall),
                    ),
                  Align(alignment: Alignment.centerLeft, child: Text('After: ${d.data()['after']}')),
                  if ('${d.data()['before'] ?? ''}'.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: '${d.data()['before']}'));
                          _toast(context, 'Old text copied. Paste it back in Google to undo.');
                        },
                        icon: const Icon(Icons.undo, size: 18),
                        label: const Text('Copy old text to undo'),
                      ),
                    ),
                ],
              ),
        ]);
      },
    );
  }
}

/// Turns the daily morning update (in Messages) on or off.
class DailyUpdateSwitch extends StatelessWidget {
  const DailyUpdateSwitch({super.key, required this.uid});
  final String uid;
  @override
  Widget build(BuildContext context) {
    final ref = _user(uid).collection('settings').doc('notify');
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ref.snapshots(),
      builder: (context, snap) {
        final on = snap.data?.data()?['daily'] != false;
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: SwitchListTile(
            dense: true,
            secondary: const Icon(Icons.wb_sunny_outlined),
            title: const Text('Daily morning update'),
            subtitle: const Text('Every morning: reviews, posts, new customers and a tip, here in Messages.'),
            value: on,
            onChanged: (v) async {
              try {
                await ref.set({'daily': v, 'by': _myEmail(), 'at': FieldValue.serverTimestamp()});
              } catch (e) {
                if (context.mounted) _toast(context, 'Could not save: $e');
              }
            },
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Photo library for the Content Calendar. At least 15 photos are needed
// before the AI posting agent schedules posts; it puts one on every post,
// least-used first.
const minLibraryPhotos = 15;

class PhotoLibraryCard extends StatefulWidget {
  const PhotoLibraryCard({super.key, required this.uid});
  final String uid;
  @override
  State<PhotoLibraryCard> createState() => _PhotoLibraryCardState();
}

class _PhotoLibraryCardState extends State<PhotoLibraryCard> {
  String? _progress;

  Future<void> _add() async {
    try {
      final files = await ImagePicker().pickMultiImage(maxWidth: 1600, imageQuality: 85);
      if (files.isEmpty) return;
      final col = _user(widget.uid).collection('photos');
      var done = 0;
      for (final f in files.take(40)) {
        setState(() => _progress = 'Uploading ${done + 1} of ${files.length > 40 ? 40 : files.length}...');
        final bytes = await f.readAsBytes();
        final path = 'posts/${widget.uid}/lib_${DateTime.now().millisecondsSinceEpoch}_$done.jpg';
        final ref = FirebaseStorage.instance.ref(path);
        await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
        final url = await ref.getDownloadURL();
        await col.add({
          'url': url,
          'path': path,
          'label': '',
          'useCount': 0,
          'at': FieldValue.serverTimestamp(),
          'by': _myEmail(),
        });
        done++;
      }
      await logActivity(widget.uid, '$done photos added to the photo library.');
      if (mounted) _toast(context, '$done photos added.');
    } catch (e) {
      if (mounted) _toast(context, 'Could not upload: $e');
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _edit(QueryDocumentSnapshot<Map<String, dynamic>> d) async {
    final label = TextEditingController(text: '${d.data()['label'] ?? ''}');
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network('${d.data()['url']}', height: 200, fit: BoxFit.cover),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: label,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'What is in this photo? (optional)',
              hintText: 'e.g. lamb biryani, our team, Christmas table',
            ),
          ),
          Text('Used in ${d.data()['useCount'] ?? 0} posts', style: Theme.of(ctx).textTheme.bodySmall),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'delete'),
            child: const Text('Remove', style: TextStyle(color: Colors.red)),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save')),
        ],
      ),
    );
    try {
      if (r == 'save') await d.reference.update({'label': label.text.trim()});
      if (r == 'delete') await d.reference.delete();
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).collection('photos').orderBy('at', descending: true).limit(300).snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? const [];
        final n = docs.length;
        final ready = n >= minLibraryPhotos;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Icons.photo_library_outlined, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(child: Text('Photo library', style: t.titleMedium)),
                Text(ready ? '$n photos' : '$n / $minLibraryPhotos',
                    style: t.labelLarge?.copyWith(color: ready ? Colors.green : Colors.orange)),
              ]),
              const SizedBox(height: 6),
              Text(ready
                  ? 'Ready. The AI puts one of these photos on every scheduled post. Keep adding new ones each week.'
                  : 'Upload at least $minLibraryPhotos photos of your work, products, place and team. '
                      'Then the AI can schedule a photo for every post.'),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: (n / minLibraryPhotos).clamp(0, 1).toDouble(), minHeight: 8),
              const SizedBox(height: 10),
              if (docs.isNotEmpty)
                SizedBox(
                  height: 84,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (context, i) => GestureDetector(
                      onTap: () => _edit(docs[i]),
                      child: Stack(children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network('${docs[i].data()['url']}',
                              width: 84, height: 84, fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(width: 84, height: 84, color: Colors.black12)),
                        ),
                        if (((docs[i].data()['useCount'] ?? 0) as num) > 0)
                          Positioned(
                            right: 4,
                            bottom: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                              child: Text('${docs[i].data()['useCount']}×',
                                  style: const TextStyle(color: Colors.white, fontSize: 11)),
                            ),
                          ),
                      ]),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _progress != null ? null : _add,
                icon: _progress != null
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.add_photo_alternate_outlined),
                label: Text(_progress ?? 'Add photos (pick many at once)'),
              ),
              const SizedBox(height: 4),
              Text('Tap a photo to say what is in it. The AI then writes a caption that matches.',
                  style: t.bodySmall),
            ]),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Online orders: sales by day, week and month from Uber Eats, Deliveroo,
// Just Eat and the business's own orders. Figures come from the report file
// each app lets you download (CSV), or are typed in. Live links to the
// delivery apps can be added when they approve partner access.
const orderPlatforms = <String, String>{
  'instore': 'In-store / dine-in',
  'own': 'Own website / phone',
  'ubereats': 'Uber Eats',
  'deliveroo': 'Deliveroo',
  'justeat': 'Just Eat',
  'doordash': 'DoorDash',
  'grubhub': 'Grubhub',
  'menulog': 'Menulog',
  'swiggy': 'Swiggy',
  'zomato': 'Zomato',
  'talabat': 'talabat',
  'grab': 'GrabFood',
  'foodpanda': 'foodpanda',
  'wolt': 'Wolt',
  'glovo': 'Glovo',
};

/// Where a business in this country takes money: in-store, own orders,
/// and the delivery apps used there.
List<String> salesChannelsFor(String iso) =>
    ['instore', 'own', ...orderAppsFor(iso).map((a) => a.id)];

const _platformColors = <String, Color>{
  'ubereats': Color(0xFF06C167),
  'deliveroo': Color(0xFF00CCBC),
  'justeat': Color(0xFFFF8000),
  'own': Color(0xFF7A2E0E),
  'instore': Color(0xFF3F51B5),
  'doordash': Color(0xFFEB1700),
  'swiggy': Color(0xFFFC8019),
  'zomato': Color(0xFFE23744),
  'talabat': Color(0xFFFF5A00),
  'grab': Color(0xFF00B14F),
  'foodpanda': Color(0xFFD70F64),
  'wolt': Color(0xFF009DE0),
};

String currencyOf(String iso) {
  const euro = ['IE', 'DE', 'FR', 'NL', 'ES', 'IT', 'PT', 'BE', 'AT', 'FI', 'GR', 'LU'];
  if (iso == 'GB') return '£';
  if (iso == 'IN') return '₹';
  if (euro.contains(iso)) return '€';
  if (['US', 'CA', 'AU', 'NZ', 'SG', 'MY'].contains(iso)) return iso == 'MY' ? 'RM' : '\$';
  if (iso == 'AE') return 'AED ';
  if (iso == 'LK') return 'Rs ';
  if (iso == 'ZA') return 'R';
  return '';
}

String _money(String cur, num v) {
  final s = v.toStringAsFixed(v >= 1000 ? 0 : 2);
  final parts = s.split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  return '$cur$whole${parts.length > 1 ? '.${parts[1]}' : ''}';
}

/// Simple CSV parser (handles quotes and commas inside quotes).
List<List<String>> _parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (quoted) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(ch);
      }
    } else if (ch == '"') {
      quoted = true;
    } else if (ch == ',' || ch == ';' || ch == '\t') {
      row.add(cell.toString().trim());
      cell.clear();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(cell.toString().trim());
      cell.clear();
      if (row.any((c) => c.isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      cell.write(ch);
    }
  }
  row.add(cell.toString().trim());
  if (row.any((c) => c.isNotEmpty)) rows.add(row);
  return rows;
}

/// Reads a date like 2026-12-05, 05/12/2026, 5 Dec 2026, 05-12-2026 14:30.
String? _isoDate(String v) {
  final s = v.trim();
  var m = RegExp(r'(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(s);
  if (m != null) {
    return '${m[1]}-${m[2]!.padLeft(2, '0')}-${m[3]!.padLeft(2, '0')}';
  }
  m = RegExp(r'(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{2,4})').firstMatch(s);
  if (m != null) {
    var y = m[3]!;
    if (y.length == 2) y = '20$y';
    // Day first (UK and most countries).
    return '$y-${m[2]!.padLeft(2, '0')}-${m[1]!.padLeft(2, '0')}';
  }
  const months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
  m = RegExp(r'(\d{1,2})\s+([A-Za-z]{3})[a-z]*\.?\s+(\d{4})').firstMatch(s);
  if (m != null) {
    final mi = months.indexOf(m[2]!.toLowerCase());
    if (mi >= 0) return '${m[3]}-${(mi + 1).toString().padLeft(2, '0')}-${m[1]!.padLeft(2, '0')}';
  }
  return null;
}

num? _num(String v) {
  final c = v.replaceAll(RegExp(r'[^0-9.\-]'), '');
  if (c.isEmpty || c == '-' || c == '.') return null;
  return num.tryParse(c);
}

/// Turns a delivery app's report into totals per day: date -> (orders, sales).
/// Works with one row per order, or one row per day with an orders column.
Map<String, (int, double)> _summariseReport(List<List<String>> rows) {
  if (rows.length < 2) return {};
  // Find the header row (first row with a date-ish and a money-ish column name).
  var h = 0;
  for (var i = 0; i < rows.length && i < 10; i++) {
    final low = rows[i].map((c) => c.toLowerCase()).toList();
    if (low.any((c) => c.contains('date') || c.contains('placed') || c.contains('time')) &&
        low.any((c) => RegExp(r'sales|total|value|amount|revenue|subtotal|gross|price').hasMatch(c))) {
      h = i;
      break;
    }
  }
  final head = rows[h].map((c) => c.toLowerCase()).toList();
  int find(List<String> words, {List<String> avoid = const []}) {
    for (final w in words) {
      final i = head.indexWhere((c) => c.contains(w) && !avoid.any(c.contains));
      if (i >= 0) return i;
    }
    return -1;
  }

  final dateCol = find(['order date', 'date', 'placed', 'created', 'time']);
  final salesCol = find(
      ['sales (incl', 'gross sales', 'total sales', 'order value', 'order total', 'sales', 'gross', 'subtotal', 'total', 'value', 'amount', 'revenue'],
      avoid: ['fee', 'commission', 'tax', 'vat amount', 'tip', 'refund', 'adjust', 'payout']);
  final ordersCol = find(['orders', 'order count', 'number of orders', 'no. of orders'],
      avoid: ['value', 'total', 'id', 'date']);
  if (dateCol < 0 || salesCol < 0) return {};
  final out = <String, (int, double)>{};
  for (final r in rows.skip(h + 1)) {
    if (r.length <= dateCol || r.length <= salesCol) continue;
    final d = _isoDate(r[dateCol]);
    final v = _num(r[salesCol]);
    if (d == null || v == null) continue;
    final n = ordersCol >= 0 && r.length > ordersCol ? (_num(r[ordersCol])?.toInt() ?? 1) : 1;
    final old = out[d] ?? (0, 0.0);
    out[d] = (old.$1 + n, old.$2 + v.toDouble());
  }
  return out;
}

class OnlineOrdersScreen extends StatefulWidget {
  const OnlineOrdersScreen({super.key, this.uid});
  final String? uid;
  @override
  State<OnlineOrdersScreen> createState() => _OnlineOrdersScreenState();
}

class _OnlineOrdersScreenState extends State<OnlineOrdersScreen> {
  String _view = 'day';
  String _platform = 'all';
  String get _id => widget.uid ?? _me();
  CollectionReference<Map<String, dynamic>> get _col => _user(_id).collection('orderDays');

  Future<void> _saveDays(String platform, Map<String, (int, double)> days, String source) async {
    final batch = FirebaseFirestore.instance.batch();
    days.forEach((d, v) {
      batch.set(_col.doc('${d}_$platform'), {
        'date': d,
        'platform': platform,
        'orders': v.$1,
        'sales': double.parse(v.$2.toStringAsFixed(2)),
        'source': source,
        'by': _myEmail(),
        'at': FieldValue.serverTimestamp(),
      });
    });
    await batch.commit();
  }

  Future<String?> _pickPlatform(String iso) => showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Where is this report from?'),
          children: [
            for (final k in salesChannelsFor(iso))
              SimpleDialogOption(onPressed: () => Navigator.pop(ctx, k), child: Text(orderPlatforms[k] ?? k)),
          ],
        ),
      );

  Future<void> _upload(String cur, String iso) async {
    final platform = await _pickPlatform(iso);
    if (platform == null) return;
    try {
      final r = await FilePicker.platform.pickFiles(
          type: FileType.custom, allowedExtensions: ['csv', 'txt'], withData: true);
      final bytes = r?.files.single.bytes;
      if (bytes == null) return;
      final days = _summariseReport(_parseCsv(utf8.decode(bytes, allowMalformed: true)));
      if (!mounted) return;
      if (days.isEmpty) {
        return _toast(context,
            'Could not read that file. Use the CSV sales or orders report, or add the day by hand.');
      }
      final keys = days.keys.toList()..sort();
      final orders = days.values.fold<int>(0, (a, b) => a + b.$1);
      final sales = days.values.fold<double>(0, (a, b) => a + b.$2);
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${orderPlatforms[platform]} report'),
          content: Text('${keys.length} days, ${keys.first} to ${keys.last}\n'
              '$orders orders, ${_money(cur, sales)} sales.\n\n'
              'Days already saved for ${orderPlatforms[platform]} will be replaced.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      );
      if (ok != true) return;
      await _saveDays(platform, days, 'report file');
      await logActivity(_id, '${orderPlatforms[platform]} report added: $orders orders, ${_money(cur, sales)}.');
      if (mounted) _toast(context, 'Saved.');
    } catch (e) {
      if (mounted) _toast(context, 'Could not upload: $e');
    }
  }

  Future<void> _addDay(String cur, String iso) async {
    var platform = 'instore';
    var date = DateTime.now().subtract(const Duration(days: 1));
    final orders = TextEditingController(), sales = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add a day'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: platform,
              decoration: const InputDecoration(labelText: 'Where'),
              items: [
                for (final k in salesChannelsFor(iso)) DropdownMenuItem(value: k, child: Text(orderPlatforms[k] ?? k)),
              ],
              onChanged: (v) => setS(() => platform = v ?? platform),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Date: ${_monthName(date.toIso8601String().substring(0, 10))}'),
              trailing: const Icon(Icons.calendar_today, size: 18),
              onTap: () async {
                final d = await showDatePicker(
                    context: ctx, initialDate: date, firstDate: DateTime(2024), lastDate: DateTime.now());
                if (d != null) setS(() => date = d);
              },
            ),
            TextField(controller: orders, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Number of orders')),
            TextField(controller: sales, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Sales total', prefixText: cur)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final o = int.tryParse(orders.text.trim()), s = _num(sales.text);
    if (o == null || s == null) return _toast(context, 'Add the orders and the sales total.');
    try {
      await _saveDays(platform, {date.toIso8601String().substring(0, 10): (o, s.toDouble())}, 'typed');
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    }
  }

  /// Period key for a date: day, Monday of the week, or month.
  static String periodOf(String date, String view) {
    if (view == 'month') return date.substring(0, 7);
    if (view == 'week') {
      final d = DateTime.parse(date);
      return d.subtract(Duration(days: d.weekday - 1)).toIso8601String().substring(0, 10);
    }
    return date;
  }

  static String periodLabel(String key, String view) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    if (view == 'month') return '${m[int.parse(key.substring(5, 7)) - 1]} ${key.substring(2, 4)}';
    final d = DateTime.parse(key);
    return view == 'week' ? 'w/c ${d.day} ${m[d.month - 1]}' : '${d.day} ${m[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(_id).snapshots(),
      builder: (context, uSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _col.orderBy('date', descending: true).limit(1500).snapshots(),
        builder: (context, snap) {
          final iso = '${uSnap.data?.data()?['seoCountry'] ?? 'GB'}';
          final cur = currencyOf(iso);
          final all = (snap.data?.docs ?? const []).map((d) => d.data()).toList();
          final chips = {
            for (final k in salesChannelsFor(iso)) k: orderPlatforms[k] ?? k,
            for (final r in all) '${r['platform']}': orderPlatforms['${r['platform']}'] ?? '${r['platform']}',
          };
          final rows = all.where((r) => _platform == 'all' || r['platform'] == _platform).toList();
          // Totals per period and per platform.
          final per = <String, (int, double)>{};
          final byPlat = <String, (int, double)>{};
          for (final r in rows) {
            final k = periodOf('${r['date']}', _view);
            final o = ((r['orders'] ?? 0) as num).toInt(), s = ((r['sales'] ?? 0) as num).toDouble();
            final a = per[k] ?? (0, 0.0);
            per[k] = (a.$1 + o, a.$2 + s);
          }
          final keys = per.keys.toList()..sort();
          final shown = keys.length > 12 ? keys.sublist(keys.length - 12) : keys;
          final last = shown.isNotEmpty ? per[shown.last]! : (0, 0.0);
          final prev = shown.length > 1 ? per[shown[shown.length - 2]]! : null;
          if (shown.isNotEmpty) {
            for (final r in all) {
              if (periodOf('${r['date']}', _view) != shown.last) continue;
              final p = '${r['platform']}';
              final a = byPlat[p] ?? (0, 0.0);
              byPlat[p] = (a.$1 + ((r['orders'] ?? 0) as num).toInt(), a.$2 + ((r['sales'] ?? 0) as num).toDouble());
            }
          }
          String change(num now, num? before) {
            if (before == null || before == 0) return '';
            final pc = ((now - before) / before * 100).round();
            return pc == 0 ? 'same as before' : '${pc > 0 ? '+' : ''}$pc% vs previous';
          }

          final maxSales = shown.isEmpty ? 1.0 : shown.map((k) => per[k]!.$2).reduce((a, b) => a > b ? a : b);
          final periodName = {'day': 'Latest day', 'week': 'This week', 'month': 'This month'}[_view]!;

          return ListView(padding: const EdgeInsets.all(16), children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'day', label: Text('Day')),
                ButtonSegment(value: 'week', label: Text('Week')),
                ButtonSegment(value: 'month', label: Text('Month')),
              ],
              selected: {_view},
              onSelectionChanged: (s) => setState(() => _view = s.first),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final e in {'all': 'All sales', ...chips}.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(e.value),
                      selected: _platform == e.key,
                      onSelected: (_) => setState(() => _platform = e.key),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            if (rows.isEmpty)
              _Section('No sales added yet', icon: Icons.point_of_sale, const [
                Text('Add your takings each day (in-store, phone and each delivery app), or upload the '
                    'sales report (CSV file) from your till or a delivery app\'s partner page. '
                    'We then show your sales by day, week and month, and how they change with our work.'),
              ])
            else ...[
              Text('$periodName · ${periodLabel(shown.last, _view)}', style: t.labelLarge),
              const SizedBox(height: 6),
              _Metrics([
                ('Sales', _money(cur, last.$2), change(last.$2, prev?.$2)),
                ('Orders', '${last.$1}', change(last.$1, prev?.$1)),
                ('Average order', last.$1 == 0 ? '-' : _money(cur, last.$2 / last.$1), ''),
              ]),
              const SizedBox(height: 12),
              _Section('Sales by ${_view == 'day' ? 'day' : _view}', icon: Icons.bar_chart, [
                SizedBox(
                  height: 180,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (final k in shown)
                      Expanded(
                        child: Tooltip(
                          message: '${periodLabel(k, _view)}: ${_money(cur, per[k]!.$2)}, ${per[k]!.$1} orders',
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                              Container(
                                height: maxSales == 0 ? 0 : 140 * per[k]!.$2 / maxSales,
                                decoration: BoxDecoration(
                                  color: k == shown.last
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context).colorScheme.primary.withOpacity(0.45),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(periodLabel(k, _view).replaceFirst('w/c ', ''),
                                  style: const TextStyle(fontSize: 9), maxLines: 1, overflow: TextOverflow.clip),
                            ]),
                          ),
                        ),
                      ),
                  ]),
                ),
              ]),
              if (byPlat.length > 1 || _platform == 'all')
                _Section('By where · ${periodLabel(shown.last, _view)}', icon: Icons.pie_chart_outline, [
                  for (final e in (byPlat.entries.toList()..sort((a, b) => b.value.$2.compareTo(a.value.$2))))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Container(width: 12, height: 12, decoration: BoxDecoration(
                            color: _platformColors[e.key] ?? Colors.grey, shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        Expanded(child: Text(orderPlatforms[e.key] ?? e.key)),
                        Text('${_money(cur, e.value.$2)} · ${e.value.$1} orders'),
                      ]),
                    ),
                ]),
              _Section('History', icon: Icons.table_rows_outlined, [
                for (final k in keys.reversed.take(24))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(child: Text(periodLabel(k, _view))),
                      SizedBox(width: 80, child: Text('${per[k]!.$1} orders', textAlign: TextAlign.right)),
                      SizedBox(width: 100, child: Text(_money(cur, per[k]!.$2), textAlign: TextAlign.right,
                          style: const TextStyle(fontWeight: FontWeight.w600))),
                    ]),
                  ),
              ]),
            ],
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
              FilledButton.icon(
                onPressed: () => _upload(cur, iso),
                icon: const Icon(Icons.upload_file),
                label: const Text('Upload report (CSV)'),
              ),
              OutlinedButton.icon(
                onPressed: () => _addDay(cur, iso),
                icon: const Icon(Icons.edit_calendar_outlined),
                label: const Text('Add a day by hand'),
              ),
            ]),
            const SizedBox(height: 8),
            Text('Live updates straight from the delivery apps switch on when they approve our partner access.',
                textAlign: TextAlign.center, style: t.bodySmall),
          ]);
        },
      ),
    );
  }
}

/// Short summary for the "Online orders and bookings" service card.
class OrdersSummaryCard extends StatelessWidget {
  const OrdersSummaryCard({super.key, required this.uid});
  final String uid;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(uid).snapshots(),
      builder: (context, uSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _user(uid).collection('orderDays').orderBy('date', descending: true).limit(400).snapshots(),
        builder: (context, snap) {
          final cur = currencyOf('${uSnap.data?.data()?['seoCountry'] ?? 'GB'}');
          final rows = (snap.data?.docs ?? const []).map((d) => d.data()).toList();
          if (rows.isEmpty) {
            return const _Note('Online order sales will show here by day, week and month. '
                'Open Online orders to add the first report.');
          }
          final latest = '${rows.first['date']}';
          final wk = _OnlineOrdersScreenState.periodOf(latest, 'week');
          final mo = latest.substring(0, 7);
          (int, double) sum(bool Function(String d) f) {
            var o = 0, s = 0.0;
            for (final r in rows.where((r) => f('${r['date']}'))) {
              o += ((r['orders'] ?? 0) as num).toInt();
              s += ((r['sales'] ?? 0) as num).toDouble();
            }
            return (o, s);
          }

          final day = sum((d) => d == latest);
          final week = sum((d) => _OnlineOrdersScreenState.periodOf(d, 'week') == wk);
          final month = sum((d) => d.startsWith(mo));
          return _Metrics([
            ('Day (${_OnlineOrdersScreenState.periodLabel(latest, 'day')})', _money(cur, day.$2), '${day.$1} orders'),
            ('This week', _money(cur, week.$2), '${week.$1} orders'),
            ('This month', _money(cur, month.$2), '${month.$1} orders'),
          ]);
        },
      ),
    );
  }
}

// ===========================================================================
// Weekly AI action plan card (top of My Services; also a client tool).
class ActionPlanCard extends StatefulWidget {
  const ActionPlanCard({super.key, this.uid});
  final String? uid;
  @override
  State<ActionPlanCard> createState() => _ActionPlanCardState();
}

class _ActionPlanCardState extends State<ActionPlanCard> {
  bool _busy = false;
  String get _id => widget.uid ?? _me();

  Future<void> _make() async {
    setState(() => _busy = true);
    try {
      await _callApi('actionPlanNow', {'uid': _id});
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(_id).snapshots(),
      builder: (context, snap) {
        final plan = (snap.data?.data()?['actionPlan'] as Map?) ?? const {};
        final items = ((plan['items'] as List?) ?? const []).map((e) => e as Map).toList();
        return Card(
          color: scheme.tertiaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Icons.flag_circle_outlined, color: scheme.onTertiaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Your 3 actions this week',
                      style: t.titleMedium?.copyWith(color: scheme.onTertiaryContainer)),
                ),
              ]),
              if (plan['at'] is Timestamp)
                Text('Made ${_when(plan['at'])} · new plan every Monday',
                    style: t.bodySmall?.copyWith(color: scheme.onTertiaryContainer)),
              const SizedBox(height: 8),
              if (items.isEmpty)
                Text('AI looks at your reviews, map ranking, posts, photos and sales, '
                    'and picks the 3 things that will bring the most customers this week.',
                    style: TextStyle(color: scheme.onTertiaryContainer))
              else
                for (var i = 0; i < items.length; i++)
                  Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      leading: CircleAvatar(radius: 14, child: Text('${i + 1}')),
                      title: Text('${items[i]['title']}',
                          style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onTertiaryContainer)),
                      childrenPadding: const EdgeInsets.only(left: 44, bottom: 8),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Why: ${items[i]['why']}', style: TextStyle(color: scheme.onTertiaryContainer)),
                        const SizedBox(height: 4),
                        Text('How: ${items[i]['how']}', style: TextStyle(color: scheme.onTertiaryContainer)),
                      ],
                    ),
                  ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _make,
                  icon: _busy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.auto_awesome, size: 18),
                  label: Text(_busy ? 'Thinking...' : (items.isEmpty ? 'Make this week\'s plan' : 'Make a new plan')),
                ),
              ),
            ]),
          ),
        );
      },
    );
  }
}

// ===========================================================================
// Multi-location groups (owner): clients that belong together, e.g. a chain.
Future<void> setClientGroup(BuildContext context, String uid, String current) async {
  final c = TextEditingController(text: current);
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Group (chain or brand)'),
      content: TextField(
        controller: c,
        maxLength: 60,
        decoration: const InputDecoration(hintText: 'e.g. Pandyas', helperText: 'Leave empty to remove from a group'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
      ],
    ),
  );
  if (r == null) return;
  try {
    await _user(uid).update({'group': r});
  } catch (e) {
    if (context.mounted) _toast(context, 'Could not save: $e');
  }
}

class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').where('group', isGreaterThan: '').snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Could not load groups: ${snap.error}'));
        final docs = snap.data?.docs ?? const [];
        final groups = <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
        for (final d in docs) {
          groups.putIfAbsent('${d.data()['group']}', () => []).add(d);
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Chains and brands with more than one location. Add a client to a group from its card in '
              'Customers (Group button). Each group gets one combined view.'),
          const SizedBox(height: 12),
          if (groups.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No groups yet.'))),
          for (final g in groups.entries) _GroupCard(name: g.key, members: g.value),
        ]);
      },
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.name, required this.members});
  final String name;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> members;
  @override
  Widget build(BuildContext context) {
    var reviews = 0, rated = 0, mapped = 0;
    var ratingSum = 0.0, mapSum = 0.0;
    for (final m in members) {
      final d = (m.data()['seoData'] as Map?) ?? const {};
      if (d['rating'] is num) {
        ratingSum += (d['rating'] as num).toDouble();
        rated++;
      }
      if (d['reviews'] is num) reviews += (d['reviews'] as num).toInt();
      if (d['mapScore'] is num) {
        mapSum += (d['mapScore'] as num).toDouble();
        mapped++;
      }
    }
    final month = DateTime.now().toIso8601String().substring(0, 7);
    return _Section('$name · ${members.length} locations', icon: Icons.store_mall_directory_outlined, [
      _Metrics([
        ('Average rating', rated == 0 ? '-' : (ratingSum / rated).toStringAsFixed(1), ''),
        ('Total reviews', '$reviews', ''),
        ('Average map score', mapped == 0 ? '-' : '${(mapSum / mapped).round()}/100', ''),
      ]),
      const SizedBox(height: 8),
      for (final m in members)
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _user(m.id).collection('orderDays').where('date', isGreaterThanOrEqualTo: '$month-01').snapshots(),
          builder: (context, os) {
            final d = (m.data()['seoData'] as Map?) ?? const {};
            var sales = 0.0;
            for (final o in os.data?.docs ?? const []) {
              sales += ((o.data()['sales'] ?? 0) as num).toDouble();
            }
            final cur = currencyOf('${m.data()['seoCountry'] ?? 'GB'}');
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${m.data()['seoBusiness'] ?? m.data()['name'] ?? 'Location'}'),
              subtitle: Text('${m.data()['seoArea'] ?? ''}\n★ ${d['rating'] ?? '-'} · ${d['reviews'] ?? 0} reviews · map ${d['mapScore'] ?? '-'}/100'
                  '${sales > 0 ? ' · online sales this month ${_money(cur, sales)}' : ''}'),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openPage(context, 'Online orders · ${m.data()['seoBusiness'] ?? ''}', OnlineOrdersScreen(uid: m.id)),
            );
          },
        ),
    ]);
  }
}

// ===========================================================================
// Website tools: review widget embed code and Google schema markup.
class WebsiteToolsScreen extends StatelessWidget {
  const WebsiteToolsScreen({super.key, this.uid});
  final String? uid;

  static String schemaFor(Map<String, dynamic> u) {
    final d = (u['seoData'] as Map?) ?? const {};
    final type = '${u['businessType'] ?? d['kind'] ?? ''}'.toLowerCase();
    final food = ['restaurant', 'takeaway', 'cafe', 'food', 'bakery', 'bar', 'pub'].any(type.contains);
    final m = <String, dynamic>{
      '@context': 'https://schema.org',
      '@type': food ? 'Restaurant' : 'LocalBusiness',
      'name': '${u['seoBusiness'] ?? u['name'] ?? ''}',
      if ('${d['address'] ?? ''}'.isNotEmpty) 'address': '${d['address']}',
      if ('${d['phone'] ?? u['phone'] ?? ''}'.isNotEmpty) 'telephone': '${d['phone'] ?? u['phone']}',
      if ('${d['website'] ?? ''}'.isNotEmpty) 'url': '${d['website']}',
      if ('${d['about'] ?? ''}'.isNotEmpty) 'description': '${d['about']}',
      if (d['placeId'] != null) 'hasMap': 'https://www.google.com/maps/place/?q=place_id:${d['placeId']}',
      if (food) 'acceptsReservations': true,
    };
    return '<script type="application/ld+json">\n${const JsonEncoder.withIndent('  ').convert(m)}\n</script>';
  }

  @override
  Widget build(BuildContext context) {
    final id = uid ?? _me();
    final t = Theme.of(context).textTheme;
    final embed = '<div id="meghna-reviews" data-c="$id"></div>\n'
        '<script src="https://orbhiker-cell.github.io/meghna-app/widget.js" async></script>';
    Widget code(String s, String what) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SelectableText(s, style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontSize: 12)),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: s));
                  _toast(context, '$what copied');
                },
                icon: const Icon(Icons.copy, size: 16, color: Colors.white70),
                label: const Text('Copy', style: TextStyle(color: Colors.white70)),
              ),
            ),
          ]),
        );
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(id).snapshots(),
      builder: (context, snap) {
        final u = snap.data?.data() ?? {};
        return ListView(padding: const EdgeInsets.all(16), children: [
          WebsiteCheckCard(uid: id, data: u),
          _Section('Google reviews on your website', icon: Icons.web_outlined, [
            const Text('Shows your Google rating, your best recent reviews and a "Write a review" button. '
                'It updates by itself every week. Paste this where you want it on your website '
                '(WordPress: add a "Custom HTML" block).'),
            const SizedBox(height: 8),
            code(embed, 'Widget code'),
          ]),
          _Section('Google business details (schema)', icon: Icons.data_object, [
            const Text('Helps Google and AI search understand your business. Paste it once in your website\'s '
                '<head> section, or ask your web person to add it.'),
            const SizedBox(height: 8),
            code(schemaFor(u), 'Schema'),
            Text('Check it at search.google.com/test/rich-results after adding.', style: t.bodySmall),
          ]),
          _Section('Links to share', icon: Icons.link, [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.rate_review_outlined),
              title: const Text('Feedback survey'),
              subtitle: Text(surveyLink(id)),
              onTap: () => Clipboard.setData(ClipboardData(text: surveyLink(id))),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.group_add_outlined),
              title: const Text('Join for offers'),
              subtitle: Text(joinLink(id)),
              onTap: () => Clipboard.setData(ClipboardData(text: joinLink(id))),
            ),
            Text('Tap a link to copy it.', style: t.bodySmall),
          ]),
        ]);
      },
    );
  }
}

// ===========================================================================
// Customer feedback (NPS survey).
String surveyLink(String uid) => 'https://orbhiker-cell.github.io/meghna-app/survey.html?c=$uid';

class FeedbackScreen extends StatelessWidget {
  const FeedbackScreen({super.key, this.uid});
  final String? uid;
  @override
  Widget build(BuildContext context) {
    final id = uid ?? _me();
    final link = surveyLink(id);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(id).collection('feedback').orderBy('at', descending: true).limit(300).snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? const [];
        final scores = docs.map((d) => d.data()['score']).whereType<num>().toList();
        final promoters = scores.where((s) => s >= 9).length;
        final detractors = scores.where((s) => s <= 6).length;
        final nps = scores.isEmpty ? null : ((promoters - detractors) * 100 / scores.length).round();
        return ListView(padding: const EdgeInsets.all(16), children: [
          _Metrics([
            ('Customer score (NPS)', nps == null ? '-' : '$nps', 'from -100 to 100'),
            ('Answers', '${scores.length}', ''),
            ('Unhappy (0-6)', '$detractors', ''),
          ]),
          const SizedBox(height: 12),
          _Section('Ask customers how you did', icon: Icons.sentiment_satisfied_alt, [
            const Text('Customers scan the QR code (on the table, receipt or bag) and score you 0 to 10. '
                'Everyone is then invited to leave a Google review. Low scores also come to you in Messages, '
                'so you can put things right.'),
            const SizedBox(height: 10),
            Center(
              child: Container(color: Colors.white, padding: const EdgeInsets.all(8), child: QrImageView(data: link, size: 150)),
            ),
            const SizedBox(height: 6),
            SelectableText(link, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
            Center(
              child: TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: link));
                  _toast(context, 'Survey link copied');
                },
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copy link'),
              ),
            ),
          ]),
          _Section('Latest feedback', icon: Icons.forum_outlined, [
            if (docs.isEmpty)
              const Text('No answers yet.')
            else
              for (final d in docs.take(50))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: ((d.data()['score'] ?? 0) as num) >= 9
                        ? Colors.green
                        : ((d.data()['score'] ?? 0) as num) <= 6
                            ? Colors.red
                            : Colors.orange,
                    child: Text('${d.data()['score']}', style: const TextStyle(color: Colors.white)),
                  ),
                  title: Text('${d.data()['comment'] ?? ''}'.isEmpty ? '(No comment)' : '${d.data()['comment']}'),
                  subtitle: Text([
                    if ('${d.data()['name'] ?? ''}'.isNotEmpty) '${d.data()['name']}',
                    if ('${d.data()['contact'] ?? ''}'.isNotEmpty) '${d.data()['contact']}',
                    if (d.data()['at'] is Timestamp) _when(d.data()['at']),
                  ].join(' · ')),
                ),
          ]),
        ]);
      },
    );
  }
}

// ===========================================================================
// Proposals with e-sign (owner and managers).
String proposalLink(String id) => 'https://orbhiker-cell.github.io/meghna-app/proposal.html?p=$id';

class ProposalsScreen extends StatelessWidget {
  const ProposalsScreen({super.key});

  static Future<void> create(BuildContext context, {String business = '', String email = '', String country = 'GB'}) async {
    final biz = TextEditingController(text: business), contact = TextEditingController();
    final mail = TextEditingController(text: email), price = TextEditingController(text: '149');
    final notes = TextEditingController();
    var plan = 'Growth';
    var iso = countryMoney.containsKey(country) ? country : 'GB';
    Map<String, dynamic>? book;
    try {
      book = (await _priceDoc.get()).data();
    } catch (_) {}
    String symbol() => planPrice(book, iso, plan.toLowerCase())?.symbol ?? (iso == 'GB' ? '£' : countryMoney[iso]?.symbol ?? '£');
    void setPrice() {
      final pp = planPrice(book, iso, plan.toLowerCase());
      if (pp != null) price.text = '${pp.price}';
    }
    setPrice();
    if (!context.mounted) return;
    final isos = countryMoney.keys.toList()..sort((a, b) => countryByIso(a).name.compareTo(countryByIso(b).name));
    final picked = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New proposal'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: biz, decoration: const InputDecoration(labelText: 'Business name')),
                TextField(controller: contact, decoration: const InputDecoration(labelText: 'Contact name (optional)')),
                TextField(controller: mail, decoration: const InputDecoration(labelText: 'Their email (optional)')),
                DropdownButtonFormField<String>(
                  value: plan,
                  decoration: const InputDecoration(labelText: 'Plan'),
                  items: const [
                    DropdownMenuItem(value: 'Basic', child: Text('Basic')),
                    DropdownMenuItem(value: 'Growth', child: Text('Growth')),
                    DropdownMenuItem(value: 'Pro', child: Text('Pro')),
                  ],
                  onChanged: (v) => setS(() {
                    plan = v ?? plan;
                    setPrice();
                  }),
                ),
                DropdownButtonFormField<String>(
                  value: iso,
                  decoration: const InputDecoration(labelText: 'Country (sets the price and currency)'),
                  items: [
                    for (final c in isos)
                      DropdownMenuItem(value: c, child: Text('${countryByIso(c).flag} ${countryByIso(c).name}')),
                  ],
                  onChanged: (v) => setS(() {
                    iso = v ?? iso;
                    setPrice();
                  }),
                ),
                TextField(
                  controller: price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                      labelText: 'Price per month',
                      prefixText: symbol(),
                      helperText: planPrice(book, iso, plan.toLowerCase()) == null
                          ? 'No price saved for this country yet (set it in Pricing)'
                          : 'From your Pricing page. You can change it for this proposal.'),
                ),
                const SizedBox(height: 10),
                const Align(alignment: Alignment.centerLeft, child: Text('Services included:')),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final s in serviceCatalog)
                    FilterChip(
                      label: Text(s.name),
                      selected: picked.contains(s.name),
                      onSelected: (on) => setS(() => on ? picked.add(s.name) : picked.remove(s.name)),
                    ),
                ]),
                TextField(controller: notes, maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Notes (e.g. first month free, results from their Health Check)')),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final p = num.tryParse(price.text.trim());
    if (biz.text.trim().isEmpty || p == null || picked.isEmpty) {
      if (context.mounted) _toast(context, 'Add the business, a price and at least one service.');
      return;
    }
    try {
      final ref = await FirebaseFirestore.instance.collection('proposals').add({
        'business': biz.text.trim(),
        'contactName': contact.text.trim(),
        'email': mail.text.trim().toLowerCase(),
        'plan': plan,
        'price': p,
        'currency': symbol(),
        'country': iso,
        'services': picked.toList(),
        'notes': notes.text.trim(),
        'status': 'sent',
        'createdBy': _myEmail(),
        'createdAt': FieldValue.serverTimestamp(),
      });
      Clipboard.setData(ClipboardData(text: proposalLink(ref.id)));
      if (context.mounted) _toast(context, 'Proposal created. Link copied, send it to the client.');
    } catch (e) {
      if (context.mounted) _toast(context, 'Could not save: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => create(context),
        icon: const Icon(Icons.add),
        label: const Text('New proposal'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('proposals').orderBy('createdAt', descending: true).limit(100).snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Could not load: ${snap.error}'));
          final docs = snap.data?.docs ?? const [];
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
            const Text('Send a proposal link. The business reads it and signs by typing their name. '
                'You see here when it is accepted.'),
            const SizedBox(height: 12),
            if (docs.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No proposals yet.'))),
            for (final d in docs)
              Card(
                child: ListTile(
                  title: Text('${d.data()['business']} · ${d.data()['plan']} ${d.data()['currency'] ?? '£'}${d.data()['price']}/month'),
                  subtitle: Text(d.data()['status'] == 'accepted'
                      ? '✅ Signed by ${d.data()['acceptedName']}${d.data()['acceptedAt'] is Timestamp ? ' · ${_when(d.data()['acceptedAt'])}' : ''}'
                      : 'Waiting for signature${d.data()['createdAt'] is Timestamp ? ' · sent ${_when(d.data()['createdAt'])}' : ''}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) {
                      final link = proposalLink(d.id);
                      if (v == 'copy') {
                        Clipboard.setData(ClipboardData(text: link));
                        _toast(context, 'Link copied');
                      } else if (v == 'wa') {
                        _openUrl(context, 'https://wa.me/?text=${Uri.encodeComponent('Here is your marketing proposal from Meghna Marketing: $link')}');
                      } else if (v == 'mail') {
                        _openUrl(context, 'mailto:${d.data()['email'] ?? ''}?subject=${Uri.encodeComponent('Your marketing proposal')}&body=${Uri.encodeComponent('Hi ${d.data()['contactName'] ?? ''},\n\nHere is your proposal from Meghna Marketing. You can read and accept it here:\n$link\n\nThanks,\nYuvaraj')}');
                      } else if (v == 'open') {
                        _openUrl(context, link);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'copy', child: Text('Copy link')),
                      PopupMenuItem(value: 'wa', child: Text('Send on WhatsApp')),
                      PopupMenuItem(value: 'mail', child: Text('Send by email')),
                      PopupMenuItem(value: 'open', child: Text('Open proposal')),
                    ],
                  ),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

// ===========================================================================
// Google Search Console card (Website and SEO report).
class SearchConsoleCard extends StatefulWidget {
  const SearchConsoleCard({super.key, required this.uid});
  final String uid;
  @override
  State<SearchConsoleCard> createState() => _SearchConsoleCardState();
}

class _SearchConsoleCardState extends State<SearchConsoleCard> {
  bool _busy = false;

  Future<void> _refresh() async {
    setState(() => _busy = true);
    try {
      await _callApi('searchConsoleNow', {'uid': widget.uid});
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connect() async {
    setState(() => _busy = true);
    try {
      final j = await _callApi('googleConnectStart', {'uid': widget.uid});
      await launchUrl(Uri.parse('${j['url']}'), webOnlyWindowName: '_self');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).snapshots(),
      builder: (context, snap) {
        final u = snap.data?.data() ?? {};
        final g = (u['gscData'] as Map?) ?? const {};
        final connected = ((u['connections'] as Map?) ?? const {})['google'] == true;
        String chg(num now, num? before) {
          if (before == null || before == 0) return '';
          final pc = ((now - before) / before * 100).round();
          return pc == 0 ? 'same as before' : '${pc > 0 ? '+' : ''}$pc% vs previous 4 weeks';
        }

        final queries = ((g['topQueries'] as List?) ?? const []).map((e) => e as Map).toList();
        final daily = ((g['daily'] as List?) ?? const []).map((e) => e as Map).toList();
        final maxC = daily.isEmpty ? 1 : daily.map((d) => (d['c'] ?? 0) as num).fold<num>(1, (a, b) => b > a ? b : a);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!connected) ...[
            const _Note('Connect Google (Connect Accounts) to see how many people find the website on Google, '
                'what they search for and how many click.'),
            if (_isStaffSide)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: _busy ? null : _connect,
                  icon: const Icon(Icons.link, size: 18),
                  label: const Text('Connect Google for this client'),
                ),
              ),
          ] else if (g.isEmpty)
            const _Note('Google is connected. Tap "Get Search Console figures" to load the last 4 weeks.')
          else ...[
            Text('Google Search, ${g['from']} to ${g['to']}', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            _Metrics([
              ('Clicks from Google', '${g['clicks']}', chg((g['clicks'] ?? 0) as num, g['prevClicks'] as num?)),
              ('Times shown', '${g['impressions']}', chg((g['impressions'] ?? 0) as num, g['prevImpressions'] as num?)),
              ('Click rate', '${g['ctr']}%', ''),
              ('Average position', '${g['position'] ?? '-'}', 'lower is better'),
            ]),
            if (daily.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 70,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final d in daily)
                    Expanded(
                      child: Tooltip(
                        message: '${d['d']}: ${d['c']} clicks, ${d['i']} shown',
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          height: 4 + 62 * ((d['c'] ?? 0) as num) / maxC,
                          color: Theme.of(context).colorScheme.primary.withOpacity(0.7),
                        ),
                      ),
                    ),
                ]),
              ),
              Text('Clicks per day', style: Theme.of(context).textTheme.bodySmall),
            ],
            if (queries.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Top searches', style: Theme.of(context).textTheme.titleSmall),
              for (final q in queries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    Expanded(child: Text('${q['q']}')),
                    Text('${q['c']} clicks · ${q['i']} shown · #${q['p']}', style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
            ],
            _SearchWins(uid: widget.uid, g: g),
            if (g['at'] is Timestamp) _Note('${g['site']} · updated ${_when(g['at'])} · refreshes every Monday'),
          ],
          if (connected && g.isEmpty && _isStaffSide)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : _connect,
                icon: const Icon(Icons.link, size: 18),
                label: const Text('Connect Google for this client'),
              ),
            ),
          if (connected)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : _refresh,
                icon: _busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh, size: 18),
                label: Text(g.isEmpty ? 'Get Search Console figures' : 'Refresh'),
              ),
            ),
        ]);
      },
    );
  }
}

// ===========================================================================
// Search wins: searches where the site shows but sits just off the top 3,
// with AI advice for each.
class _SearchWins extends StatefulWidget {
  const _SearchWins({required this.uid, required this.g});
  final String uid;
  final Map g;
  @override
  State<_SearchWins> createState() => _SearchWinsState();
}

class _SearchWinsState extends State<_SearchWins> {
  bool _busy = false;

  Future<void> _tips() async {
    setState(() => _busy = true);
    try {
      await _callApi('searchWinsAi', {'uid': widget.uid});
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wins = ((widget.g['wins'] as List?) ?? const []).map((e) => e as Map).toList();
    if (wins.isEmpty) return const SizedBox.shrink();
    final tips = {for (final t in ((widget.g['tips'] as List?) ?? const [])) '${(t as Map)['q']}': t};
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _Section('Search wins to go after', icon: Icons.trending_up, [
        const Text('These searches already show the website, but just below the top 3, where most clicks go. '
            'Moving them up is the quickest way to get more customers from Google.'),
        const SizedBox(height: 8),
        for (final w in wins)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('"${w['q']}"', style: t.titleSmall),
              Text('Position ${w['p']} · shown ${w['i']} times · ${w['c']} clicks'
                  '${(w['gain'] ?? 0) > 0 ? ' · about ${w['gain']} more clicks a month in the top 3' : ''}',
                  style: t.bodySmall),
              Text('Page: ${Uri.tryParse('${w['page']}')?.path ?? w['page']}', style: t.bodySmall),
              if (tips['${w['q']}'] case final Map tip)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.lightbulb_outline, size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text('${tip['action']}'
                            '${'${tip['where'] ?? ''}'.isEmpty ? '' : ' (${tip['where']})'}')),
                  ]),
                ),
            ]),
          ),
        const _Note('"More clicks" is a rough guide: top 3 results usually get about 15 in every 100 searches.'),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: _busy ? null : _tips,
            icon: _busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.auto_awesome, size: 18),
            label: Text(tips.isEmpty ? 'Get AI advice for each search' : 'Write new advice'),
          ),
        ),
      ]),
    );
  }
}

// ===========================================================================
// Google Analytics 4 card: visitors, where they came from, key actions.
class Ga4Card extends StatefulWidget {
  const Ga4Card({super.key, required this.uid});
  final String uid;
  @override
  State<Ga4Card> createState() => _Ga4CardState();
}

class _Ga4CardState extends State<Ga4Card> {
  bool _busy = false;

  Future<void> _run(String fn) async {
    setState(() => _busy = true);
    try {
      final j = await _callApi(fn, {'uid': widget.uid});
      if (fn == 'googleConnectStart') await launchUrl(Uri.parse('${j['url']}'), webOnlyWindowName: '_self');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).snapshots(),
      builder: (context, snap) {
        final u = snap.data?.data() ?? {};
        final a = (u['ga4Data'] as Map?) ?? const {};
        final connected = ((u['connections'] as Map?) ?? const {})['google'] == true;
        String chg(num now, num? before) {
          if (before == null || before == 0) return '';
          final pc = ((now - before) / before * 100).round();
          return pc == 0 ? 'same as before' : '${pc > 0 ? '+' : ''}$pc% vs previous 4 weeks';
        }

        final channels = ((a['channels'] as List?) ?? const []).map((e) => e as Map).toList();
        final pages = ((a['pages'] as List?) ?? const []).map((e) => e as Map).toList();
        final events = ((a['events'] as List?) ?? const []).map((e) => e as Map).toList();
        final t = Theme.of(context).textTheme;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (a.isEmpty)
            const _Note('See how many people visit the website, where they come from (Google, Maps, social, ads) '
                'and how many book, call or order. Uses Google Analytics.')
          else ...[
            Text('Website visitors, last 4 weeks', style: t.labelLarge),
            const SizedBox(height: 6),
            _Metrics([
              ('Visits', '${a['sessions']}', chg((a['sessions'] ?? 0) as num, a['prevSessions'] as num?)),
              ('People', '${a['users']}', chg((a['users'] ?? 0) as num, a['prevUsers'] as num?)),
              ('Key actions', '${a['keyEvents']}', chg((a['keyEvents'] ?? 0) as num, a['prevKeyEvents'] as num?)),
            ]),
            if (channels.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Where visitors came from', style: t.titleSmall),
              for (final c in channels)
                Row(children: [
                  Expanded(child: Text('${c['n']}')),
                  Text('${c['s']} visits${(c['k'] ?? 0) > 0 ? ' · ${c['k']} actions' : ''}', style: t.bodySmall),
                ]),
            ],
            if (events.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Key actions', style: t.titleSmall),
              for (final e in events)
                Row(children: [Expanded(child: Text('${e['n']}')), Text('${e['k']}', style: t.bodySmall)]),
            ] else if ((a['keyEvents'] ?? 0) == 0)
              const _Note('No key actions are set up in Google Analytics yet (for example booking, call or order clicks). '
                  'Setting these up shows which marketing brings real customers.'),
            if (pages.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Most visited first pages', style: t.titleSmall),
              for (final p in pages)
                Row(children: [Expanded(child: Text('${p['p']}', overflow: TextOverflow.ellipsis)), Text('${p['s']}', style: t.bodySmall)]),
            ],
            if (a['at'] is Timestamp) _Note('${a['property']} · updated ${_when(a['at'])} · refreshes every Monday'),
          ],
          Wrap(spacing: 8, children: [
            if (connected)
              TextButton.icon(
                onPressed: _busy ? null : () => _run('ga4Now'),
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(a.isEmpty ? 'Get website visitor figures' : 'Refresh'),
              ),
            if (_isStaffSide)
              TextButton.icon(
                onPressed: _busy ? null : () => _run('googleConnectStart'),
                icon: const Icon(Icons.link, size: 18),
                label: Text(connected ? 'Reconnect Google (adds Analytics)' : 'Connect Google for this client'),
              ),
          ]),
        ]);
      },
    );
  }
}

// ===========================================================================
// "What our work changed": each profile change and posted post, with Google
// clicks and times shown in the 14 days before and after.
class ProofScreen extends StatefulWidget {
  const ProofScreen({super.key, this.uid});
  final String? uid;
  @override
  State<ProofScreen> createState() => _ProofScreenState();
}

class _ProofScreenState extends State<ProofScreen> {
  int _v = 0;

  Future<void> _log(String id) async {
    final text = TextEditingController();
    var date = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Log work done'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: text,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'What was done', hintText: 'e.g. Added 20 new food photos to Google'),
            ),
            Row(children: [
              Text('Date: ${date.toIso8601String().substring(0, 10)}'),
              TextButton(
                onPressed: () async {
                  final d = await showDatePicker(
                      context: ctx, initialDate: date, firstDate: DateTime(2024), lastDate: DateTime.now());
                  if (d != null) setD(() => date = d);
                },
                child: const Text('Change'),
              ),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true || text.text.trim().isEmpty) return;
    try {
      await _user(id).collection('workLog').add({
        'text': text.text.trim(),
        'date': date.toIso8601String().substring(0, 10),
        'by': _myEmail(),
        'at': FieldValue.serverTimestamp(),
      });
      if (mounted) setState(() => _v++);
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.uid ?? _me();
    return Scaffold(
      floatingActionButton: _isStaffSide
          ? FloatingActionButton.extended(
              onPressed: () => _log(id), icon: const Icon(Icons.add), label: const Text('Log work done'))
          : null,
      body: _body(context, id),
    );
  }

  Widget _body(BuildContext context, String id) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(id).snapshots(),
      builder: (context, us) {
        final hist = (((us.data?.data() ?? {})['gscData'] as Map?)?['hist'] as Map?) ?? const {};
        return FutureBuilder<List<QuerySnapshot<Map<String, dynamic>>>>(
          future: Future.wait([
            _user(id).collection('profileChanges').orderBy('at', descending: true).limit(40).get(),
            _user(id).collection('posts').where('status', isEqualTo: 'posted').limit(200).get(),
            _user(id).collection('workLog').orderBy('date', descending: true).limit(60).get(),
          ]),
          key: ValueKey(_v),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final items = <(DateTime, String)>[];
            for (final d in snap.data![0].docs) {
              final at = d.data()['at'];
              if (at is Timestamp) items.add((at.toDate(), 'Profile change: ${d.data()['field'] ?? ''}'));
            }
            for (final d in snap.data![1].docs) {
              final dt = DateTime.tryParse('${d.data()['date'] ?? ''}');
              final topic = '${d.data()['topic'] ?? d.data()['caption'] ?? 'Post'}';
              if (dt != null) items.add((dt, 'Post: ${topic.length > 60 ? '${topic.substring(0, 60)}…' : topic}'));
            }
            for (final d in snap.data![2].docs) {
              final dt = DateTime.tryParse('${d.data()['date'] ?? ''}');
              if (dt != null) items.add((dt, 'Work: ${d.data()['text'] ?? ''}'));
            }
            items.sort((a, b) => b.$1.compareTo(a.$1));
            final days = hist.keys.map((k) => '$k').toList()..sort();
            final last = days.isEmpty ? null : DateTime.parse(days.last);
            String key(DateTime d) => d.toIso8601String().substring(0, 10);
            (double, double, int) avg(DateTime from, int n) {
              var c = 0.0, i = 0.0, k = 0;
              for (var x = 0; x < n; x++) {
                final v = hist[key(from.add(Duration(days: x)))];
                if (v is List && v.length == 2) {
                  c += (v[0] as num).toDouble();
                  i += (v[1] as num).toDouble();
                  k++;
                }
              }
              return k == 0 ? (0, 0, 0) : (c / k, i / k, k);
            }

            String pct(double a, double b) {
              if (a == 0) return b > 0 ? 'up from zero' : 'no change';
              final p = ((b - a) / a * 100).round();
              return '${p > 0 ? '+' : ''}$p%';
            }

            final t = Theme.of(context).textTheme;
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Text('Every change to the Google profile, every post and all logged work, with how many people found '
                  'the business on Google in the 2 weeks before and after.'),
              const SizedBox(height: 4),
              const _Note('Google figures arrive about 3 days late. Changes close together share the same weeks, '
                  'and seasons and holidays also move the numbers, so read this as a guide, not exact proof.'),
              if (hist.isEmpty)
                const _Note('No Google history yet. Connect Google and get the Search Console figures first.'),
              if (items.isEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: Text('No changes or posted posts yet.')),
              for (final it in items)
                Builder(builder: (context) {
                  final d0 = DateTime(it.$1.year, it.$1.month, it.$1.day);
                  final before = avg(d0.subtract(const Duration(days: 14)), 14);
                  final after = avg(d0.add(const Duration(days: 1)), 14);
                  final ready = last != null && after.$3 > 0;
                  return Card(
                    child: ListTile(
                      title: Text(it.$2),
                      subtitle: Text(!ready || before.$3 == 0
                          ? '${key(d0)} · still measuring (Google figures not in yet)'
                          : '${key(d0)} · clicks a day ${before.$1.toStringAsFixed(1)} → ${after.$1.toStringAsFixed(1)} '
                              '(${pct(before.$1, after.$1)}) · shown a day ${before.$2.toStringAsFixed(0)} → '
                              '${after.$2.toStringAsFixed(0)} (${pct(before.$2, after.$2)})'
                              '${after.$3 < 14 ? ' · ${after.$3} of 14 days so far' : ''}'),
                      leading: Icon(it.$2.startsWith('Post')
                          ? Icons.campaign_outlined
                          : it.$2.startsWith('Work')
                              ? Icons.handyman_outlined
                              : Icons.edit_note),
                    ),
                  );
                }),
              if (items.isNotEmpty) Text('Showing recent profile changes, posted posts and logged work.', style: t.bodySmall),
              const SizedBox(height: 80),
            ]);
          },
        );
      },
    );
  }
}

// ===========================================================================
// When posts go out: shared labels and the "Coming up" card clients see.
const postChannels = {
  'google': 'Google profile',
  'facebook': 'Facebook',
  'instagram': 'Instagram',
  'tiktok': 'TikTok',
  'linkedin': 'LinkedIn',
};

const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Today", "Tomorrow" or "Tue 9 Dec".
String postDayLabel(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final diff = DateTime(d.year, d.month, d.day).difference(today).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  return '${_wd[d.weekday - 1]} ${d.day} ${_mo[d.month - 1]}${d.year != now.year ? ' ${d.year}' : ''}';
}

/// "6:00 pm" from "18:00".
String postTimeLabel(String hhmm) {
  final m = RegExp(r'^(\d\d):(\d\d)$').firstMatch(hhmm);
  if (m == null) return hhmm;
  final h = int.parse(m[1]!);
  return '${h % 12 == 0 ? 12 : h % 12}:${m[2]} ${h < 12 ? 'am' : 'pm'}';
}

/// "Tue 9 Dec at 6:00 pm".
String postWhen(Map d) {
  final t = '${d['time'] ?? ''}';
  return '${postDayLabel('${d['date'] ?? ''}')}${t.isEmpty ? '' : ' at ${postTimeLabel(t)}'}';
}

String _postWhere(Map d) =>
    ((d['channels'] as List?) ?? const []).map((c) => postChannels['$c'] ?? '$c').join(', ');

class UpcomingPostsCard extends StatelessWidget {
  const UpcomingPostsCard({super.key, this.uid});
  final String? uid;

  @override
  Widget build(BuildContext context) {
    final id = uid ?? _me();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day).toIso8601String().substring(0, 10);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(id).collection('posts').where('date', isGreaterThanOrEqualTo: today).orderBy('date').limit(15).snapshots(),
      builder: (context, snap) {
        final all = (snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
            .where((d) => _isStaffSide || d.data()['status'] != 'draft')
            .toList()
          ..sort((a, b) => '${a.data()['date']} ${a.data()['time'] ?? ''}'.compareTo('${b.data()['date']} ${b.data()['time'] ?? ''}'));
        final t = Theme.of(context).textTheme;
        final scheme = Theme.of(context).colorScheme;
        final next = all.where((d) => d.data()['status'] != 'posted').toList();
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Icons.event_available, color: scheme.primary),
                const SizedBox(width: 8),
                Text('Coming up', style: t.titleMedium),
              ]),
              const SizedBox(height: 8),
              if (!snap.hasData)
                const LinearProgressIndicator()
              else if (next.isEmpty)
                const Text('No posts are booked yet. Your team will add them to the calendar.')
              else ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(12)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Next post', style: t.labelMedium?.copyWith(color: scheme.onPrimaryContainer)),
                    Text(postWhen(next.first.data()), style: t.titleLarge?.copyWith(color: scheme.onPrimaryContainer)),
                    Text('${next.first.data()['topic'] ?? ''}',
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: scheme.onPrimaryContainer)),
                    if (_postWhere(next.first.data()).isNotEmpty)
                      Text('On ${_postWhere(next.first.data())}', style: t.bodySmall?.copyWith(color: scheme.onPrimaryContainer)),
                  ]),
                ),
                const SizedBox(height: 8),
                for (final d in all.skip(all.indexOf(next.first) + 1).take(6))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: d.data()['photoUrl'] != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.network('${d.data()['photoUrl']}', width: 40, height: 40, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Icon(Icons.image_outlined)))
                        : const Icon(Icons.campaign_outlined),
                    title: Text(postWhen(d.data()), style: t.titleSmall),
                    subtitle: Text(
                        '${d.data()['topic'] ?? ''}${_postWhere(d.data()).isEmpty ? '' : '\n${_postWhere(d.data())}'}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    trailing: Text(_statusText['${d.data()['status']}'] ?? '',
                        style: t.bodySmall?.copyWith(color: _statusColor('${d.data()['status']}'))),
                    onTap: () => const ['github', 'repo'].contains(d.data()['source'])
                        ? _toast(context, 'This post is booked in the posting schedule and will go out automatically.')
                        : _editPost(context, id, d.id, d.data()),
                  ),
                if (next.any((d) => d.data()['status'] == 'review'))
                  const _Note('Posts marked "Waiting for approval" need your OK. Tap one to approve it or ask for changes.'),
                _AutoApproveSwitch(uid: id),
              ],
            ]),
          ),
        );
      },
    );
  }
}

/// Client choice: posts our team made go out by themselves if not answered within 24 hours.
class _AutoApproveSwitch extends StatelessWidget {
  const _AutoApproveSwitch({required this.uid});
  final String uid;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(uid).snapshots(),
      builder: (context, snap) {
        final on = snap.data?.data()?['autoApprove'] == true;
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: on,
          title: const Text('Auto-approve after 24 hours'),
          subtitle: const Text('Posts our team writes go out on their date if you have not answered within 24 hours. '
              'You can still edit or stop any post before then.'),
          onChanged: (v) async {
            try {
              await _user(uid).set({'autoApprove': v}, SetOptions(merge: true));
              await logActivity(uid, v ? 'Auto-approve switched on.' : 'Auto-approve switched off.');
            } catch (e) {
              if (context.mounted) _toast(context, _err(e));
            }
          },
        );
      },
    );
  }
}

// ===========================================================================
// How to plan a client's posts in the shared GitHub repo (meghna-clients).
String githubSlug(String name) {
  final s = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return s.isEmpty ? 'client' : (s.length > 40 ? s.substring(0, 40) : s);
}

Future<void> showGithubSetup(BuildContext context, String uid, String name) {
  final slug = githubSlug(name);
  final line = '"$slug": "$uid"';
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('GitHub schedule · $name'),
      content: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          const Text('Plan this client\'s posts in the private GitHub repo "meghna-clients". '
              'They show in the client\'s app, and approved posts go to their Google profile at the set time.'),
          const SizedBox(height: 12),
          const Text('1. Add this line to clients.json (once):'),
          SelectableText(line, style: const TextStyle(fontFamily: 'monospace')),
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: line));
              _toast(ctx, 'Copied');
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy line'),
          ),
          const SizedBox(height: 8),
          Text('2. For each post, add a folder:\nclients/$slug/scheduled/2026-12-24_1800-christmas-offer/'),
          const SizedBox(height: 4),
          const Text('with a photo (1.jpg) and the caption (caption.txt). The folder name is the date and time (UK time).'),
          const SizedBox(height: 8),
          const Text('3. That\'s it. The app updates within minutes, and again every hour.'),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ),
  );
}

// ===========================================================================
// Country pricing. The owner sets UK prices once; every other country gets a
// suggested local price (UK price x local price level x today's exchange
// rate, rounded), which the owner can change. Saved in pricing/plans.
class CountryMoney {
  const CountryMoney(this.code, this.symbol, this.level);
  final String code; // ISO currency code, for exchange rates
  final String symbol; // shown before the amount
  final double level; // rough price level compared with the UK (UK = 1.0)
}

/// Rough price levels (UK = 1.0), based on how far money goes in each country.
/// Only a starting point for suggestions; the owner sets the real prices.
const countryMoney = <String, CountryMoney>{
  'GB': CountryMoney('GBP', '£', 1.00), 'IE': CountryMoney('EUR', '€', 1.05),
  'US': CountryMoney('USD', '\$', 1.10), 'CA': CountryMoney('CAD', 'C\$', 0.95),
  'AU': CountryMoney('AUD', 'A\$', 1.00), 'NZ': CountryMoney('NZD', 'NZ\$', 0.95),
  'DE': CountryMoney('EUR', '€', 0.95), 'FR': CountryMoney('EUR', '€', 0.95),
  'NL': CountryMoney('EUR', '€', 1.00), 'BE': CountryMoney('EUR', '€', 0.95),
  'AT': CountryMoney('EUR', '€', 0.95), 'LU': CountryMoney('EUR', '€', 1.15),
  'FI': CountryMoney('EUR', '€', 1.00), 'ES': CountryMoney('EUR', '€', 0.75),
  'IT': CountryMoney('EUR', '€', 0.85), 'PT': CountryMoney('EUR', '€', 0.70),
  'GR': CountryMoney('EUR', '€', 0.70), 'CH': CountryMoney('CHF', 'CHF ', 1.40),
  'SE': CountryMoney('SEK', 'kr ', 0.95), 'NO': CountryMoney('NOK', 'kr ', 1.10),
  'DK': CountryMoney('DKK', 'kr ', 1.10), 'PL': CountryMoney('PLN', 'zł ', 0.55),
  'CZ': CountryMoney('CZK', 'Kč ', 0.65), 'HU': CountryMoney('HUF', 'Ft ', 0.55),
  'RO': CountryMoney('RON', 'lei ', 0.50), 'TR': CountryMoney('TRY', '₺', 0.40),
  'AE': CountryMoney('AED', 'AED ', 0.80), 'SA': CountryMoney('SAR', 'SAR ', 0.65),
  'QA': CountryMoney('QAR', 'QAR ', 0.80), 'KW': CountryMoney('KWD', 'KWD ', 0.75),
  'IN': CountryMoney('INR', '₹', 0.25), 'LK': CountryMoney('LKR', 'Rs ', 0.30),
  'PK': CountryMoney('PKR', 'Rs ', 0.20), 'BD': CountryMoney('BDT', '৳', 0.25),
  'NP': CountryMoney('NPR', 'Rs ', 0.25), 'SG': CountryMoney('SGD', 'S\$', 0.95),
  'MY': CountryMoney('MYR', 'RM ', 0.40), 'TH': CountryMoney('THB', '฿', 0.40),
  'PH': CountryMoney('PHP', '₱', 0.40), 'ID': CountryMoney('IDR', 'Rp ', 0.35),
  'JP': CountryMoney('JPY', '¥', 0.75), 'KR': CountryMoney('KRW', '₩', 0.75),
  'CN': CountryMoney('CNY', '¥', 0.55), 'HK': CountryMoney('HKD', 'HK\$', 0.85),
  'ZA': CountryMoney('ZAR', 'R', 0.45), 'NG': CountryMoney('NGN', '₦', 0.25),
  'KE': CountryMoney('KES', 'KSh ', 0.35), 'EG': CountryMoney('EGP', 'E£', 0.25),
  'MX': CountryMoney('MXN', 'MX\$', 0.55), 'BR': CountryMoney('BRL', 'R\$', 0.50),
};

const planOrder = ['basic', 'growth', 'pro'];
const defaultUkPrices = {'basic': 29, 'growth': 59, 'pro': 99};

DocumentReference<Map<String, dynamic>> get _priceDoc => FirebaseFirestore.instance.collection('pricing').doc('plans');

/// Rounds to a tidy local price: 9 → 9, 47 → 45, 3,480 → 3,500, 182,300 → 182,500.
num tidyPrice(double v) {
  if (v <= 0) return 0;
  final step = v < 20 ? 1 : v < 200 ? 5 : v < 2000 ? 10 : v < 20000 ? 100 : v < 200000 ? 500 : 5000;
  return (v / step).round() * step;
}

/// Today's exchange rates from the pound (free public source, no key).
Future<Map<String, double>> gbpRates() async {
  try {
    final r = await http.get(Uri.parse('https://open.er-api.com/v6/latest/GBP')).timeout(const Duration(seconds: 15));
    final j = jsonDecode(r.body);
    return {for (final e in ((j['rates'] as Map?) ?? const {}).entries) '${e.key}': (e.value as num).toDouble()};
  } catch (_) {
    return const {};
  }
}

/// The saved price for a plan in a country, or null if none is set.
({String symbol, num price})? planPrice(Map<String, dynamic>? book, String iso, String plan) {
  if (book == null) return null;
  final c = ((book['countries'] as Map?) ?? const {})[iso] as Map?;
  if (c != null && c[plan] is num) return (symbol: '${c['symbol'] ?? countryMoney[iso]?.symbol ?? ''}', price: c[plan] as num);
  if (iso == 'GB') {
    final b = ((book['base'] as Map?) ?? const {})[plan];
    if (b is num) return (symbol: '£', price: b);
  }
  return null;
}

class PricingScreen extends StatefulWidget {
  const PricingScreen({super.key});
  @override
  State<PricingScreen> createState() => _PricingScreenState();
}

class _PricingScreenState extends State<PricingScreen> {
  Map<String, double> _rates = const {};
  bool _loading = true, _saving = false;
  final _base = {for (final p in planOrder) p: TextEditingController()};
  final Map<String, Map<String, TextEditingController>> _c = {};
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([_priceDoc.get(), gbpRates()]);
    final book = (results[0] as DocumentSnapshot<Map<String, dynamic>>).data() ?? {};
    _rates = results[1] as Map<String, double>;
    final base = (book['base'] as Map?) ?? const {};
    for (final p in planOrder) {
      _base[p]!.text = '${base[p] ?? defaultUkPrices[p]}';
    }
    final saved = (book['countries'] as Map?) ?? const {};
    for (final iso in countryMoney.keys) {
      if (iso == 'GB') continue;
      final s = (saved[iso] as Map?) ?? const {};
      _c[iso] = {for (final p in planOrder) p: TextEditingController(text: s[p] is num ? '${s[p]}' : '')};
    }
    if (mounted) setState(() => _loading = false);
  }

  num? _suggest(String iso, String plan) {
    final m = countryMoney[iso];
    final uk = num.tryParse(_base[plan]!.text.trim());
    final rate = _rates[m?.code ?? ''];
    if (m == null || uk == null || rate == null) return null;
    return tidyPrice(uk * m.level * rate);
  }

  void _fillSuggested({bool onlyEmpty = true}) {
    setState(() {
      for (final iso in _c.keys) {
        for (final p in planOrder) {
          final s = _suggest(iso, p);
          if (s != null && (!onlyEmpty || _c[iso]![p]!.text.trim().isEmpty)) _c[iso]![p]!.text = '$s';
        }
      }
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final base = <String, num>{};
      for (final p in planOrder) {
        final v = num.tryParse(_base[p]!.text.trim());
        if (v == null || v < 0) throw Exception('Check the UK price for ${planNames[p]}.');
        base[p] = v;
      }
      final countries = <String, dynamic>{};
      for (final e in _c.entries) {
        final row = <String, dynamic>{'symbol': countryMoney[e.key]!.symbol, 'currency': countryMoney[e.key]!.code};
        var any = false;
        for (final p in planOrder) {
          final v = num.tryParse(e.value[p]!.text.trim());
          if (v != null && v >= 0) {
            row[p] = v;
            any = true;
          }
        }
        if (any) countries[e.key] = row;
      }
      await _priceDoc.set({'base': base, 'countries': countries, 'updatedAt': FieldValue.serverTimestamp(), 'by': _myEmail()});
      if (mounted) _toast(context, 'Prices saved for ${countries.length + 1} countries.');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final t = Theme.of(context).textTheme;
    final list = _c.keys
        .where((iso) => _q.isEmpty || countryByIso(iso).name.toLowerCase().contains(_q.toLowerCase()))
        .toList()
      ..sort((a, b) => countryByIso(a).name.compareTo(countryByIso(b).name));
    Widget priceField(TextEditingController c, String prefix, String? hint) => SizedBox(
          width: 110,
          child: TextField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(isDense: true, prefixText: prefix, hintText: hint, border: const OutlineInputBorder()),
          ),
        );
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: _saving ? null : _save,
        icon: const Icon(Icons.save),
        label: const Text('Save prices'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
        const LaunchCard(),
        const AiEngineCard(),
        const ServicePricesCard(),
        const PayWaysCard(),
        const Text('Set your monthly plan prices per country. Clients and proposals use the price for the client\'s country.'),
        const SizedBox(height: 12),
        Text('🇬🇧 United Kingdom (your base prices)', style: t.titleMedium),
        const SizedBox(height: 6),
        Wrap(spacing: 12, runSpacing: 8, children: [
          for (final p in planOrder)
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(planNames[p]!, style: t.labelMedium),
              priceField(_base[p]!, '£', null),
            ]),
        ]),
        const SizedBox(height: 12),
        _Note(_rates.isEmpty
            ? 'Could not load today\'s exchange rates, so there are no suggestions. You can still type prices.'
            : 'Suggestions = UK price, adjusted for local prices, converted at today\'s exchange rate and rounded. '
                'Grey numbers are suggestions; type a price to set it.'),
        Wrap(spacing: 8, children: [
          FilledButton.tonalIcon(
            onPressed: _rates.isEmpty ? null : () => _fillSuggested(),
            icon: const Icon(Icons.auto_fix_high, size: 18),
            label: const Text('Fill empty countries with suggestions'),
          ),
          TextButton(
            onPressed: _rates.isEmpty ? null : () => _fillSuggested(onlyEmpty: false),
            child: const Text('Reset all to suggestions'),
          ),
        ]),
        const SizedBox(height: 8),
        TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Find a country', isDense: true),
          onChanged: (v) => setState(() => _q = v.trim()),
        ),
        const SizedBox(height: 8),
        for (final iso in list)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${countryByIso(iso).flag} ${countryByIso(iso).name} · ${countryMoney[iso]!.code}',
                    style: t.titleSmall),
                const SizedBox(height: 6),
                Wrap(spacing: 12, runSpacing: 8, children: [
                  for (final p in planOrder)
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(planNames[p]!, style: t.labelMedium),
                      priceField(_c[iso]![p]!, countryMoney[iso]!.symbol, _suggest(iso, p)?.toString()),
                    ]),
                ]),
              ]),
            ),
          ),
        const _Note('Countries not listed here use your UK prices in pounds until you add them.'),
      ]),
    );
  }
}

// ============================================================ Free trial
// Every client gets 60 days free. After that the app asks them to start a
// paid plan. The owner marks a client as paid (or adds days) on their card.
const trialDays = 60;

class TrialInfo {
  const TrialInfo(this.state, this.daysLeft, this.ends);
  final String state; // 'paid', 'trial' or 'ended'
  final int daysLeft;
  final DateTime ends;
  bool get ended => state == 'ended';
  bool get onTrial => state == 'trial';
}

TrialInfo trialOf(Map<String, dynamic>? d) {
  final data = d ?? const {};
  final now = DateTime.now();
  final ends = data['trialEnds'] is Timestamp
      ? (data['trialEnds'] as Timestamp).toDate()
      : now.add(const Duration(days: trialDays)); // set by the server within a day
  watchLaunch();
  if (!paymentsLive.value || data['paid'] == true || data['managed'] == true) return TrialInfo('paid', 0, ends);
  if (!now.isBefore(ends)) return TrialInfo('ended', 0, ends);
  final left = (ends.difference(now).inHours / 24).ceil();
  return TrialInfo('trial', left, ends);
}

String _dayMonth(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

/// The monthly price of the client's plan in their own currency, with the
/// card and currency-conversion fees for their country (worked out by the server,
/// the same amount the payment page charges).
class _TrialPrice extends StatefulWidget {
  const _TrialPrice({required this.data, this.style});
  final Map<String, dynamic> data;
  final TextStyle? style;
  @override
  State<_TrialPrice> createState() => _TrialPriceState();
}

class _TrialPriceState extends State<_TrialPrice> {
  late final Future<Map<String, dynamic>> _q = _callApi('payQuote', {'plan': '${widget.data['plan'] ?? 'basic'}'});
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _q,
      builder: (context, snap) {
        final q = snap.data;
        if (q == null) return const SizedBox.shrink();
        final sym = '${q['symbol']}';
        return Text(
          '${q['planName']}: $sym${q['total']} a month\n'
          '${q['items'] is List ? '${(q['items'] as List).map((e) => '${serviceCatalog.where((x) => x.id == (e as Map)['id']).map((x) => x.name).firstOrNull ?? e['id']} $sym${e['price']}').join(' · ')}\n' : ''}'
          '($sym${q['base']} plan + $sym${q['fees']} card and currency fees for your country)',
          style: widget.style,
          textAlign: TextAlign.center,
        );
      },
    );
  }
}

/// Client home: how many free days are left.
class TrialCard extends StatelessWidget {
  const TrialCard({super.key});
  @override
  Widget build(BuildContext context) {
    watchLaunch();
    attachReferral();
    return ValueListenableBuilder<bool>(
      valueListenable: paymentsLive,
      builder: (context, live, _) => live ? _trialCard(context) : const SizedBox.shrink(),
    );
  }

  Widget _trialCard(BuildContext context) {
    final uid = _me();
    if (uid.isEmpty || _isStaffSide) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(uid).snapshots(),
      builder: (context, snap) {
        final data = snap.data?.data();
        if (data == null) return const SizedBox.shrink();
        final tr = trialOf(data);
        if (!tr.onTrial) return const SizedBox.shrink();
        final cs = Theme.of(context).colorScheme;
        final soon = tr.daysLeft <= 7;
        final used = (trialDays - tr.daysLeft).clamp(0, trialDays);
        return Card(
          color: soon ? cs.errorContainer : cs.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.card_giftcard),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                      'Free trial: ${tr.daysLeft} ${tr.daysLeft == 1 ? 'day' : 'days'} left',
                      style: Theme.of(context).textTheme.titleMedium),
                ),
              ]),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: used / trialDays),
              const SizedBox(height: 8),
              Text('Everything is free until ${_dayMonth(tr.ends)}. '
                  'After that, keep it going with a monthly plan.'),
              _TrialPrice(data: data, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: () => openPage(context, 'Plans', const PlansScreen()),
                  icon: const Icon(Icons.workspace_premium_outlined),
                  label: const Text('See plans and subscribe'),
                ),
                if (soon)
                  OutlinedButton.icon(
                    onPressed: () => openWhatsApp(
                        'Hi, my free trial ends on ${_dayMonth(tr.ends)}. I would like to start my plan.'),
                    icon: const Icon(Icons.chat),
                    label: const Text('Ask on WhatsApp'),
                  ),
              ]),
            ]),
          ),
        );
      },
    );
  }
}

/// Shown instead of the app once the 60 free days are over and not paid.
class TrialEndedScreen extends StatelessWidget {
  const TrialEndedScreen({super.key, required this.data});
  final Map<String, dynamic> data;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.card_giftcard, size: 64),
            const SizedBox(height: 12),
            Text('Your $trialDays free days have ended',
                style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            const Text(
              'Thank you for trying Meghna Marketing. Your posts, reports and '
              'review work are paused for now. Start a monthly plan and '
              'everything switches straight back on, with nothing lost.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            _TrialPrice(data: data, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => Scaffold(appBar: AppBar(title: const Text('Plans')), body: const PlansScreen()))),
              icon: const Icon(Icons.workspace_premium_outlined),
              label: const Text('Choose a plan and start now'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => openWhatsApp('Hi, my free trial has ended. I would like to start my plan.'),
              icon: const Icon(Icons.chat),
              label: const Text('Start my plan on WhatsApp'),
            ),
            TextButton(
              onPressed: () => FirebaseAuth.instance.signOut(),
              child: const Text('Sign out'),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Owner/team view of a client's trial, with owner controls.
class TrialAdminRow extends StatelessWidget {
  const TrialAdminRow({super.key, required this.uid, required this.data});
  final String uid;
  final Map<String, dynamic> data;
  @override
  Widget build(BuildContext context) {
    final tr = trialOf(data);
    final label = switch (tr.state) {
      'paid' => data['managed'] == true && data['paid'] != true ? 'Managed (no trial)' : 'Paid',
      'ended' => 'Trial ended ${_dayMonth(tr.ends)}',
      _ => 'Free trial · ${tr.daysLeft} days left',
    };
    final color = switch (tr.state) {
      'paid' => Colors.green,
      'ended' => Colors.red,
      _ => tr.daysLeft <= 7 ? Colors.orange : Colors.blue,
    };
    Future<void> save(Map<String, Object> v, String note) async {
      try {
        await _user(uid).update(v);
        await logActivity(uid, note);
      } catch (e) {
        if (context.mounted) _toast(context, 'Could not save: $e');
      }
    }

    return Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Chip(
        avatar: Icon(Icons.card_giftcard, size: 18, color: color),
        label: Text(label, style: TextStyle(color: color)),
      ),
      if (isAdmin() && data['managed'] != true) ...[
        Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('Paid'),
          Switch(
            value: data['paid'] == true,
            onChanged: (on) => save({'paid': on}, on ? 'Marked as paid.' : 'Marked as not paid.'),
          ),
        ]),
        if (data['paid'] != true)
          TextButton.icon(
            icon: const Icon(Icons.more_time, size: 18),
            label: const Text('+30 days'),
            onPressed: () {
              final base = tr.ended ? DateTime.now() : tr.ends;
              save({'trialEnds': Timestamp.fromDate(base.add(const Duration(days: 30)))},
                  'Free trial extended to ${_dayMonth(base.add(const Duration(days: 30)))}.');
            },
          ),
      ],
    ]);
  }
}

// ============================================================ Google onboarding
// After a client connects Google: we read their Business Profile, they pick
// services, the first round of work runs, and they see their first results.
bool needsOnboarding(Map<String, dynamic>? d) {
  final ob = d?['onboard'];
  if (ob is! Map || d?['onboardSeen'] == true) return false;
  return const ['reading', 'choose', 'working', 'done'].contains(ob['stage']);
}

class GoogleOnboardScreen extends StatefulWidget {
  const GoogleOnboardScreen({super.key, required this.data});
  final Map<String, dynamic> data;
  @override
  State<GoogleOnboardScreen> createState() => _GoogleOnboardScreenState();
}

class _GoogleOnboardScreenState extends State<GoogleOnboardScreen> {
  static const _suggested = ['google_profile', 'review_replies', 'more_reviews', 'maps_ranking'];
  late final Set<String> _chosen = {
    ...(((widget.data['services'] as List?) ?? const []).cast<String>()),
  };
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (_chosen.isEmpty) _chosen.addAll(_suggested);
  }

  Map get _ob => (widget.data['onboard'] as Map?) ?? const {};

  Future<void> _finish() async {
    try {
      await _user(_me()).update({'onboardSeen': true});
    } catch (e) {
      if (mounted) _toast(context, 'Could not continue: $e');
    }
  }

  Future<void> _start() async {
    if (_chosen.isEmpty) {
      _toast(context, 'Please choose at least one service.');
      return;
    }
    setState(() => _busy = true);
    try {
      await _user(_me()).set({
        'services': _chosen.toList(),
        'servicesUpdated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await _callApi('startWork', {});
    } catch (e) {
      if (mounted) _toast(context, 'Could not start: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stage = '${_ob['stage']}';
    final body = switch (stage) {
      'reading' => _reading(context),
      'choose' => _choose(context),
      'working' => _working(context),
      _ => _results(context),
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Setting up your marketing')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            _StepDots(stage: stage),
            const SizedBox(height: 16),
            ...body,
          ]),
        ),
      ),
    );
  }

  List<Widget> _reading(BuildContext context) => [
        const SizedBox(height: 40),
        const Center(child: CircularProgressIndicator()),
        const SizedBox(height: 16),
        Text('Reading your Google Business Profile…',
            textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        const Text('Name, address, category and website. This takes a few seconds.',
            textAlign: TextAlign.center),
      ];

  Widget _profileCard(BuildContext context) {
    final p = _ob['profile'];
    if (p is! Map) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.info_outline),
          title: Text('We could not read your Business Profile automatically'),
          subtitle: Text('No problem: our team will check it by hand.'),
        ),
      );
    }
    final lines = [p['category'], p['address'], p['website']]
        .where((e) => e != null && '$e'.isNotEmpty)
        .join('\n');
    return Card(
      child: ListTile(
        leading: const Icon(Icons.storefront, size: 36),
        title: Text('${p['title']}', style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(lines),
        trailing: const Icon(Icons.check_circle, color: Colors.green),
      ),
    );
  }

  List<Widget> _choose(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return [
      Text('We found your business', style: t.titleLarge),
      const SizedBox(height: 8),
      _profileCard(context),
      const SizedBox(height: 16),
      Text('What would you like us to do?', style: t.titleLarge),
      const Text('We have ticked the most popular ones. Change them as you like.'),
      const SizedBox(height: 8),
      for (final s in serviceCatalog)
        CheckboxListTile(
          value: _chosen.contains(s.id),
          onChanged: (v) => setState(() => v == true ? _chosen.add(s.id) : _chosen.remove(s.id)),
          secondary: Icon(s.icon),
          title: Text(s.name),
          subtitle: Text(s.description),
        ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: _busy ? null : _start,
        icon: const Icon(Icons.rocket_launch),
        label: Text(_busy ? 'Starting…' : 'Start work (${_chosen.length} chosen)'),
      ),
    ];
  }

  List<Widget> _working(BuildContext context) {
    final steps = (_ob['steps'] as Map?) ?? const {};
    Widget row(String key, String label) {
      final s = '${steps[key] ?? 'waiting'}';
      final icon = switch (s) {
        'ok' => const Icon(Icons.check_circle, color: Colors.green),
        'failed' => const Icon(Icons.error_outline, color: Colors.orange),
        'skipped' => const Icon(Icons.remove_circle_outline, color: Colors.grey),
        'running' => const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
        _ => const Icon(Icons.radio_button_unchecked, color: Colors.grey),
      };
      final note = switch (s) {
        'failed' => 'We will try again later',
        'skipped' => 'Not available yet',
        _ => null,
      };
      return ListTile(leading: icon, title: Text(label), subtitle: note == null ? null : Text(note));
    }

    return [
      Text('Working on it', style: Theme.of(context).textTheme.titleLarge),
      const Text('Your first results usually take 2 to 5 minutes. '
          'You can leave this screen; the work carries on.'),
      const SizedBox(height: 8),
      if (_ob['autoServices'] == true)
        Card(
          child: ListTile(
            leading: const Icon(Icons.auto_mode),
            title: const Text('We switched on your core services'),
            subtitle: const Text('Google profile care, review replies, more reviews, Maps ranking and '
                'website SEO. You can change them any time in My Services.'),
          ),
        ),
      row('profile', 'Reading your Google profile'),
      row('seo', 'Google Maps ranking grid, reviews and competitors'),
      row('search', 'Website visits and Google searches'),
      row('profileFix', 'Google profile fixes: description, categories, services'),
      row('ai', 'Checking if AI search (ChatGPT-style answers) recommends you'),
      row('plan', 'Your first action plan'),
      const SizedBox(height: 12),
      OutlinedButton(onPressed: _finish, child: const Text('Carry on in the background')),
    ];
  }

  List<Widget> _results(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final seo = (widget.data['seoData'] as Map?) ?? const {};
    final gsc = (widget.data['gscData'] as Map?) ?? const {};
    final plan = (((widget.data['actionPlan'] as Map?) ?? const {})['items'] as List?) ?? const [];
    Widget tile(IconData i, String label, String value, [String? note]) => Card(
          child: ListTile(
            leading: Icon(i, size: 32),
            title: Text(value, style: t.headlineSmall),
            subtitle: Text(note == null ? label : '$label\n$note'),
          ),
        );
    return [
      Text('Your first results 🎉', style: t.headlineSmall),
      const Text('Here is where you stand today. We will track these every week.'),
      const SizedBox(height: 12),
      if (seo['profileScore'] != null)
        tile(Icons.storefront, 'Google profile score', '${seo['profileScore']}/100'),
      if (seo['mapScore'] != null)
        tile(Icons.map, 'Google Maps visibility', '${seo['mapScore']}/100',
            seo['total'] != null ? 'Top 3 in ${seo['top3'] ?? 0} of ${seo['total']} map spots' : null),
      if (seo['rating'] != null)
        tile(Icons.star, 'Google rating', '${seo['rating']} ⭐', '${seo['reviews'] ?? 0} reviews'),
      if ((widget.data['aiVisibility'] as Map?)?['score'] != null)
        tile(Icons.auto_awesome, 'Recommended by AI search', '${(widget.data['aiVisibility'] as Map)['score']}%',
            'How often AI answers name your business'),
      if ((((widget.data['aiProfile'] as Map?)?['fixes']) as List?)?.isNotEmpty == true)
        tile(Icons.build_circle_outlined, 'Google profile fixes found',
            '${((widget.data['aiProfile'] as Map)['fixes'] as List).length}', 'See them in Profile editor'),
      if (gsc['clicks'] != null)
        tile(Icons.search, 'Clicks from Google search (last 28 days)', '${gsc['clicks']}',
            '${gsc['impressions'] ?? 0} times your site was shown'),
      if (plan.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('Your first 3 actions', style: t.titleMedium),
        for (final (i, it) in plan.take(3).indexed)
          ListTile(
            leading: CircleAvatar(child: Text('${i + 1}')),
            title: Text('${(it as Map)['title'] ?? ''}'),
          ),
      ],
      if (seo.isEmpty && gsc.isEmpty && plan.isEmpty)
        const Card(
          child: ListTile(
            leading: Icon(Icons.hourglass_bottom),
            title: Text('Your results are still being prepared'),
            subtitle: Text('They will appear in My Services shortly.'),
          ),
        ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: _finish,
        icon: const Icon(Icons.dashboard),
        label: const Text('Go to my dashboard'),
      ),
    ];
  }
}

class _StepDots extends StatelessWidget {
  const _StepDots({required this.stage});
  final String stage;
  @override
  Widget build(BuildContext context) {
    const names = ['Read profile', 'Choose services', 'Work', 'Results'];
    final at = switch (stage) { 'reading' => 0, 'choose' => 1, 'working' => 2, _ => 3 };
    const names2 = ['Read profile', 'Services on', 'Work', 'Results'];
    final cs = Theme.of(context).colorScheme;
    return Row(children: [
      for (var i = 0; i < names.length; i++)
        Expanded(
          child: Column(children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: i <= at ? cs.primary : cs.surfaceContainerHighest,
              child: i < at
                  ? Icon(Icons.check, size: 14, color: cs.onPrimary)
                  : Text('${i + 1}', style: TextStyle(fontSize: 12, color: i <= at ? cs.onPrimary : null)),
            ),
            const SizedBox(height: 4),
            Text(names2[i], style: Theme.of(context).textTheme.labelSmall, textAlign: TextAlign.center),
          ]),
        ),
    ]);
  }
}

// ============================================================ Order apps by country
// The online-order apps used in each country, with the partner log-in and
// join pages, so each client sees the right apps for where they trade.
class OrderApp {
  const OrderApp(this.id, this.name, this.login, [this.join, this.note]);
  final String id, name, login;
  final String? join, note;
}

const orderAppsById = <String, OrderApp>{
  'ubereats': OrderApp('ubereats', 'Uber Eats', 'https://merchants.ubereats.com/manager', 'https://merchants.ubereats.com/'),
  'deliveroo': OrderApp('deliveroo', 'Deliveroo', 'https://restaurants.deliveroo.com/', 'https://restaurants.deliveroo.com/'),
  'justeat': OrderApp('justeat', 'Just Eat', 'https://partner.just-eat.co.uk/', 'https://restaurants.just-eat.co.uk/'),
  'doordash': OrderApp('doordash', 'DoorDash', 'https://merchants.doordash.com/login', 'https://get.doordash.com/'),
  'grubhub': OrderApp('grubhub', 'Grubhub', 'https://restaurant.grubhub.com/', 'https://get.grubhub.com/'),
  'menulog': OrderApp('menulog', 'Menulog', 'https://partneressentials.menulog.com.au/'),
  'swiggy': OrderApp('swiggy', 'Swiggy', 'https://partner.swiggy.com/login', 'https://partner.swiggy.com/login'),
  'zomato': OrderApp('zomato', 'Zomato', 'https://www.zomato.com/', null,
      'To join, tap "Add restaurant" at the bottom of the Zomato page.'),
  'talabat': OrderApp('talabat', 'talabat', 'https://apps.apple.com/app/talabat-portal/id6448633451', null,
      'Partners manage orders in the talabat portal app.'),
  'grab': OrderApp('grab', 'GrabFood', 'https://merchant.grab.com/', 'https://www.grab.com/merchant/food/'),
  'foodpanda': OrderApp('foodpanda', 'foodpanda', 'https://foodpanda.portal.restaurant/'),
  'wolt': OrderApp('wolt', 'Wolt', 'https://merchant.wolt.com/', 'https://merchant.wolt.com/'),
  'glovo': OrderApp('glovo', 'Glovo', 'https://sell.glovoapp.com/', 'https://sell.glovoapp.com/'),
  'boltfood': OrderApp('boltfood', 'Bolt Food', 'https://partners.food.bolt.eu/', 'https://bolt.eu/en/food/partners/'),
  'chowdeck': OrderApp('chowdeck', 'Chowdeck', 'https://chowdeck.com/', 'https://chowdeck.com/'),
  'pathao': OrderApp('pathao', 'Pathao Food', 'https://pathao.com/', 'https://pathao.com/'),
  'foodmandu': OrderApp('foodmandu', 'Foodmandu', 'https://foodmandu.com/', 'https://foodmandu.com/'),
  'gofood': OrderApp('gofood', 'GoFood', 'https://gobiz.co.id/', 'https://www.gojek.com/gobiz/'),
  'lineman': OrderApp('lineman', 'LINE MAN', 'https://lineman.line.me/', 'https://lineman.line.me/'),
  'elmenus': OrderApp('elmenus', 'elmenus', 'https://www.elmenus.com/', 'https://www.elmenus.com/'),
  'magicpin': OrderApp('magicpin', 'magicpin', 'https://www.magicpin.in/', 'https://www.magicpin.in/'),
};

const _orderAppsByCountry = <String, List<String>>{
  'GB': ['ubereats', 'deliveroo', 'justeat'],
  'IE': ['ubereats', 'deliveroo'],
  'IN': ['swiggy', 'zomato', 'magicpin'],
  'US': ['ubereats', 'doordash', 'grubhub'],
  'CA': ['ubereats', 'doordash'],
  'AU': ['ubereats', 'doordash', 'menulog'],
  'NZ': ['ubereats', 'doordash'],
  'AE': ['talabat', 'deliveroo'], 'QA': ['talabat', 'deliveroo'], 'KW': ['talabat', 'deliveroo'],
  'BH': ['talabat'], 'OM': ['talabat'],
  'SG': ['grab', 'foodpanda', 'deliveroo'], 'HK': ['foodpanda', 'deliveroo'],
  'MY': ['grab', 'foodpanda'], 'TH': ['grab', 'lineman', 'foodpanda'], 'PH': ['grab', 'foodpanda'],
  'ID': ['grab', 'gofood'], 'VN': ['grab'], 'TW': ['foodpanda', 'ubereats'],
  'PK': ['foodpanda'], 'BD': ['foodpanda', 'pathao'], 'NP': ['foodmandu'],
  'NG': ['chowdeck', 'glovo', 'boltfood'], 'GH': ['glovo', 'boltfood'], 'EG': ['talabat', 'elmenus'], 'MA': ['glovo'],
  'FR': ['ubereats', 'deliveroo'], 'BE': ['ubereats', 'deliveroo'], 'IT': ['deliveroo', 'glovo', 'ubereats'],
  'ES': ['glovo', 'ubereats'], 'PT': ['glovo', 'ubereats'], 'NL': ['ubereats'], 'DE': ['ubereats', 'wolt'],
  'JP': ['ubereats', 'wolt'], 'ZA': ['ubereats'], 'KE': ['glovo', 'boltfood', 'ubereats'], 'UG': ['glovo'],
  'FI': ['wolt'], 'SE': ['wolt', 'ubereats'], 'NO': ['wolt'], 'DK': ['wolt'], 'EE': ['wolt'], 'LV': ['wolt'],
  'LT': ['wolt'], 'PL': ['wolt', 'glovo', 'ubereats'], 'CZ': ['wolt'], 'SK': ['wolt'], 'HR': ['wolt', 'glovo'],
  'CY': ['wolt'], 'GR': ['wolt'], 'AT': ['wolt'],
};

List<OrderApp> orderAppsFor(String iso) =>
    (_orderAppsByCountry[iso.toUpperCase()] ?? const ['ubereats'])
        .map((id) => orderAppsById[id]!)
        .toList();

class OrderAppsCard extends StatefulWidget {
  const OrderAppsCard({super.key, required this.uid});
  final String uid;
  @override
  State<OrderAppsCard> createState() => _OrderAppsCardState();
}

class _OrderAppsCardState extends State<OrderAppsCard> {
  String? _iso; // chosen here, or from the profile, or from where they are
  String? _guess;

  @override
  void initState() {
    super.initState();
    guessCountryIso().then((g) {
      if (mounted) setState(() => _guess = g);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final isClient = widget.uid == _me();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).snapshots(),
      builder: (context, snap) {
        final d = snap.data?.data() ?? const {};
        final iso = _iso ?? (d['seoCountry'] as String?) ?? _guess ?? 'GB';
        final c = countryByIso(iso);
        final on = ((d['orderApps'] as List?) ?? const []).cast<String>().toSet();
        final apps = orderAppsFor(c.iso);
        Future<void> toggle(String id, bool v) async {
          final next = {...on};
          v ? next.add(id) : next.remove(id);
          try {
            await _user(widget.uid).update({'orderApps': next.toList()});
          } catch (e) {
            if (context.mounted) _toast(context, 'Could not save: $e');
          }
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.delivery_dining),
                const SizedBox(width: 8),
                Expanded(child: Text('Online order apps in ${c.name}', style: t.titleMedium)),
                TextButton(
                  onPressed: () async {
                    final p = await showCountryPicker(context);
                    if (p != null) setState(() => _iso = p.iso);
                  },
                  child: Text('${c.flag} Change'),
                ),
              ]),
              Text(isClient
                  ? 'Log in to the apps you are already on, or join the ones you are not. Tick the ones you use so we can look after them.'
                  : 'The apps used in this country. Ticks show which ones the client uses.',
                  style: t.bodySmall),
              const SizedBox(height: 4),
              for (final a in apps)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Checkbox(
                        value: on.contains(a.id),
                        onChanged: isClient ? (v) => toggle(a.id, v == true) : null,
                      ),
                      Expanded(child: Text(a.name, style: t.titleSmall)),
                      TextButton(
                        onPressed: () => launchUrl(Uri.parse(a.login), webOnlyWindowName: '_blank'),
                        child: const Text('Log in'),
                      ),
                      if (a.join != null && a.join != a.login)
                        OutlinedButton(
                          onPressed: () => launchUrl(Uri.parse(a.join!), webOnlyWindowName: '_blank'),
                          child: const Text('Join'),
                        ),
                    ]),
                    if (a.note != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 48),
                        child: Text(a.note!, style: t.bodySmall),
                      ),
                  ]),
                ),
              if (!_orderAppsByCountry.containsKey(c.iso))
                Text('Other local apps may be popular in ${c.name}. Message us and we will add them.',
                    style: t.bodySmall),
            ]),
          ),
        );
      },
    );
  }
}

// ============================================================ Sales report
// Every client's sales in one place (in-store, own orders and delivery
// apps), compared month to month and before vs after our work started.

/// When our work for this client started (start of their free trial).
DateTime? workStartOf(Map<String, dynamic> d) {
  if (d['trialEnds'] is Timestamp) {
    return (d['trialEnds'] as Timestamp).toDate().subtract(const Duration(days: trialDays));
  }
  final ob = d['onboard'];
  if (ob is Map && ob['startedAt'] is Timestamp) return (ob['startedAt'] as Timestamp).toDate();
  return null;
}

String _ymd(DateTime d) => d.toIso8601String().substring(0, 10);

/// 'December 2026' from 'yyyy-mm'.
String _monthLong(String ym) {
  const m = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
    'September', 'October', 'November', 'December'];
  return '${m[int.parse(ym.substring(5, 7)) - 1]} ${ym.substring(0, 4)}';
}

class _SalesSum {
  int orders = 0;
  double sales = 0;
  final days = <String>{};
  final byChannel = <String, double>{};
  void add(Map r) {
    orders += ((r['orders'] ?? 0) as num).toInt();
    final s = ((r['sales'] ?? 0) as num).toDouble();
    sales += s;
    days.add('${r['date']}');
    final c = '${r['platform']}';
    byChannel[c] = (byChannel[c] ?? 0) + s;
  }

  double get perDay => days.isEmpty ? 0 : sales / days.length;
}

_SalesSum _sumWhere(List<Map<String, dynamic>> rows, bool Function(String date) f) {
  final out = _SalesSum();
  for (final r in rows) {
    if (f('${r['date']}')) out.add(r);
  }
  return out;
}

String _pct(num now, num before) {
  if (before == 0) return '';
  final p = ((now - before) / before * 100).round();
  return p == 0 ? 'same' : '${p > 0 ? '+' : ''}$p%';
}

/// A one-month sales report as a PDF the client can keep or share.
Future<Uint8List> salesReportPdf({
  required String business,
  required String cur,
  required String month, // yyyy-mm
  required List<Map<String, dynamic>> rows,
}) async {
  pw.ThemeData? theme;
  try {
    theme = pw.ThemeData.withFont(
        base: await PdfGoogleFonts.notoSansRegular(), bold: await PdfGoogleFonts.notoSansBold());
  } catch (_) {}
  final prevMonth = () {
    final d = DateTime.parse('$month-01');
    return _ymd(DateTime(d.year, d.month - 1, 1)).substring(0, 7);
  }();
  final now = _sumWhere(rows, (d) => d.startsWith(month));
  final prev = _sumWhere(rows, (d) => d.startsWith(prevMonth));
  final label = _monthLong(month);
  final daily = <String, _SalesSum>{};
  for (final r in rows.where((r) => '${r['date']}'.startsWith(month))) {
    (daily['${r['date']}'] ??= _SalesSum()).add(r);
  }
  final dayKeys = daily.keys.toList()..sort();
  final doc = pw.Document(theme: theme);
  pw.Widget box(String l, String v, String n) => pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.all(4),
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400), borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(l, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
            pw.Text(v, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            if (n.isNotEmpty) pw.Text(n, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          ]),
        ),
      );
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    build: (c) => [
      pw.Text('Sales report', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
      pw.Text('$business · $label', style: const pw.TextStyle(fontSize: 13)),
      pw.SizedBox(height: 14),
      pw.Row(children: [
        box('Sales', _money(cur, now.sales), prev.sales > 0 ? '${_pct(now.sales, prev.sales)} vs last month' : ''),
        box('Orders', '${now.orders}', prev.orders > 0 ? '${_pct(now.orders, prev.orders)} vs last month' : ''),
        box('Average order', now.orders == 0 ? '-' : _money(cur, now.sales / now.orders), ''),
      ]),
      pw.SizedBox(height: 14),
      pw.Text('Where the sales came from', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 6),
      pw.TableHelper.fromTextArray(
        headers: ['Where', 'Sales', 'Share'],
        data: [
          for (final e in (now.byChannel.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
            [orderPlatforms[e.key] ?? e.key, _money(cur, e.value),
              now.sales == 0 ? '-' : '${(e.value / now.sales * 100).round()}%'],
        ],
        cellAlignments: {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight},
      ),
      pw.SizedBox(height: 14),
      pw.Text('Day by day', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 6),
      pw.TableHelper.fromTextArray(
        headers: ['Date', 'Orders', 'Sales'],
        data: [
          for (final k in dayKeys) [_monthName(k), '${daily[k]!.orders}', _money(cur, daily[k]!.sales)],
        ],
        cellAlignments: {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight},
      ),
      pw.SizedBox(height: 16),
      pw.Text('Prepared by Meghna Marketing from the sales figures added in the app.',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
    ],
  ));
  return doc.save();
}

/// Sales at a glance, for every client (top of My Services and the client card).
class SalesReportCard extends StatelessWidget {
  const SalesReportCard({super.key, this.uid});
  final String? uid;

  @override
  Widget build(BuildContext context) {
    final id = uid ?? _me();
    if (id.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(id).snapshots(),
      builder: (context, uSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _user(id).collection('orderDays').orderBy('date', descending: true).limit(1500).snapshots(),
        builder: (context, snap) {
          final u = uSnap.data?.data() ?? const <String, dynamic>{};
          final cur = currencyOf('${u['seoCountry'] ?? 'GB'}');
          final rows = (snap.data?.docs ?? const []).map((d) => d.data()).toList();
          final business = '${u['seoBusiness'] ?? u['name'] ?? 'Your business'}';
          final today = DateTime.now();
          final month = _ymd(today).substring(0, 7);
          final lastM = DateTime(today.year, today.month - 1, 1);
          final lastMonth = _ymd(lastM).substring(0, 7);
          // This month so far vs the same days last month (a fair comparison).
          final dayN = today.day.toString().padLeft(2, '0');
          final now = _sumWhere(rows, (d) => d.startsWith(month));
          final same = _sumWhere(rows, (d) => d.startsWith(lastMonth) && d.substring(8).compareTo(dayN) <= 0);
          // Before vs since our work started: average sales per day.
          final start = workStartOf(u);
          _SalesSum? before, since;
          if (start != null) {
            final s = _ymd(start), b = _ymd(start.subtract(const Duration(days: 60)));
            before = _sumWhere(rows, (d) => d.compareTo(b) >= 0 && d.compareTo(s) < 0);
            since = _sumWhere(rows, (d) => d.compareTo(s) >= 0);
          }
          final top = (now.byChannel.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));

          Future<void> share(String m) async {
            try {
              final bytes = await salesReportPdf(business: business, cur: cur, month: m, rows: rows);
              await Printing.sharePdf(
                  bytes: bytes,
                  filename: 'Sales report $business ${_monthLong(m)}.pdf'
                      .replaceAll(RegExp(r'[^A-Za-z0-9 ._-]'), ''));
            } catch (e) {
              if (context.mounted) _toast(context, 'Could not make PDF: $e');
            }
          }

          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.point_of_sale),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Sales report', style: t.titleMedium)),
                ]),
                const SizedBox(height: 8),
                if (rows.isEmpty)
                  const Text('Add your daily takings (in-store, phone and delivery apps) and we will show '
                      'your sales by day, week and month, and how they change with our marketing.')
                else ...[
                  _Metrics([
                    ('Sales this month', _money(cur, now.sales),
                        same.sales > 0 ? '${_pct(now.sales, same.sales)} vs same days last month' : ''),
                    ('Orders', '${now.orders}', same.orders > 0 ? '${_pct(now.orders, same.orders)}' : ''),
                    ('Average order', now.orders == 0 ? '-' : _money(cur, now.sales / now.orders), ''),
                  ]),
                  if (top.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('Most sales from ${orderPlatforms[top.first.key] ?? top.first.key} '
                          '(${now.sales == 0 ? 0 : (top.first.value / now.sales * 100).round()}%).',
                          style: t.bodySmall),
                    ),
                  if (before != null && since != null && before.days.length >= 7 && since.days.length >= 7)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Since we started: ${_money(cur, since.perDay)} a day on average, '
                        'vs ${_money(cur, before.perDay)} before (${_pct(since.perDay, before.perDay)}).',
                        style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    )
                  else if (start != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('Add at least a week of sales from before ${_monthName(_ymd(start))} '
                          'and a week since, and we will show the before-and-after change.',
                          style: t.bodySmall),
                    ),
                ],
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                    onPressed: () => openPage(context, 'Sales report · $business', OnlineOrdersScreen(uid: id)),
                    icon: const Icon(Icons.bar_chart),
                    label: Text(rows.isEmpty ? 'Add sales' : 'Open full report'),
                  ),
                  if (rows.isNotEmpty) ...[
                    OutlinedButton.icon(
                      onPressed: () => share(month),
                      icon: const Icon(Icons.picture_as_pdf),
                      label: const Text('This month PDF'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => share(lastMonth),
                      icon: const Icon(Icons.picture_as_pdf),
                      label: Text('${_monthLong(lastMonth).split(' ').first} PDF'),
                    ),
                  ],
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }
}

// ============================================================ Social media report
// One section per platform: posts we made there this month, and the results
// (followers, reach, engagement, clicks) compared with last month.
const socialPlatforms = <String, (String, IconData, Color)>{
  'google': ('Google profile', Icons.storefront, Color(0xFF4285F4)),
  'instagram': ('Instagram', Icons.camera_alt_outlined, Color(0xFFE1306C)),
  'facebook': ('Facebook', Icons.facebook, Color(0xFF1877F2)),
  'tiktok': ('TikTok', Icons.music_note, Color(0xFF111111)),
  'youtube': ('YouTube', Icons.smart_display_outlined, Color(0xFFFF0000)),
  'linkedin': ('LinkedIn', Icons.work_outline, Color(0xFF0A66C2)),
};

String _ymOf(DateTime d) => d.toIso8601String().substring(0, 7);
String _prevYm(String ym) => _ymOf(DateTime(int.parse(ym.substring(0, 4)), int.parse(ym.substring(5, 7)) - 1, 1));

class SocialReportScreen extends StatefulWidget {
  const SocialReportScreen({super.key, required this.uid});
  final String uid;
  @override
  State<SocialReportScreen> createState() => _SocialReportScreenState();
}

class _SocialReportScreenState extends State<SocialReportScreen> {
  late String _month = _ymOf(DateTime.now());

  CollectionReference<Map<String, dynamic>> get _stats => _user(widget.uid).collection('socialStats');

  Future<void> _edit(String platform, Map<String, dynamic>? cur) async {
    final f = {
      for (final k in ['followers', 'reach', 'engagement', 'clicks'])
        k: TextEditingController(text: cur?[k] == null ? '' : '${cur![k]}'),
    };
    const labels = {
      'followers': 'Followers at the end of the month',
      'reach': 'Reach / views this month',
      'engagement': 'Likes, comments and shares',
      'clicks': 'Clicks (website, calls, directions)',
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${socialPlatforms[platform]!.$1} · ${_monthLong(_month)}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Copy these from the platform\'s insights page. Leave a box empty if it does not apply.'),
            for (final e in f.entries)
              TextField(
                controller: e.value,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: labels[e.key]),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    final data = <String, Object>{'month': _month, 'platform': platform, 'by': _myEmail(), 'at': FieldValue.serverTimestamp()};
    for (final e in f.entries) {
      final n = int.tryParse(e.value.text.replaceAll(RegExp(r'[^0-9]'), ''));
      if (n != null) data[e.key] = n;
    }
    try {
      await _stats.doc('${_month}_$platform').set(data);
      await logActivity(widget.uid, '${socialPlatforms[platform]!.$1} results added for ${_monthLong(_month)}.');
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final now = DateTime.now();
    final months = [for (var i = 0; i < 6; i++) _ymOf(DateTime(now.year, now.month - i, 1))];
    final prev = _prevYm(_month);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).collection('posts').where('date', isGreaterThanOrEqualTo: '$prev-01').snapshots(),
      builder: (context, ps) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _stats.where('month', whereIn: [_month, prev]).snapshots(),
        builder: (context, ss) {
          final posts = (ps.data?.docs ?? const []).map((d) => d.data()).where((p) => '${p['date']}'.startsWith(_month)).toList();
          final stats = {for (final d in ss.data?.docs ?? const []) d.id: d.data()};
          List<String> chOf(Map p) => ((p['channels'] as List?) ?? const ['google']).map((e) => '$e').toList();
          // Totals across all platforms.
          var reach = 0, eng = 0, posted = 0;
          for (final k in socialPlatforms.keys) {
            final s = stats['${_month}_$k'];
            reach += ((s?['reach'] ?? 0) as num).toInt();
            eng += ((s?['engagement'] ?? 0) as num).toInt();
          }
          posted = posts.where((p) => p['status'] == 'posted').length;
          final used = socialPlatforms.keys.where((k) =>
              posts.any((p) => chOf(p).contains(k)) || stats.containsKey('${_month}_$k') || stats.containsKey('${prev}_$k')).toList();
          final shown = used.isEmpty ? ['google', 'instagram', 'facebook', 'tiktok'] : used;

          String delta(num? a, num? b) {
            if (a == null || b == null || b == 0) return '';
            final p = ((a - b) / b * 100).round();
            return p == 0 ? 'same as last month' : '${p > 0 ? '+' : ''}$p% vs last month';
          }

          return ListView(padding: const EdgeInsets.all(16), children: [
            _MetaConnectRow(uid: widget.uid),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final m in months)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(_monthLong(m)),
                      selected: m == _month,
                      onSelected: (_) => setState(() => _month = m),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            _ReachTrend(uid: widget.uid, selected: _month, onPick: (m) => setState(() => _month = m)),
            const SizedBox(height: 12),
            Text('All platforms · ${_monthLong(_month)}', style: t.titleMedium),
            const SizedBox(height: 6),
            _Metrics([
              ('Posts published', '$posted', '${posts.length} planned'),
              ('Total reach', reach == 0 ? '-' : '$reach', ''),
              ('Total engagement', eng == 0 ? '-' : '$eng', ''),
            ]),
            const SizedBox(height: 12),
            for (final k in shown) ...[
              () {
                final (name, icon, color) = socialPlatforms[k]!;
                final mine = posts.where((p) => chOf(p).contains(k)).toList();
                final done = mine.where((p) => p['status'] == 'posted').length;
                final ok = mine.where((p) => p['status'] == 'approved').length;
                final s = stats['${_month}_$k'];
                final b = stats['${prev}_$k'];
                num? v(Map? m, String key) => m?[key] as num?;
                final rate = (v(s, 'reach') ?? 0) > 0 && v(s, 'engagement') != null
                    ? '${(v(s, 'engagement')! / v(s, 'reach')! * 100).toStringAsFixed(1)}%'
                    : '-';
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        CircleAvatar(backgroundColor: color, radius: 16, child: Icon(icon, size: 18, color: Colors.white)),
                        const SizedBox(width: 10),
                        Expanded(child: Text(name, style: t.titleMedium)),
                        TextButton.icon(
                          onPressed: () => _edit(k, s),
                          icon: const Icon(Icons.edit, size: 16),
                          label: Text(s == null ? 'Add results' : 'Edit'),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      Text('Posts: $done published, $ok approved, ${mine.length} planned this month', style: t.bodySmall),
                      const SizedBox(height: 8),
                      if (s == null)
                        Text('No results added for ${_monthLong(_month)} yet.', style: t.bodySmall)
                      else
                        _Metrics([
                          ('Followers', '${v(s, 'followers') ?? '-'}', delta(v(s, 'followers'), v(b, 'followers'))),
                          ('Reach / views', '${v(s, 'reach') ?? '-'}', delta(v(s, 'reach'), v(b, 'reach'))),
                          ('Engagement', '${v(s, 'engagement') ?? '-'}', 'Rate $rate'),
                          ('Clicks', '${v(s, 'clicks') ?? '-'}', delta(v(s, 'clicks'), v(b, 'clicks'))),
                        ]),
                    ]),
                  ),
                );
              }(),
              const SizedBox(height: 8),
            ],
            Wrap(spacing: 8, children: [
              for (final k in socialPlatforms.keys.where((k) => !shown.contains(k)))
                ActionChip(
                  avatar: Icon(socialPlatforms[k]!.$2, size: 16),
                  label: Text('Add ${socialPlatforms[k]!.$1}'),
                  onPressed: () => _edit(k, null),
                ),
            ]),
            const SizedBox(height: 8),
            Text('Results come from each platform\'s own insights page. Live numbers switch on '
                'automatically once each account is connected.', style: t.bodySmall, textAlign: TextAlign.center),
          ]);
        },
      ),
    );
  }
}

/// Month-by-month comparison for the last 12 months: one bar per month, split by platform,
/// with the change against the month before. Tap a month to open its details below.
class _ReachTrend extends StatefulWidget {
  const _ReachTrend({required this.uid, required this.selected, required this.onPick});
  final String uid;
  final String selected;
  final ValueChanged<String> onPick;
  @override
  State<_ReachTrend> createState() => _ReachTrendState();
}

class _ReachTrendState extends State<_ReachTrend> {
  String _metric = 'reach';
  static const _metrics = {
    'reach': 'Reach / views',
    'engagement': 'Engagement',
    'clicks': 'Clicks',
    'followers': 'Followers',
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final now = DateTime.now();
    final months = [for (var i = 11; i >= 0; i--) _ymOf(DateTime(now.year, now.month - i, 1))];
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).collection('socialStats').where('month', isGreaterThanOrEqualTo: months.first).snapshots(),
      builder: (context, snap) {
        // month -> platform -> value
        final data = <String, Map<String, num>>{};
        for (final d in snap.data?.docs ?? const []) {
          final m = d.data();
          final v = m[_metric];
          if (v is num && socialPlatforms.containsKey(m['platform'])) {
            (data['${m['month']}'] ??= {})['${m['platform']}'] = v;
          }
        }
        num total(String ym) => (data[ym] ?? const {}).values.fold<num>(0, (a, b) => a + b);
        final shown = months.where((m) => data.containsKey(m)).toList();
        final maxV = shown.isEmpty ? 1 : shown.map(total).reduce((a, b) => a > b ? a : b);
        final used = socialPlatforms.keys.where((k) => data.values.any((m) => m.containsKey(k))).toList();
        String fmt(num n) => n >= 10000 ? '${(n / 1000).toStringAsFixed(n >= 100000 ? 0 : 1)}k' : '${n.round()}';

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Month by month', style: t.titleMedium),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final e in _metrics.entries)
                  ChoiceChip(label: Text(e.value), selected: _metric == e.key, onSelected: (_) => setState(() => _metric = e.key)),
              ]),
              const SizedBox(height: 10),
              if (shown.isEmpty)
                Text('No ${_metrics[_metric]!.toLowerCase()} numbers yet. They fill in by themselves each week once '
                    'Google, Facebook or Instagram is connected, or add them by hand below.', style: t.bodySmall)
              else ...[
                for (final ym in months.reversed)
                  if (data.containsKey(ym))
                    Builder(builder: (_) {
                      final v = total(ym);
                      final before = total(_prevYm(ym));
                      final pc = data.containsKey(_prevYm(ym)) && before > 0 ? ((v - before) / before * 100).round() : null;
                      final sel = ym == widget.selected;
                      return InkWell(
                        onTap: () => widget.onPick(ym),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                          decoration: sel
                              ? BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(6))
                              : null,
                          child: Row(children: [
                            SizedBox(width: 64, child: Text('${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][int.parse(ym.substring(5, 7)) - 1]} ${ym.substring(2, 4)}', style: t.bodySmall)),
                            Expanded(
                              child: LayoutBuilder(builder: (context, c) {
                                final w = c.maxWidth * (maxV == 0 ? 0 : v / maxV);
                                return Align(
                                  alignment: Alignment.centerLeft,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: SizedBox(
                                      width: w < 2 ? 2.0 : w,
                                      height: 16,
                                      child: Row(children: [
                                        for (final k in used)
                                          if ((data[ym]![k] ?? 0) > 0)
                                            Expanded(
                                              flex: ((data[ym]![k]! / (v == 0 ? 1 : v)) * 1000).round().clamp(1, 1000).toInt(),
                                              child: Container(color: socialPlatforms[k]!.$3),
                                            ),
                                      ]),
                                    ),
                                  ),
                                );
                              }),
                            ),
                            SizedBox(
                              width: 92,
                              child: Text(
                                '${fmt(v)}${pc == null ? '' : '  ${pc >= 0 ? '▲' : '▼'}${pc.abs()}%'}',
                                textAlign: TextAlign.right,
                                style: t.bodySmall?.copyWith(
                                    fontWeight: sel ? FontWeight.bold : null,
                                    color: pc == null ? null : (pc >= 0 ? Colors.green.shade700 : Colors.red.shade700)),
                              ),
                            ),
                          ]),
                        ),
                      );
                    }),
                const SizedBox(height: 8),
                Wrap(spacing: 10, runSpacing: 4, children: [
                  for (final k in used)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: socialPlatforms[k]!.$3, borderRadius: BorderRadius.circular(2))),
                      const SizedBox(width: 4),
                      Text(socialPlatforms[k]!.$1, style: t.bodySmall),
                    ]),
                ]),
                const SizedBox(height: 4),
                Text('▲▼ = change against the month before. Tap a month to see its details.', style: t.bodySmall),
              ],
            ]),
          ),
        );
      },
    );
  }
}

/// Small per-platform summary for the "Social media posting" service card.
class SocialSummaryCard extends StatelessWidget {
  const SocialSummaryCard({super.key, required this.uid});
  final String uid;
  @override
  Widget build(BuildContext context) {
    final month = _ymOf(DateTime.now());
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(uid).collection('socialStats').where('month', isEqualTo: month).snapshots(),
      builder: (context, ss) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _user(uid).collection('posts').where('date', isGreaterThanOrEqualTo: '$month-01').snapshots(),
        builder: (context, ps) {
          final stats = {for (final d in ss.data?.docs ?? const []) '${d.data()['platform']}': d.data()};
          final posts = (ps.data?.docs ?? const []).map((d) => d.data()).toList();
          final rows = <Widget>[];
          for (final e in socialPlatforms.entries) {
            final n = posts.where((p) => ((p['channels'] as List?) ?? const ['google']).contains(e.key)).length;
            final s = stats[e.key];
            if (n == 0 && s == null) continue;
            rows.add(ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(e.value.$2, color: e.value.$3),
              title: Text(e.value.$1),
              subtitle: Text('$n posts this month'
                  '${s?['reach'] != null ? ' · reach ${s!['reach']}' : ''}'
                  '${s?['followers'] != null ? ' · ${s!['followers']} followers' : ''}'),
            ));
          }
          return Column(children: [
            ...rows,
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => openPage(context, 'Social media report', SocialReportScreen(uid: uid)),
                icon: const Icon(Icons.insights),
                label: const Text('Social media report (each platform)'),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

// ============================================================ Report maker
// Like a "My Reports" suite: pick a template or your own sections, a month,
// then make a branded PDF and send it to the client.
const reportSections = <String, String>{
  'summary': 'Summary',
  'google': 'Google profile and Maps',
  'reviews': 'Reviews',
  'search': 'Google search (Search Console)',
  'website': 'Website visitors (Analytics)',
  'ai': 'AI search',
  'sales': 'Sales',
  'social': 'Social media',
  'posts': 'Posts',
  'work': 'Work we did',
  'next': 'Next steps',
};

const reportTemplates = <String, List<String>>{
  'Full marketing report': ['summary', 'google', 'reviews', 'search', 'website', 'ai', 'sales', 'social', 'posts', 'work', 'next'],
  'Monthly SEO': ['summary', 'google', 'reviews', 'search', 'ai', 'work', 'next'],
  'Google Analytics 4': ['summary', 'website'],
  'Google Search Console': ['summary', 'search'],
  'Sales': ['summary', 'sales'],
  'Social media': ['summary', 'social', 'posts'],
  'Reviews and reputation': ['summary', 'reviews', 'google'],
};

class _ReportData {
  _ReportData(this.u, this.month);
  final Map<String, dynamic> u;
  final String month;
  Map<String, dynamic>? seoFirst, seoLast;
  final orders = <Map<String, dynamic>>[];
  final posts = <Map<String, dynamic>>[];
  final social = <String, Map<String, dynamic>>{};
  final work = <String>[];

  String get prev => _prevYm(month);
  String get business => '${u['seoBusiness'] ?? u['name'] ?? 'Your business'}';
  String get cur => currencyOf('${u['seoCountry'] ?? 'GB'}');

  static Future<_ReportData> load(String uid, String month) async {
    final ref = _user(uid);
    final d = _ReportData((await ref.get()).data() ?? {}, month);
    final prev = d.prev;
    final hist = await ref.collection('seoHistory')
        .where(FieldPath.documentId, isGreaterThanOrEqualTo: '$month-01')
        .where(FieldPath.documentId, isLessThanOrEqualTo: '$month-31').get();
    if (hist.docs.isNotEmpty) {
      d.seoFirst = hist.docs.first.data();
      d.seoLast = hist.docs.last.data();
    }
    final od = await ref.collection('orderDays').where('date', isGreaterThanOrEqualTo: '$prev-01').get();
    d.orders.addAll(od.docs.map((x) => x.data()).where((r) => '${r['date']}'.compareTo('$month-32') < 0));
    final ps = await ref.collection('posts')
        .where('date', isGreaterThanOrEqualTo: '$month-01').where('date', isLessThanOrEqualTo: '$month-31').get();
    d.posts.addAll(ps.docs.map((x) => x.data()));
    final ss = await ref.collection('socialStats').where('month', whereIn: [month, prev]).get();
    for (final x in ss.docs) {
      d.social[x.id] = x.data();
    }
    try {
      final wl = await ref.collection('workLog')
          .where('date', isGreaterThanOrEqualTo: '$month-01').where('date', isLessThanOrEqualTo: '$month-31').get();
      d.work.addAll(wl.docs.map((x) => '${x.data()['text']}'));
    } catch (_) {}
    return d;
  }

  num? _n(Map? m, String k) => m?[k] is num ? m![k] as num : null;
  String _chg(num? a, num? b) {
    if (a == null || b == null) return '';
    final x = b - a;
    if (x == 0) return 'no change';
    final s = x is double ? x.toStringAsFixed(1) : '$x';
    return x > 0 ? '+$s' : s;
  }

  // Google search clicks for a month, from the 16-month daily history.
  (num, num) gscMonth(String ym) {
    num c = 0, i = 0;
    for (final r in ((u['gscData'] as Map?)?['hist'] as List?) ?? const []) {
      if (r is Map && '${r['d']}'.startsWith(ym)) {
        c += (r['c'] ?? 0) as num;
        i += (r['i'] ?? 0) as num;
      }
    }
    return (c, i);
  }

  _SalesSum salesFor(String ym) => _sumWhere(orders, (x) => x.startsWith(ym));

  List<String> summary() {
    final out = <String>[];
    final m = _chg(_n(seoFirst, 'mapScore'), _n(seoLast, 'mapScore'));
    if (seoLast != null) out.add('Google Maps visibility ${_n(seoLast, 'mapScore') ?? '-'}/100${m.isEmpty ? '' : ' ($m)'}.');
    final r = _chg(_n(seoFirst, 'reviews'), _n(seoLast, 'reviews'));
    if (r.startsWith('+')) out.add('$r new Google reviews this month.');
    final c = gscMonth(month).$1;
    final pc = gscMonth(prev).$1;
    if (c > 0) out.add('$c clicks from Google search${pc > 0 ? ' (${_pct(c, pc)} vs last month)' : ''}.');
    final s = salesFor(month), ps = salesFor(prev);
    if (s.sales > 0) out.add('Sales ${_money(cur, s.sales)}${ps.sales > 0 ? ' (${_pct(s.sales, ps.sales)} vs last month)' : ''}.');
    final done = posts.where((p) => p['status'] == 'posted').length;
    if (done > 0) out.add('$done posts published.');
    if (out.isEmpty) out.add('Figures for this month will fill in as our weekly checks run.');
    return out;
  }
}

/// Your branding on every report: name, colour, logo and footer.
final _reportThemeDoc = FirebaseFirestore.instance.collection('pricing').doc('reportTheme');

class ReportTheme {
  const ReportTheme(this.name, this.color, this.logoUrl, this.footer);
  final String name, logoUrl, footer;
  final int color;
  static const fallback = ReportTheme('Meghna Marketing', 0xFF7A2E0E, '', '');
  factory ReportTheme.from(Map<String, dynamic>? m) {
    if (m == null) return fallback;
    final hex = '${m['color'] ?? ''}'.replaceAll('#', '');
    return ReportTheme(
      '${m['name'] ?? ''}'.trim().isEmpty ? fallback.name : '${m['name']}',
      int.tryParse('FF$hex', radix: 16) ?? fallback.color,
      '${m['logoUrl'] ?? ''}',
      '${m['footer'] ?? ''}',
    );
  }
}

Future<ReportTheme> loadReportTheme() async {
  try {
    return ReportTheme.from((await _reportThemeDoc.get()).data());
  } catch (_) {
    return ReportTheme.fallback;
  }
}

Future<Uint8List> buildClientReportPdf(_ReportData d, String title, List<String> sections) async {
  final th = await loadReportTheme();
  pw.ImageProvider? logo;
  if (th.logoUrl.startsWith('https://')) {
    try {
      final r = await http.get(Uri.parse(th.logoUrl)).timeout(const Duration(seconds: 8));
      if (r.statusCode == 200) logo = pw.MemoryImage(r.bodyBytes);
    } catch (_) {}
  }
  pw.ThemeData? theme;
  try {
    theme = pw.ThemeData.withFont(base: await PdfGoogleFonts.notoSansRegular(), bold: await PdfGoogleFonts.notoSansBold());
  } catch (_) {}
  final brand = PdfColor.fromInt(th.color);
  final doc = pw.Document(theme: theme);
  pw.Widget h(String s) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(s, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: brand)));
  pw.Widget boxes(List<(String, String, String)> items) => pw.Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (l, v, n) in items)
          pw.Container(
            width: 120,
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400), borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(l, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              pw.Text(v, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
              if (n.isNotEmpty) pw.Text(n, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
            ]),
          ),
      ]);
  pw.Widget note(String s) => pw.Text(s, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700));
  final seo = (d.u['seoData'] as Map?) ?? const {};
  final ga = (d.u['ga4Data'] as Map?) ?? const {};
  final gsc = (d.u['gscData'] as Map?) ?? const {};
  final body = <pw.Widget>[];
  for (final s in sections) {
    switch (s) {
      case 'summary':
        body..add(h('Summary'))..addAll(d.summary().map((x) => pw.Bullet(text: x)));
      case 'google':
        body.add(h('Google profile and Maps'));
        body.add(d.seoLast == null && seo.isEmpty
            ? note('No Google check yet this month.')
            : boxes([
                ('Maps visibility', '${d._n(d.seoLast, 'mapScore') ?? seo['mapScore'] ?? '-'}/100', d._chg(d._n(d.seoFirst, 'mapScore'), d._n(d.seoLast, 'mapScore'))),
                ('Profile score', '${d._n(d.seoLast, 'profileScore') ?? seo['profileScore'] ?? '-'}/100', d._chg(d._n(d.seoFirst, 'profileScore'), d._n(d.seoLast, 'profileScore'))),
                ('Top 3 on the map', '${d._n(d.seoLast, 'top3') ?? seo['top3'] ?? '-'} of ${d._n(d.seoLast, 'total') ?? seo['total'] ?? '-'}', ''),
              ]));
        final comps = ((seo['competitors'] as List?) ?? const []).whereType<Map>().take(6).toList();
        if (comps.isNotEmpty) {
          body.add(pw.SizedBox(height: 8));
          body.add(pw.TableHelper.fromTextArray(headers: ['Nearby business', 'Rating', 'Reviews'], data: [
            for (final c in comps) ['${c['name']}${c['you'] == true ? ' (you)' : ''}', '${c['rating'] ?? '-'}', '${c['reviews'] ?? '-'}'],
          ]));
        }
      case 'reviews':
        body.add(h('Reviews'));
        body.add(boxes([
          ('Google rating', '${d._n(d.seoLast, 'rating') ?? seo['rating'] ?? '-'}', d._chg(d._n(d.seoFirst, 'rating'), d._n(d.seoLast, 'rating'))),
          ('Total reviews', '${d._n(d.seoLast, 'reviews') ?? seo['reviews'] ?? '-'}', d._chg(d._n(d.seoFirst, 'reviews'), d._n(d.seoLast, 'reviews'))),
        ]));
      case 'search':
        body.add(h('Google search (Search Console)'));
        final (c, i) = d.gscMonth(d.month);
        final (pc, pi) = d.gscMonth(d.prev);
        if (c == 0 && i == 0) {
          body.add(note('No Search Console figures for this month. Connect Google to switch this on.'));
        } else {
          body.add(boxes([
            ('Clicks', '$c', pc > 0 ? '${_pct(c, pc)} vs last month' : ''),
            ('Times shown', '$i', pi > 0 ? '${_pct(i, pi)} vs last month' : ''),
            ('Click rate', i == 0 ? '-' : '${(c / i * 100).toStringAsFixed(1)}%', ''),
          ]));
          final q = ((gsc['topQueries'] as List?) ?? const []).whereType<Map>().take(10).toList();
          if (q.isNotEmpty) {
            body..add(pw.SizedBox(height: 8))..add(note('Top searches (latest 28 days)'));
            body.add(pw.TableHelper.fromTextArray(headers: ['Search', 'Clicks', 'Shown', 'Position'], data: [
              for (final x in q) ['${x['q']}', '${x['c']}', '${x['i']}', '${x['p']}'],
            ]));
          }
        }
      case 'website':
        body.add(h('Website visitors (Analytics, latest 28 days)'));
        if (ga['sessions'] == null) {
          body.add(note('No Analytics figures yet. Connect Google to switch this on.'));
        } else {
          body.add(boxes([
            ('Visits', '${ga['sessions']}', ga['prevSessions'] is num ? '${_pct(ga['sessions'] as num, ga['prevSessions'] as num)} vs before' : ''),
            ('Visitors', '${ga['users'] ?? '-'}', ga['prevUsers'] is num ? '${_pct((ga['users'] ?? 0) as num, ga['prevUsers'] as num)} vs before' : ''),
            ('Key actions', '${ga['keyEvents'] ?? '-'}', ''),
          ]));
          final ch = ((ga['channels'] as List?) ?? const []).whereType<Map>().toList();
          if (ch.isNotEmpty) {
            body..add(pw.SizedBox(height: 8))..add(pw.TableHelper.fromTextArray(headers: ['Where visitors came from', 'Visits'], data: [
              for (final x in ch) ['${x['n']}', '${x['s']}'],
            ]));
          }
          final pg = ((ga['pages'] as List?) ?? const []).whereType<Map>().take(8).toList();
          if (pg.isNotEmpty) {
            body..add(pw.SizedBox(height: 8))..add(pw.TableHelper.fromTextArray(headers: ['Top pages', 'Visits'], data: [
              for (final x in pg) ['${x['p']}', '${x['s']}'],
            ]));
          }
        }
      case 'ai':
        body.add(h('AI search'));
        final ai = d.u['aiVisibility'] as Map?;
        body.add(ai?['score'] == null
            ? note('No AI search check yet.')
            : pw.Text('Recommended in ${ai!['score']}% of AI answers we checked (ChatGPT-style questions about your area).'));
      case 'sales':
        body.add(h('Sales'));
        final s = d.salesFor(d.month), p = d.salesFor(d.prev);
        if (s.sales == 0) {
          body.add(note('No sales added for this month.'));
        } else {
          body.add(boxes([
            ('Sales', _money(d.cur, s.sales), p.sales > 0 ? '${_pct(s.sales, p.sales)} vs last month' : ''),
            ('Orders', '${s.orders}', p.orders > 0 ? '${_pct(s.orders, p.orders)} vs last month' : ''),
            ('Average order', s.orders == 0 ? '-' : _money(d.cur, s.sales / s.orders), ''),
          ]));
          body..add(pw.SizedBox(height: 8))..add(pw.TableHelper.fromTextArray(headers: ['Where', 'Sales', 'Share'], data: [
            for (final e in (s.byChannel.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
              [orderPlatforms[e.key] ?? e.key, _money(d.cur, e.value), '${(e.value / s.sales * 100).round()}%'],
          ]));
        }
      case 'social':
        body.add(h('Social media'));
        final rows = <List<String>>[];
        for (final k in socialPlatforms.keys) {
          final now = d.social['${d.month}_$k'], before = d.social['${d.prev}_$k'];
          if (now == null) continue;
          String cell(String f) => '${now[f] ?? '-'}${now[f] is num && before?[f] is num && (before![f] as num) > 0 ? ' (${_pct(now[f] as num, before[f] as num)})' : ''}';
          rows.add([socialPlatforms[k]!.$1, cell('followers'), cell('reach'), cell('engagement'), cell('clicks')]);
        }
        body.add(rows.isEmpty
            ? note('No social results added for this month.')
            : pw.TableHelper.fromTextArray(headers: ['Platform', 'Followers', 'Reach', 'Engagement', 'Clicks'], data: rows));
      case 'posts':
        body.add(h('Posts'));
        final done = d.posts.where((p) => p['status'] == 'posted').toList();
        body.add(pw.Text('${done.length} published, ${d.posts.length} planned this month.'));
        if (done.isNotEmpty) {
          body..add(pw.SizedBox(height: 6))..add(pw.TableHelper.fromTextArray(headers: ['Date', 'Post', 'Where'], data: [
            for (final p in done.take(15))
              ['${p['date']}', '${p['topic'] ?? ''}', ((p['channels'] as List?) ?? const ['google']).join(', ')],
          ]));
        }
      case 'work':
        body.add(h('Work we did'));
        body.add(d.work.isEmpty ? note('Weekly checks, review replies and posts as planned.') : pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start, children: [for (final w in d.work) pw.Bullet(text: w)]));
      case 'next':
        body.add(h('Next steps'));
        final items = (((d.u['actionPlan'] as Map?)?['items']) as List?) ?? const [];
        body.add(items.isEmpty ? note('Your next action plan arrives on Monday.') : pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [for (final it in items.take(5)) pw.Bullet(text: '${(it as Map)['title'] ?? ''}')]));
    }
  }
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    header: (c) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Row(children: [
        if (logo != null) pw.Padding(padding: const pw.EdgeInsets.only(right: 6), child: pw.Image(logo, height: 22)),
        pw.Text(th.name, style: pw.TextStyle(color: brand, fontWeight: pw.FontWeight.bold)),
      ]),
      pw.Text('${d.business} · ${_monthLong(d.month)}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
    ]),
    footer: (c) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Text(th.footer, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
      pw.Text('Page ${c.pageNumber} of ${c.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
    ]),
    build: (c) => [
      pw.SizedBox(height: 8),
      pw.Text(title, style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
      pw.Text('${d.business} · ${_monthLong(d.month)}', style: const pw.TextStyle(fontSize: 13)),
      ...body,
    ],
  ));
  return doc.save();
}

Future<void> _shareReport(BuildContext context, String uid, String month, String title, List<String> sections) async {
  try {
    final d = await _ReportData.load(uid, month);
    final bytes = await buildClientReportPdf(d, title, sections);
    await Printing.sharePdf(
        bytes: bytes,
        filename: '$title ${d.business} ${_monthLong(month)}.pdf'.replaceAll(RegExp(r'[^A-Za-z0-9 ._-]'), ''));
  } catch (e) {
    if (context.mounted) _toast(context, 'Could not make the report: $e');
  }
}

/// Team side: build a report from a template or chosen sections.
class ReportBuilderScreen extends StatefulWidget {
  const ReportBuilderScreen({super.key, required this.uid});
  final String uid;
  @override
  State<ReportBuilderScreen> createState() => _ReportBuilderScreenState();
}

final _customTemplates = FirebaseFirestore.instance.collection('reportTemplates');

class _ReportBuilderScreenState extends State<ReportBuilderScreen> {
  String _template = 'Full marketing report';
  late Set<String> _sections = {...reportTemplates[_template]!};
  late String _month = () {
    final n = DateTime.now();
    return _ymOf(DateTime(n.year, n.month - 1, 1)); // last full month
  }();
  bool _busy = false;
  final _title = TextEditingController(text: 'Full marketing report');

  List<String> get _ordered => reportSections.keys.where(_sections.contains).toList();

  Future<void> _send() async {
    if (_sections.isEmpty) {
      _toast(context, 'Pick at least one section.');
      return;
    }
    setState(() => _busy = true);
    try {
      final title = _title.text.trim().isEmpty ? _template : _title.text.trim();
      final biz = '${(await _user(widget.uid).get()).data()?['seoBusiness'] ?? ''}';
      await _user(widget.uid).collection('reports').add({
        'title': title.length > 80 ? title.substring(0, 80) : title,
        'month': _month,
        'sections': _ordered,
        'business': biz.length > 100 ? biz.substring(0, 100) : biz,
        'by': _myEmail(),
        'at': FieldValue.serverTimestamp(),
      });
      await _user(widget.uid).collection('messages').add({
        'text': '📊 Your $title for ${_monthLong(_month)} is ready. Open My Services > My reports to view or download it.',
        'by': _myEmail(),
        'byName': 'Meghna Marketing',
        'fromTeam': true,
        'at': FieldValue.serverTimestamp(),
      });
      await logActivity(widget.uid, '$title for ${_monthLong(_month)} sent to the client.');
      if (mounted) _toast(context, 'Sent to the client.');
    } catch (e) {
      if (mounted) _toast(context, 'Could not send: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final n = DateTime.now();
    final months = [for (var i = 0; i < 12; i++) _ymOf(DateTime(n.year, n.month - i, 1))];
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Template', style: t.titleMedium),
      const SizedBox(height: 6),
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _customTemplates.snapshots(),
        builder: (context, cs) {
          final custom = {
            for (final d in cs.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
              '${d.data()['name']}': ((d.data()['sections'] as List?) ?? const []).map((e) => '$e').toList(),
          };
          final all = {...reportTemplates, ...custom};
          return Wrap(spacing: 6, runSpacing: 6, children: [
            for (final k in all.keys)
              ChoiceChip(
                avatar: custom.containsKey(k) ? const Icon(Icons.bookmark, size: 16) : null,
                label: Text(k),
                selected: _template == k,
                onSelected: (_) => setState(() {
                  _template = k;
                  _sections = {...all[k]!};
                  _title.text = k;
                }),
              ),
          ]);
        },
      ),
      const SizedBox(height: 14),
      TextField(controller: _title, decoration: const InputDecoration(labelText: 'Report title')),
      const SizedBox(height: 14),
      Text('Month', style: t.titleMedium),
      DropdownButton<String>(
        value: _month,
        items: [for (final m in months) DropdownMenuItem(value: m, child: Text(_monthLong(m)))],
        onChanged: (v) => setState(() => _month = v ?? _month),
      ),
      const SizedBox(height: 10),
      Text('Sections', style: t.titleMedium),
      for (final e in reportSections.entries)
        CheckboxListTile(
          dense: true,
          value: _sections.contains(e.key),
          onChanged: (v) => setState(() => v == true ? _sections.add(e.key) : _sections.remove(e.key)),
          title: Text(e.value),
        ),
      const SizedBox(height: 12),
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _user(widget.uid).snapshots(),
        builder: (context, us) {
          final ar = us.data?.data()?['autoReport'] as Map?;
          final on = ar != null && ((ar['sections'] as List?) ?? const []).isNotEmpty;
          return SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Send this report automatically every month'),
            subtitle: Text(on ? 'On: "${ar?['title']}" goes to the client on the 1st of each month.' : 'Off'),
            value: on,
            onChanged: (v) async {
              try {
                await _user(widget.uid).update({
                  'autoReport': v
                      ? {'title': _title.text.trim().isEmpty ? _template : _title.text.trim(), 'sections': _ordered}
                      : {'title': '', 'sections': <String>[]},
                });
                if (mounted) _toast(context, v ? 'Monthly report switched on.' : 'Monthly report switched off.');
              } catch (e) {
                if (mounted) _toast(context, 'Could not save: $e');
              }
            },
          );
        },
      ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (isAdmin())
          TextButton.icon(
            onPressed: () async {
              final name = _title.text.trim();
              if (name.isEmpty || _sections.isEmpty) {
                _toast(context, 'Give it a title and pick sections first.');
                return;
              }
              await _customTemplates.doc(name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim().replaceAll(' ', '_'))
                  .set({'name': name.length > 60 ? name.substring(0, 60) : name, 'sections': _ordered,
                        'by': _myEmail(), 'at': FieldValue.serverTimestamp()});
              if (mounted) _toast(context, 'Saved as a template for every client.');
            },
            icon: const Icon(Icons.bookmark_add_outlined),
            label: const Text('Save as template'),
          ),
        OutlinedButton.icon(
          onPressed: () => _shareReport(context, widget.uid, _month,
              _title.text.trim().isEmpty ? _template : _title.text.trim(), _ordered),
          icon: const Icon(Icons.picture_as_pdf),
          label: const Text('Preview PDF'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _send,
          icon: const Icon(Icons.send),
          label: Text(_busy ? 'Sending…' : 'Send to client'),
        ),
      ]),
      const SizedBox(height: 16),
      Text('Sent reports', style: t.titleMedium),
      _ReportList(uid: widget.uid),
    ]);
  }
}

class _ReportList extends StatelessWidget {
  const _ReportList({required this.uid});
  final String uid;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(uid).collection('reports').orderBy('at', descending: true).limit(24).snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? const [];
        if (docs.isEmpty) return const Padding(padding: EdgeInsets.all(8), child: Text('No reports sent yet.'));
        return Column(children: [
          for (final r in docs)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.description_outlined),
              title: Text('${r.data()['title']}'),
              subtitle: Text(_monthLong('${r.data()['month']}')),
              trailing: IconButton(
                icon: const Icon(Icons.picture_as_pdf),
                tooltip: 'Download PDF',
                onPressed: () => _shareReport(context, uid, '${r.data()['month']}', '${r.data()['title']}',
                    ((r.data()['sections'] as List?) ?? const []).map((e) => '$e').toList()),
              ),
            ),
        ]);
      },
    );
  }
}

/// Client side: the reports the team has sent.
class MyReportsCard extends StatelessWidget {
  const MyReportsCard({super.key});
  @override
  Widget build(BuildContext context) {
    final uid = _me();
    if (uid.isEmpty || _isStaffSide) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.description_outlined),
            const SizedBox(width: 8),
            Text('My reports', style: Theme.of(context).textTheme.titleMedium),
          ]),
          _ReportList(uid: uid),
        ]),
      ),
    );
  }
}

/// Facebook/Instagram connection status, with a connect button.
class _MetaConnectRow extends StatefulWidget {
  const _MetaConnectRow({required this.uid});
  final String uid;
  @override
  State<_MetaConnectRow> createState() => _MetaConnectRowState();
}

class _MetaConnectRowState extends State<_MetaConnectRow> {
  bool _busy = false;
  Future<void> _connect() async {
    setState(() => _busy = true);
    try {
      final j = await _callApi('metaConnectStart', {'uid': widget.uid});
      await launchUrl(Uri.parse('${j['url']}'), webOnlyWindowName: '_self');
    } catch (e) {
      if (mounted) _toast(context, '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).snapshots(),
      builder: (context, snap) {
        final d = snap.data?.data() ?? const {};
        final c = (d['connections'] as Map?) ?? const {};
        final mp = d['metaPage'] as Map?;
        final on = c['facebook'] == true && mp != null;
        return Card(
          child: ListTile(
            leading: Icon(on ? Icons.check_circle : Icons.link, color: on ? Colors.green : null),
            title: Text(on ? 'Facebook: ${mp['name']}' : 'Facebook and Instagram not connected'),
            subtitle: Text(on
                ? ((mp['ig'] ?? '').toString().isNotEmpty
                    ? 'Instagram @${mp['ig']} · results update every week, posts go out automatically'
                    : 'No Instagram business account linked to this Page')
                : 'Connect to post automatically and fill these results with real numbers.'),
            trailing: TextButton(onPressed: _busy ? null : _connect, child: Text(on ? 'Reconnect' : 'Connect')),
          ),
        );
      },
    );
  }
}

// ============================================================ Search keywords
// At least 10 keywords per client (up to 30). The first 4 are the main ones
// (full Google Maps grid); the rest are checked from the business location.
// Clients and the team can edit them; AI can suggest more.
const minKeywords = 10, maxKeywords = 30;

List<String> keywordsOf(Map<String, dynamic> d) {
  final l = d['seoKeywordList'];
  if (l is List && l.isNotEmpty) return l.map((e) => '$e').toList();
  return '${d['seoKeywords'] ?? ''}'.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
}

class KeywordsEditor extends StatefulWidget {
  const KeywordsEditor({super.key, required this.uid});
  final String uid;
  @override
  State<KeywordsEditor> createState() => _KeywordsEditorState();
}

class _KeywordsEditorState extends State<KeywordsEditor> {
  List<String>? _list; // local copy being edited
  int _max = maxKeywords; // 10 on the Basic plan, 30 otherwise
  bool _dirty = false, _busy = false, _asking = false;
  final _add = TextEditingController();
  List<String> _ideas = [];
  final Set<String> _picked = {};

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  void _addText() {
    final parts = _add.text.split(',').map((s) => s.trim().toLowerCase()).where((s) => s.length > 1);
    setState(() {
      for (final p in parts) {
        if (_list!.length >= _max) break;
        if (!_list!.any((x) => x.toLowerCase() == p)) _list!.add(p.length > 60 ? p.substring(0, 60) : p);
      }
      _add.clear();
      _dirty = true;
    });
  }

  Future<void> _suggest() async {
    setState(() => _asking = true);
    try {
      final j = await _callApi('aiKeywords', {'uid': widget.uid, 'have': _list});
      final ideas = ((j['keywords'] as List?) ?? const []).map((e) => '$e').toList();
      setState(() {
        _ideas = ideas;
        _picked
          ..clear()
          ..addAll(ideas.take((minKeywords - _list!.length).clamp(0, ideas.length)));
      });
      if (ideas.isEmpty && mounted) _toast(context, 'No new ideas this time. Try again later.');
    } catch (e) {
      if (mounted) _toast(context, '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  Future<void> _save() async {
    final l = _list!;
    if (l.length < minKeywords) {
      _toast(context, 'Please add at least $minKeywords keywords (you have ${l.length}).');
      return;
    }
    setState(() => _busy = true);
    try {
      final main = l.take(4).join(', ');
      await _user(widget.uid).set({
        'seoKeywordList': l.take(_max).toList(),
        'seoKeywords': main.length > 200 ? main.substring(0, 200) : main,
        'seoKeywordsAuto': false,
      }, SetOptions(merge: true));
      await logActivity(widget.uid, 'Search keywords updated (${l.length}). They are checked in the next weekly report.');
      setState(() => _dirty = false);
      if (mounted) _toast(context, 'Saved. Positions update in the next check.');
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).snapshots(),
      builder: (context, snap) {
        final d = snap.data?.data() ?? const <String, dynamic>{};
        _max = planAllows(d, 'reachMap') ? maxKeywords : minKeywords;
        if (snap.hasData && (_list == null || !_dirty)) _list = keywordsOf(d);
        final list = _list ?? const <String>[];
        final ranks = {
          for (final r in (((d['seoData'] as Map?)?['keywordRanks'] as List?) ?? const []).whereType<Map>())
            '${r['k']}'.toLowerCase(): r['rank'],
        };
        final short = list.length < minKeywords;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.key),
                const SizedBox(width: 8),
                Expanded(child: Text('Search keywords', style: t.titleMedium)),
                Text('${list.length} / $_max', style: t.labelMedium?.copyWith(color: short ? cs.error : null)),
              ]),
              const SizedBox(height: 4),
              Text(
                short
                    ? 'Add at least $minKeywords keywords that customers type into Google. Tap "Suggest with AI" for ideas.'
                    : '★ = main keywords (first 4): checked across 25 spots on the map. The rest are checked from your location. '
                        'Tap a keyword to make it main, or ✕ to remove it.',
                style: t.bodySmall?.copyWith(color: short ? cs.error : null),
              ),
              if (d['seoKeywordsAuto'] == true && !_dirty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('These were picked by AI. Change them any time.', style: t.bodySmall),
                ),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (i, k) in list.indexed)
                  InputChip(
                    avatar: i < 4 ? const Icon(Icons.star, size: 16) : null,
                    label: Text(ranks.containsKey(k.toLowerCase())
                        ? '$k  ·  ${ranks[k.toLowerCase()] ?? '–'}'
                        : k),
                    onPressed: i < 4
                        ? null
                        : () => setState(() {
                              _list!.removeAt(i);
                              _list!.insert(0, k);
                              _dirty = true;
                            }),
                    onDeleted: () => setState(() {
                      _list!.removeAt(i);
                      _dirty = true;
                    }),
                  ),
              ]),
              if (ranks.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('The number after each keyword is its latest Google Maps position (1 = top, – = not in top 20).',
                      style: t.bodySmall),
                ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _add,
                    enabled: list.length < _max,
                    decoration: const InputDecoration(
                        labelText: 'Add keywords', hintText: 'e.g. indian restaurant near me, best biryani',
                        border: OutlineInputBorder(), isDense: true),
                    onSubmitted: (_) => _addText(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(onPressed: _addText, icon: const Icon(Icons.add)),
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: _asking || list.length >= _max ? null : _suggest,
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(_asking ? 'Thinking…' : 'Suggest with AI'),
                ),
                FilledButton.icon(
                  onPressed: _busy || !_dirty ? null : _save,
                  icon: const Icon(Icons.save),
                  label: Text(_busy ? 'Saving…' : 'Save keywords'),
                ),
              ]),
              if (_ideas.isNotEmpty) ...[
                const Divider(height: 24),
                Text('AI ideas: tick the ones you want', style: t.titleSmall),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final k in _ideas.where((k) => !list.any((x) => x.toLowerCase() == k.toLowerCase())))
                    FilterChip(
                      label: Text(k),
                      selected: _picked.contains(k),
                      onSelected: (v) => setState(() => v ? _picked.add(k) : _picked.remove(k)),
                    ),
                ]),
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: _picked.isEmpty
                      ? null
                      : () => setState(() {
                            for (final k in _picked) {
                              if (_list!.length < _max && !_list!.any((x) => x.toLowerCase() == k.toLowerCase())) {
                                _list!.add(k);
                              }
                            }
                            _ideas = [];
                            _picked.clear();
                            _dirty = true;
                          }),
                  icon: const Icon(Icons.playlist_add),
                  label: Text('Add ${_picked.length} selected'),
                ),
              ],
            ]),
          ),
        );
      },
    );
  }
}

// ============================================================ AI PR
// Media that AI tools quote, a media list with AI pitches, and mentions.
const prStatuses = <String, String>{
  'new': 'New', 'drafted': 'Pitch ready', 'sent': 'Sent', 'replied': 'Replied', 'featured': 'Featured ⭐', 'no': 'Not interested',
};

class AiPrScreen extends StatefulWidget {
  const AiPrScreen({super.key, required this.uid});
  final String uid;
  @override
  State<AiPrScreen> createState() => _AiPrScreenState();
}

class _AiPrScreenState extends State<AiPrScreen> {
  bool _finding = false;
  CollectionReference<Map<String, dynamic>> get _list => _user(widget.uid).collection('prList');

  Future<void> _find() async {
    setState(() => _finding = true);
    try {
      final j = await _callApi('prFind', {'uid': widget.uid});
      if (mounted) _toast(context, 'Found ${j['found']} outlets, ${j['added']} new added to your media list.');
    } catch (e) {
      if (mounted) _toast(context, '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _finding = false);
    }
  }

  Future<void> _pitch(String id, Map<String, dynamic> o) async {
    final angle = TextEditingController();
    String? text = (o['pitch'] as String?);
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        Future<void> write() async {
          setD(() => busy = true);
          try {
            final j = await _callApi('prPitch', {'uid': widget.uid, 'id': id, 'angle': angle.text.trim()});
            setD(() => text = '${j['pitch']}');
          } catch (e) {
            if (ctx.mounted) _toast(ctx, '$e'.replaceFirst('Exception: ', ''));
          } finally {
            setD(() => busy = false);
          }
        }

        final t = text;
        final subject = t != null && t.startsWith('Subject:') ? t.split('\n').first.substring(8).trim() : 'Story idea';
        final body = t != null && t.startsWith('Subject:') ? t.split('\n').skip(1).join('\n').trim() : (t ?? '');
        return AlertDialog(
          title: Text('Pitch to ${o['name']}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextField(
                  controller: angle,
                  decoration: const InputDecoration(
                      labelText: 'Story angle (optional)', hintText: 'e.g. family-run since 1964, new tasting menu'),
                ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: busy ? null : write,
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(busy ? 'Writing…' : (t == null ? 'Write pitch with AI' : 'Write again')),
                ),
                if (t != null) ...[
                  const SizedBox(height: 12),
                  SelectableText(t),
                  const SizedBox(height: 8),
                  Text('Read it, fill in your name and phone, then send it from your own email to the outlet '
                      '(use their contact page to find the right address).',
                      style: Theme.of(ctx).textTheme.bodySmall),
                ],
              ]),
            ),
          ),
          actions: [
            if (t != null) ...[
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: t));
                  _toast(ctx, 'Copied');
                },
                child: const Text('Copy'),
              ),
              TextButton(
                onPressed: () => launchUrl(Uri(scheme: 'mailto', queryParameters: {'subject': subject, 'body': body})),
                child: const Text('Open in email'),
              ),
              TextButton(
                onPressed: () async {
                  await _list.doc(id).update({'status': 'sent'});
                  await logActivity(widget.uid, 'PR pitch sent to ${o['name']}.');
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Mark as sent'),
              ),
            ],
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        );
      }),
    );
  }

  Future<void> _addManual() async {
    final name = TextEditingController(), url = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add an outlet'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name (paper, blog, creator)')),
          TextField(controller: url, decoration: const InputDecoration(labelText: 'Website or profile link')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final u = url.text.trim().startsWith('http') ? url.text.trim() : (url.text.trim().isEmpty ? '' : 'https://${url.text.trim()}');
    await _list.add({
      'name': name.text.trim().length > 100 ? name.text.trim().substring(0, 100) : name.text.trim(),
      'type': 'other', 'url': u, 'contactUrl': u, 'status': 'new', 'by': _myEmail(),
      'at': FieldValue.serverTimestamp(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).snapshots(),
      builder: (context, us) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _list.orderBy('at', descending: true).limit(100).snapshots(),
        builder: (context, ls) {
          final u = us.data?.data() ?? const <String, dynamic>{};
          final pr = (u['prData'] as Map?) ?? const {};
          final mentions = ((pr['mentions'] as List?) ?? const []).whereType<Map>().toList();
          // AI-cited sites: from the saved PR data, or straight from the last AI search check.
          var cited = ((pr['cited'] as List?) ?? const []).whereType<Map>().toList();
          if (cited.isEmpty) {
            final count = <String, int>{};
            for (final r in (((u['aiVisibility'] as Map?)?['results'] as List?) ?? const []).whereType<Map>()) {
              for (final s in ((r['sources'] as List?) ?? const []).whereType<Map>()) {
                final dom = '${s['title'] ?? ''}'.toLowerCase().replaceFirst('www.', '');
                if (dom.contains('.')) count[dom] = (count[dom] ?? 0) + 1;
              }
            }
            cited = (count.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
                .take(15).map((e) => {'site': e.key, 'n': e.value}).toList();
          }
          final docs = ls.data?.docs ?? const [];
          int n(String st) => docs.where((d) => d.data()['status'] == st).length;
          return DefaultTabController(
            length: 3,
            child: Column(children: [
              const TabBar(tabs: [Tab(text: 'Dashboard'), Tab(text: 'Media list'), Tab(text: 'Mentions')]),
              Expanded(
                child: TabBarView(children: [
                  // Dashboard
                  ListView(padding: const EdgeInsets.all(16), children: [
                    _Metrics([
                      ('Media list', '${docs.length}', '${n('sent')} pitched'),
                      ('Replies', '${n('replied') + n('featured')}', '${n('featured')} featured'),
                      ('Mentions found', '${mentions.length}', '${mentions.where((m) => m['isNew'] == true).length} new'),
                    ]),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _finding ? null : _find,
                      icon: const Icon(Icons.travel_explore),
                      label: Text(_finding ? 'Searching… (about a minute)' : 'Find media with AI'),
                    ),
                    const SizedBox(height: 16),
                    Text('Sites AI tools quote for this area', style: t.titleMedium),
                    Text('When ChatGPT-style tools answer "best places near you", they lean on these sites. '
                        'Getting listed or reviewed on them helps you get recommended.', style: t.bodySmall),
                    const SizedBox(height: 6),
                    if (cited.isEmpty)
                      const Text('Run the AI search check first (Local SEO > AI search) to see these.')
                    else
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final c in cited)
                          ActionChip(
                            avatar: const Icon(Icons.auto_awesome, size: 16),
                            label: Text('${c['site']} · ${c['n']}'),
                            onPressed: () => launchUrl(Uri.parse('https://${c['site']}'), webOnlyWindowName: '_blank'),
                          ),
                      ]),
                  ]),
                  // Media list
                  ListView(padding: const EdgeInsets.all(16), children: [
                    Row(children: [
                      Expanded(child: Text('${docs.length} outlets', style: t.titleMedium)),
                      TextButton.icon(onPressed: _addManual, icon: const Icon(Icons.add), label: const Text('Add')),
                    ]),
                    if (docs.isEmpty) const Text('Tap "Find media with AI" on the Dashboard to build your list.'),
                    for (final d in docs)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(
                                child: Text('${d.data()['name']}', style: t.titleSmall),
                              ),
                              if (d.data()['aiCited'] == true)
                                const Tooltip(message: 'Quoted by AI tools', child: Icon(Icons.auto_awesome, size: 16)),
                              const SizedBox(width: 6),
                              DropdownButton<String>(
                                value: prStatuses.containsKey(d.data()['status']) ? '${d.data()['status']}' : 'new',
                                isDense: true,
                                underline: const SizedBox.shrink(),
                                items: [for (final e in prStatuses.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                                onChanged: (v) => v == null ? null : d.reference.update({'status': v}),
                              ),
                            ]),
                            Text('${d.data()['type'] ?? ''}${(d.data()['why'] ?? '').toString().isNotEmpty ? ' · ${d.data()['why']}' : ''}',
                                style: t.bodySmall),
                            Wrap(spacing: 4, children: [
                              if ((d.data()['contactUrl'] ?? '').toString().isNotEmpty)
                                TextButton.icon(
                                  onPressed: () => launchUrl(Uri.parse('${d.data()['contactUrl']}'), webOnlyWindowName: '_blank'),
                                  icon: const Icon(Icons.open_in_new, size: 16),
                                  label: const Text('Contact page'),
                                ),
                              TextButton.icon(
                                onPressed: () => _pitch(d.id, d.data()),
                                icon: const Icon(Icons.edit_note, size: 18),
                                label: Text((d.data()['pitch'] ?? '').toString().isEmpty ? 'Write pitch' : 'View pitch'),
                              ),
                              TextButton.icon(
                                onPressed: () => d.reference.delete(),
                                icon: const Icon(Icons.delete_outline, size: 16),
                                label: const Text('Remove'),
                              ),
                            ]),
                          ]),
                        ),
                      ),
                  ]),
                  // Mentions
                  ListView(padding: const EdgeInsets.all(16), children: [
                    Text('Where the business was mentioned online', style: t.titleMedium),
                    Text('Checked every week (news, blogs, guides, lists).', style: t.bodySmall),
                    const SizedBox(height: 8),
                    if (mentions.isEmpty) const Text('No mentions found yet. The weekly check will keep looking.'),
                    for (final m in mentions)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(m['isNew'] == true ? Icons.fiber_new : Icons.article_outlined),
                        title: Text('${m['title']}'),
                        subtitle: Text('${m['source'] ?? ''}${(m['date'] ?? '').toString().isNotEmpty ? ' · ${m['date']}' : ''}'),
                        onTap: () => launchUrl(Uri.parse('${m['url']}'), webOnlyWindowName: '_blank'),
                      ),
                  ]),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }
}

/// The agency's Reports suite: every report sent, create one for any client,
/// templates and your report theme (like a "My Reports" suite).
class ReportsHubScreen extends StatelessWidget {
  const ReportsHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 4,
      child: Column(children: [
        TabBar(isScrollable: true, tabs: [
          Tab(text: 'My Reports'), Tab(text: 'Create report'), Tab(text: 'Templates'), Tab(text: 'Themes'),
        ]),
        Expanded(child: TabBarView(children: [_AllReports(), _CreateReport(), _TemplatesTab(), _ThemeTab()])),
      ]),
    );
  }
}

class _AllReports extends StatelessWidget {
  const _AllReports();
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collectionGroup('reports').limit(300).snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Padding(padding: const EdgeInsets.all(16), child: Text('Could not load: ${snap.error}'));
        final docs = [...(snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[])];
        docs.sort((a, b) {
          final x = a.data()['at'], y = b.data()['at'];
          return (y is Timestamp ? y.millisecondsSinceEpoch : 0).compareTo(x is Timestamp ? x.millisecondsSinceEpoch : 0);
        });
        if (docs.isEmpty) {
          return const Padding(padding: EdgeInsets.all(16), child: Text('No reports yet. Use "Create report" to make the first one.'));
        }
        return ListView(padding: const EdgeInsets.all(12), children: [
          for (final r in docs)
            Card(
              child: ListTile(
                leading: Icon(r.data()['by'] == 'auto' ? Icons.schedule_send : Icons.description_outlined),
                title: Text('${r.data()['title']}'),
                subtitle: Text('${(r.data()['business'] ?? '').toString().isEmpty ? 'Client' : r.data()['business']}'
                    ' · ${_monthLong('${r.data()['month']}')}${r.data()['by'] == 'auto' ? ' · sent automatically' : ''}'),
                trailing: IconButton(
                  tooltip: 'Download PDF',
                  icon: const Icon(Icons.picture_as_pdf),
                  onPressed: () => _shareReport(context, r.reference.parent.parent!.id, '${r.data()['month']}',
                      '${r.data()['title']}', ((r.data()['sections'] as List?) ?? const []).map((e) => '$e').toList()),
                ),
              ),
            ),
        ]);
      },
    );
  }
}

class _CreateReport extends StatelessWidget {
  const _CreateReport();
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').where('seoBusiness', isGreaterThan: '').limit(300).snapshots(),
      builder: (context, snap) {
        final docs = [...(snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[])]
          ..sort((a, b) => '${a.data()['seoBusiness']}'.toLowerCase().compareTo('${b.data()['seoBusiness']}'.toLowerCase()));
        return ListView(padding: const EdgeInsets.all(12), children: [
          const Padding(
            padding: EdgeInsets.all(4),
            child: Text('Pick a client to make a report: choose a template or your own sections, then preview or send.'),
          ),
          for (final d in docs)
            ListTile(
              leading: const Icon(Icons.storefront),
              title: Text('${d.data()['seoBusiness']}'),
              subtitle: Text('${d.data()['seoArea'] ?? ''}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openPage(context, 'Report · ${d.data()['seoBusiness']}', ReportBuilderScreen(uid: d.id)),
            ),
        ]);
      },
    );
  }
}

class _TemplatesTab extends StatelessWidget {
  const _TemplatesTab();
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _customTemplates.snapshots(),
      builder: (context, snap) {
        final custom = snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        String names(List l) => l.map((e) => reportSections['$e'] ?? '$e').join(', ');
        return ListView(padding: const EdgeInsets.all(12), children: [
          Text('Top templates', style: t.titleMedium),
          for (final e in reportTemplates.entries)
            ListTile(leading: const Icon(Icons.article_outlined), title: Text(e.key), subtitle: Text(names(e.value))),
          const Divider(),
          Text('Your templates', style: t.titleMedium),
          if (custom.isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Make one in any client\'s report maker: pick sections, name it, tap "Save as template".'),
            ),
          for (final d in custom)
            ListTile(
              leading: const Icon(Icons.bookmark),
              title: Text('${d.data()['name']}'),
              subtitle: Text(names((d.data()['sections'] as List?) ?? const [])),
              trailing: isAdmin()
                  ? IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => d.reference.delete())
                  : null,
            ),
        ]);
      },
    );
  }
}

class _ThemeTab extends StatefulWidget {
  const _ThemeTab();
  @override
  State<_ThemeTab> createState() => _ThemeTabState();
}

class _ThemeTabState extends State<_ThemeTab> {
  final _name = TextEditingController(), _logo = TextEditingController(), _footer = TextEditingController();
  String _color = '7A2E0E';
  bool _loaded = false;
  static const _colors = ['7A2E0E', '1A237E', '00695C', '2E7D32', 'AD1457', '6A1B9A', 'E65100', '263238'];

  @override
  void initState() {
    super.initState();
    _reportThemeDoc.get().then((d) {
      final m = d.data() ?? {};
      setState(() {
        _name.text = '${m['name'] ?? 'Meghna Marketing'}';
        _logo.text = '${m['logoUrl'] ?? ''}';
        _footer.text = '${m['footer'] ?? ''}';
        _color = '${m['color'] ?? _color}'.replaceAll('#', '');
        _loaded = true;
      });
    }).catchError((_) => setState(() => _loaded = true));
  }

  Future<void> _save() async {
    final logo = _logo.text.trim();
    if (logo.isNotEmpty && !logo.startsWith('https://')) {
      _toast(context, 'The logo link must start with https://');
      return;
    }
    try {
      await _reportThemeDoc.set({
        'name': _name.text.trim(), 'color': _color, 'logoUrl': logo, 'footer': _footer.text.trim(),
      });
      if (mounted) _toast(context, 'Theme saved. Every new PDF uses it.');
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    final admin = isAdmin();
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Your branding on every client report.'),
      const SizedBox(height: 12),
      TextField(controller: _name, enabled: admin, decoration: const InputDecoration(labelText: 'Name at the top')),
      TextField(
        controller: _logo,
        enabled: admin,
        decoration: const InputDecoration(labelText: 'Logo link (https://..., PNG or JPG)'),
      ),
      TextField(
        controller: _footer,
        enabled: admin,
        decoration: const InputDecoration(labelText: 'Footer text', hintText: 'e.g. meghnamarketing.com · 07429 993888'),
      ),
      const SizedBox(height: 12),
      const Text('Colour'),
      const SizedBox(height: 6),
      Wrap(spacing: 8, children: [
        for (final c in _colors)
          GestureDetector(
            onTap: admin ? () => setState(() => _color = c) : null,
            child: CircleAvatar(
              radius: 16,
              backgroundColor: Color(int.parse('FF$c', radix: 16)),
              child: _color == c ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
            ),
          ),
      ]),
      const SizedBox(height: 16),
      if (admin) FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Save theme')),
    ]);
  }
}


/// Opens the secure Stripe payment page for the client's monthly plan.
Future<void> startCardPayment(BuildContext context, String plan, {String billing = 'month', bool forcePlan = false}) async {
  _toast(context, 'Opening the secure payment page…');
  try {
    final r = await _callApi('payStart', {'plan': plan, 'billing': billing, 'forcePlan': forcePlan});
    final url = '${r['url'] ?? ''}';
    if (url.startsWith('https://')) {
      await launchUrl(Uri.parse(url), webOnlyWindowName: '_self');
    }
  } catch (e) {
    if (context.mounted) _toast(context, _err(e));
  }
}

/// Website check: speed, title, phone friendliness, broken links and more.
class WebsiteCheckCard extends StatefulWidget {
  const WebsiteCheckCard({super.key, required this.uid, required this.data});
  final String uid;
  final Map<String, dynamic> data;
  @override
  State<WebsiteCheckCard> createState() => _WebsiteCheckCardState();
}

class _WebsiteCheckCardState extends State<WebsiteCheckCard> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      final r = await _callApi('siteAudit', {'uid': widget.uid});
      if (mounted) _toast(context, 'Website checked: ${r['score']}/100.');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final a = widget.data['siteAudit'] is Map ? Map<String, dynamic>.from(widget.data['siteAudit'] as Map) : null;
    final checks = ((a?['checks'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final bad = checks.where((c) => c['ok'] != true).toList();
    final good = checks.where((c) => c['ok'] == true).toList();
    final score = (a?['score'] as num?)?.toInt();
    final col = score == null ? Colors.grey : score >= 80 ? Colors.green : score >= 50 ? Colors.orange : Colors.red;
    return _Section('Website check', icon: Icons.speed, [
      const Text('Checks your website like Google does: speed on phones, title and description, '
          'mobile friendliness, your details, broken links and more. It also runs every month.'),
      const SizedBox(height: 10),
      if (a != null) ...[
        Row(children: [
          CircleAvatar(radius: 28, backgroundColor: col, child: Text('$score', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${a['url'] ?? ''}', style: t.titleSmall, overflow: TextOverflow.ellipsis),
              if (a['speed'] != null) Text('Phone speed ${a['speed']}/100${'${a['lcp'] ?? ''}'.isEmpty ? '' : ' · main content in ${a['lcp']}'}', style: t.bodySmall),
              Text('${bad.length} to fix · ${good.length} good${a['at'] is Timestamp ? ' · checked ${_dayMonth((a['at'] as Timestamp).toDate())}' : ''}', style: t.bodySmall),
            ]),
          ),
        ]),
        const SizedBox(height: 8),
        for (final c in bad)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.error_outline, color: Colors.orange),
            title: Text('${c['name']}'),
            subtitle: Text('${c['tip']}'),
          ),
        if (good.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('${good.length} things already good', style: t.bodyMedium),
            children: [
              for (final c in good)
                ListTile(dense: true, leading: const Icon(Icons.check_circle, color: Colors.green), title: Text('${c['name']}')),
            ],
          ),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: _busy ? null : _run,
          icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.play_arrow),
          label: Text(_busy ? 'Checking (up to a minute)…' : (a == null ? 'Check my website' : 'Check again')),
        ),
      ),
    ]);
  }
}

/// The bell: alerts like a new low review, a competitor jumping ahead,
/// listings with wrong details or a new report.
class AlertsBell extends StatelessWidget {
  const AlertsBell({super.key});
  @override
  Widget build(BuildContext context) {
    final uid = _me();
    if (uid.isEmpty || _isStaffSide) return const SizedBox.shrink();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(uid).collection('alerts').where('read', isEqualTo: false).limit(50).snapshots(),
      builder: (context, snap) {
        final n = snap.data?.docs.length ?? 0;
        return IconButton(
          tooltip: 'Alerts',
          onPressed: () => openPage(context, 'Alerts', AlertsScreen(uid: uid)),
          icon: Badge(isLabelVisible: n > 0, label: Text(n > 9 ? '9+' : '$n'), child: const Icon(Icons.notifications_outlined)),
        );
      },
    );
  }
}

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key, required this.uid});
  final String uid;
  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  static const _icons = {
    'seo': Icons.travel_explore, 'listings': Icons.list_alt, 'website': Icons.web,
    'report': Icons.description_outlined, 'payment': Icons.credit_card, 'info': Icons.notifications,
  };

  @override
  void initState() {
    super.initState();
    // Opening the list marks everything as read.
    _user(widget.uid).collection('alerts').where('read', isEqualTo: false).limit(50).get().then((q) async {
      for (final d in q.docs) {
        await d.reference.update({'read': true}).catchError((_) {});
      }
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).collection('alerts').orderBy('at', descending: true).limit(60).snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        if (snap.hasData && docs.isEmpty) {
          return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No alerts yet. We will tell you here about new reviews, competitors, listings and reports.')));
        }
        return ListView(padding: const EdgeInsets.all(12), children: [
          for (final d in docs)
            Card(
              child: ListTile(
                leading: Icon(_icons[d.data()['kind']] ?? Icons.notifications,
                    color: d.data()['read'] == true ? Colors.grey : Theme.of(context).colorScheme.primary),
                title: Text('${d.data()['text']}'),
                subtitle: d.data()['at'] is Timestamp ? Text(_dayMonth((d.data()['at'] as Timestamp).toDate())) : null,
              ),
            ),
        ]);
      },
    );
  }
}

/// A client connects their own AI account (ChatGPT, Claude or Gemini API key).
/// The app's AI writing, replies and plans then run on their account.
class OwnAiCard extends StatefulWidget {
  const OwnAiCard({super.key, required this.uid});
  final String uid;
  @override
  State<OwnAiCard> createState() => _OwnAiCardState();
}

class _OwnAiCardState extends State<OwnAiCard> {
  static const _providers = {
    'openai': ('ChatGPT (OpenAI)', 'https://platform.openai.com/api-keys'),
    'anthropic': ('Claude (Anthropic)', 'https://console.anthropic.com/settings/keys'),
    'google': ('Gemini (Google)', 'https://aistudio.google.com/app/apikey'),
    'groq': ('Groq (free tier)', 'https://console.groq.com/keys'),
    'mistral': ('Mistral (free tier)', 'https://console.mistral.ai/api-keys'),
  };
  String _p = 'openai';
  final _key = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _save({bool remove = false}) async {
    setState(() => _busy = true);
    try {
      final body = <String, dynamic>{'uid': widget.uid};
      if (remove) {
        body['remove'] = true;
      } else {
        body['provider'] = _p;
        body['key'] = _key.text.trim();
      }
      final r = await _callApi('aiKeySave', body);
      _key.clear();
      if (mounted) {
        _toast(context, remove ? 'Disconnected. The app\'s own AI is used again.' : 'Connected: ${r['name']} (${r['model']}).');
      }
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).snapshots(),
      builder: (context, snap) {
        final own = snap.data?.data()?['aiOwn'] as Map?;
        final on = own != null && own['provider'] != null;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.auto_awesome),
                const SizedBox(width: 8),
                Expanded(child: Text('Use your own AI account', style: t.titleMedium)),
              ]),
              const SizedBox(height: 6),
              const Text('Connect ChatGPT, Claude or Gemini with an API key. Your posts, review replies, '
                  'offers and plans are then written by your own AI. Searches of Google always use Gemini.'),
              const SizedBox(height: 4),
              Text('An API key is different from a ChatGPT Plus or Claude Pro subscription. '
                  'Create one on the provider\'s developer site and add a little credit there.', style: t.bodySmall),
              const SizedBox(height: 10),
              if (on) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.check_circle, color: Colors.green),
                  title: Text('Connected: ${own['name']}'),
                  subtitle: Text('Key ending ${own['last4'] ?? '…'} · model ${own['model'] ?? ''}'
                      '${'${own['error'] ?? ''}'.isNotEmpty ? '\nLast problem: ${own['error']} (the app used its own AI instead)' : ''}'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _save(remove: true),
                  icon: const Icon(Icons.link_off),
                  label: const Text('Disconnect'),
                ),
              ] else ...[
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in _providers.entries)
                    ChoiceChip(label: Text(e.value.$1), selected: _p == e.key, onSelected: (_) => setState(() => _p = e.key)),
                ]),
                const SizedBox(height: 8),
                TextField(
                  controller: _key,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(labelText: 'Paste your API key', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _save(),
                    icon: _busy
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.link),
                    label: const Text('Test and connect'),
                  ),
                  TextButton.icon(
                    onPressed: () => launchUrl(Uri.parse(_providers[_p]!.$2), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('Get a key'),
                  ),
                ]),
              ],
            ]),
          ),
        );
      },
    );
  }
}

/// Client: connect till (Square, SumUp) and email-list tools (Mailchimp, Klaviyo, Brevo) with an API key.
/// The key goes straight to the server, is tested, and is never shown again (only the last 4 characters).
class ToolKeysCard extends StatefulWidget {
  const ToolKeysCard({super.key, required this.uid});
  final String uid;
  @override
  State<ToolKeysCard> createState() => _ToolKeysCardState();
}

class _ToolKeysCardState extends State<ToolKeysCard> {
  // id: (name, what we use it for, where to get the key, how)
  static const _tools = {
    'square': ('Square', 'Daily till sales', 'https://developer.squareup.com/apps',
        'Open Square Developer, tap "+" to make an app (any name), switch to Production and copy the "Production access token".'),
    'sumup': ('SumUp', 'Daily card sales', 'https://me.sumup.com/settings/api-keys',
        'In the SumUp dashboard go to Settings > For developers > API keys, create a key and copy it.'),
    'mailchimp': ('Mailchimp', 'Email list size and offers', 'https://admin.mailchimp.com/account/api/',
        'Profile > Extras > API keys > Create a key. Copy the whole key, including the end like -us21.'),
    'klaviyo': ('Klaviyo', 'Email list size and offers', 'https://www.klaviyo.com/settings/account/api-keys',
        'Settings > API keys > Create Private API Key. Choose "Read-only" (or Full if you want us to send offers).'),
    'brevo': ('Brevo', 'Email list size and offers', 'https://app.brevo.com/settings/keys/api',
        'Settings > SMTP & API > API keys > Generate a new API key and copy it.'),
  };
  String _p = 'square';
  final _key = TextEditingController();
  String? _busy;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _call(String tool, {bool remove = false, bool sync = false}) async {
    setState(() => _busy = tool);
    try {
      final body = <String, dynamic>{'uid': widget.uid, 'tool': tool};
      if (remove) {
        body['remove'] = true;
      } else if (sync) {
        body['sync'] = true;
      } else {
        body['key'] = _key.text.trim();
      }
      final r = await _callApi('toolKeySave', body);
      if (!remove && !sync) _key.clear();
      if (mounted) {
        _toast(context, remove
            ? '${_tools[tool]!.$1} disconnected.'
            : sync
                ? 'Updated: ${r['summary'] ?? ''}'
                : 'Connected: ${r['account'] ?? _tools[tool]!.$1}. ${r['summary'] ?? ''}');
      }
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).snapshots(),
      builder: (context, snap) {
        final tools = (snap.data?.data()?['tools'] as Map?) ?? const {};
        final free = _tools.keys.where((k) => tools[k] == null).toList();
        if (!free.contains(_p) && free.isNotEmpty) _p = free.first;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.vpn_key_outlined),
                const SizedBox(width: 8),
                Expanded(child: Text('Connect your till and email list', style: t.titleMedium)),
              ]),
              const SizedBox(height: 6),
              const Text('Paste a key from Square, SumUp, Mailchimp, Klaviyo or Brevo. Every night the app '
                  'brings in your sales and list size, so you can see which marketing brings money.'),
              const SizedBox(height: 4),
              Text('Your key is tested, kept locked on our server and never shown again. '
                  'Never send a key by WhatsApp or email. You can disconnect or delete the key in that app any time.',
                  style: t.bodySmall),
              for (final e in _tools.entries)
                if (tools[e.key] is Map) ...[
                  const Divider(height: 20),
                  Builder(builder: (_) {
                    final m = tools[e.key] as Map;
                    final ok = m['ok'] != false;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(ok ? Icons.check_circle : Icons.error_outline,
                          color: ok ? Colors.green : Theme.of(context).colorScheme.error),
                      title: Text('${e.value.$1}${'${m['account'] ?? ''}'.isNotEmpty ? ' · ${m['account']}' : ''}'),
                      subtitle: Text('Key ending ${m['last4'] ?? '…'}'
                          '${m['summary'] != null ? '\n${m['summary']}' : ''}'
                          '${m['lastSync'] is Timestamp ? '\nUpdated ${_when(m['lastSync'] as Timestamp)}' : ''}'
                          '${!ok && m['error'] != null ? '\nProblem: ${m['error']}' : ''}'),
                    );
                  }),
                  Wrap(spacing: 8, children: [
                    OutlinedButton.icon(
                      onPressed: _busy != null ? null : () => _call(e.key, sync: true),
                      icon: _busy == e.key
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.sync),
                      label: const Text('Update now'),
                    ),
                    TextButton.icon(
                      onPressed: _busy != null ? null : () => _call(e.key, remove: true),
                      icon: const Icon(Icons.link_off),
                      label: const Text('Disconnect'),
                    ),
                  ]),
                ],
              if (free.isNotEmpty) ...[
                const Divider(height: 20),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final k in free)
                    ChoiceChip(label: Text(_tools[k]!.$1), selected: _p == k, onSelected: (_) => setState(() => _p = k)),
                ]),
                const SizedBox(height: 8),
                Text('${_tools[_p]!.$2}. ${_tools[_p]!.$4}', style: t.bodySmall),
                const SizedBox(height: 8),
                TextField(
                  controller: _key,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(labelText: 'Paste your ${_tools[_p]!.$1} key', border: const OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                    onPressed: _busy != null ? null : () => _call(_p),
                    icon: _busy == _p
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.link),
                    label: const Text('Test and connect'),
                  ),
                  TextButton.icon(
                    onPressed: () => launchUrl(Uri.parse(_tools[_p]!.$3), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('Get the key'),
                  ),
                ]),
              ],
            ]),
          ),
        );
      },
    );
  }
}

/// Owner: which AI the app uses for clients without their own key.
class AiEngineCard extends StatefulWidget {
  const AiEngineCard({super.key});
  @override
  State<AiEngineCard> createState() => _AiEngineCardState();
}

class _AiEngineCardState extends State<AiEngineCard> {
  bool _busy = false;
  static const _names = {'gemini': 'Gemini (default)', 'openai': 'ChatGPT', 'anthropic': 'Claude', 'groq': 'Groq (free)', 'mistral': 'Mistral (free)'};

  @override
  Widget build(BuildContext context) {
    if (!isAdmin()) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('pricing').doc('ai').snapshots(),
      builder: (context, snap) {
        final d = snap.data?.data() ?? const <String, dynamic>{};
        final cur = '${d['provider'] ?? 'gemini'}';
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('App AI engine', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text('Used for every client who has not connected their own AI. Now: ${_names[cur] ?? cur}'
                  '${'${d['model'] ?? ''}'.isNotEmpty ? ' (${d['model']})' : ''}. '
                  'Google searches always use Gemini. For the others, first add the key in Cloud Shell: bash setup-ai-keys.sh. '
                  'A Groq or Mistral key also works as a free backup if Gemini fails.'),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final e in _names.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: cur == e.key,
                    onSelected: _busy
                        ? null
                        : (_) async {
                            setState(() => _busy = true);
                            try {
                              final r = await _callApi('aiEngineSet', {'provider': e.key});
                              if (context.mounted) _toast(context, 'App AI is now ${_names[r['provider']]}.');
                            } catch (err) {
                              if (context.mounted) _toast(context, _err(err));
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                  ),
              ]),
            ]),
          ),
        );
      },
    );
  }
}


/// Owner: a monthly price (in pounds) for each service. When set, each client
/// pays for the services they chose; other countries pay it converted, plus fees.
class ServicePricesCard extends StatefulWidget {
  const ServicePricesCard({super.key});
  @override
  State<ServicePricesCard> createState() => _ServicePricesCardState();
}

class _ServicePricesCardState extends State<ServicePricesCard> {
  final _c = {for (final s in serviceCatalog) s.id: TextEditingController()};
  bool _loaded = false, _saving = false;

  @override
  void initState() {
    super.initState();
    FirebaseFirestore.instance.collection('pricing').doc('plans').get().then((d) {
      final m = (d.data()?['services'] as Map?) ?? const {};
      for (final e in _c.entries) {
        final v = m[e.key];
        if (v is num) e.value.text = v == v.roundToDouble() ? '${v.toInt()}' : '$v';
      }
      if (mounted) setState(() => _loaded = true);
    }).catchError((_) {
      if (mounted) setState(() => _loaded = true);
    });
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final out = <String, dynamic>{};
    for (final e in _c.entries) {
      final t = e.value.text.trim();
      if (t.isEmpty) continue;
      final v = num.tryParse(t);
      if (v == null || v < 0 || v > 100000) {
        _toast(context, 'Check the price for ${serviceCatalog.firstWhere((s) => s.id == e.key).name}.');
        return;
      }
      if (v > 0) out[e.key] = v;
    }
    setState(() => _saving = true);
    try {
      await FirebaseFirestore.instance.collection('pricing').doc('plans').set({'services': out}, SetOptions(merge: true));
      if (mounted) _toast(context, out.isEmpty ? 'Service prices cleared: plan prices are used.' : 'Service prices saved.');
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!isAdmin()) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    var total = 0.0;
    for (final c in _c.values) {
      total += double.tryParse(c.text.trim()) ?? 0;
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Price by service (£ a month)', style: t.titleMedium),
          const SizedBox(height: 4),
          const Text('Set a price for each service. Each client then pays for the services they chose, '
              'instead of a plan. Other countries pay the same converted to their money, plus their card and '
              'currency fees. Leave all empty to use the plan prices.'),
          const SizedBox(height: 8),
          if (!_loaded)
            const LinearProgressIndicator()
          else
            for (final s in serviceCatalog)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Icon(s.icon, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(s.name)),
                  SizedBox(
                    width: 90,
                    child: TextField(
                      controller: _c[s.id],
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(prefixText: '£', isDense: true, hintText: '0'),
                    ),
                  ),
                ]),
              ),
          const SizedBox(height: 8),
          Text('All services together: £${total.toStringAsFixed(total == total.roundToDouble() ? 0 : 2)} a month', style: t.bodySmall),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _saving || !_loaded ? null : _save,
            icon: const Icon(Icons.save),
            label: const Text('Save service prices'),
          ),
        ]),
      ),
    );
  }
}


/// Plans to choose from (like a pricing page): Basic, Growth and Pro with what
/// each includes, monthly or yearly (15% off). Prices are in the client's own
/// currency with their country's card and conversion fees.
class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});
  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  String _billing = 'month';
  final Map<String, Future<Map<String, dynamic>>> _q = {};

  Future<Map<String, dynamic>> _quote(String plan) =>
      _q.putIfAbsent('$plan-$_billing', () => _callApi('payQuote', {'plan': plan, 'billing': _billing, 'forcePlan': true}));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(_me()).snapshots(),
      builder: (context, us) {
        final u = us.data?.data() ?? const <String, dynamic>{};
        final current = u['paid'] == true ? '${u['plan'] ?? ''}' : '';
        return ListView(padding: const EdgeInsets.all(16), children: [
          Text('Choose your plan', style: t.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text('Cancel any time. Pay yearly and save 15%.', textAlign: TextAlign.center, style: t.bodyMedium),
          const SizedBox(height: 12),
          Center(
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'month', label: Text('Monthly')),
                ButtonSegment(value: 'year', label: Text('Yearly  –15%')),
              ],
              selected: {_billing},
              onSelectionChanged: (v) => setState(() => _billing = v.first),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: [
            for (final plan in ['basic', 'growth', 'pro'])
              SizedBox(
                width: 320,
                child: FutureBuilder<Map<String, dynamic>>(
                  future: _quote(plan),
                  builder: (context, snap) {
                    final q = snap.data;
                    final popular = plan == 'growth';
                    final mine = current == plan;
                    return Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: popular ? cs.primary : cs.outlineVariant, width: popular ? 2 : 1),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: q == null
                            ? SizedBox(
                                height: 220,
                                child: Center(
                                  child: snap.hasError
                                      ? Text(_err(snap.error!))
                                      : const CircularProgressIndicator()))
                            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Text(planNames[plan] ?? plan, style: t.titleLarge),
                                  const Spacer(),
                                  if (popular) Chip(label: const Text('Most popular'), backgroundColor: cs.primaryContainer),
                                ]),
                                Text('${q['tag']}', style: t.bodySmall),
                                const SizedBox(height: 12),
                                Text.rich(TextSpan(children: [
                                  TextSpan(text: '${q['symbol']}${q['perMonth']}', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                                  const TextSpan(text: ' /month'),
                                ])),
                                Text(
                                  _billing == 'year'
                                      ? '${q['symbol']}${q['total']} billed yearly · you save ${q['symbol']}${q['saving']}'
                                      : 'billed monthly',
                                  style: t.bodySmall,
                                ),
                                Text('Includes card and currency fees for your country', style: t.bodySmall?.copyWith(color: cs.outline)),
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: mine
                                      ? const OutlinedButton(onPressed: null, child: Text('Your current plan'))
                                      : FilledButton(
                                          onPressed: () => startCardPayment(context, plan, billing: _billing, forcePlan: true),
                                          child: Text(_billing == 'year' ? 'Subscribe yearly' : 'Subscribe'),
                                        ),
                                ),
                                const Divider(height: 24),
                                for (final f in (q['features'] as List? ?? const []))
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 3),
                                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Icon(Icons.check, size: 18, color: cs.primary),
                                      const SizedBox(width: 6),
                                      Expanded(child: Text('$f')),
                                    ]),
                                  ),
                              ]),
                      ),
                    );
                  },
                ),
              ),
          ]),
          const SizedBox(height: 16),
          LocalPayList(
              iso: '${u['seoCountry'] ?? 'GB'}',
              planName: planNames['${u['plan'] ?? 'basic'}'] ?? 'Basic',
              billing: _billing == 'year' ? 'yearly' : 'monthly'),
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: () => openWhatsApp('Hi, I have a question about the Meghna Marketing plans.'),
              icon: const Icon(Icons.chat),
              label: const Text('Questions? Ask us on WhatsApp'),
            ),
          ),
        ]);
      },
    );
  }
}


// ===================== What each plan includes =====================
// During the free trial everything is on. On a paid plan, features above the
// plan show an upgrade card instead. The team always sees everything.
const _planRank = {'basic': 1, 'growth': 2, 'pro': 3};
const featurePlan = {
  'social': 'growth', 'reachMap': 'growth', 'website': 'growth', 'aiSearch': 'growth',
  'customers': 'growth', 'sales': 'growth',
  'aiPr': 'pro', 'competitors': 'pro', 'searchConsole': 'pro', 'ownAi': 'pro',
};
const _featureNames = {
  'social': 'Social media posting', 'reachMap': 'Google Maps reach map', 'website': 'Website check and tools',
  'aiSearch': 'AI search visibility', 'customers': 'Customer list, offers and campaigns', 'sales': 'Sales report and online orders',
  'aiPr': 'AI PR', 'competitors': 'Competitor watch', 'searchConsole': 'Search Console and Analytics reports',
  'ownAi': 'Your own AI account',
};

bool planAllows(Map<String, dynamic>? u, String feature) {
  watchLaunch();
  if (!paymentsLive.value || u == null || u['paid'] != true) return true;
  return (_planRank['${u['plan']}'] ?? 1) >= (_planRank[featurePlan[feature]] ?? 1);
}

/// Shows [child] when the client's plan includes [feature], otherwise an upgrade card.
class PlanGate extends StatelessWidget {
  const PlanGate({super.key, required this.feature, required this.child, this.compact = false});
  final String feature;
  final Widget child;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (_isStaffSide || _me().isEmpty) return child;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(_me()).snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) return compact ? const SizedBox.shrink() : const Center(child: CircularProgressIndicator());
        if (planAllows(snap.data!.data(), feature)) return child;
        final need = featurePlan[feature] == 'pro' ? 'Pro' : 'Growth';
        final card = Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.lock_outline, size: compact ? 28 : 44, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 8),
              Text(_featureNames[feature] ?? 'This feature',
                  style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text('Included in the $need plan. Upgrade to switch it on straight away.', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => openPage(context, 'Plans', const PlansScreen()),
                icon: const Icon(Icons.workspace_premium_outlined),
                label: Text('Upgrade to $need'),
              ),
            ]),
          ),
        );
        return compact ? card : Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: Padding(padding: const EdgeInsets.all(16), child: card)));
      },
    );
  }
}


// ===================== Launch switch =====================
/// Until the owner switches payments on, every client has full access:
/// no trial countdown, no plan limits, no Plans menu and no payment buttons.
final paymentsLive = ValueNotifier<bool>(false);
bool _launchWatching = false;
void watchLaunch() {
  if (_launchWatching || FirebaseAuth.instance.currentUser == null) return;
  _launchWatching = true;
  FirebaseFirestore.instance.collection('pricing').doc('launch').snapshots().listen(
    (d) => paymentsLive.value = d.data()?['payments'] == true,
    onError: (_) => _launchWatching = false,
  );
}

class LaunchCard extends StatelessWidget {
  const LaunchCard({super.key});
  @override
  Widget build(BuildContext context) {
    if (!isAdmin()) return const SizedBox.shrink();
    watchLaunch();
    return ValueListenableBuilder<bool>(
      valueListenable: paymentsLive,
      builder: (context, live, _) => Card(
        color: live ? null : Theme.of(context).colorScheme.secondaryContainer,
        child: SwitchListTile(
          title: const Text('Payments and plans'),
          subtitle: Text(live
              ? 'ON: 60-day trials count down, plans and limits apply, clients can pay by card.'
              : 'OFF: every client has full access for free. No trial countdown, no plans, no payment buttons. '
                  'Switch on when you launch.'),
          value: live,
          onChanged: (v) async {
            if (v) {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Start payments and plans?'),
                  content: const Text('Each client gets a 60-day free trial from today, then needs a plan. '
                      'Plan limits switch on for paying clients.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Switch on')),
                  ],
                ),
              );
              if (ok != true) return;
            }
            try {
              if (v) {
                // Everyone not yet paying gets a fresh 60-day trial from today.
                final ends = Timestamp.fromDate(DateTime.now().add(const Duration(days: trialDays)));
                final users = await FirebaseFirestore.instance.collection('users').get();
                for (final d in users.docs) {
                  if (d.data()['paid'] == true || d.data()['managed'] == true) continue;
                  await d.reference.update({'trialEnds': ends}).catchError((_) {});
                }
              }
              await FirebaseFirestore.instance.collection('pricing').doc('launch').set(
                  {'payments': v, 'by': _myEmail(), 'at': FieldValue.serverTimestamp()});
              if (context.mounted) _toast(context, v ? 'Payments and plans are on.' : 'Payments off: everyone has full access.');
            } catch (e) {
              if (context.mounted) _toast(context, 'Could not save: $e');
            }
          },
        ),
      ),
    );
  }
}
