part of 'growth_screens.dart';

// ===========================================================================
// AI assistant, menu / orders / bookings page, and the poster maker.
// ===========================================================================

/// Chat with an AI that knows the client's own results.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key, this.uid});
  final String? uid;
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _msgs = <Map<String, String>>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;

  static const _starters = [
    'How did my business do this month?',
    'What should I do this week to get more customers?',
    'Write a post for this Friday\'s special',
    'Why is my competitor ahead of me on Google Maps?',
    'Write a WhatsApp offer for my regular customers',
    'Reply to a 2-star review politely',
  ];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? text]) async {
    final q = (text ?? _input.text).trim();
    if (q.isEmpty || _busy) return;
    setState(() {
      _msgs.add({'role': 'user', 'text': q});
      _busy = true;
    });
    _input.clear();
    _toBottom();
    try {
      final r = await _callApi('assistant', {
        if (widget.uid != null) 'uid': widget.uid,
        'messages': _msgs.length > 12 ? _msgs.sublist(_msgs.length - 12) : _msgs,
      });
      setState(() => _msgs.add({'role': 'ai', 'text': '${r['reply'] ?? ''}'}));
    } catch (e) {
      setState(() => _msgs.add({'role': 'ai', 'text': _err(e)}));
    } finally {
      if (mounted) setState(() => _busy = false);
      _toBottom();
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Column(children: [
      Expanded(
        child: ListView(controller: _scroll, padding: const EdgeInsets.all(16), children: [
          if (_msgs.isEmpty) ...[
            Icon(Icons.auto_awesome, size: 48, color: cs.primary),
            const SizedBox(height: 8),
            Text('Ask me anything about your marketing', style: t.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            const Text('I can see your Google results, reviews, posts and sales. Ask in any language.',
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
              for (final s in _starters) ActionChip(label: Text(s), onPressed: () => _send(s)),
            ]),
          ],
          for (final m in _msgs)
            Align(
              alignment: m['role'] == 'user' ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 560),
                margin: const EdgeInsets.symmetric(vertical: 4),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: m['role'] == 'user' ? cs.primaryContainer : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SelectableText('${m['text']}'),
                  if (m['role'] == 'ai')
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        tooltip: 'Copy',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.copy, size: 16),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: '${m['text']}'));
                          _toast(context, 'Copied.');
                        },
                      ),
                    ),
                ]),
              ),
            ),
          if (_busy)
            const Padding(padding: EdgeInsets.all(8), child: Align(alignment: Alignment.centerLeft, child: CircularProgressIndicator())),
        ]),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: const InputDecoration(
                    hintText: 'Type or tap the mic on your keyboard…', border: OutlineInputBorder()),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(onPressed: _busy ? null : () => _send(), icon: const Icon(Icons.send)),
          ]),
        ),
      ),
    ]);
  }
}

// ===================== Menu, orders and bookings =====================
/// The client's menu / price list on their free website, with ordering and
/// table booking straight to WhatsApp (no commission), and a QR menu to print.
class MenuEditorScreen extends StatefulWidget {
  const MenuEditorScreen({super.key, required this.uid});
  final String uid;
  @override
  State<MenuEditorScreen> createState() => _MenuEditorScreenState();
}

class _MenuEditorScreenState extends State<MenuEditorScreen> {
  List<Map<String, dynamic>>? _menu;
  bool _orders = true, _booking = false, _busy = false;
  String _currency = '';
  Map<String, dynamic> _site = const {};
  Map<String, dynamic> _u = const {};

