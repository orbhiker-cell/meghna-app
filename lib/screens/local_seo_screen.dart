import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/app_config.dart';
import '../services/github_service.dart';
import 'connected_screens.dart' show MarkdownView;
import 'services_screen.dart' show isAdmin;

const _workflow = 'local-seo-check.yml';

/// Runs the Local SEO check for one person (owner only: needs the GitHub key
/// with Actions write) and saves the report into that person's record.
Future<void> runLocalSeoFor({
  required String uid,
  required String business,
  required String area,
  String keywords = '',
  void Function(String)? progress,
}) async {
  final gh = GitHubService();
  final file = 'reports/local_seo/${uid.toLowerCase()}';
  final started = DateTime.now().toUtc().subtract(const Duration(seconds: 5));
  progress?.call('Starting the check…');
  try {
    await gh.runWorkflowFile(_workflow, {
      'business': business,
      'area': area,
      'keywords': keywords,
      'client_id': uid,
    });
  } on GitHubException catch (e) {
    if (e.status == 403 || e.status == 404) {
      throw Exception('Your GitHub key needs "Actions: Read and write" '
          'permission. Update the key on github.com, then paste it in Settings.');
    }
    rethrow;
  }
  final doc = FirebaseFirestore.instance.collection('users').doc(uid);
  await doc.set({'seoStatus': 'running'}, SetOptions(merge: true));
  for (var i = 0; i < 40; i++) {
    await Future.delayed(const Duration(seconds: 15));
    progress?.call('Checking Google Maps… (${(i + 1) * 15}s)');
    try {
      final j = jsonDecode(await gh.readFile('$file.json'));
      final runAt = DateTime.tryParse('${j['run_at']}');
      if (runAt != null && runAt.isAfter(started)) {
        final md = await gh.readFile('$file.md');
        await doc.set({
          'seoReport': md.length > 19000 ? md.substring(0, 19000) : md,
          'seoReportAt': FieldValue.serverTimestamp(),
          'seoStatus': 'ready',
        }, SetOptions(merge: true));
        progress?.call('Done.');
        return;
      }
    } catch (_) {
      // Not ready yet.
    }
  }
  await doc.set({'seoStatus': 'requested'}, SetOptions(merge: true));
  throw Exception('The check is taking longer than usual. Try "Refresh" in a few minutes.');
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
    if (isAdmin() && AppConfig.instance.isConnected) {
      try {
        await runLocalSeoFor(
          uid: FirebaseAuth.instance.currentUser!.uid,
          business: b,
          area: a,
          keywords: _keywords.text.trim(),
          progress: (s) {
            if (mounted) setState(() => _busy = s);
          },
        );
      } catch (e) {
        _toast('$e'.replaceFirst('Exception: ', ''));
      }
      if (mounted) setState(() => _busy = null);
    } else {
      _toast('Request sent. We\'ll run your check and the report will appear here.');
    }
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
          if (status == 'requested' && report == null)
            const Text('Your check is booked. The report will appear here.'),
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
