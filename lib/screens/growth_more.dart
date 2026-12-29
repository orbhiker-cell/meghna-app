part of 'growth_screens.dart';

// ===========================================================================
// Leads inbox, website articles, brand kit, gift vouchers, competitor ads.
// ===========================================================================

const leadStages = <String, (String, Color)>{
  'new': ('New', Color(0xFF1A73E8)),
  'contacted': ('Contacted', Color(0xFFF9AB00)),
  'booked': ('Booked', Color(0xFF8E24AA)),
  'won': ('Won', Color(0xFF1E8E3E)),
  'lost': ('Lost', Color(0xFF9E9E9E)),
};
const leadSources = <String, (String, IconData)>{
  'website': ('Website', Icons.language),
  'whatsapp': ('WhatsApp', Icons.chat),
  'call': ('Phone call', Icons.call),
  'google': ('Google', Icons.travel_explore),
  'instagram': ('Instagram', Icons.camera_alt_outlined),
  'facebook': ('Facebook', Icons.facebook),
  'walkin': ('Walk-in', Icons.storefront_outlined),
  'finder': ('Lead finder', Icons.business_center_outlined),
  'other': ('Other', Icons.more_horiz),
};

/// Every enquiry in one place, moved through new → contacted → booked → won.
class EnquiriesScreen extends StatefulWidget {
  const EnquiriesScreen({super.key, this.uid});
  final String? uid;
  @override
  State<EnquiriesScreen> createState() => _EnquiriesScreenState();
}

class _EnquiriesScreenState extends State<EnquiriesScreen> {
  String _stage = 'new';
  String _cur = '';
  String get _id => widget.uid ?? _me();

  @override
  void initState() {
    super.initState();
    _user(_id).get().then((d) {
      if (mounted) setState(() => _cur = currencyOf('${d.data()?['seoCountry'] ?? 'GB'}'));
    }).catchError((_) {});
  }
  CollectionReference<Map<String, dynamic>> get _col => _user(_id).collection('leads');

