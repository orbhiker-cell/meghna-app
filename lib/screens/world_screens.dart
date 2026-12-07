part of 'growth_screens.dart';

// ===========================================================================
// For developing countries: content language, WhatsApp alerts, lite mode,
// a free one-page website, local ways to pay and local agents.
// ===========================================================================

/// Languages the AI can write posts, replies and offers in.
const contentLanguages = <String, String>{
  'en': 'English', 'hi': 'हिन्दी Hindi', 'ta': 'தமிழ் Tamil', 'te': 'తెలుగు Telugu', 'ml': 'മലയാളം Malayalam',
  'kn': 'ಕನ್ನಡ Kannada', 'mr': 'मराठी Marathi', 'bn': 'বাংলা Bengali', 'ur': 'اردو Urdu', 'pa': 'ਪੰਜਾਬੀ Punjabi',
  'gu': 'ગુજરાતી Gujarati', 'si': 'සිංහල Sinhala', 'ne': 'नेपाली Nepali', 'sw': 'Kiswahili Swahili', 'ha': 'Hausa',
  'yo': 'Yorùbá Yoruba', 'am': 'አማርኛ Amharic', 'id': 'Bahasa Indonesia', 'ms': 'Bahasa Melayu', 'fil': 'Filipino',
  'vi': 'Tiếng Việt Vietnamese', 'th': 'ไทย Thai', 'ar': 'العربية Arabic', 'es': 'Español', 'fr': 'Français',
  'pt': 'Português', 'tr': 'Türkçe Turkish',
};

/// Lite mode: smaller photos and maps only when tapped (saves mobile data).
final liteMode = ValueNotifier<bool>(false);
bool _liteWatching = false;
void watchLite() {
  final uid = _me();
  if (_liteWatching || uid.isEmpty) return;
  _liteWatching = true;
  _user(uid).snapshots().listen((d) => liteMode.value = d.data()?['liteMode'] == true, onError: (_) => _liteWatching = false);
}

/// Shows heavy content (like a map) only after a tap when lite mode is on.
class LiteGate extends StatefulWidget {
  const LiteGate({super.key, required this.child, this.label = 'Show map'});
  final Widget child;
  final String label;
  @override
  State<LiteGate> createState() => _LiteGateState();
}

class _LiteGateState extends State<LiteGate> {
  bool _show = false;
  @override
  Widget build(BuildContext context) {
    watchLite();
    return ValueListenableBuilder<bool>(
      valueListenable: liteMode,
      builder: (context, lite, _) => !lite || _show
          ? widget.child
          : OutlinedButton.icon(
              onPressed: () => setState(() => _show = true),
              icon: const Icon(Icons.data_saver_on),
              label: Text('${widget.label} (uses mobile data)'),
            ),
    );
  }
}

/// Saves the agent's referral code (from a ?ref= link) on the client's record, once.
bool _refDone = false;
Future<void> attachReferral() async {
  if (_refDone) return;
  _refDone = true;
  try {
    final uid = _me();
    if (uid.isEmpty || _isStaffSide) return;
    final p = await SharedPreferences.getInstance();
    final code = (p.getString('mm_ref') ?? '').toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{4,12}$').hasMatch(code)) return;
    final d = (await _user(uid).get()).data() ?? const {};
    if ('${d['referredBy'] ?? ''}'.isNotEmpty) return;
    await _user(uid).update({'referredBy': code});
  } catch (_) {}
}

/// Client settings for their country: AI language, WhatsApp alerts, lite mode.
class WorldSettingsCard extends StatefulWidget {
  const WorldSettingsCard({super.key, required this.uid});
  final String uid;
  @override
  State<WorldSettingsCard> createState() => _WorldSettingsCardState();
}

class _WorldSettingsCardState extends State<WorldSettingsCard> {
  final _wa = TextEditingController();
  bool _loaded = false;

  @override
  void dispose() {
    _wa.dispose();
    super.dispose();
  }

