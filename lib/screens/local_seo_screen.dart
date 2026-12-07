import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'connected_screens.dart' show MarkdownView;
import 'countries.dart';
import 'growth_screens.dart' show KeywordsEditor, PlanGate, LiteGate;

const backendUrl =
    'https://europe-west2-meghna-marketing.cloudfunctions.net/localSeo';

/// Asks the Meghna server to run the Local SEO check for [uid]. The server
/// holds all the keys; the app only sends the person's login proof.
Future<void> runLocalSeoFor({
  required String uid,
  void Function(String)? progress,
}) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw Exception('Please sign in again.');
  progress?.call('Checking Google Maps… (about 1 minute)');
  final idToken = await user.getIdToken();
  final res = await http
      .post(Uri.parse(backendUrl),
          headers: {
            'Authorization': 'Bearer $idToken',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'uid': uid}))
      .timeout(const Duration(minutes: 5));
  if (res.statusCode != 200) {
    var msg = 'The check failed (${res.statusCode}). Please try again.';
    try {
      final j = jsonDecode(res.body);
      if (j is Map && j['error'] is String) msg = j['error'] as String;
    } catch (_) {}
    throw Exception(msg);
  }
  progress?.call('Done.');
}

/// Client screen: one tap to request (or, for the owner, run) a Local SEO check.
class LocalSeoScreen extends StatefulWidget {
  const LocalSeoScreen({super.key});

  @override
  State<LocalSeoScreen> createState() => _LocalSeoScreenState();
}

class _LocalSeoScreenState extends State<LocalSeoScreen> {
  final _business = TextEditingController();
  final _area = TextEditingController();
  final _keywords = TextEditingController();
  Map<String, dynamic> _data = {};
  String _country = 'GB';
  bool _loading = true;
  String? _busy;

  DocumentReference<Map<String, dynamic>> get _doc => FirebaseFirestore
      .instance
      .collection('users')
      .doc(FirebaseAuth.instance.currentUser!.uid);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _business.dispose();
    _area.dispose();
    _keywords.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final m = (await _doc.get()).data() ?? {};
    if (!mounted) return;
    setState(() {
      _data = m;
      _business.text = (m['seoBusiness'] as String?) ?? _business.text;
      _area.text = (m['seoArea'] as String?) ?? _area.text;
      _keywords.text = (m['seoKeywords'] as String?) ?? _keywords.text;
      _country = (m['seoCountry'] as String?) ?? _country;
      _loading = false;
    });
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _go() async {
    final b = _business.text.trim(), a = _area.text.trim();
    if (b.length < 2 || a.length < 2) {
      _toast('Enter your business name and area or postcode.');
      return;
    }
    await _doc.set({
      'seoBusiness': b.substring(0, b.length.clamp(0, 100)),
      'seoArea': a.substring(0, a.length.clamp(0, 120)),
      'seoCountry': _country,
      'seoStatus': 'requested',
      'seoRequested': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    try {
      await runLocalSeoFor(
        uid: FirebaseAuth.instance.currentUser!.uid,
        progress: (s) {
          if (mounted) setState(() => _busy = s);
        },
      );
    } catch (e) {
      _toast('$e'.replaceFirst('Exception: ', ''));
    }
    if (mounted) setState(() => _busy = null);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final t = Theme.of(context).textTheme;
    final status = _data['seoStatus'] as String?;
    final report = _data['seoReport'] as String?;
    final at = _data['seoReportAt'];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Local SEO check', style: t.headlineSmall),
          const SizedBox(height: 6),
          const Text(
              'One tap checks your Google profile, where you show on Google Maps '
              'around you, and which local competitors are beating you, with a '
              'clear to-do list.'),
          const SizedBox(height: 16),
          TextField(
            controller: _business,
            decoration: const InputDecoration(
                labelText: 'Business name (as on Google Maps)',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: Text(countryByIso(_country).flag, style: const TextStyle(fontSize: 26)),
              title: Text(countryByIso(_country).name),
              subtitle: const Text('Country where the business is'),
              trailing: const Icon(Icons.expand_more),
              onTap: () async {
                final c = await showCountryPicker(context);
                if (c != null) setState(() => _country = c.iso);
              },
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _area,
            decoration: const InputDecoration(
                labelText: 'Address, city or postcode',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          if (FirebaseAuth.instance.currentUser != null)
            KeywordsEditor(uid: FirebaseAuth.instance.currentUser!.uid),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy != null ? null : _go,
            icon: const Icon(Icons.travel_explore),
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_busy ?? 'Run my Local SEO check'),
            ),
          ),
          if (_busy != null) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: 8),
          if (status == 'failed')
            const Text('The last check didn\'t finish. Please try again.'),
          if (status == 'running')
            const Text('Your check is running now (about 1–2 minutes).'),
          if (_data['seoData'] is Map) ...[
            const SizedBox(height: 16),
            SeoHeatmap(data: Map<String, dynamic>.from(_data['seoData'] as Map)),
          ],
          const SizedBox(height: 16),
          SeoHistory(uid: FirebaseAuth.instance.currentUser!.uid),
          if (report != null) ...[
            const SizedBox(height: 16),
            if (at is Timestamp)
              Text('Last report: ${at.toDate().toLocal().toString().substring(0, 16)}',
                  style: t.bodySmall),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: MarkdownView(report),
              ),
            ),
          ],
        ],
      ),
    );
  }
}