  Future<void> _edit([QueryDocumentSnapshot<Map<String, dynamic>>? doc]) async {
    final m = doc?.data() ?? const <String, dynamic>{};
    final name = TextEditingController(text: '${m['name'] ?? ''}');
    final phone = TextEditingController(text: '${m['phone'] ?? ''}');
    final note = TextEditingController(text: '${m['note'] ?? ''}');
    final value = TextEditingController(text: m['value'] == null ? '' : '${m['value']}');
    var source = leadSources.containsKey(m['source']) ? '${m['source']}' : 'whatsapp';
    var stage = leadStages.containsKey(m['stage']) ? '${m['stage']}' : 'new';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(doc == null ? 'New lead' : 'Lead'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
              TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone / WhatsApp')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('src$source'),
                // ignore: deprecated_member_use
                value: source,
                decoration: const InputDecoration(labelText: 'Came from'),
                items: [for (final e in leadSources.entries) DropdownMenuItem(value: e.key, child: Text(e.value.$1))],
                onChanged: (v) => set(() => source = v ?? 'other'),
              ),
              DropdownButtonFormField<String>(
                key: ValueKey('stg$stage'),
                // ignore: deprecated_member_use
                value: stage,
                decoration: const InputDecoration(labelText: 'Stage'),
                items: [for (final e in leadStages.entries) DropdownMenuItem(value: e.key, child: Text(e.value.$1))],
                onChanged: (v) => set(() => stage = v ?? 'new'),
              ),
              TextField(controller: value, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Value (what they spent or will spend)')),
              TextField(controller: note, maxLines: 4, decoration: const InputDecoration(labelText: 'Notes')),
            ]),
          ),
          actions: [
            if (doc != null)
              TextButton(
                onPressed: () async {
                  await doc.reference.delete();
                  if (ctx.mounted) Navigator.pop(ctx, false);
                },
                child: const Text('Delete', style: TextStyle(color: Colors.red)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final data = {
      'name': name.text.trim().length > 80 ? name.text.trim().substring(0, 80) : name.text.trim(),
      'phone': phone.text.trim().length > 30 ? phone.text.trim().substring(0, 30) : phone.text.trim(),
      'note': note.text.trim().length > 1000 ? note.text.trim().substring(0, 1000) : note.text.trim(),
      'value': num.tryParse(value.text.trim()),
      'source': source,
      'stage': stage,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    try {
      if (doc == null) {
        await _col.add({...data, 'kind': 'contact', 'at': FieldValue.serverTimestamp()});
      } else {
        await doc.reference.update(data);
      }
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    }
  }

  bool _finding = false;
  Future<void> _find() async {
    const types = {
      'offices': 'Offices & companies',
      'schools': 'Schools & colleges',
      'medical': 'Hospitals & clinics',
      'property': 'Estate agents',
      'venues': 'Theatres, studios, gyms & hotels',
      'community': 'Temples, churches & community groups',
    };
    var kind = 'offices';
    var miles = 1.5;
    final area = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Find company leads'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Finds nearby organisations that could book team meals, parties or catering, '
                  'with only the phone numbers and general emails they publish. They are added here as new enquiries.'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('k$kind'),
                // ignore: deprecated_member_use
                value: kind,
                decoration: const InputDecoration(labelText: 'Type of organisation'),
                items: [for (final e in types.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => set(() => kind = v ?? 'offices'),
              ),
              TextField(controller: area, decoration: const InputDecoration(
                  labelText: 'Area (optional)', hintText: 'Leave empty to search around your address')),
              const SizedBox(height: 8),
              Text('Within ${miles.toStringAsFixed(1)} miles'),
              Slider(value: miles, min: 0.5, max: 5, divisions: 9, onChanged: (v) => set(() => miles = v)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Search')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _finding = true);
    try {
      final r = await _callApi('findLeads', {'uid': _id, 'kind': kind, 'area': area.text.trim(), 'miles': miles});
      if (!mounted) return;
      final n = (r['added'] as num?)?.toInt() ?? 0;
      setState(() => _stage = 'new');
      _toast(context, n == 0 ? 'No new organisations found. Try another type or a bigger distance.'
          : 'Added $n new lead${n == 1 ? '' : 's'} (${r['withEmail'] ?? 0} with an email). Check each before you contact them.');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _finding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cur = _cur;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _col.orderBy('at', descending: true).limit(300).snapshots(),
      builder: (context, snap) {
        final all = snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        int count(String s) => all.where((d) => (d.data()['stage'] ?? 'new') == s).length;
        final month = DateTime.now().toIso8601String().substring(0, 7);
        var wonValue = 0.0;
        var wonCount = 0;
        final bySource = <String, int>{};
        for (final d in all) {
          final at = d.data()['at'];
          final inMonth = at is Timestamp && at.toDate().toIso8601String().startsWith(month);
          if (inMonth) bySource['${d.data()['source'] ?? 'other'}'] = (bySource['${d.data()['source'] ?? 'other'}'] ?? 0) + 1;
          if (inMonth && d.data()['stage'] == 'won') {
            wonCount++;
            wonValue += (d.data()['value'] as num?)?.toDouble() ?? 0;
          }
        }
        final list = all.where((d) => (d.data()['stage'] ?? 'new') == _stage).toList();
        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(),
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Add lead'),
          ),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
            Text('Enquiries', style: t.headlineSmall),
            const Text('Every enquiry in one place. Orders, bookings and voucher requests from your free website '
                'arrive here by themselves; add WhatsApp, phone and walk-in enquiries with the button.'),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _finding ? null : _find,
                icon: _finding
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.business_center_outlined),
                label: Text(_finding ? 'Searching… (about a minute)' : 'Find company leads nearby'),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('This month', style: t.titleSmall),
                  const SizedBox(height: 4),
                  Text('$wonCount won${wonValue > 0 ? ' · $cur${wonValue.toStringAsFixed(wonValue % 1 == 0 ? 0 : 2)}' : ''}'
                      ' · ${bySource.values.fold<int>(0, (a, b) => a + b)} new enquiries', style: t.titleMedium),
                  if (bySource.isNotEmpty)
                    Wrap(spacing: 6, runSpacing: 4, children: [
                      for (final e in bySource.entries)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(leadSources[e.key]?.$2 ?? Icons.more_horiz, size: 16),
                          label: Text('${leadSources[e.key]?.$1 ?? e.key} ${e.value}'),
                        ),
                    ]),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final e in leadStages.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('${e.value.$1} ${count(e.key)}'),
                      selected: _stage == e.key,
                      onSelected: (_) => setState(() => _stage = e.key),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 8),
            if (snap.hasData && list.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Nothing here.')),
            for (final d in list)
              Card(
                child: ListTile(
                  onTap: () => _edit(d),
                  leading: CircleAvatar(
                    backgroundColor: leadStages[d.data()['stage'] ?? 'new']?.$2.withValues(alpha: 0.15),
                    child: Icon(leadSources[d.data()['source']]?.$2 ?? Icons.person, color: leadStages[d.data()['stage'] ?? 'new']?.$2),
                  ),
                  title: Text('${d.data()['name'] ?? ''}'.isEmpty ? '(no name)' : '${d.data()['name']}'),
                  subtitle: Text([
                    if ('${d.data()['kind'] ?? ''}' != 'contact' && '${d.data()['kind'] ?? ''}'.isNotEmpty) '${d.data()['kind']}',
                    if (d.data()['value'] != null) '$cur${d.data()['value']}',
                    '${d.data()['note'] ?? ''}',
                    '${d.data()['why'] ?? ''}',
                    '${d.data()['email'] ?? ''}',
                    '${d.data()['address'] ?? ''}',
                  ].where((s) => s.isNotEmpty).join(' · '), maxLines: 4, overflow: TextOverflow.ellipsis),
                  trailing: Wrap(children: [
                    if ('${d.data()['phone'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '').length >= 7) ...[
                      IconButton(
                        tooltip: 'WhatsApp',
                        icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
                        onPressed: () => launchUrl(
                            Uri.parse('https://wa.me/${'${d.data()['phone']}'.replaceAll(RegExp(r'[^0-9]'), '')}'),
                            mode: LaunchMode.externalApplication),
                      ),
                      IconButton(
                        tooltip: 'Call',
                        icon: const Icon(Icons.call),
                        onPressed: () => launchUrl(Uri.parse('tel:${d.data()['phone']}')),
                      ),
                    ],
                    if ('${d.data()['email'] ?? ''}'.contains('@'))
                      IconButton(
                        tooltip: 'Email',
                        icon: const Icon(Icons.email_outlined),
                        onPressed: () => launchUrl(Uri.parse('mailto:${d.data()['email']}')),
                      ),
                    if ('${d.data()['web'] ?? ''}'.startsWith('http'))
                      IconButton(
                        tooltip: 'Website',
                        icon: const Icon(Icons.open_in_new),
                        onPressed: () => launchUrl(Uri.parse('${d.data()['web']}'), mode: LaunchMode.externalApplication),
                      ),
                    PopupMenuButton<String>(
                      tooltip: 'Move to',
                      icon: const Icon(Icons.arrow_forward),
                      onSelected: (s) => d.reference.update({'stage': s, 'updatedAt': FieldValue.serverTimestamp()}),
                      itemBuilder: (_) => [
                        for (final e in leadStages.entries)
                          if (e.key != _stage) PopupMenuItem(value: e.key, child: Text('Move to ${e.value.$1}')),
                      ],
                    ),
                  ]),
                ),
              ),
          ]),
        );
      },
    );
  }
}