  Future<void> _set(Map<String, dynamic> m, String done) async {
    try {
      await _user(widget.uid).update(m);
      if (mounted) _toast(context, done);
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).snapshots(),
      builder: (context, snap) {
        final d = snap.data?.data() ?? const <String, dynamic>{};
        if (snap.hasData && !_loaded) {
          _wa.text = '${d['whatsappAlerts'] ?? d['phone'] ?? ''}';
          _loaded = true;
        }
        final lang = contentLanguages.containsKey(d['contentLang']) ? '${d['contentLang']}' : 'en';
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.public),
                const SizedBox(width: 8),
                Expanded(child: Text('Language, WhatsApp and data', style: t.titleMedium)),
              ]),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey(lang),
                // ignore: deprecated_member_use
                value: lang,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Language for your posts, replies and offers', border: OutlineInputBorder()),
                items: [for (final e in contentLanguages.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => _set({'contentLang': v ?? 'en'}, 'The AI will now write in ${contentLanguages[v] ?? 'English'}.'),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _wa,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                        labelText: 'WhatsApp number for alerts and reports',
                        hintText: 'With country code, e.g. 919876543210',
                        border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () {
                    final n = _wa.text.replaceAll(RegExp(r'[^0-9]'), '');
                    if (n.isNotEmpty && (n.length < 8 || n.length > 15)) {
                      _toast(context, 'Type the full number with the country code.');
                      return;
                    }
                    _set({'whatsappAlerts': n}, n.isEmpty ? 'WhatsApp alerts off.' : 'Alerts will also come on WhatsApp.');
                  },
                  child: const Text('Save'),
                ),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Lite mode (save mobile data)'),
                subtitle: const Text('Smaller photos, and maps load only when you tap them.'),
                value: d['liteMode'] == true,
                onChanged: (v) => _set({'liteMode': v}, v ? 'Lite mode on.' : 'Lite mode off.'),
              ),
              Text('Tip: to speak instead of typing, tap the microphone on your phone keyboard. '
                  'It works in your own language.', style: t.bodySmall),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                leading: const Icon(Icons.chat, color: Color(0xFF25D366)),
                title: const Text('Sell more on WhatsApp'),
                children: [
                  const ListTile(dense: true, leading: Text('1'), title: Text('Install WhatsApp Business (free) and add your hours, address and a short description.')),
                  const ListTile(dense: true, leading: Text('2'), title: Text('Add a Catalogue: a photo, price and name for each best seller.')),
                  const ListTile(dense: true, leading: Text('3'), title: Text('Post a Status every day: today\'s special, a happy customer or an offer.')),
                  const ListTile(dense: true, leading: Text('4'), title: Text('Use Labels (new customer, paid, regular) and quick replies for common questions.')),
                  ListTile(
                    dense: true,
                    leading: const Text('5'),
                    title: const Text('Share your WhatsApp link everywhere: Google profile, Instagram bio and your free website.'),
                    trailing: TextButton(
                      onPressed: () => launchUrl(Uri.parse('https://business.whatsapp.com/products/business-app'),
                          mode: LaunchMode.externalApplication),
                      child: const Text('Get the app'),
                    ),
                  ),
                ],
              ),
            ]),
          ),
        );
      },
    );
  }
}

/// A free one-page website made from the client's Google details.
class MiniSiteCard extends StatefulWidget {
  const MiniSiteCard({super.key, required this.uid});
  final String uid;
  @override
  State<MiniSiteCard> createState() => _MiniSiteCardState();
}

class _MiniSiteCardState extends State<MiniSiteCard> {
  final _about = TextEditingController(), _hours = TextEditingController(), _wa = TextEditingController();
  final _offer = TextEditingController(), _photo = TextEditingController();
  bool _loaded = false, _busy = false;

  @override
  void dispose() {
    for (final c in [_about, _hours, _wa, _offer, _photo]) {
      c.dispose();
    }
    super.dispose();
  }

  String _slugFor(Map<String, dynamic> d) {
    final name = '${(d['seoData'] as Map?)?['name'] ?? d['seoBusiness'] ?? d['name'] ?? 'my-business'}'.toLowerCase();
    var s = name.replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    if (s.length < 3) s = 'business';
    if (s.length > 40) s = s.substring(0, 40);
    return '$s-${widget.uid.substring(0, 4).toLowerCase()}';
  }

