import 'package:flutter/material.dart';

import '../services/github_service.dart';

/// Live versions of the module screens, reading the real Meghna Grill
/// marketing files from the meghna-marketing GitHub repo.

// ------------------------------------------------------------ Loader

class _Live<T> extends StatefulWidget {
  const _Live({super.key, required this.load, required this.build});
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, VoidCallback refresh) build;

  @override
  State<_Live<T>> createState() => _LiveState<T>();
}

class _LiveState<T> extends State<_Live<T>> {
  late Future<T> _f = widget.load();

  void _refresh() => setState(() => _f = widget.load());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Could not load: ${snap.error}',
                  textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.tonal(
                  onPressed: _refresh, child: const Text('Try again')),
            ]),
          );
        }
        return widget.build(context, snap.data as T, _refresh);
      },
    );
  }
}

// ------------------------------------------------------- Markdown view

String _clean(String s) => s
    .replaceAll('**', '')
    .replaceAll('`', '')
    .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m[1]!)
    .replaceAllMapped(RegExp(r'^_(.*)_$'), (m) => m[1]!)
    .trim();

/// Small Markdown renderer: headings, tables, bullet lists, paragraphs.
class MarkdownView extends StatelessWidget {
  const MarkdownView(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final lines = text.split('\n');
    final out = <Widget>[];
    var i = 0;
    while (i < lines.length) {
      final line = lines[i].trimRight();
      if (line.trim().isEmpty || line.trim() == '---') {
        i++;
        continue;
      }
      if (line.startsWith('#')) {
        final level = line.indexOf(RegExp(r'[^#]'));
        final style = level <= 1
            ? t.headlineSmall
            : level == 2
                ? t.titleLarge
                : t.titleMedium;
        out.add(Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 6),
          child: Text(_clean(line.substring(level < 0 ? 0 : level)),
              style: style),
        ));
        i++;
        continue;
      }
      if (line.trimLeft().startsWith('|')) {
        final rows = <List<String>>[];
        while (i < lines.length && lines[i].trimLeft().startsWith('|')) {
          final r = lines[i].trim();
          final cells = r
              .substring(1, r.endsWith('|') ? r.length - 1 : r.length)
              .split('|')
              .map((c) => _clean(c))
              .toList();
          if (!cells.every((c) => RegExp(r'^:?-{2,}:?$').hasMatch(c))) {
            rows.add(cells);
          }
          i++;
        }
        if (rows.isNotEmpty) out.add(_table(context, rows));
        continue;
      }
      if (RegExp(r'^\s*([-*]|\d+\.)\s+').hasMatch(line)) {
        out.add(Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('•  '),
            Expanded(
                child: Text(
                    _clean(line.replaceFirst(RegExp(r'^\s*([-*]|\d+\.)\s+'), '')))),
          ]),
        ));
        i++;
        continue;
      }
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(_clean(line)),
      ));
      i++;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: out);
  }

  Widget _table(BuildContext context, List<List<String>> rows) {
    final cols = rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
    final head = rows.first;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 40,
          dataRowMinHeight: 36,
          dataRowMaxHeight: 64,
          columns: [
            for (var c = 0; c < cols; c++)
              DataColumn(
                  label: Text(c < head.length ? head[c] : '',
                      style: const TextStyle(fontWeight: FontWeight.bold))),
          ],
          rows: [
            for (final r in rows.skip(1))
              DataRow(cells: [
                for (var c = 0; c < cols; c++)
                  DataCell(ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Text(c < r.length ? r[c] : ''),
                  )),
              ]),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------- File-backed screen

/// Shows one Markdown file from the repo, with a title note and refresh.
class LiveDocScreen extends StatelessWidget {
  const LiveDocScreen({super.key, required this.path, this.note});
  final String path;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return _Live<String>(
      key: ValueKey(path),
      load: () => GitHubService().readFile(path),
      build: (context, text, refresh) => RefreshIndicator(
        onRefresh: () async => refresh(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              const Icon(Icons.cloud_done_outlined,
                  size: 18, color: Colors.green),
              const SizedBox(width: 8),
              Expanded(
                child: Text(note ?? 'Live from $path',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
              IconButton(
                  tooltip: 'Refresh',
                  onPressed: refresh,
                  icon: const Icon(Icons.refresh)),
            ]),
            MarkdownView(text),
          ],
        ),
      ),
    );
  }
}

/// Dashboard section: the repo's DASHBOARD.md, embedded in the home screen.
class LiveDashboardPanel extends StatelessWidget {
  const LiveDashboardPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return _Live<String>(
      load: () => GitHubService().readFile('DASHBOARD.md'),
      build: (context, text, refresh) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text('Live marketing dashboard',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            IconButton(
                tooltip: 'Refresh',
                onPressed: refresh,
                icon: const Icon(Icons.refresh)),
          ]),
          MarkdownView(text),
        ],
      ),
    );
  }
}

// ------------------------------------------------------- CSV helpers