/// AI-written local articles published on the free website.
class ArticlesScreen extends StatefulWidget {
  const ArticlesScreen({super.key, this.uid});
  final String? uid;
  @override
  State<ArticlesScreen> createState() => _ArticlesScreenState();
}

class _ArticlesScreenState extends State<ArticlesScreen> {
  final _topic = TextEditingController();
  bool _busy = false;
  String get _id => widget.uid ?? _me();

  @override
  void dispose() {
    _topic.dispose();
    super.dispose();
  }

  Future<void> _write() async {
    setState(() => _busy = true);
    try {
      final r = await _callApi('blogWrite', {'uid': _id, 'topic': _topic.text.trim()});
      _topic.clear();
      if (mounted) _toast(context, 'Written: ${r['title']}. Check it, then publish.');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(QueryDocumentSnapshot<Map<String, dynamic>> d, String slug) async {
    final title = TextEditingController(text: '${d.data()['title'] ?? ''}');
    final body = TextEditingController(text: '${d.data()['body'] ?? ''}');
    final published = d.data()['status'] == 'published';
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Article'),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, maxLength: 140, decoration: const InputDecoration(labelText: 'Title')),
              TextField(controller: body, maxLines: 18, decoration: const InputDecoration(labelText: 'Text', border: OutlineInputBorder())),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Delete', style: TextStyle(color: Colors.red))),
          if (published && slug.isNotEmpty)
            TextButton(onPressed: () => Navigator.pop(ctx, 'open'), child: const Text('Open on website')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save')),
          FilledButton(onPressed: () => Navigator.pop(ctx, published ? 'unpublish' : 'publish'),
              child: Text(published ? 'Unpublish' : 'Publish')),
        ],
      ),
    );
    if (res == null) return;
    try {
      if (res == 'delete') {
        await d.reference.delete();
      } else if (res == 'open') {
        await launchUrl(Uri.parse('https://meghna-marketing.web.app/site.html?s=$slug&a=${d.id}'), mode: LaunchMode.externalApplication);
      } else {
        await d.reference.update({
          'title': title.text.trim().length > 140 ? title.text.trim().substring(0, 140) : title.text.trim(),
          'body': body.text.length > 20000 ? body.text.substring(0, 20000) : body.text,
          if (res == 'publish') 'status': 'published',
          if (res == 'unpublish') 'status': 'draft',
        });
        if (mounted && res == 'publish') _toast(context, 'Published on your free website.');
      }
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(_id).snapshots(),
      builder: (context, us) {
        final u = us.data?.data() ?? const <String, dynamic>{};
        final ms = (u['miniSite'] as Map?) ?? const {};
        final slug = ms['on'] == true ? '${ms['slug'] ?? ''}' : '';
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _user(_id).collection('articles').orderBy('at', descending: true).limit(60).snapshots(),
          builder: (context, snap) {
            final docs = snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
            return ListView(padding: const EdgeInsets.all(16), children: [
              Text('Website articles', style: t.headlineSmall),
              const Text('Helpful local articles (for example "Best biryani near you") on your free website. '
                  'They help Google and AI tools find and recommend you.'),
              if (slug.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Publish your free website (My Services) to show articles.', style: t.bodySmall?.copyWith(color: Colors.orange.shade800)),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Write and publish one article every month automatically'),
                value: u['autoBlog'] == true,
                onChanged: (v) => _user(_id).update({'autoBlog': v}),
              ),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _topic,
                    decoration: const InputDecoration(labelText: 'Topic (optional)', hintText: 'Leave empty to use your keywords'),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _busy ? null : _write,
                  icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.edit_note),
                  label: const Text('Write article'),
                ),
              ]),
              const SizedBox(height: 12),
              if (snap.hasData && docs.isEmpty) const Text('No articles yet.'),
              for (final d in docs)
                Card(
                  child: ListTile(
                    onTap: () => _open(d, slug),
                    leading: Icon(d.data()['status'] == 'published' ? Icons.public : Icons.edit_document,
                        color: d.data()['status'] == 'published' ? Colors.green : null),
                    title: Text('${d.data()['title']}'),
                    subtitle: Text('${d.data()['status'] == 'published' ? 'Published' : 'Draft'}'
                        '${'${d.data()['keyword'] ?? ''}'.isEmpty ? '' : ' · ${d.data()['keyword']}'}'),
                  ),
                ),
            ]);
          },
        );
      },
    );
  }
}

/// Logo, brand colour and tagline, used on the free website and posters.
class BrandKitCard extends StatefulWidget {
  const BrandKitCard({super.key, required this.uid});
  final String uid;
  @override
  State<BrandKitCard> createState() => _BrandKitCardState();
}

class _BrandKitCardState extends State<BrandKitCard> {
  static const brandColors = ['7A2E0E', 'B71C1C', 'AD1457', '6A1B9A', '1A237E', '0D47A1', '00695C', '1B5E20', 'E65100', '212121'];
  final _tag = TextEditingController();
  bool _loaded = false, _busy = false;

  @override
  void dispose() {
    _tag.dispose();
    super.dispose();
  }