  Future<void> _save(Map<String, dynamic> d, bool on) async {
    final photo = _photo.text.trim();
    if (photo.isNotEmpty && !photo.startsWith('https://')) {
      _toast(context, 'The photo link must start with https://');
      return;
    }
    setState(() => _busy = true);
    try {
      final old = (d['miniSite'] as Map?) ?? const {};
      final hadSlug = '${old['slug'] ?? ''}'.isNotEmpty;
      final slug = hadSlug ? '${old['slug']}' : _slugFor(d);
      final batch = FirebaseFirestore.instance.batch();
      // Reserve the address first, so nobody else can use it.
      if (!hadSlug) {
        batch.set(FirebaseFirestore.instance.collection('slugs').doc(slug),
            {'uid': widget.uid, 'at': FieldValue.serverTimestamp()});
      }
      batch.update(_user(widget.uid), {
        'miniSite': {
          ...Map<String, dynamic>.from(old),
          'on': on,
          'slug': slug,
          'about': _about.text.trim(),
          'hours': _hours.text.trim(),
          'whatsapp': _wa.text.replaceAll(RegExp(r'[^0-9]'), ''),
          'offer': _offer.text.trim(),
          'photo': photo,
          'color': '${old['color'] ?? '7A2E0E'}',
        },
      });
      await batch.commit();
      if (mounted) _toast(context, on ? 'Your website is live.' : 'Website saved (not public).');
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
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
        final d = snap.data?.data() ?? const <String, dynamic>{};
        final ms = (d['miniSite'] as Map?) ?? const {};
        if (snap.hasData && !_loaded) {
          _about.text = '${ms['about'] ?? ''}';
          _hours.text = '${ms['hours'] ?? ''}';
          _wa.text = '${ms['whatsapp'] ?? d['whatsappAlerts'] ?? ''}';
          _offer.text = '${ms['offer'] ?? ''}';
          _photo.text = '${ms['photo'] ?? ''}';
          _loaded = true;
        }
        final on = ms['on'] == true;
        final link = 'https://meghna-marketing.web.app/site.html?s=${ms['slug'] ?? _slugFor(d)}';
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.language),
                const SizedBox(width: 8),
                Expanded(child: Text('Your free website', style: t.titleMedium)),
                if (on) const Chip(label: Text('Live'), avatar: Icon(Icons.check_circle, color: Colors.green, size: 18)),
              ]),
              const SizedBox(height: 4),
              const Text('A one-page website made from your Google details: name, rating, address, phone, '
                  'map and a WhatsApp button. Add a few lines below and publish.'),
              const SizedBox(height: 10),
              TextField(controller: _about, maxLines: 3, maxLength: 800,
                  decoration: const InputDecoration(labelText: 'About your business', border: OutlineInputBorder())),
              TextField(controller: _hours, maxLines: 2, maxLength: 400,
                  decoration: const InputDecoration(labelText: 'Opening hours', hintText: 'Mon–Sat 9am–9pm, Sun closed', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: _wa, keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'WhatsApp number (with country code)', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: _offer, maxLength: 200,
                  decoration: const InputDecoration(labelText: 'Offer to show (optional)', hintText: '10% off your first order', border: OutlineInputBorder())),
              TextField(controller: _photo,
                  decoration: const InputDecoration(labelText: 'Main photo link (optional, https://...)', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: _busy ? null : () => _save(d, true),
                  icon: const Icon(Icons.publish),
                  label: Text(on ? 'Update website' : 'Publish website'),
                ),
                OutlinedButton.icon(
                  onPressed: () => openPage(context, 'Menu, orders and bookings', MenuEditorScreen(uid: widget.uid)),
                  icon: const Icon(Icons.restaurant_menu),
                  label: const Text('Menu, orders and bookings'),
                ),
                if (on) ...[
                  OutlinedButton.icon(
                    onPressed: () => launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Open'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(link)}'),
                        mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.share),
                    label: const Text('Share on WhatsApp'),
                  ),
                  TextButton(onPressed: _busy ? null : () => _save(d, false), child: const Text('Take it down')),
                ],
              ]),
              if (on) Padding(padding: const EdgeInsets.only(top: 6), child: SelectableText(link, style: t.bodySmall)),
            ]),
          ),
        );
      },
    );
  }
}

// ===================== Local ways to pay =====================
final _payWaysDoc = FirebaseFirestore.instance.collection('pricing').doc('payways');

/// Owner: payment methods per country (UPI, M-Pesa, bKash, bank transfer...).
class PayWaysCard extends StatefulWidget {
  const PayWaysCard({super.key});
  @override
  State<PayWaysCard> createState() => _PayWaysCardState();
}

class _PayWaysCardState extends State<PayWaysCard> {
  final _iso = TextEditingController(), _name = TextEditingController();
  final _link = TextEditingController(), _note = TextEditingController();