  @override
  void initState() {
    super.initState();
    _user(widget.uid).get().then((d) {
      final u = d.data() ?? {};
      final ms = Map<String, dynamic>.from((u['miniSite'] as Map?) ?? const {});
      setState(() {
        _u = u;
        _site = ms;
        _menu = ((ms['menu'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _orders = ms['orders'] != false;
        _booking = ms['booking'] == true;
        _currency = '${ms['currency'] ?? ''}';
        if (_currency.isEmpty) _currency = currencyOf('${u['seoCountry'] ?? 'GB'}');
      });
    });
  }

  String get _slug {
    final s = '${_site['slug'] ?? ''}';
    if (s.isNotEmpty) return s;
    final name = '${(_u['seoData'] as Map?)?['name'] ?? _u['seoBusiness'] ?? _u['name'] ?? 'business'}'.toLowerCase();
    var b = name.replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    if (b.length < 3) b = 'business';
    if (b.length > 40) b = b.substring(0, 40);
    return '$b-${widget.uid.substring(0, 4).toLowerCase()}';
  }

  String get _link => 'https://meghna-marketing.web.app/site.html?s=$_slug';

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final ms = {
        ..._site,
        'slug': _slug,
        'on': _site['on'] == true,
        'menu': (_menu ?? const []).take(200).toList(),
        'orders': _orders,
        'booking': _booking,
        'currency': _currency.length > 6 ? _currency.substring(0, 6) : _currency,
      };
      await _user(widget.uid).update({'miniSite': ms});
      _site = ms;
      if (mounted) {
        _toast(context, ms['on'] == true ? 'Saved. Your page is updated.' : 'Saved. Publish your free website to show it.');
      }
    } catch (e) {
      if (mounted) _toast(context, 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _fromPhoto() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, imageQuality: 80);
    if (f == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await f.readAsBytes();
      final r = await _callApi('menuRead', {'uid': widget.uid, 'image': base64Encode(bytes), 'mime': 'image/jpeg'});
      final items = ((r['items'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      setState(() => _menu = [...?_menu, ...items]);
      if (mounted) _toast(context, 'Added ${items.length} items. Check the prices, then Save.');
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editItem([int? i]) async {
    final m = i == null ? <String, dynamic>{} : _menu![i];
    final name = TextEditingController(text: '${m['name'] ?? ''}');
    final price = TextEditingController(text: m['price'] == null ? '' : '${m['price']}');
    final desc = TextEditingController(text: '${m['desc'] ?? ''}');
    final cat = TextEditingController(text: '${m['cat'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(i == null ? 'Add item' : 'Edit item'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
            TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Price', prefixText: _currency)),
            TextField(controller: desc, decoration: const InputDecoration(labelText: 'Short description (optional)')),
            TextField(controller: cat, decoration: const InputDecoration(labelText: 'Section, e.g. Starters (optional)')),
          ]),
        ),
        actions: [
          if (i != null)
            TextButton(
              onPressed: () {
                setState(() => _menu!.removeAt(i));
                Navigator.pop(ctx, false);
              },
              child: const Text('Delete', style: TextStyle(color: Colors.red)),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final item = {
      'name': name.text.trim().length > 80 ? name.text.trim().substring(0, 80) : name.text.trim(),
      'price': num.tryParse(price.text.trim()),
      'desc': desc.text.trim().length > 160 ? desc.text.trim().substring(0, 160) : desc.text.trim(),
      'cat': cat.text.trim().length > 40 ? cat.text.trim().substring(0, 40) : cat.text.trim(),
    };
    setState(() {
      if (i == null) {
        _menu!.add(item);
      } else {
        _menu![i] = item;
      }
    });
  }

  Future<void> _printQr() async {
    final name = '${(_u['seoData'] as Map?)?['name'] ?? _u['seoBusiness'] ?? 'Our menu'}';
    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a5,
      build: (_) => pw.Center(
        child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
          pw.Text(name, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.Text('Scan for our menu', style: const pw.TextStyle(fontSize: 16)),
          if (_orders || _booking)
            pw.Text([if (_orders) 'Order', if (_booking) 'Book a table'].join(' · ') + ' on WhatsApp',
                style: const pw.TextStyle(fontSize: 12)),
          pw.SizedBox(height: 16),
          pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: '$_link#menu', width: 220, height: 220),
          pw.SizedBox(height: 16),
          pw.Text('No app needed: point your phone camera at the code.', style: const pw.TextStyle(fontSize: 10)),
        ]),
      ),
    ));
    await Printing.sharePdf(bytes: await doc.save(), filename: 'qr-menu.pdf');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (_menu == null) return const Center(child: CircularProgressIndicator());
    final cats = <String, List<int>>{};
    for (var i = 0; i < _menu!.length; i++) {
      cats.putIfAbsent('${_menu![i]['cat'] ?? ''}'.isEmpty ? 'Menu' : '${_menu![i]['cat']}', () => []).add(i);
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Menu, orders and bookings', style: t.headlineSmall),
      const SizedBox(height: 4),
      const Text('Your menu or price list on your free website. Customers pick items and the order comes to your '
          'WhatsApp, with no commission. Print the QR code for tables, the counter or the window.'),
      const SizedBox(height: 12),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Take orders on WhatsApp'),
        subtitle: const Text('Customers add items and send you the order with their name and pickup or delivery.'),
        value: _orders,
        onChanged: (v) => setState(() => _orders = v),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Take table bookings on WhatsApp'),
        subtitle: const Text('Customers choose a date, time and number of people.'),
        value: _booking,
        onChanged: (v) => setState(() => _booking = v),
      ),
      Row(children: [
        const Text('Currency symbol: '),
        SizedBox(
          width: 80,
          child: TextFormField(initialValue: _currency, maxLength: 6, onChanged: (v) => _currency = v.trim(),
              decoration: const InputDecoration(counterText: '')),
        ),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: _busy ? null : _fromPhoto, icon: const Icon(Icons.document_scanner_outlined),
            label: const Text('Read menu from a photo (AI)')),
        OutlinedButton.icon(onPressed: () => _editItem(), icon: const Icon(Icons.add), label: const Text('Add item')),
      ]),
      const SizedBox(height: 8),
      if (_menu!.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('No items yet.')),
      for (final c in cats.entries) ...[
        Padding(padding: const EdgeInsets.only(top: 12, bottom: 4), child: Text(c.key, style: t.titleMedium)),
        for (final i in c.value)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text('${_menu![i]['name']}'),
            subtitle: '${_menu![i]['desc'] ?? ''}'.isEmpty ? null : Text('${_menu![i]['desc']}'),
            trailing: Text(_menu![i]['price'] == null ? '' : '$_currency${_menu![i]['price']}'),
            onTap: () => _editItem(i),
          ),
      ],
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: _busy ? null : _save, icon: const Icon(Icons.save), label: const Text('Save')),
        OutlinedButton.icon(onPressed: _printQr, icon: const Icon(Icons.qr_code_2), label: const Text('Print QR menu')),
        OutlinedButton.icon(
          onPressed: () => launchUrl(Uri.parse('$_link#menu'), mode: LaunchMode.externalApplication),
          icon: const Icon(Icons.open_in_new),
          label: const Text('See my page'),
        ),
      ]),
      if (_site['on'] != true)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Your free website is not published yet: publish it in My Services so customers can see the menu.',
              style: t.bodySmall?.copyWith(color: Colors.orange.shade800)),
        ),
    ]);
  }
}