  Future<void> _logo() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 90);
    if (f == null) return;
    setState(() => _busy = true);
    try {
      final ref = FirebaseStorage.instance.ref('posts/${widget.uid}/logo_${DateTime.now().millisecondsSinceEpoch}.png');
      await ref.putData(await f.readAsBytes(), SettableMetadata(contentType: f.mimeType ?? 'image/png'));
      await _user(widget.uid).update({'brandKit.logoUrl': await ref.getDownloadURL()});
      if (mounted) _toast(context, 'Logo saved.');
    } catch (e) {
      if (mounted) _toast(context, 'Could not add the logo: $e');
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
        final bk = (snap.data?.data()?['brandKit'] as Map?) ?? const {};
        if (snap.hasData && !_loaded) {
          _tag.text = '${bk['tagline'] ?? ''}';
          _loaded = true;
        }
        final color = '${bk['color'] ?? '7A2E0E'}';
        final logo = '${bk['logoUrl'] ?? ''}';
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.palette_outlined),
                const SizedBox(width: 8),
                Expanded(child: Text('Your brand kit', style: t.titleMedium)),
              ]),
              const SizedBox(height: 4),
              const Text('Your logo, colour and tagline, used on your free website and as the colour of your posters.'),
              const SizedBox(height: 10),
              Row(children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(border: Border.all(color: Colors.black12), borderRadius: BorderRadius.circular(12)),
                  clipBehavior: Clip.antiAlias,
                  child: logo.startsWith('https://') ? Image.network(logo, fit: BoxFit.contain) : const Icon(Icons.image_outlined),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _logo,
                  icon: const Icon(Icons.upload),
                  label: Text(logo.isEmpty ? 'Add logo' : 'Change logo'),
                ),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in brandColors)
                  GestureDetector(
                    onTap: () => _user(widget.uid).update({'brandKit.color': c}),
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: Color(int.parse('FF$c', radix: 16)),
                      child: color == c ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
                    ),
                  ),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: TextField(controller: _tag, maxLength: 120,
                      decoration: const InputDecoration(labelText: 'Tagline', hintText: 'e.g. Family recipes since 1964')),
                ),
                TextButton(
                  onPressed: () => _user(widget.uid).update({'brandKit.tagline': _tag.text.trim()})
                      .then((_) => _toast(context, 'Saved.')),
                  child: const Text('Save'),
                ),
              ]),
            ]),
          ),
        );
      },
    );
  }
}

/// Gift voucher amounts customers can request from the free website.
class VouchersCard extends StatefulWidget {
  const VouchersCard({super.key, required this.uid});
  final String uid;
  @override
  State<VouchersCard> createState() => _VouchersCardState();
}

class _VouchersCardState extends State<VouchersCard> {
  final _c = TextEditingController();
  bool _loaded = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(widget.uid).snapshots(),
      builder: (context, snap) {
        final ms = (snap.data?.data()?['miniSite'] as Map?) ?? const {};
        if (snap.hasData && !_loaded) {
          _c.text = ((ms['vouchers'] as List?) ?? const []).join(', ');
          _loaded = true;
        }
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.card_giftcard),
                const SizedBox(width: 8),
                Expanded(child: Text('Gift vouchers', style: Theme.of(context).textTheme.titleMedium)),
              ]),
              const SizedBox(height: 4),
              const Text('Sell gift vouchers from your free website. Customers pick an amount and message you on '
                  'WhatsApp; you take payment your usual way. Great for birthdays and festivals.'),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: TextField(controller: _c,
                      decoration: const InputDecoration(labelText: 'Amounts, separated by commas', hintText: '10, 25, 50')),
                ),
                TextButton(
                  onPressed: () async {
                    if ('${ms['slug'] ?? ''}'.isEmpty) {
                      _toast(context, 'Publish your free website first.');
                      return;
                    }
                    final list = _c.text.split(',').map((e) => num.tryParse(e.trim())).whereType<num>()
                        .where((n) => n > 0).take(6).toList();
                    await _user(widget.uid).update({'miniSite.vouchers': list});
                    if (context.mounted) _toast(context, list.isEmpty ? 'Vouchers off.' : 'Vouchers on your website.');
                  },
                  child: const Text('Save'),
                ),
              ]),
            ]),
          ),
        );
      },
    );
  }
}

/// Links to each competitor's running Facebook / Instagram ads.
class CompetitorAdsCard extends StatelessWidget {
  const CompetitorAdsCard({super.key, required this.names, required this.iso});
  final List<String> names;
  final String iso;
  @override
  Widget build(BuildContext context) {
    if (names.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Competitors\' ads', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text('See the Facebook and Instagram ads your competitors are running right now: offers, photos and words.'),
          const SizedBox(height: 6),
          for (final n in names.take(8))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.campaign_outlined),
              title: Text(n),
              trailing: TextButton(
                onPressed: () => launchUrl(
                    Uri.parse('https://www.facebook.com/ads/library/?active_status=active&ad_type=all'
                        '&country=${iso.toUpperCase()}&q=${Uri.encodeComponent(n)}&search_type=keyword_unordered'),
                    mode: LaunchMode.externalApplication),
                child: const Text('See ads'),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Owner only: show this client's before/after numbers on the public website.
class CaseStudyRow extends StatelessWidget {
  const CaseStudyRow({super.key, required this.uid, required this.data});
  final String uid;
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final cs = (data['caseStudy'] as Map?) ?? const {};
    final on = cs['on'] == true;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      secondary: const Icon(Icons.emoji_events_outlined),
      title: const Text('Show results on our website'),
      subtitle: Text(on
          ? 'Their before/after Maps and review numbers show in "Real results".${'${cs['quote'] ?? ''}'.isEmpty ? '' : ' Quote added.'} Tap to edit.'
          : 'Only switch on with the client\'s written OK.'),
      value: on,
      onChanged: (v) async {
        var quote = '${cs['quote'] ?? ''}';
        if (v) {
          final c = TextEditingController(text: quote);
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Show as a case study?'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Their business name, area and real Maps ranking and review numbers '
                    '(first check vs latest) appear on the Meghna Marketing website. '
                    'Make sure the client has agreed in writing.'),
                TextField(
                  controller: c,
                  maxLength: 300,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Client quote (optional, their own words)'),
                ),
              ]),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Client agreed, show it')),
              ],
            ),
          );
          if (ok != true) return;
          quote = c.text.trim();
        }
        try {
          await _user(uid).update({'caseStudy': {'on': v, 'quote': quote}});
          await logActivity(uid, v ? 'Shown as a case study on the website.' : 'Removed from website case studies.');
        } catch (e) {
          if (context.mounted) _toast(context, 'Could not save: $e');
        }
      },
    );
  }
}