  @override
  void dispose() {
    for (final c in [_iso, _name, _link, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!isAdmin()) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _payWaysDoc.snapshots(),
      builder: (context, snap) {
        final list = ((snap.data?.data()?['list'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        Future<void> save(List<Map<String, dynamic>> l) => _payWaysDoc.set({'list': l});
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Local ways to pay', style: t.titleMedium),
              const SizedBox(height: 4),
              const Text('For countries where card payment is hard: UPI or Razorpay link (India), M-Pesa till (Kenya), '
                  'bKash (Bangladesh), JazzCash (Pakistan), GCash (Philippines), Paystack link (Nigeria), bank transfer. '
                  'Clients see the ones for their country on the Plans page, pay, and message you; you mark them paid.'),
              const SizedBox(height: 8),
              for (var i = 0; i < list.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(child: Text('${list[i]['iso']}')),
                  title: Text('${list[i]['name']}'),
                  subtitle: Text([list[i]['link'], list[i]['note']].where((e) => '${e ?? ''}'.isNotEmpty).join('\n')),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => save([...list]..removeAt(i)),
                  ),
                ),
              const Divider(),
              Wrap(spacing: 8, runSpacing: 8, children: [
                SizedBox(width: 90, child: TextField(controller: _iso, decoration: const InputDecoration(labelText: 'Country', hintText: 'IN or ALL'))),
                SizedBox(width: 200, child: TextField(controller: _name, decoration: const InputDecoration(labelText: 'Method', hintText: 'UPI / M-Pesa'))),
                SizedBox(width: 260, child: TextField(controller: _link, decoration: const InputDecoration(labelText: 'Payment link (optional)'))),
                SizedBox(width: 260, child: TextField(controller: _note, decoration: const InputDecoration(labelText: 'Instructions', hintText: 'Till 123456, name OrbHiker'))),
              ]),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () async {
                  final iso = _iso.text.trim().toUpperCase();
                  final link = _link.text.trim();
                  if (!RegExp(r'^([A-Z]{2}|ALL)$').hasMatch(iso) || _name.text.trim().isEmpty) {
                    _toast(context, 'Add a 2-letter country code (or ALL) and a method name.');
                    return;
                  }
                  if (link.isNotEmpty && !link.startsWith('https://')) {
                    _toast(context, 'The link must start with https://');
                    return;
                  }
                  await save([
                    ...list,
                    {'iso': iso, 'name': _name.text.trim(), 'link': link, 'note': _note.text.trim()},
                  ]);
                  for (final c in [_iso, _name, _link, _note]) {
                    c.clear();
                  }
                },
                icon: const Icon(Icons.add),
                label: const Text('Add way to pay'),
              ),
            ]),
          ),
        );
      },
    );
  }
}

/// Client (Plans page): the local ways to pay for their country.
class LocalPayList extends StatelessWidget {
  const LocalPayList({super.key, required this.iso, required this.planName, required this.billing});
  final String iso, planName, billing;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _payWaysDoc.snapshots(),
      builder: (context, snap) {
        final list = ((snap.data?.data()?['list'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((m) => m['iso'] == iso.toUpperCase() || m['iso'] == 'ALL')
            .toList();
        if (list.isEmpty) return const SizedBox.shrink();
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Other ways to pay in your country', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              for (final m in list)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: Text('${m['name']}'),
                  subtitle: '${m['note'] ?? ''}'.isEmpty ? null : SelectableText('${m['note']}'),
                  trailing: '${m['link'] ?? ''}'.startsWith('https://')
                      ? FilledButton(
                          onPressed: () => launchUrl(Uri.parse('${m['link']}'), mode: LaunchMode.externalApplication),
                          child: const Text('Pay'))
                      : null,
                ),
              const SizedBox(height: 4),
              OutlinedButton.icon(
                onPressed: () => openWhatsApp('Hi, I have paid for the $planName plan ($billing) by ___. Payment reference: ___'),
                icon: const Icon(Icons.chat),
                label: const Text('I have paid: tell us on WhatsApp'),
              ),
            ]),
          ),
        );
      },
    );
  }
}

// ===================== Local agents =====================
/// Owner: people who sign up businesses in their area for a commission.
class AgentsScreen extends StatefulWidget {
  const AgentsScreen({super.key});
  @override
  State<AgentsScreen> createState() => _AgentsScreenState();
}

class _AgentsScreenState extends State<AgentsScreen> {
  final _name = TextEditingController(), _phone = TextEditingController(), _area = TextEditingController();
  final _pct = TextEditingController(text: '20');

  @override
  void dispose() {
    for (final c in [_name, _phone, _area, _pct]) {
      c.dispose();
    }
    super.dispose();
  }