// ===================== Poster maker =====================
/// Turns a photo into a ready-to-post offer poster (square), with AI words.
class PosterMakerScreen extends StatefulWidget {
  const PosterMakerScreen({super.key, this.uid});
  final String? uid;
  @override
  State<PosterMakerScreen> createState() => _PosterMakerScreenState();
}

class _PosterMakerScreenState extends State<PosterMakerScreen> {
  final _key = GlobalKey();
  final _about = TextEditingController();
  final _head = TextEditingController(text: 'Weekend Special');
  final _sub = TextEditingController(text: 'Fresh, hot and made with love');
  final _cta = TextEditingController(text: 'Order now');
  Uint8List? _photo;
  int _style = 0;
  bool _busy = false;
  String _url = '';
  static const _colors = [Color(0xFF7A2E0E), Color(0xFF1A237E), Color(0xFF1B5E20), Color(0xFFAD1457), Color(0xFF212121)];
  Color _color = _colors.first;

  String get _uid => widget.uid ?? _me();

  @override
  void initState() {
    super.initState();
    // Start with the client's brand colour.
    _user(_uid).get().then((d) {
      final c = '${(d.data()?['brandKit'] as Map?)?['color'] ?? ''}';
      if (mounted && RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(c)) setState(() => _color = Color(int.parse('FF$c', radix: 16)));
    }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [_about, _head, _sub, _cta]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (f == null) return;
    final b = await f.readAsBytes();
    setState(() {
      _photo = b;
      _url = '';
    });
  }

  Future<void> _aiWords() async {
    setState(() => _busy = true);
    try {
      final r = await _callApi('posterText', {'uid': _uid, 'about': _about.text.trim()});
      setState(() {
        if ('${r['headline']}'.isNotEmpty) _head.text = '${r['headline']}';
        if ('${r['sub']}'.isNotEmpty) _sub.text = '${r['sub']}';
        if ('${r['cta']}'.isNotEmpty) _cta.text = '${r['cta']}';
        _url = '';
      });
    } catch (e) {
      if (mounted) _toast(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final boundary = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await boundary.toImage(pixelRatio: 1080 / boundary.size.width);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      final ref = FirebaseStorage.instance.ref('posts/$_uid/poster_${DateTime.now().millisecondsSinceEpoch}.png');
      await ref.putData(data!.buffer.asUint8List(), SettableMetadata(contentType: 'image/png'));
      final url = await ref.getDownloadURL();
      setState(() => _url = url);
      if (mounted) _toast(context, 'Poster ready.');
    } catch (e) {
      if (mounted) _toast(context, 'Could not make the poster: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _poster() {
    final photo = _photo == null
        ? Container(color: _color.withValues(alpha: 0.25), child: const Center(child: Icon(Icons.add_photo_alternate_outlined, size: 64)))
        : Image.memory(_photo!, fit: BoxFit.cover);
    final head = Text(_head.text, textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900, height: 1.05));
    final sub = Text(_sub.text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18));
    final cta = Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(40)),
      child: Text(_cta.text, style: TextStyle(color: _color, fontWeight: FontWeight.w800, fontSize: 18)),
    );
    switch (_style) {
      case 1: // photo top, colour band bottom
        return Column(children: [
          Expanded(flex: 3, child: SizedBox.expand(child: photo)),
          Expanded(
            flex: 2,
            child: Container(
              color: _color,
              padding: const EdgeInsets.all(16),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [head, const SizedBox(height: 6), sub, const SizedBox(height: 10), cta]),
            ),
          ),
        ]);
      case 2: // framed
        return Container(
          color: _color,
          padding: const EdgeInsets.all(18),
          child: Column(children: [
            head,
            const SizedBox(height: 10),
            Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(16), child: SizedBox.expand(child: photo))),
            const SizedBox(height: 10),
            sub,
            const SizedBox(height: 10),
            cta,
          ]),
        );
      default: // full photo with dark gradient
        return Stack(fit: StackFit.expand, children: [
          photo,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black.withValues(alpha: 0.75)],
                stops: const [0.35, 1],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [head, const SizedBox(height: 6), sub, const SizedBox(height: 12), cta]),
          ),
        ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Poster maker', style: t.headlineSmall),
      const SizedBox(height: 4),
      const Text('Turn a photo into a ready-to-post square poster for Instagram, Facebook, WhatsApp Status or Google.'),
      const SizedBox(height: 12),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: AspectRatio(
            aspectRatio: 1,
            child: GestureDetector(
              onTap: _photo == null ? _pick : null,
              child: RepaintBoundary(key: _key, child: ClipRRect(borderRadius: BorderRadius.circular(8), child: _poster())),
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
        OutlinedButton.icon(onPressed: _pick, icon: const Icon(Icons.photo_library_outlined), label: Text(_photo == null ? 'Choose photo' : 'Change photo')),
        for (var i = 0; i < 3; i++)
          ChoiceChip(label: Text(['Full photo', 'Colour band', 'Frame'][i]), selected: _style == i,
              onSelected: (_) => setState(() { _style = i; _url = ''; })),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
        for (final c in _colors)
          GestureDetector(
            onTap: () => setState(() { _color = c; _url = ''; }),
            child: CircleAvatar(radius: 14, backgroundColor: c, child: _color == c ? const Icon(Icons.check, size: 16, color: Colors.white) : null),
          ),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: TextField(controller: _about, decoration: const InputDecoration(labelText: 'What is it about?', hintText: 'e.g. 20% off biryani this weekend'))),
        const SizedBox(width: 8),
        FilledButton.tonalIcon(onPressed: _busy ? null : _aiWords, icon: const Icon(Icons.auto_awesome), label: const Text('AI words')),
      ]),
      TextField(controller: _head, maxLength: 40, onChanged: (_) => setState(() => _url = ''), decoration: const InputDecoration(labelText: 'Headline')),
      TextField(controller: _sub, maxLength: 90, onChanged: (_) => setState(() => _url = ''), decoration: const InputDecoration(labelText: 'Line under it')),
      TextField(controller: _cta, maxLength: 24, onChanged: (_) => setState(() => _url = ''), decoration: const InputDecoration(labelText: 'Button text')),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: _busy || _photo == null ? null : _export,
        icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
        label: const Text('Make poster'),
      ),
      if (_url.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            onPressed: () => launchUrl(Uri.parse(_url), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.download),
            label: const Text('Open / save'),
          ),
          OutlinedButton.icon(
            onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_url)}'), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.share),
            label: const Text('Share on WhatsApp'),
          ),
          FilledButton.icon(
            onPressed: () => _editPost(context, _uid, null, {'photoUrl': _url, 'topic': _head.text.trim()}),
            icon: const Icon(Icons.post_add),
            label: const Text('Use in a new post'),
          ),
        ]),
      ],
    ]);
  }
}