// ===================== Client health (owner) =====================

class _HealthItem {
  const _HealthItem(this.level, this.text, this.task);
  final int level; // 2 = red, 1 = amber
  final String text;
  final String task; // task title when made into a task
}

class _ClientHealth {
  _ClientHealth(this.id, this.data, this.items);
  final String id;
  final Map<String, dynamic> data;
  final List<_HealthItem> items;
  int get level => items.isEmpty ? 0 : items.map((i) => i.level).reduce((a, b) => a > b ? a : b);
  String get name => '${(data['seoData'] as Map?)?['name'] ?? data['seoBusiness'] ?? data['name'] ?? data['email'] ?? 'Client'}';
}

DateTime? _ts(dynamic v) => v is Timestamp ? v.toDate() : null;

/// Owner view: every client with a green/amber/red score and the work to do.
class ClientHealthScreen extends StatefulWidget {
  const ClientHealthScreen({super.key, this.onOpenCustomers});
  final VoidCallback? onOpenCustomers;

  @override
  State<ClientHealthScreen> createState() => _ClientHealthScreenState();
}

class _ClientHealthScreenState extends State<ClientHealthScreen> {
  late Future<List<_ClientHealth>> _f = _load();
  int _show = -1; // -1 all, else level

  Future<List<_ClientHealth>> _load() async {
    final db = FirebaseFirestore.instance;
    Set<String> team = {};
    try {
      team = {for (final d in (await db.collection('team').get()).docs) d.id.toLowerCase()};
    } catch (_) {}
    final users = await db.collection('users').get();
    final clients = users.docs.where((d) {
      final e = '${d.data()['email'] ?? ''}'.toLowerCase();
      return e != adminEmail && !team.contains(e) && d.data()['demo'] != true;
    }).toList();
    final now = DateTime.now();
    String day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final since = day(now.subtract(const Duration(days: 14)));
    final out = await Future.wait(clients.map((c) async {
      final d = c.data();
      final items = <_HealthItem>[];
      if (d['paused'] == true) {
        items.add(_HealthItem(2, 'Account frozen${'${d['pausedReason'] ?? ''}'.isEmpty ? '' : ': ${d['pausedReason']}'}', 'Sort out frozen account'));
      }
      final tr = trialOf(d);
      if (tr.ended) {
        items.add(const _HealthItem(2, 'Trial ended: app is locked for them', 'Call client about their plan'));
      } else if (tr.onTrial && tr.daysLeft <= 3) {
        items.add(_HealthItem(1, 'Trial ends in ${tr.daysLeft} day${tr.daysLeft == 1 ? '' : 's'}', 'Call client about choosing a plan'));
      }
      final conn = (d['connections'] as Map?) ?? const {};
      if (conn['google'] != true) items.add(const _HealthItem(2, 'Google profile not connected', 'Connect their Google Business Profile'));
      if (conn['facebook'] != true && conn['meta'] != true) items.add(const _HealthItem(1, 'Facebook / Instagram not connected', 'Connect their Facebook and Instagram'));
      if ('${d['seoBusiness'] ?? ''}'.isEmpty || '${d['seoArea'] ?? ''}'.length < 2) {
        items.add(const _HealthItem(2, 'Local SEO not set up (business and area)', 'Set up Local SEO: business name and area'));
      } else {
        final last = _ts(d['seoLastRun']);
        if (last == null || now.difference(last).inDays > 10) {
          items.add(_HealthItem(1, last == null ? 'No Maps check yet' : 'Last Maps check ${now.difference(last).inDays} days ago', 'Run a Local SEO check'));
        }
      }
      final alerts = (d['seoAlerts'] as List?) ?? const [];
      if (alerts.isNotEmpty) items.add(_HealthItem(1, '${alerts.first}', 'Act on Maps alert: ${alerts.first}'));
      final sa = (d['siteAudit'] as Map?);
      if (sa == null) {
        items.add(const _HealthItem(1, 'Website not checked yet', 'Run the website check'));
      } else if ((sa['score'] as num? ?? 100) < 60) {
        items.add(_HealthItem(1, 'Website score ${sa['score']}/100', 'Fix website problems from the check'));
      }
      final ls = (d['listingsScan'] as Map?);
      if (ls == null) {
        items.add(const _HealthItem(1, 'Listings not checked yet', 'Run the listings check'));
      } else {
        final fix = (ls['fix'] as num? ?? 0).toInt(), miss = (ls['missing'] as num? ?? 0).toInt();
        if (fix > 0) items.add(_HealthItem(1, '$fix listing${fix == 1 ? '' : 's'} with wrong details', 'Fix $fix listings with wrong details'));
        if (miss > 3) items.add(_HealthItem(1, 'Missing from $miss directories', 'Add business to missing directories'));
      }
      try {
        final p = await c.reference.collection('posts').where('date', isGreaterThanOrEqualTo: since).limit(1).get();
        if (p.docs.isEmpty) items.add(const _HealthItem(1, 'No posts in the last 14 days', 'Write and schedule posts for this week'));
      } catch (_) {}
      try {
        // Posts only go out by themselves once approved.
        final w = await c.reference.collection('posts').where('status', whereIn: ['draft', 'review']).limit(30).get();
        final stuck = w.docs.where((x) => '${x.data()['date'] ?? ''}'.compareTo(day(now.add(const Duration(days: 3)))) <= 0).length;
        if (stuck > 0) items.add(_HealthItem(1, '$stuck post${stuck == 1 ? '' : 's'} due soon but not approved, so ${stuck == 1 ? 'it' : 'they'} will not go out', 'Approve or fix $stuck waiting posts'));
      } catch (_) {}
      try {
        final l = await c.reference.collection('leads').where('stage', isEqualTo: 'new').limit(20).get();
        final old = l.docs.where((x) {
          final at = _ts(x.data()['at']);
          return at != null && now.difference(at).inHours >= 48 && x.data()['source'] != 'finder';
        }).length;
        if (old > 0) items.add(_HealthItem(2, '$old enquir${old == 1 ? 'y' : 'ies'} waiting over 2 days', 'Reply to $old waiting enquiries'));
      } catch (_) {}
      return _ClientHealth(c.id, d, items);
    }));
    out.sort((a, b) => b.level != a.level ? b.level.compareTo(a.level) : b.items.length.compareTo(a.items.length));
    return out;
  }