List<List<String>> _csv(String text) {
  final rows = <List<String>>[];
  for (final raw in text.split('\n')) {
    if (raw.trim().isEmpty) continue;
    final cells = <String>[];
    final b = StringBuffer();
    var q = false;
    for (var k = 0; k < raw.length; k++) {
      final ch = raw[k];
      if (ch == '"') {
        if (q && k + 1 < raw.length && raw[k + 1] == '"') {
          b.write('"');
          k++;
        } else {
          q = !q;
        }
      } else if (ch == ',' && !q) {
        cells.add(b.toString());
        b.clear();
      } else {
        b.write(ch);
      }
    }
    cells.add(b.toString().trimRight());
    rows.add(cells);
  }
  return rows;
}

// -------------------------------------------------------- Maps tracker

class LiveMapsScreen extends StatelessWidget {
  const LiveMapsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _Live<String>(
      load: () => GitHubService().readFile('results/history_v2.csv'),
      build: (context, text, refresh) {
        final rows = _csv(text);
        if (rows.length < 2) {
          return const Center(child: Text('No rank data yet.'));
        }
        final h = rows.first;
        int col(String n) => h.indexOf(n);
        final iDate = col('date'),
            iGrid = col('grid'),
            iKw = col('keyword'),
            iAvg = col('avg_rank'),
            iTop = col('top3_spots'),
            iFound = col('found_spots'),
            iTotal = col('total_spots');
        final data = rows.skip(1).where((r) => r.length >= h.length).toList();
        final dates = data.map((r) => r[iDate]).toSet().toList()..sort();
        final latest = dates.last;
        final grids = data.map((r) => r[iGrid]).toSet().toList();

        // Average rank per keyword + grid over the dates.
        String trend(String grid, String kw) {
          final pts = [
            for (final d in dates)
              for (final r in data)
                if (r[iDate] == d && r[iGrid] == grid && r[iKw] == kw) r[iAvg]
          ];
          final last = pts.length > 5 ? pts.sublist(pts.length - 5) : pts;
          return last.join(' → ');
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              Expanded(
                child: Text('Latest check: $latest · ${dates.length} checks',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
              IconButton(
                  tooltip: 'Refresh',
                  onPressed: refresh,
                  icon: const Icon(Icons.refresh)),
            ]),
            for (final g in grids) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 6),
                child: Text(g, style: Theme.of(context).textTheme.titleMedium),
              ),
              Card(
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Search')),
                      DataColumn(label: Text('Avg position'), numeric: true),
                      DataColumn(label: Text('Top 3 spots'), numeric: true),
                      DataColumn(label: Text('Found in')),
                      DataColumn(label: Text('Last 5 checks')),
                    ],
                    rows: [
                      for (final r in data)
                        if (r[iDate] == latest && r[iGrid] == g)
                          DataRow(cells: [
                            DataCell(Text(r[iKw])),
                            DataCell(Text(r[iAvg])),
                            DataCell(Text(r[iTop])),
                            DataCell(Text('${r[iFound]} of ${r[iTotal]}')),
                            DataCell(Text(trend(g, r[iKw]))),
                          ]),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text('Lower position is better. "Found in" = how many grid points '
                'show Meghna Grill at all.',
                style: Theme.of(context).textTheme.bodySmall),
          ],
        );
      },
    );
  }
}

// --------------------------------------------------------- Delivery

class LiveDeliveryScreen extends StatelessWidget {
  const LiveDeliveryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _Live<String>(
      load: () => GitHubService().readFile('delivery/sales.csv'),
      build: (context, text, refresh) {
        final rows = _csv(text);
        if (rows.length < 2) {
          return const Center(child: Text('No delivery sales entered yet.'));
        }
        final h = rows.first;
        final data = rows.skip(1).toList().reversed.toList(); // newest first
        int col(String n) => h.indexOf(n);
        String cell(List<String> r, String n) {
          final i = col(n);
          return i >= 0 && i < r.length ? r[i] : '';
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              Expanded(
                child: Text('Weekly delivery sales · goal £500 per app',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
              IconButton(
                  tooltip: 'Refresh',
                  onPressed: refresh,
                  icon: const Icon(Icons.refresh)),
            ]),
            for (final r in data)
              Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.delivery_dining_outlined),
                  title: Text('${cell(r, 'platform')} · £${cell(r, 'sales_gbp')}'),
                  subtitle: Text('Week of ${cell(r, 'week_start')}'
                      '${cell(r, 'orders').isEmpty ? '' : ' · ${cell(r, 'orders')} orders'}'
                      '${cell(r, 'rating').isEmpty ? '' : ' · rating ${cell(r, 'rating')}'}'),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (cell(r, 'ad_spend_gbp').isNotEmpty)
                      Text('Ad spend: £${cell(r, 'ad_spend_gbp')}'),
                    if (cell(r, 'offline_hours').isNotEmpty)
                      Text('Offline: ${cell(r, 'offline_hours')} h'),
                    if (cell(r, 'notes').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(cell(r, 'notes'),
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