/// Colour map of Google Maps positions around the business, like a
/// rank-tracker heatmap: green = top 3, amber = 4-10, orange = 11-20,
/// grey = not in the top 20. North at the top.
class SeoHeatmap extends StatefulWidget {
  const SeoHeatmap({super.key, required this.data});
  final Map<String, dynamic> data;

  @override
  State<SeoHeatmap> createState() => _SeoHeatmapState();
}

class _SeoHeatmapState extends State<SeoHeatmap> {
  int _k = 0;

  static Color _bg(int r) => r == 0
      ? const Color(0xFF9E9E9E)
      : r <= 3
          ? const Color(0xFF1E8E3E)
          : r <= 10
              ? const Color(0xFFF9AB00)
              : const Color(0xFFE8710A);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final kws = ((widget.data['keywords'] as List?) ?? const []).cast<String>();
    final ranks = (widget.data['ranks'] as Map?) ?? const {};
    if (kws.isEmpty) return const SizedBox.shrink();
    final k = kws[_k.clamp(0, kws.length - 1)];
    final cells = ((ranks[k] as List?) ?? const []).map((e) => (e as num).toInt()).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Map ranking heatmap', style: t.titleMedium),
            const SizedBox(height: 4),
            Text(
                'Profile ${widget.data['profileScore']}/100 · Map visibility ${widget.data['mapScore']}/100',
                style: t.bodySmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < kws.length; i++)
                ChoiceChip(
                  label: Text(kws[i]),
                  selected: i == _k,
                  onSelected: (_) => setState(() => _k = i),
                ),
            ]),
            const SizedBox(height: 12),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: GridView.count(
                  crossAxisCount: 5,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  children: [
                    for (var i = 0; i < cells.length; i++)
                      Container(
                        decoration: BoxDecoration(
                          color: _bg(cells[i]),
                          shape: BoxShape.circle,
                          border: i == 12
                              ? Border.all(color: Colors.white, width: 3)
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: Text(cells[i] == 0 ? '20+' : '${cells[i]}',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text('North at top · about 1 mile across · white ring = your business',
                style: t.bodySmall),
            const SizedBox(height: 4),
            Wrap(spacing: 12, children: const [
              _Legend(Color(0xFF1E8E3E), 'Top 3'),
              _Legend(Color(0xFFF9AB00), '4–10'),
              _Legend(Color(0xFFE8710A), '11–20'),
              _Legend(Color(0xFF9E9E9E), 'Not in top 20'),
            ]),
            const Divider(height: 28),
            if (widget.data['center'] is Map)
              PlanGate(feature: 'reachMap', compact: true, child: LiteGate(child: SeoReachMap(data: widget.data, keyword: k)))
            else
              Text('The reach map with competitors appears after the next check.', style: t.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ]);
}

/// Week-by-week progress (the server re-checks every client weekly).
class SeoHistory extends StatelessWidget {
  const SeoHistory({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final q = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('seoHistory')
        .orderBy('at', descending: true)
        .limit(12);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: q.snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs.reversed.toList() ?? const [];
        if (docs.isEmpty) return const SizedBox.shrink();
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Progress over time', style: t.titleMedium),
                const SizedBox(height: 4),
                Text('Checked automatically every week', style: t.bodySmall),
                const SizedBox(height: 12),
                SizedBox(
                  height: 120,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final d in docs)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text('${d.data()['mapScore'] ?? 0}', style: t.labelSmall),
                                const SizedBox(height: 2),
                                Container(
                                  height: 4 + 80 * ((d.data()['mapScore'] ?? 0) as num) / 100,
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.primary,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(d.id.length >= 10 ? d.id.substring(5) : d.id,
                                    style: t.labelSmall),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text('Bars = map visibility score (out of 100)', style: t.bodySmall),
              ],
            ),
          ),
        );
      },
    );
  }
}