  Future<void> _makeTask(_ClientHealth c, _HealthItem i) async {
    final me = TeamService.myEmail;
    try {
      await _user(c.id).collection('tasks').add({
        'title': i.task.length > 200 ? i.task.substring(0, 200) : i.task,
        'details': i.text.length > 2000 ? i.text.substring(0, 2000) : i.text,
        'assignedTo': me,
        'clientName': c.name.length > 100 ? c.name.substring(0, 100) : c.name,
        'status': 'open',
        'createdBy': me,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await logActivity(c.id, 'Task "${i.task}" created from Client health.');
      if (mounted) _toast(context, 'Task added to My Tasks. You can give it to a team member there.');
    } catch (e) {
      if (mounted) _toast(context, 'Could not add the task: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    const colors = [Colors.green, Colors.orange, Colors.red];
    const labels = ['All good', 'Needs work', 'Urgent'];
    return FutureBuilder<List<_ClientHealth>>(
      future: _f,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Could not load: ${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final all = snap.data!;
        final n = [for (var l = 0; l < 3; l++) all.where((c) => c.level == l).length];
        final list = _show < 0 ? all : all.where((c) => c.level == _show).toList();
        return RefreshIndicator(
          onRefresh: () async => setState(() => _f = _load()),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              Expanded(child: Text('Client health', style: t.headlineSmall)),
              IconButton(tooltip: 'Refresh', onPressed: () => setState(() => _f = _load()), icon: const Icon(Icons.refresh)),
            ]),
            const Text('Every client checked for missing connections, overdue checks, posts, website, listings and waiting enquiries.'),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChip(label: Text('All (${all.length})'), selected: _show < 0, onSelected: (_) => setState(() => _show = -1)),
              for (var l = 2; l >= 0; l--)
                ChoiceChip(
                  avatar: CircleAvatar(backgroundColor: colors[l], radius: 6),
                  label: Text('${labels[l]} (${n[l]})'),
                  selected: _show == l,
                  onSelected: (_) => setState(() => _show = l),
                ),
            ]),
            const SizedBox(height: 10),
            if (list.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No clients here.'))),
            for (final c in list)
              Card(
                child: ExpansionTile(
                  leading: CircleAvatar(backgroundColor: colors[c.level], radius: 8),
                  title: Text(c.name),
                  subtitle: Text([
                    if ('${c.data['email'] ?? ''}'.isNotEmpty) '${c.data['email']}',
                    c.items.isEmpty ? 'All good' : '${c.items.length} thing${c.items.length == 1 ? '' : 's'} to do',
                  ].join(' · ')),
                  initiallyExpanded: c.level == 2 && list.length <= 5,
                  children: [
                    for (final i in c.items)
                      ListTile(
                        dense: true,
                        leading: Icon(i.level == 2 ? Icons.error_outline : Icons.warning_amber_outlined, color: colors[i.level]),
                        title: Text(i.text),
                        trailing: TextButton(onPressed: () => _makeTask(c, i), child: const Text('Make task')),
                      ),
                    if (widget.onOpenCustomers != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 0, 12, 8),
                          child: TextButton.icon(onPressed: () { focusCustomer.value = c.id; widget.onOpenCustomers!(); }, icon: const Icon(Icons.open_in_new, size: 18), label: const Text('Open in Customers')),
                        ),
                      ),
                  ],
                ),
              ),
          ]),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Results: tracked links. One short link per post, ad, QR or message, and a
// count of clicks by channel next to online-order sales.
class ResultsLinksScreen extends StatefulWidget {
  const ResultsLinksScreen({super.key, this.uid});
  final String? uid;
  @override
  State<ResultsLinksScreen> createState() => _ResultsLinksScreenState();
}

class _ResultsLinksScreenState extends State<ResultsLinksScreen> {
  String get _id => widget.uid ?? _me();
  static const _channels = {
    'instagram': 'Instagram', 'facebook': 'Facebook', 'tiktok': 'TikTok', 'google': 'Google profile',
    'whatsapp': 'WhatsApp', 'email': 'Email', 'sms': 'Text message', 'qr': 'QR code', 'flyer': 'Flyer',
    'ads': 'Paid ads', 'website': 'Website', 'other': 'Other',
  };

  Future<void> _new(Map<String, dynamic> u) async {
    final label = TextEditingController();
    final target = TextEditingController(text: '${(u['seoData'] as Map?)?['website'] ?? ''}');
    var channel = 'instagram';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('New tracked link'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: label, decoration: const InputDecoration(labelText: 'What is it for?', hintText: 'e.g. Boxing Day Reel')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: channel,
                decoration: const InputDecoration(labelText: 'Where it will be used'),
                items: [for (final e in _channels.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => set(() => channel = v ?? 'other'),
              ),
              const SizedBox(height: 8),
              TextField(controller: target, decoration: const InputDecoration(labelText: 'Where the link goes',
                  helperText: 'Order page, booking page or website (https://...)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Make link')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final j = await _callApi('trackLink', {'uid': _id, 'label': label.text.trim(), 'channel': channel, 'target': target.text.trim()});
      await Clipboard.setData(ClipboardData(text: '${j['url']}'));
      if (mounted) _toast(context, 'Link made and copied. Use it in the post, ad or QR.');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    }
  }

  void _qr(String url, String label) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: SizedBox(width: 240, height: 240, child: QrImageView(data: url, backgroundColor: Colors.white)),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final since = DateTime.now().subtract(const Duration(days: 30)).toIso8601String().substring(0, 10);
    final t = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _user(_id).snapshots(),
      builder: (context, uSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _user(_id).collection('links').orderBy('createdAt', descending: true).limit(100).snapshots(),
        builder: (context, lSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _user(_id).collection('linkDays').where('date', isGreaterThanOrEqualTo: since).snapshots(),
          builder: (context, dSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _user(_id).collection('orderDays').where('date', isGreaterThanOrEqualTo: since).snapshots(),
            builder: (context, oSnap) {
              final links = lSnap.data?.docs ?? const [];
              final byCh = <String, int>{};
              var clicks = 0;
              for (final d in dSnap.data?.docs ?? const []) {
                d.data().forEach((k, v) {
                  if (k == 'total' && v is num) clicks += v.toInt();
                  if (_channels.containsKey(k) && v is num) byCh[k] = (byCh[k] ?? 0) + v.toInt();
                });
              }
              var orders = 0;
              num sales = 0;
              for (final d in oSnap.data?.docs ?? const []) {
                orders += ((d.data()['orders'] as num?) ?? 0).toInt();
                sales += (d.data()['sales'] as num?) ?? 0;
              }
              final ch = byCh.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
              final maxV = ch.isEmpty ? 1 : ch.first.value;
              return ListView(padding: const EdgeInsets.all(16), children: [
                const Text('Give every post, ad, QR code and message its own tracked link. '
                    'Then you can see which channel brings people to order or book.'),
                const SizedBox(height: 12),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final m in [
                    ('Link clicks (30 days)', '$clicks'),
                    ('Online orders (30 days)', '$orders'),
                    ('Online sales (30 days)', '£${sales.toStringAsFixed(0)}'),
                  ])
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(m.$1, style: t.labelMedium),
                          Text(m.$2, style: t.headlineSmall),
                        ]),
                      ),
                    ),
                 _TillSalesTile(uid: _id, since: since),
                ]),
                const SizedBox(height: 12),
                _AdMoneyCard(uid: _id),
                const SizedBox(height: 12),
                if (ch.isNotEmpty) ...[
                  Text('Clicks by channel', style: t.titleSmall),
                  const SizedBox(height: 6),
                  for (final e in ch)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        SizedBox(width: 120, child: Text(_channels[e.key] ?? e.key)),
                        Expanded(child: LinearProgressIndicator(value: e.value / maxV, minHeight: 10)),
                        SizedBox(width: 44, child: Text('  ${e.value}')),
                      ]),
                    ),
                  const SizedBox(height: 12),
                ],
                FilledButton.icon(
                  onPressed: () => _new(uSnap.data?.data() ?? {}),
                  icon: const Icon(Icons.add_link),
                  label: const Text('New tracked link'),
                ),
                const SizedBox(height: 12),
                if (links.isEmpty) const Text('No tracked links yet.'),
                for (final d in links)
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(child: Text('${d.data()['clicks'] ?? 0}')),
                      title: Text('${d.data()['label'] ?? 'Link'}'),
                      subtitle: Text('${_channels[d.data()['channel']] ?? 'Other'} · ${d.data()['target'] ?? ''}',
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Wrap(children: [
                        IconButton(
                          tooltip: 'QR code',
                          icon: const Icon(Icons.qr_code),
                          onPressed: () => _qr('$_goUrl?c=${d.id}', '${d.data()['label'] ?? 'Link'}'),
                        ),
                        IconButton(
                          tooltip: 'Copy link',
                          icon: const Icon(Icons.copy),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: '$_goUrl?c=${d.id}'));
                            _toast(context, 'Link copied.');
                          },
                        ),
                      ]),
                    ),
                  ),
              ]);
            },
          ),
        ),
      ),
    );
  }
}

