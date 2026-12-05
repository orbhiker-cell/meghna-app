import 'package:flutter/material.dart';

import '../services/app_config.dart';
import 'connected_screens.dart';
import 'growth_screens.dart' show openPage;
import 'live_screens.dart';
import 'module_screens.dart';

/// Your own restaurant's work (Meghna Grill), kept in one separate place
/// so it never mixes with the marketing company screens.
class RestaurantHubScreen extends StatelessWidget {
  const RestaurantHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final live = AppConfig.instance.isConnected;
    final items = <(IconData, String, String, Widget)>[
      (Icons.storefront_outlined, 'Business Profile', 'Posts, hours, menu and links',
          live ? const LiveDocScreen(path: 'reports/google_profile/LATEST.md') : const GoogleProfileScreen()),
      (Icons.star_outline, 'Reviews', 'Reviews and replies',
          live ? const LiveDocScreen(path: 'reports/reviews/LATEST.md') : const ReviewsScreen()),
      (Icons.map_outlined, 'Map Ranking', 'Weekly position vs nearby rivals',
          live ? const LiveMapsScreen() : const MapsScreen()),
      (Icons.photo_camera_outlined, 'Social Posts', 'Post calendar',
          live ? const LiveDocScreen(path: 'CALENDAR.md') : const SocialScreen()),
      (Icons.delivery_dining_outlined, 'Delivery Apps', 'Orders and menus on delivery apps',
          live ? const LiveDeliveryScreen() : const DeliveryScreen()),
      (Icons.insights_outlined, 'Weekly Report', 'Results every week',
          live ? const LiveDocScreen(path: 'reports/LATEST.md') : const ReportScreen()),
      (Icons.task_alt, 'Approvals', 'Approve review replies and posts', const ApprovalsScreen()),
      (Icons.bolt_outlined, 'Automations', 'Jobs that run by themselves', const AutomationsScreen()),
      (Icons.folder_outlined, 'Reports', 'All saved reports', const ReportsScreen()),
      (Icons.chat_outlined, 'Chat Orders', 'Orders by message', const WhatsAppScreen()),
      (Icons.settings_outlined, 'Connection', 'Backend connection for this restaurant', const SettingsScreen()),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Meghna Grill', style: Theme.of(context).textTheme.headlineSmall),
        Text('Your own restaurant. Only you can see this.',
            style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 8),
        if (live) const LiveDashboardPanel(),
        const SizedBox(height: 8),
        for (final it in items)
          Card(
            child: ListTile(
              leading: Icon(it.$1),
              title: Text(it.$2),
              subtitle: Text(it.$3),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openPage(context, it.$2, it.$4),
            ),
          ),
      ],
    );
  }
}
