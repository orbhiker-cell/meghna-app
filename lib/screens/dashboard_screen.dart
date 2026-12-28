import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/language.dart';
import 'services_screen.dart' show adminEmail;

/// Meghna Marketing agency home: your clients, leads and team at a glance.
/// (Each business, Meghna Grill included, is just one client in Customers.)
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.onOpen});

  /// Opens a menu screen by its title.
  final void Function(String title) onOpen;

  static const _tiles = [
    (Icons.groups_outlined, 'Customers', 'Every client, their plan, work and results'),
    (Icons.person_search_outlined, 'Leads', 'New businesses from your free check link'),
    (Icons.task_alt, 'My Tasks', 'Work given to you and your team'),
    (Icons.badge_outlined, 'Team', 'Staff logins and who works on what'),
    (Icons.health_and_safety_outlined, 'Health Check', 'Score any business out of 100'),
    (Icons.record_voice_over_outlined, 'Sales Coach', 'Pitch, answers and follow-ups to win clients'),
    (Icons.translate, 'Language & Clock', 'Languages and world clocks'),
    (Icons.palette_outlined, 'Theme', 'Colours and look of the app'),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final db = FirebaseFirestore.instance;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Meghna Marketing', style: text.headlineSmall),
        Text('Local marketing for every business',
            style: text.bodyMedium),
        const SizedBox(height: 16),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: db.collection('team').snapshots(),
          builder: (context, teamSnap) {
            final team = {
              for (final d in teamSnap.data?.docs ?? const []) d.id.toLowerCase()
            };
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db.collection('users').snapshots(),
              builder: (context, snap) {
                final clients = (snap.data?.docs ?? const [])
                    .where((d) {
                      final e = '${d.data()['email'] ?? ''}'.toLowerCase();
                      return e != adminEmail && !team.contains(e) && d.data()['demo'] != true;
                    })
                    .toList();
                final paying = clients
                    .where((d) => ['basic', 'growth', 'pro']
                        .contains(d.data()['plan']))
                    .length;
                final paused =
                    clients.where((d) => d.data()['paused'] == true).toList();
                final alerts = clients
                    .where((d) =>
                        ((d.data()['seoAlerts'] as List?) ?? const [])
                            .isNotEmpty)
                    .toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(spacing: 12, runSpacing: 12, children: [
                      _Stat(
                          icon: Icons.groups,
                          label: 'Clients',
                          value: '${clients.length}',
                          onTap: () => onOpen('Customers')),
                      _Stat(
                          icon: Icons.workspace_premium,
                          label: 'On a plan',
                          value: '$paying',
                          onTap: () => onOpen('Customers')),
                      const _LeadsStat(),
                      const _TasksStat(),
                      _Stat(
                          icon: Icons.badge,
                          label: 'Team members',
                          value: '${team.length}',
                          onTap: () => onOpen('Team')),
                    ]),
                    if (alerts.isNotEmpty || paused.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text('Needs attention', style: text.titleMedium),
                      const SizedBox(height: 6),
                      for (final d in alerts.take(5))
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.campaign_outlined,
                                color: Colors.orange),
                            title: Text(
                                '${d.data()['seoBusiness'] ?? d.data()['name'] ?? 'Client'}'),
                            subtitle: Text(
                                '${(d.data()['seoAlerts'] as List).first}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis),
                            onTap: () => onOpen('Customers'),
                          ),
                        ),
                      for (final d in paused.take(5))
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.pause_circle_outline,
                                color: Colors.red),
                            title: Text(
                                '${d.data()['seoBusiness'] ?? d.data()['name'] ?? 'Client'}'),
                            subtitle: const Text('Account paused'),
                            onTap: () => onOpen('Customers'),
                          ),
                        ),
                    ],
                  ],
                );
              },
            );
          },
        ),
        const SizedBox(height: 24),
        Text('Tools', style: text.titleMedium),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth > 900 ? 4 : c.maxWidth > 560 ? 3 : 2;
          return GridView.count(
            crossAxisCount: cols,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.95,
            children: [
              for (var k = 0; k < _tiles.length; k++)
                _ModuleTile(
                  icon: _tiles[k].$1,
                  title: tr(_tiles[k].$2),
                  subtitle: _tiles[k].$3,
                  color: _tileColors[k % _tileColors.length],
                  onTap: () => onOpen(_tiles[k].$2),
                ),
            ],
          );
        }),
      ],
    );
  }
}

class _LeadsStat extends StatelessWidget {
  const _LeadsStat();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('leads')
          .where('status', isEqualTo: 'new')
          .snapshots(),
      builder: (context, snap) => _Stat(
        icon: Icons.person_search,
        label: 'New leads',
        value: '${snap.data?.docs.length ?? 0}',
      ),
    );
  }
}

class _TasksStat extends StatelessWidget {
  const _TasksStat();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collectionGroup('tasks')
          .limit(500)
          .snapshots(),
      builder: (context, snap) => _Stat(
        icon: Icons.task_alt,
        label: 'Open tasks',
        value:
            '${(snap.data?.docs ?? const []).where((d) => d.data()['status'] == 'open').length}',
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(
      {required this.icon, required this.label, required this.value, this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        width: 160,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: scheme.onPrimaryContainer),
          const SizedBox(height: 6),
          Text(value,
              style: Theme.of(context)
                  .textTheme
                  .headlineMedium
                  ?.copyWith(color: scheme.onPrimaryContainer)),
          Text(label, style: TextStyle(color: scheme.onPrimaryContainer)),
        ]),
      ),
    );
  }
}

/// One colour per module so the grid is easy to scan.
const _tileColors = <Color>[
  Color(0xFF2E7D32), // approvals - green
  Color(0xFFEF6C00), // automations - orange
  Color(0xFF5E35B1), // reports - purple
  Color(0xFFD81B60), // health - pink
  Color(0xFF1E88E5), // google profile - blue
  Color(0xFFF9A825), // reviews - gold
  Color(0xFF00897B), // maps - teal
  Color(0xFFC2185B), // social - magenta
  Color(0xFF6D4C41), // delivery - brown
  Color(0xFF43A047), // whatsapp - green
  Color(0xFF3949AB), // weekly report - indigo
  Color(0xFF7A2E0E), // sales coach - brand
];

/// Module card with a coloured picture area and a big icon.
class _ModuleTile extends StatelessWidget {
  const _ModuleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 3,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [color, Color.lerp(color, Colors.black, 0.35)!],
                  ),
                ),
                child: Stack(
                  children: [
                    // Large faded icon as a background picture.
                    Positioned(
                      right: -18,
                      bottom: -18,
                      child: Icon(icon,
                          size: 110, color: Colors.white.withOpacity(0.15)),
                    ),
                    Positioned(
                      left: -20,
                      top: -20,
                      child: Container(
                        width: 70,
                        height: 70,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withOpacity(0.10),
                        ),
                      ),
                    ),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withOpacity(0.22),
                          border: Border.all(
                              color: Colors.white.withOpacity(0.5), width: 1.5),
                        ),
                        child: Icon(icon, size: 34, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: text.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: text.bodySmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