const _goUrl = 'https://europe-west2-meghna-marketing.cloudfunctions.net/go';


/// Till / card-reader sales (Square, SumUp) for the last 30 days. Hidden if nothing is connected.
class _TillSalesTile extends StatelessWidget {
  const _TillSalesTile({required this.uid, required this.since});
  final String uid;
  final String since;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _user(uid).collection('salesDays').where('date', isGreaterThanOrEqualTo: since).snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? const [];
        if (docs.isEmpty) return const SizedBox.shrink();
        num sales = 0;
        var orders = 0;
        var cur = '';
        for (final d in docs) {
          sales += (d.data()['sales'] as num?) ?? 0;
          orders += ((d.data()['orders'] as num?) ?? 0).toInt();
          if (cur.isEmpty) cur = '${d.data()['currency'] ?? ''}';
        }
        final sym = {'GBP': '£', 'USD': r'$', 'EUR': '€', 'INR': '₹', 'AUD': r'$', 'CAD': r'$'}[cur] ?? (cur.isEmpty ? '' : '$cur ');
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Till sales (30 days)', style: t.labelMedium),
              Text('$sym${sales.toStringAsFixed(0)}', style: t.headlineSmall),
              Text('$orders payments', style: t.bodySmall),
            ]),
          ),
        );
      },
    );
  }
}