  String _newCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = DateTime.now().microsecondsSinceEpoch;
    return List.generate(6, (i) => chars[(r ~/ (i * 7 + 1) + i * 13) % chars.length]).join();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final agents = FirebaseFirestore.instance.collection('agents');
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Local agents', style: t.headlineSmall),
      const SizedBox(height: 4),
      const Text('Agents share their own link with shops in their area. Businesses who join through it are counted '
          'here, and the agent earns their commission on every paying client. Agents can check their own numbers '
          'on their stats page.'),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.end, children: [
            SizedBox(width: 200, child: TextField(controller: _name, decoration: const InputDecoration(labelText: 'Agent name'))),
            SizedBox(width: 180, child: TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone / WhatsApp'))),
            SizedBox(width: 180, child: TextField(controller: _area, decoration: const InputDecoration(labelText: 'Area / city'))),
            SizedBox(width: 110, child: TextField(controller: _pct, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Commission %'))),
            FilledButton.icon(
              onPressed: () async {
                final pct = int.tryParse(_pct.text.trim()) ?? -1;
                if (_name.text.trim().isEmpty || pct < 0 || pct > 90) {
                  _toast(context, 'Add a name and a commission between 0 and 90%.');
                  return;
                }
                final code = _newCode();
                await agents.doc(code).set({
                  'name': _name.text.trim(), 'phone': _phone.text.trim(), 'area': _area.text.trim(),
                  'commission': pct, 'active': true, 'at': FieldValue.serverTimestamp(),
                });
                _name.clear();
                _phone.clear();
                _area.clear();
                if (context.mounted) _toast(context, 'Agent added with code $code.');
              },
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Add agent'),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: agents.snapshots(),
        builder: (context, snap) {
          final docs = snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
          if (snap.hasData && docs.isEmpty) return const Padding(padding: EdgeInsets.all(8), child: Text('No agents yet.'));
          return Column(children: [for (final a in docs) _AgentTile(code: a.id, data: a.data())]);
        },
      ),
    ]);
  }
}

class _AgentTile extends StatelessWidget {
  const _AgentTile({required this.code, required this.data});
  final String code;
  final Map<String, dynamic> data;
  @override
  Widget build(BuildContext context) {
    final link = 'https://meghna-marketing.web.app/?ref=$code';
    final stats = 'https://meghna-marketing.web.app/agent.html?code=$code';
    return Card(
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('users').where('referredBy', isEqualTo: code).snapshots(),
        builder: (context, snap) {
          final users = snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
          final paying = users.where((u) => u.data()['paid'] == true).toList();
          var monthly = 0.0;
          for (final u in paying) {
            monthly += (defaultUkPrices['${u.data()['plan'] ?? 'basic'}'] ?? 0).toDouble();
          }
          final pct = (data['commission'] as num?) ?? 0;
          return ExpansionTile(
            leading: CircleAvatar(child: Text('${data['name'] ?? '?'}'.isEmpty ? '?' : '${data['name']}'[0].toUpperCase())),
            title: Text('${data['name']}  ·  $code'),
            subtitle: Text('${users.length} joined · ${paying.length} paying · about £${(monthly * pct / 100).toStringAsFixed(2)} a month to pay ($pct%)'
                '${data['active'] == false ? ' · stopped' : ''}'),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            children: [
              if ('${data['area'] ?? ''}'.isNotEmpty) Align(alignment: Alignment.centerLeft, child: Text('Area: ${data['area']}')),
              Align(alignment: Alignment.centerLeft, child: SelectableText('Sign-up link: $link')),
              Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: () {
                    final phone = '${data['phone'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');
                    final text = 'Hi ${data['name']}, your Meghna Marketing agent link: $link\nYour numbers: $stats';
                    launchUrl(Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication);
                  },
                  icon: const Icon(Icons.chat),
                  label: const Text('Send link on WhatsApp'),
                ),
                OutlinedButton(
                  onPressed: () => FirebaseFirestore.instance.collection('agents').doc(code).update({'active': data['active'] == false}),
                  child: Text(data['active'] == false ? 'Start again' : 'Stop agent'),
                ),
              ]),
              for (final u in users)
                ListTile(
                  dense: true,
                  leading: Icon(u.data()['paid'] == true ? Icons.paid : Icons.storefront_outlined),
                  title: Text('${u.data()['seoBusiness'] ?? u.data()['name'] ?? u.data()['email'] ?? 'Client'}'),
                  subtitle: Text(u.data()['paid'] == true ? 'Paying · ${planNames[u.data()['plan']] ?? 'plan'}' : 'On free access'),
                ),
            ],
          );
        },
      ),
    );
  }
}
