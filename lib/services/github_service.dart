import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_config.dart';

class GitHubException implements Exception {
  GitHubException(this.status, this.message);
  final int status;
  final String message;

  @override
  String toString() {
    switch (status) {
      case 401:
        return 'GitHub key not accepted. Check it in Settings.';
      case 403:
        return 'The GitHub key is missing a permission. $message';
      case 404:
        return 'Not found. Check the repo name, or give the key access to it.';
      case 422:
        return 'GitHub refused this: $message';
      default:
        return 'GitHub error $status: $message';
    }
  }
}

class GhIssue {
  GhIssue(this.number, this.title, this.body, this.labels, this.url,
      this.createdAt);
  final int number;
  final String title;
  final String body;
  final List<String> labels;
  final String url;
  final DateTime createdAt;
}

class GhWorkflow {
  GhWorkflow(this.id, this.name, this.path, this.state);
  final int id;
  final String name;
  final String path;
  final String state;
}

class GhRun {
  GhRun(this.workflowId, this.status, this.conclusion, this.createdAt,
      this.url);
  final int workflowId;
  final String status;
  final String? conclusion;
  final DateTime createdAt;
  final String url;
}

class GhEntry {
  GhEntry(this.name, this.path, this.type);
  final String name;
  final String path;

  /// "file" or "dir"
  final String type;
}

/// Talks to the GitHub REST API for the marketing repo.
class GitHubService {
  GitHubService([AppConfig? config]) : _c = config ?? AppConfig.instance;
  final AppConfig _c;

  /// Encodes each path segment (so '#', '?' and spaces in file names work).
  static String _encodePath(String path) =>
      path.split('/').map(Uri.encodeComponent).join('/');

  String get _base => 'https://api.github.com/repos/${_c.owner}/${_c.repo}';

  Map<String, String> _headers({bool raw = false}) => {
        'Authorization': 'Bearer ${_c.token}',
        'Accept':
            raw ? 'application/vnd.github.raw+json' : 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      };

  Future<dynamic> _get(String path) async {
    final res = await http.get(Uri.parse('$_base$path'), headers: _headers());
    _check(res);
    return jsonDecode(res.body);
  }

  Future<void> _post(String path, Map<String, dynamic> body) async {
    final res = await http.post(
      Uri.parse('$_base$path'),
      headers: {..._headers(), 'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    _check(res);
  }

  void _check(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    var msg = res.reasonPhrase ?? '';
    try {
      final j = jsonDecode(res.body);
      if (j is Map && j['message'] is String) msg = j['message'] as String;
    } catch (_) {}
    throw GitHubException(res.statusCode, msg);
  }

  /// Checks the key works and returns the repo's main branch name.
  Future<String> testConnection() async {
    final j = await _get('') as Map<String, dynamic>;
    return (j['default_branch'] as String?) ?? 'main';
  }

  /// Open issues = drafts waiting for approval (review replies, posts...).
  Future<List<GhIssue>> openIssues() async {
    final list = await _get('/issues?state=open&per_page=50') as List;
    return [
      for (final i in list.cast<Map<String, dynamic>>())
        if (!i.containsKey('pull_request'))
          GhIssue(
            i['number'] as int,
            (i['title'] as String?) ?? '',
            (i['body'] as String?) ?? '',
            [
              for (final l in (i['labels'] as List? ?? const []))
                if (l is Map && l['name'] is String) l['name'] as String
            ],
            (i['html_url'] as String?) ?? '',
            DateTime.tryParse(i['created_at'] as String? ?? '') ??
                DateTime.now(),
          )
    ];
  }

  /// Posts a comment such as "/approve", "/skip" or "/reply <text>".
  Future<void> comment(int issue, String text) =>
      _post('/issues/$issue/comments', {'body': text});

  Future<List<GhWorkflow>> workflows() async {
    final j = await _get('/actions/workflows?per_page=100')
        as Map<String, dynamic>;
    return [
      for (final w in (j['workflows'] as List).cast<Map<String, dynamic>>())
        GhWorkflow(w['id'] as int, (w['name'] as String?) ?? '',
            (w['path'] as String?) ?? '', (w['state'] as String?) ?? '')
    ];
  }

  Future<List<GhRun>> recentRuns() async {
    final j =
        await _get('/actions/runs?per_page=60') as Map<String, dynamic>;
    return [
      for (final r
          in (j['workflow_runs'] as List).cast<Map<String, dynamic>>())
        GhRun(
          r['workflow_id'] as int,
          (r['status'] as String?) ?? '',
          r['conclusion'] as String?,
          DateTime.tryParse(r['created_at'] as String? ?? '') ??
              DateTime.now(),
          (r['html_url'] as String?) ?? '',
        )
    ];
  }

  /// Starts a workflow now. It must have "workflow_dispatch:" in its file.
  Future<void> runWorkflow(int id, String branch) =>
      _post('/actions/workflows/$id/dispatches', {'ref': branch});

  /// Starts a workflow by file name with form inputs (needs Actions: write).
  Future<void> runWorkflowFile(String file, Map<String, String> inputs,
          {String branch = 'main'}) =>
      _post('/actions/workflows/${Uri.encodeComponent(file)}/dispatches',
          {'ref': branch, 'inputs': inputs});

  Future<List<GhEntry>> listFolder(String path) async {
    final j = await _get('/contents/${_encodePath(path)}');
    if (j is! List) return [];
    final entries = [
      for (final e in j.cast<Map<String, dynamic>>())
        GhEntry((e['name'] as String?) ?? '', (e['path'] as String?) ?? '',
            (e['type'] as String?) ?? 'file')
    ];
    // Folders first, then newest-looking names first (dated file names).
    entries.sort((a, b) {
      if (a.type != b.type) return a.type == 'dir' ? -1 : 1;
      return b.name.compareTo(a.name);
    });
    return entries;
  }

  Future<String> readFile(String path) async {
    final res = await http.get(
      Uri.parse('$_base/contents/${_encodePath(path)}'),
      headers: _headers(raw: true),
    );
    _check(res);
    return utf8.decode(res.bodyBytes);
  }
}