/// Ad spend for a month and what it brought back: ROAS, cost per order,
/// cost per new customer and cost per click. Uses online orders, till sales
/// and new customers already in the app.
class _AdMoneyCard extends StatefulWidget {
  const _AdMoneyCard({required this.uid});
  final String uid;
  @override
  State<_AdMoneyCard> createState() => _AdMoneyCardState();
}

class _AdMoneyCardState extends State<_AdMoneyCard> {
  late String _month = _ymOf(DateTime.now());
  final _spend = TextEditingController();
  final _clicks = TextEditingController();
  String? _loadedFor;
  bool _busy = false;

  @override
  void dispose() {
    _spend.dispose();
    _clicks.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final spend = double.tryParse(_spend.text.replaceAll(RegExp(r'[^0-9.]'), ''));
    if (spend == null) {
      _toast(context, 'Type how much was spent on ads, for example 150.');
      return;
    }
    final clicks = int.tryParse(_clicks.text.replaceAll(RegExp(r'[^0-9]'), ''));
    setState(() => _busy = true);
    try {
      await _user(widget.uid).collection('adSpend').doc(_month).set({
        'month': _month,
        'spend': spend,
        if (clicks != null) 'clicks': clicks,
        'by': '${FirebaseAuth.instance.currentUser?.email ?? ''}',
        'at': FieldValue.serverTimestamp(),
      });
      if (mounted) _toast(context, 'Ad spend saved.');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final now = DateTime.now();
    final months = [_ymOf(now), _ymOf(DateTime(now.year, now.month - 1, 1)), _ymOf(DateTime(now.year, now.month - 2, 1))];
    final start = '$_month-01';
    final next = _ymOf(DateTime(int.parse(_month.substring(0, 4)), int.parse(_month.substring(5, 7)) + 1, 1));
    final end = '$next-01';
    final u = _user(widget.uid);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: u.collection('adSpend').doc(_month).snapshots(),
      builder: (context, aSnap) {
        final a = aSnap.data?.data();
        if (aSnap.hasData && _loadedFor != _month) {
          _loadedFor = _month;
          _spend.text = a?['spend'] == null ? '' : '${a!['spend']}';
          _clicks.text = a?['clicks'] == null ? '' : '${a!['clicks']}';
        }
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: u.collection('orderDays').where('date', isGreaterThanOrEqualTo: start).where('date', isLessThan: end).snapshots(),
          builder: (context, oSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: u.collection('salesDays').where('date', isGreaterThanOrEqualTo: start).where('date', isLessThan: end).snapshots(),
            builder: (context, sSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: u
                  .collection('customers')
                  .where('at', isGreaterThanOrEqualTo: Timestamp.fromDate(DateTime.parse('${start}T00:00:00Z')))
                  .where('at', isLessThan: Timestamp.fromDate(DateTime.parse('${end}T00:00:00Z')))
                  .snapshots(),
              builder: (context, cSnap) {
                num sales = 0;
                var orders = 0;
                for (final d in [...?oSnap.data?.docs, ...?sSnap.data?.docs]) {
                  sales += (d.data()['sales'] as num?) ?? 0;
                  orders += ((d.data()['orders'] as num?) ?? 0).toInt();
                }
                final newCust = cSnap.data?.size ?? 0;
                final spend = (a?['spend'] as num?) ?? 0;
                final clicks = (a?['clicks'] as num?) ?? 0;
                String money(num n) => '£${n.toStringAsFixed(n < 10 ? 2 : 0)}';
                final rows = <(String, String, String)>[
                  ('ROAS', spend > 0 ? '${(sales / spend).toStringAsFixed(1)}×' : '—', 'Sales ÷ ad spend. 3× or more is healthy for most local businesses.'),
                  ('Cost per order', spend > 0 && orders > 0 ? money(spend / orders) : '—', 'Ad spend ÷ orders and till payments.'),
                  ('Cost per new customer', spend > 0 && newCust > 0 ? money(spend / newCust) : '—', 'Ad spend ÷ people who joined your offers list.'),
                  ('Cost per click', spend > 0 && clicks > 0 ? money(spend / clicks) : '—', 'Ad spend ÷ ad clicks (from Meta or Google Ads).'),
                ];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Ads: money in vs money out', style: t.titleMedium),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, children: [
                        for (final m in months)
                          ChoiceChip(
                            label: Text(_monthLong(m)),
                            selected: _month == m,
                            onSelected: (_) => setState(() => _month = m),
                          ),
                      ]),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _spend,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'Ad spend this month (£)', isDense: true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _clicks,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Ad clicks (optional)', isDense: true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(onPressed: _busy ? null : _save, child: const Text('Save')),
                      ]),
                      const SizedBox(height: 10),
                      Text('${_monthLong(_month)}: ${money(sales)} sales from $orders orders/payments, $newCust new customers.',
                          style: t.bodySmall),
                      const SizedBox(height: 6),
                      for (final r in rows)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(r.$1),
                          subtitle: Text(r.$3),
                          trailing: Text(r.$2, style: t.titleMedium),
                        ),
                    ]),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