/// Real map for one keyword: a circle per business showing how far it reaches
/// (the furthest spot where it is in Google's top 3), yours and competitors'.
/// Tap a business to see its position at each of the 25 spots.
class SeoReachMap extends StatefulWidget {
  const SeoReachMap({super.key, required this.data, required this.keyword});
  final Map<String, dynamic> data;
  final String keyword;
  @override
  State<SeoReachMap> createState() => _SeoReachMapState();
}

class _Biz {
  _Biz(this.name, this.you, this.at, this.ranks);
  final String name;
  final bool you;
  final LatLng? at;
  final List<int> ranks;
  int get top3 => ranks.where((r) => r > 0 && r <= 3).length;
}

class _SeoReachMapState extends State<SeoReachMap> {
  static const _palette = [
    Color(0xFF1A73E8), Color(0xFFD93025), Color(0xFF8E24AA), Color(0xFF00897B),
    Color(0xFFF4511E), Color(0xFF6D4C41), Color(0xFF3949AB), Color(0xFFC0CA33),
  ];
  Set<int>? _on;
  int _focus = 0;
  String _type = 'map'; // map, satellite, terrain (remembered on this device)

  // Free map styles: OpenStreetMap streets, Esri satellite photos (with place
  // names on top) and OpenTopoMap terrain.
  static const _styles = {
    'map': ('Map', 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', 'OpenStreetMap contributors', 19),
    'satellite': ('Satellite',
        'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
        'Esri, Maxar, Earthstar Geographics', 19),
    'terrain': ('Terrain', 'https://tile.opentopomap.org/{z}/{x}/{y}.png', 'OpenTopoMap (CC-BY-SA), OpenStreetMap contributors', 17),
  };

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final v = p.getString('mapType') ?? 'map';
      if (mounted && _styles.containsKey(v) && v != _type) setState(() => _type = v);
    }).catchError((_) {});
  }

  void _setType(String v) {
    setState(() => _type = v);
    SharedPreferences.getInstance().then((p) => p.setString('mapType', v)).catchError((_) => false);
  }

  List<LatLng> get _pts {
    final f = ((widget.data['gridPts'] as List?) ?? const []).map((e) => (e as num).toDouble()).toList();
    return [for (var i = 0; i + 1 < f.length; i += 2) LatLng(f[i], f[i + 1])];
  }

  List<_Biz> _businesses() {
    final out = <_Biz>[];
    List<int> grid(dynamic g) =>
        ((g is Map ? g[widget.keyword] : null) as List? ?? const []).map((e) => (e as num).toInt()).toList();
    for (final c in (widget.data['competitors'] as List?) ?? const []) {
      final m = Map<String, dynamic>.from(c as Map);
      final at = m['lat'] is num && m['lng'] is num ? LatLng((m['lat'] as num).toDouble(), (m['lng'] as num).toDouble()) : null;
      out.add(_Biz('${m['name']}', m['you'] == true, at, grid(m['grid'])));
    }
    if (!out.any((b) => b.you) && widget.data['you'] is Map) {
      final y = Map<String, dynamic>.from(widget.data['you'] as Map);
      out.insert(0, _Biz('${widget.data['name'] ?? 'You'}', true,
          LatLng((y['lat'] as num).toDouble(), (y['lng'] as num).toDouble()), grid(y['grid'])));
    }
    // You first, then by how many top-3 spots they hold for this keyword.
    out.sort((a, b) => a.you ? -1 : b.you ? 1 : b.top3.compareTo(a.top3));
    return out;
  }

  double _reach(_Biz b, List<LatLng> pts) {
    if (b.at == null) return 0;
    var r = 0.0;
    for (var i = 0; i < pts.length && i < b.ranks.length; i++) {
      if (b.ranks[i] > 0 && b.ranks[i] <= 3) {
        final d = const Distance().distance(b.at!, pts[i]);
        if (d > r) r = d;
      }
    }
    return r;
  }

  @override
  void didUpdateWidget(SeoReachMap old) {
    super.didUpdateWidget(old);
    if (old.keyword != widget.keyword) _focus = 0;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final pts = _pts;
    final biz = _businesses();
    if (pts.isEmpty || biz.isEmpty) return const SizedBox.shrink();
    _on ??= {for (var i = 0; i < biz.length && i < 4; i++) i};
    final focus = _focus.clamp(0, biz.length - 1);
    final fb = biz[focus];
    Color col(int i) => _palette[i % _palette.length];
    Color rankCol(int r) => r == 0
        ? const Color(0xFF9E9E9E)
        : r <= 3
            ? const Color(0xFF1E8E3E)
            : r <= 10
                ? const Color(0xFFF9AB00)
                : const Color(0xFFE8710A);
    final bounds = LatLngBounds.fromPoints([...pts, for (final i in _on!) if (biz[i].at != null) biz[i].at!]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Reach map: "${widget.keyword}"', style: t.titleMedium),
      const SizedBox(height: 4),
      Text('Each circle shows how far a business reaches the top 3 on Google Maps. '
          'Dots show ${fb.you ? 'your' : '${fb.name}\'s'} position at each spot.', style: t.bodySmall),
      const SizedBox(height: 8),
      SegmentedButton<String>(
        segments: [
          for (final e in _styles.entries)
            ButtonSegment(
              value: e.key,
              label: Text(e.value.$1),
              icon: Icon(e.key == 'map' ? Icons.map_outlined : e.key == 'satellite' ? Icons.satellite_alt : Icons.terrain),
            ),
        ],
        selected: {_type},
        onSelectionChanged: (v) => _setType(v.first),
        showSelectedIcon: false,
      ),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 360,
          child: FlutterMap(
            key: ValueKey('${widget.keyword}-${_on!.join(',')}'),
            options: MapOptions(
              initialCameraFit: CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(28)),
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            ),
            children: [
              TileLayer(
                key: ValueKey(_type),
                urlTemplate: _styles[_type]!.$2,
                maxNativeZoom: _styles[_type]!.$4,
                userAgentPackageName: 'app.meghna.marketing',
              ),
              if (_type == 'satellite')
                TileLayer(
                  urlTemplate:
                      'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
                  userAgentPackageName: 'app.meghna.marketing',
                ),
              CircleLayer(circles: [
                for (final i in _on!)
                  if (biz[i].at != null && _reach(biz[i], pts) > 0)
                    CircleMarker(
                      point: biz[i].at!,
                      radius: _reach(biz[i], pts) + 150,
                      useRadiusInMeter: true,
                      color: col(i).withValues(alpha: i == focus ? 0.22 : 0.12),
                      borderColor: col(i),
                      borderStrokeWidth: i == focus ? 3 : 1.5,
                    ),
              ]),
              MarkerLayer(markers: [
                for (var i = 0; i < pts.length; i++)
                  Marker(
                    point: pts[i],
                    width: 26,
                    height: 26,
                    child: Container(
                      decoration: BoxDecoration(
                        color: rankCol(i < fb.ranks.length ? fb.ranks[i] : 0),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        i < fb.ranks.length && fb.ranks[i] > 0 ? '${fb.ranks[i]}' : '–',
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                for (final i in _on!)
                  if (biz[i].at != null)
                    Marker(
                      point: biz[i].at!,
                      width: 34,
                      height: 34,
                      child: Icon(biz[i].you ? Icons.star : Icons.location_on, color: col(i), size: 32,
                          shadows: const [Shadow(color: Colors.white, blurRadius: 4)]),
                    ),
              ]),
              RichAttributionWidget(attributions: [TextSourceAttribution(_styles[_type]!.$3)]),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      Text('Businesses (tick to show, tap the name to see its positions)', style: t.labelLarge),
      for (var i = 0; i < biz.length; i++)
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: col(i),
          value: _on!.contains(i),
          onChanged: (v) => setState(() {
            if (v == true) {
              _on!.add(i);
            } else if (_on!.length > 1) {
              _on!.remove(i);
            }
          }),
          secondary: i == focus ? const Icon(Icons.visibility) : null,
          title: GestureDetector(
            onTap: () => setState(() {
              _focus = i;
              _on!.add(i);
            }),
            child: Text(biz[i].you ? '${biz[i].name} (you)' : biz[i].name,
                style: TextStyle(color: col(i), fontWeight: biz[i].you || i == focus ? FontWeight.bold : null)),
          ),
          subtitle: Text('Top 3 in ${biz[i].top3} of ${pts.length} spots · reach '
              '${(_reach(biz[i], pts) / 1609.34).toStringAsFixed(1)} miles'),
        ),
    ]);
  }
}
