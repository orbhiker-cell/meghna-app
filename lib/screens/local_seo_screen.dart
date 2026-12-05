import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:http/http.dart' as http;
import 'connected_screens.dart' show MarkdownView;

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
      'seoKeywords': _keywords.text.trim().substring(
          0, _keywords.text.trim().length.clamp(0, 200)),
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
          TextField(
            controller: _area,
            decoration: const InputDecoration(
                labelText: 'Address or postcode',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _keywords,
            decoration: const InputDecoration(
                labelText: 'Searches to check (optional)',
                helperText: 'e.g. indian restaurant, curry, biryani',
                border: OutlineInputBorder()),
          ),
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
