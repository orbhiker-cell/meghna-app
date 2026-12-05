import 'package:flutter/material.dart';

import '../services/app_config.dart';
import '../services/github_service.dart';

void _toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

/// Shown on live screens until a GitHub key is saved.
class _NotConnected extends StatelessWidget {
  const _NotConnected();

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Not connected yet.\nOpen Settings and add your GitHub key.',
            textAlign: TextAlign.center,
          ),
        ),
      );
}

/// Loads data once, with pull-to-refresh and a clear error message.
class _Loader<T> extends StatefulWidget {
  const _Loader({required this.load, required this.builder, super.key});
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, Future<void> Function() reload)
      builder;

  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  late Future<T> _future = widget.load();

  Future<void> _reload() async {
    final f = widget.load();
    setState(() => _future = f);
    try {
      await f;
    } catch (_) {
      // The error is shown by the FutureBuilder.
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snap) {
        // Keep showing the old data while a refresh is running, so the
        // RefreshIndicator is not torn down mid-refresh.
        if (snap.connectionState != ConnectionState.done && !snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${snap.error}', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: _reload, child: const Text('Try again')),
              ]),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: _reload,
          child: widget.builder(context, snap.data as T, _reload),
        );
      },
    );
  }
}

// ------------------------------------------------------------- Settings

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _c = AppConfig.instance;
  late final _token = TextEditingController(text: _c.token);
  late final _owner = TextEditingController(text: _c.owner);
  late final _repo = TextEditingController(text: _c.repo);
  late final _reports = TextEditingController(text: _c.reportsPath);
  bool _busy = false;
  bool _hide = true;

  @override
  void dispose() {
    _token.dispose();
    _owner.dispose();
    _repo.dispose();
    _reports.dispose();
    super.dispose();
  }

  Future<void> _saveAndTest() async {
    setState(() => _busy = true);
    try {
      await _c.save(
        token: _token.text,
        owner: _owner.text,
        repo: _repo.text,
        reportsPath: _reports.text,
      );
      final branch = await GitHubService().testConnection();
      if (mounted) _toast(context, 'Connected ✓ (main branch: $branch)');
    } catch (e) {
      if (mounted) _toast(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Card(
          child: ListTile(
            leading: Icon(Icons.lock_outline),
            title: Text('One key connects everything'),
            subtitle: Text(
              'The app uses a GitHub key for your meghna-marketing repo. '
              'Your Google, Meta, TikTok and delivery-app keys stay safely '
              'inside GitHub, where the automations already use them.',
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _token,
          obscureText: _hide,
          decoration: InputDecoration(
            labelText: 'GitHub key (fine-grained token)',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _owner,
              decoration: const InputDecoration(
                  labelText: 'GitHub user', border: OutlineInputBorder()),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _repo,
              decoration: const InputDecoration(
                  labelText: 'Repo', border: OutlineInputBorder()),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: _reports,
          decoration: const InputDecoration(
            labelText: 'Reports folder in the repo',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _saveAndTest,
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.link),
          label: const Text('Save and test connection'),
        ),
        const SizedBox(height: 8),
        if (_c.isConnected)
          TextButton(
            onPressed: () async {
              await _c.disconnect();
              _token.clear();
              if (!mounted) return;
              _toast(context, 'Disconnected');
              setState(() {});
            },
            child: const Text('Disconnect'),
          ),
        const SizedBox(height: 16),
        const ExpansionTile(
          title: Text('How to make the GitHub key'),
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(
                '1. github.com → your photo → Settings → Developer settings '
                '→ Personal access tokens → Fine-grained tokens → Generate.\n'
                '2. Name: Meghna app. Expiry: 90 days.\n'
                '3. Repository access: Only select repositories → '
                'meghna-marketing.\n'
                '4. Permissions: Contents = Read-only, Issues = Read and '
                'write, Actions = Read and write.\n'
                '5. Generate, copy the key, paste it above. Never share it '
                'in chats or emails.',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ Approvals

/// Drafts waiting for you: the automations open a GitHub issue for each
/// review reply or post; commenting /approve, /reply or /skip acts on it.
class ApprovalsScreen extends StatelessWidget {
  const ApprovalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.instance.isConnected) return const _NotConnected();
    final gh = GitHubService();
    return _Loader<List<GhIssue>>(
      load: gh.openIssues,
      builder: (context, issues, reload) {
        if (issues.isEmpty) {
          return ListView(children: const [
            SizedBox(height: 120),
            Center(child: Text('Nothing waiting for approval ✓')),
          ]);
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Text('${issues.length} waiting', textAlign: TextAlign.center),
            for (final i in issues)
              _IssueCard(issue: i, gh: gh, onDone: reload),
          ],
        );
      },
    );
  }
}

class _IssueCard extends StatefulWidget {
  const _IssueCard(
      {required this.issue, required this.gh, required this.onDone});
  final GhIssue issue;
  final GitHubService gh;
  final Future<void> Function() onDone;

  @override
  State<_IssueCard> createState() => _IssueCardState();
}

class _IssueCardState extends State<_IssueCard> {
  bool _busy = false;
  bool _expanded = false;

  Future<void> _send(String text, String done) async {
    setState(() => _busy = true);
    try {
      await widget.gh.comment(widget.issue.number, text);
      if (mounted) _toast(context, done);
      await widget.onDone();
    } catch (e) {
      if (mounted) _toast(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _customReply() async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Write your own reply'),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text.trim()),
              child: const Text('Send')),
        ],
      ),
    );
    // Not disposed here: the dialog's TextField still uses the controller
    // during the closing animation. It is garbage-collected afterwards.
    if (!mounted) return;
    if (text != null && text.isNotEmpty) {
      await _send('/reply $text', 'Reply sent for posting');
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.issue;
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(i.title, style: text.titleSmall),
            const SizedBox(height: 4),
            Wrap(spacing: 6, children: [
              Text('#${i.number} · ${_ago(i.createdAt)}',
                  style: text.bodySmall),
              for (final l in i.labels)
                Text('· $l', style: text.bodySmall),
            ]),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Text(
                i.body.isEmpty ? '(no details)' : i.body,
                maxLines: _expanded ? null : 6,
                overflow:
                    _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 10),
            if (_busy)
              const LinearProgressIndicator()
            else
              Wrap(spacing: 8, runSpacing: 6, children: [
                FilledButton.icon(
                  icon: const Icon(Icons.check),
                  label: const Text('Approve'),
                  onPressed: () => _send('/approve', 'Approved ✓'),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Own reply'),
                  onPressed: _customReply,
                ),
                TextButton(
                  onPressed: () => _send('/skip', 'Skipped'),
                  child: const Text('Skip'),
                ),
              ]),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- Automations

class AutomationsScreen extends StatelessWidget {
  const AutomationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.instance.isConnected) return const _NotConnected();
    final gh = GitHubService();
    return _Loader<(List<GhWorkflow>, List<GhRun>, String)>(
      load: () async {
        final results = await Future.wait([
          gh.workflows(),
          gh.recentRuns(),
          gh.testConnection(),
        ]);
        return (
          results[0] as List<GhWorkflow>,
          results[1] as List<GhRun>,
          results[2] as String,
        );
      },
      builder: (context, data, reload) {
        final (flows, runs, branch) = data;
        GhRun? lastRun(int id) {
          for (final r in runs) {
            if (r.workflowId == id) return r;
          }
          return null;
        }

        final failing = flows.where((w) {
          final r = lastRun(w.id);
          return r != null && r.conclusion == 'failure';
        }).length;

        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              child: ListTile(
                leading: Icon(
                  failing == 0 ? Icons.check_circle : Icons.error,
                  color: failing == 0 ? Colors.green : Colors.red,
                ),
                title: Text('${flows.length} automations'),
                subtitle: Text(failing == 0
                    ? 'All last runs OK'
                    : '$failing failed on their last run'),
              ),
            ),
            for (final w in flows)
              _WorkflowTile(
                  flow: w,
                  last: lastRun(w.id),
                  gh: gh,
                  branch: branch,
                  onRun: reload),
          ],
        );
      },
    );
  }
}

class _WorkflowTile extends StatelessWidget {
  const _WorkflowTile({
    required this.flow,
    required this.last,
    required this.gh,
    required this.branch,
    required this.onRun,
  });
  final GhWorkflow flow;
  final GhRun? last;
  final GitHubService gh;
  final String branch;
  final Future<void> Function() onRun;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String status) = switch (last) {
      null => (Icons.circle_outlined, Colors.grey, 'Not run yet'),
      GhRun(status: 'completed', conclusion: 'success', createdAt: final t) =>
        (Icons.check_circle, Colors.green, 'OK · ${_ago(t)}'),
      GhRun(status: 'completed', conclusion: 'failure', createdAt: final t) =>
        (Icons.error, Colors.red, 'Failed · ${_ago(t)}'),
      GhRun(status: 'completed', conclusion: final c, createdAt: final t) =>
        (Icons.remove_circle_outline, Colors.orange, '${c ?? 'Done'} · ${_ago(t)}'),
      _ => (Icons.autorenew, Colors.blue, 'Running now'),
    };

    return Card(
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(flow.name),
        subtitle: Text(
            flow.state == 'active' ? status : '$status · switched off'),
        trailing: IconButton(
          tooltip: 'Run now',
          icon: const Icon(Icons.play_arrow),
          onPressed: () async {
            try {
              await gh.runWorkflow(flow.id, branch);
              if (context.mounted) _toast(context, 'Started: ${flow.name}');
              await Future<void>.delayed(const Duration(seconds: 3));
              await onRun();
            } catch (e) {
              if (context.mounted) {
                _toast(
                    context,
                    e is GitHubException && e.status == 422
                        ? 'This one only runs on its schedule.'
                        : '$e');
              }
            }
          },
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- Reports

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late String _path = AppConfig.instance.reportsPath;

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.instance.isConnected) return const _NotConnected();
    final gh = GitHubService();
    final root = AppConfig.instance.reportsPath;
    return Column(children: [
      ListTile(
        leading: _path == root
            ? const Icon(Icons.folder_outlined)
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() {
                  final cut = _path.lastIndexOf('/');
                  _path = cut <= 0 ? root : _path.substring(0, cut);
                }),
              ),
        title: Text(_path),
      ),
      const Divider(height: 1),
      Expanded(
        child: _Loader<List<GhEntry>>(
          key: ValueKey(_path),
          load: () => gh.listFolder(_path),
          builder: (context, entries, _) => ListView(
            children: [
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('This folder is empty.'),
                ),
              for (final e in entries)
                ListTile(
                  leading: Icon(e.type == 'dir'
                      ? Icons.folder
                      : Icons.description_outlined),
                  title: Text(e.name),
                  onTap: () {
                    if (e.type == 'dir') {
                      setState(() => _path = e.path);
                    } else {
                      Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => _FileView(entry: e, gh: gh),
                      ));
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    ]);
  }
}

class _FileView extends StatelessWidget {
  const _FileView({required this.entry, required this.gh});
  final GhEntry entry;
  final GitHubService gh;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(entry.name)),
      body: _Loader<String>(
        load: () => gh.readFile(entry.path),
        builder: (context, text, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [SelectableText(text)],
        ),
      ),
    );
  }
}
