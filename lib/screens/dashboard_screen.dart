import 'package:flutter/material.dart';

import '../data/demo_data.dart';
import '../services/app_config.dart';
import '../services/language.dart';
import 'connected_screens.dart';

/// Home screen: quick stats plus a tile for every module.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.onOpen});

  /// Opens a module by its index in the navigation list.
  final void Function(int) onOpen;

  /// Position of the Settings screen in the menu.
  static const settingsIndex = 14;

  static const _tiles = [
    (1, Icons.task_alt, 'Approvals', 'Approve review replies and posts'),
    (2, Icons.bolt_outlined, 'Automations', 'Marketing jobs that run by themselves'),
    (3, Icons.folder_outlined, 'Reports', 'Ranking, review and order results'),
    (4, Icons.health_and_safety_outlined, 'Health Check',
        'Free score out of 100 for any restaurant'),
    (5, Icons.storefront_outlined, 'Business Profile',
        'Posts, hours, menu and order links kept fresh'),
    (6, Icons.star_outline, 'Reviews', 'Every customer review answered fast'),
    (7, Icons.map_outlined, 'Map Ranking', 'Weekly position vs nearby rivals'),
    (8, Icons.photo_camera_outlined, 'Social Autopilot',
        'One photo, posted on every channel'),
    (9, Icons.delivery_dining_outlined, 'Delivery Booster',
        'More orders from delivery apps'),
    (10, Icons.chat_outlined, 'Chat Orders', 'Orders by message, straight to the till'),
    (11, Icons.insights_outlined, 'Weekly Report', 'Clear results every week'),
    (12, Icons.record_voice_over_outlined, 'Sales Coach',
        'Pitch, answers and follow-ups to win clients'),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final unreplied = DemoData.reviews.where((r) => !r.replied).length;
    final rank = DemoData.rankHistory.last.position;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('${DemoData.client.name} · ${DemoData.client.area}',
            style: text.headlineSmall),
        const SizedBox(height: 4),
        const SizedBox(height: 8),
        // Backend link (GitHub) stays hidden: only a gentle prompt
        // when live data is not switched on yet.
        if (!AppConfig.instance.isConnected)
          Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_off_outlined),
              title: const Text('Live data is not switched on yet'),
              subtitle: const Text('Showing sample numbers for now.'),
              trailing: FilledButton(
                onPressed: () => onOpen(settingsIndex),
                child: const Text('Switch on'),
              ),
            ),
          ),
        const SizedBox(height: 16),
        if (!AppConfig.instance.isConnected)
        Wrap(spacing: 12, runSpacing: 12, children: [
          _Stat(label: 'Maps position', value: '#$rank'),
          _Stat(label: 'Reviews to answer', value: '$unreplied'),
          _Stat(
              label: 'Channels posting',
              value: '${DemoData.socialChannels.length}'),
        ]),
        const SizedBox(height: 24),
        Text('Modules', style: text.titleMedium),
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
                  icon: _tiles[k].$2,
                  title: tr(_tiles[k].$3),
                  subtitle: _tiles[k].$4,
                  color: _tileColors[k % _tileColors.length],
                  onTap: () => onOpen(_tiles[k].$1),
                ),
            ],
          );
        }),
        if (AppConfig.instance.isConnected) ...[
          const SizedBox(height: 24),
          const LiveDashboardPanel(),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 170,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value,
            style: Theme.of(context)
                .textTheme
                .headlineMedium
                ?.copyWith(color: scheme.onPrimaryContainer)),
        Text(label, style: TextStyle(color: scheme.onPrimaryContainer)),
      ]),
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
