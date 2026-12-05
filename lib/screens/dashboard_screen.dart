import 'package:flutter/material.dart';

import '../data/demo_data.dart';
import '../services/app_config.dart';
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
    (2, Icons.bolt_outlined, 'Automations', 'All your GitHub automations'),
    (3, Icons.folder_outlined, 'Reports', 'Rank, review and delivery reports'),
    (4, Icons.health_and_safety_outlined, 'Health Check',
        'Free score out of 100 for any restaurant'),
    (5, Icons.storefront_outlined, 'Google Profile',
        'Posts, hours, menu and order links'),
    (6, Icons.star_outline, 'Reviews', 'Reply to every review fast'),
    (7, Icons.map_outlined, 'Maps Tracker', 'Weekly position vs competitors'),
    (8, Icons.photo_camera_outlined, 'Social Autopilot',
        'One photo, posted everywhere'),
    (9, Icons.delivery_dining_outlined, 'Delivery Booster',
        'Uber Eats, Deliveroo, Just Eat'),
    (10, Icons.chat_outlined, 'WhatsApp Orders', 'Orders straight to the till'),
    (11, Icons.insights_outlined, 'Weekly Report', 'Plain-English results'),
    (12, Icons.record_voice_over_outlined, 'Sales Coach',
        'Pitch script, objections, follow-ups'),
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
        if (AppConfig.instance.isConnected)
          Card(
            child: ListTile(
              leading: const Icon(Icons.link, color: Colors.green),
              title: Text('Connected to '
                  '${AppConfig.instance.owner}/${AppConfig.instance.repo}'),
              subtitle: const Text('Live: dashboard, Maps Tracker, Google '
                  'Profile, Reviews, Social, Delivery and Weekly Report. '
                  'WhatsApp Orders is still a demo.'),
            ),
          )
        else
          Card(
            child: ListTile(
              leading: const Icon(Icons.link_off),
              title: const Text('Connect your marketing setup'),
              subtitle: const Text('Add your GitHub key to go live.'),
              trailing: FilledButton(
                onPressed: () => onOpen(settingsIndex),
                child: const Text('Connect'),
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
            childAspectRatio: 1.15,
            children: [
              for (final t in _tiles)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onOpen(t.$1),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(t.$2,
                              color: Theme.of(context).colorScheme.primary),
                          const Spacer(),
                          Text(t.$3, style: text.titleSmall),
                          const SizedBox(height: 4),
                          Text(t.$4,
                              style: text.bodySmall,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  ),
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
