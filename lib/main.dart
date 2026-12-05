import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'firebase_options.dart';
import 'screens/auth_screens.dart';

import 'screens/dashboard_screen.dart';
import 'screens/health_check_screen.dart';
import 'screens/live_screens.dart';
import 'screens/module_screens.dart';
import 'screens/sales_screen.dart';
import 'screens/connected_screens.dart';
import 'screens/services_screen.dart';
import 'screens/connect_screen.dart';
import 'screens/app_lock_screens.dart';
import 'screens/local_seo_screen.dart';
import 'screens/team_screen.dart';
import 'screens/my_tasks_screen.dart';
import 'screens/growth_screens.dart';
import 'services/team.dart';
import 'theme.dart';
import 'services/app_config.dart';
import 'services/session_guard.dart';
import 'services/language.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.instance.load();
  await ThemeController.instance.load();
  await LanguageController.instance.load();

  String? setupProblem;
  try {
    await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform);
    // App Check: proves requests come from this real app, not bots or copies.
    // (The site key is public by design.)
    try {
      await FirebaseAppCheck.instance.activate(
        webProvider: ReCaptchaEnterpriseProvider(
            '6LcOKUAuAAAAAGWonq2Zr9qVBKNfa-pxmHb06W9X'),
      );
    } catch (_) {
      // Keep the app working if the check can't start; Firebase shows this
      // in the App Check metrics.
    }
    // Use the theme saved in the person's account when they sign in.
    FirebaseAuth.instance.authStateChanges().listen((u) {
      if (u != null) {
        ThemeController.instance.loadFromAccount();
        TeamService.instance.load();
      } else {
        TeamService.instance.clear();
      }
    });
    // Sign out logins older than 30 days (or idle ones not remembered).
    await SessionGuard.instance.start();
  } catch (e) {
    setupProblem = '$e';
  }

  runApp(MeghnaMarketingApp(
    home: setupProblem == null
        ? const AuthGate(
            signedIn: AppLockGate(child: PausedGate(child: HomeShell())))
        // Never open the app without a login: show the problem instead.
        : _SetupNeeded(message: setupProblem),
  ));
}

/// Shown if Firebase (the login service) isn't set up yet.
class _SetupNeeded extends StatelessWidget {
  const _SetupNeeded({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Login is not set up yet.\n\n$message\n\n'
              'See README → Login setup.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
}

/// Brand colours for Meghna Marketing.
class Brand {
  static const Color saffron = Color(0xFFC9A14A);
  static const Color deep = Color(0xFF7A2E0E);
}

class MeghnaMarketingApp extends StatelessWidget {
  const MeghnaMarketingApp({super.key, this.home = const HomeShell()});

  /// First screen. The real app passes the login gate; tests use HomeShell.
  final Widget home;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [ThemeController.instance, LanguageController.instance]),
      builder: (context, _) => MaterialApp(
        title: 'Meghna Marketing',
        debugShowCheckedModeBanner: false,
        // Language follows the device region unless the person picks one.
        locale: LanguageController.instance.locale,
        supportedLocales: [for (final l in appLanguages) Locale(l.code)],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeController.instance.theme,
        builder: (context, child) => Listener(
          // Any tap or scroll counts as "still using the app".
          onPointerDown: (_) => SessionGuard.instance.touch(),
          onPointerSignal: (_) => SessionGuard.instance.touch(),
          child: ThemedBackground(child: child),
        ),
        home: home,
      ),
    );
  }
}

/// One entry in the app's navigation.
class AppSection {
  const AppSection(this.title, this.icon, this.builder);
  final String title;
  final IconData icon;
  final Widget Function(void Function(int) open) builder;
}

final List<AppSection> sections = [
  AppSection('Dashboard', Icons.dashboard_outlined,
      (open) => DashboardScreen(onOpen: open)),
  AppSection('Approvals', Icons.task_alt, (_) => const ApprovalsScreen()),
  AppSection('Automations', Icons.bolt_outlined,
      (_) => const AutomationsScreen()),
  AppSection('Reports', Icons.folder_outlined, (_) => const ReportsScreen()),
  AppSection('Health Check', Icons.health_and_safety_outlined,
      (_) => const HealthCheckScreen()),
  AppSection('Google Profile', Icons.storefront_outlined,
      (_) => AppConfig.instance.isConnected
          ? const LiveDocScreen(path: 'reports/google_profile/LATEST.md')
          : const GoogleProfileScreen()),
  AppSection('Reviews', Icons.star_outline, (_) => AppConfig.instance.isConnected
      ? const LiveDocScreen(path: 'reports/reviews/LATEST.md')
      : const ReviewsScreen()),
  AppSection('Maps Tracker', Icons.map_outlined, (_) => AppConfig.instance.isConnected
      ? const LiveMapsScreen()
      : const MapsScreen()),
  AppSection('Social Autopilot', Icons.photo_camera_outlined,
      (_) => AppConfig.instance.isConnected
          ? const LiveDocScreen(path: 'CALENDAR.md')
          : const SocialScreen()),
  AppSection('Delivery Booster', Icons.delivery_dining_outlined,
      (_) => AppConfig.instance.isConnected
          ? const LiveDeliveryScreen()
          : const DeliveryScreen()),
  AppSection('WhatsApp Orders', Icons.chat_outlined,
      (_) => const WhatsAppScreen()),
  AppSection('Weekly Report', Icons.insights_outlined,
      (_) => AppConfig.instance.isConnected
          ? const LiveDocScreen(path: 'reports/LATEST.md')
          : const ReportScreen()),
  AppSection('Sales Coach', Icons.record_voice_over_outlined,
      (_) => const SalesScreen()),
  AppSection('My Profile', Icons.person_outline,
      (_) => const ProfileScreen()),
  AppSection('Settings', Icons.settings_outlined,
      (_) => const SettingsScreen()),
  AppSection('My Services', Icons.checklist_outlined,
      (_) => const MyServicesScreen()),
  AppSection('Theme', Icons.palette_outlined,
      (_) => const ThemePickerScreen()),
  AppSection('Connect Accounts', Icons.link,
      (_) => const ConnectAccountsScreen()),
  AppSection('Local SEO', Icons.travel_explore,
      (_) => const LocalSeoScreen()),
  AppSection('App Lock', Icons.lock_outline,
      (_) => const AppLockSettingsScreen()),
  AppSection('My Tasks', Icons.task_alt, (_) => const MyTasksScreen()),
  AppSection('Team', Icons.badge_outlined, (_) => const TeamScreen()),
  AppSection('Customers', Icons.groups_outlined,
      (_) => const CustomersScreen()),
  AppSection('Language & Clock', Icons.translate,
      (_) => const LanguageClockScreen()),
  AppSection('Messages', Icons.chat_bubble_outline, (_) => const ChatScreen()),
  AppSection('Content Calendar', Icons.calendar_month_outlined,
      (_) => const ContentCalendarScreen()),
  AppSection('Monthly Report', Icons.summarize_outlined,
      (_) => const MonthlyReportScreen()),
  AppSection('Review QR Card', Icons.qr_code_2,
      (_) => const ReviewCardScreen()),
  AppSection('Leads', Icons.person_search_outlined,
      (_) => const LeadsScreen()),
];

/// Screens a client (not the owner) is allowed to open.
/// Everything else (Meghna Grill data, GitHub key, automations, sales notes,
/// the Customers list) is for the owner only.
const clientSections = {
  'My Services',
  'Local SEO',
  'Connect Accounts',
  'Theme',
  'My Profile',
  'App Lock',
  'Language & Clock',
  'Messages',
  'Content Calendar',
  'Monthly Report',
  'Review QR Card',
};

/// Menu entries this person can see.
/// Extra screens for team members (managers and staff).
// Settings holds the backend (GitHub) key, so it is owner-only.
const teamSections = {'Customers', 'My Tasks'};

List<int> visibleIndexes() {
  final admin = isAdmin();
  final team = TeamService.instance.isTeam;
  return [
    for (var i = 0; i < sections.length; i++)
      if (admin ||
          clientSections.contains(sections[i].title) ||
          (team && teamSections.contains(sections[i].title)))
        i
  ];
}

/// Adapts navigation to the screen:
/// phone = drawer, iPad / Mac / desktop = side rail.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _open(int i) {
    if (!visibleIndexes().contains(i)) return; // owner-only screen
    setState(() => _index = i);
  }

  void _configChanged() => setState(() {});

  @override
  void initState() {
    super.initState();
    // Refresh the screens when the GitHub connection changes.
    AppConfig.instance.addListener(_configChanged);
    LanguageController.instance.addListener(_configChanged);
    TeamService.instance.addListener(_configChanged);
  }

  @override
  void dispose() {
    AppConfig.instance.removeListener(_configChanged);
    LanguageController.instance.removeListener(_configChanged);
    TeamService.instance.removeListener(_configChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final vis = visibleIndexes();
    if (!vis.contains(_index)) {
      // Never show a screen this person isn't allowed to see.
      final start = sections.indexWhere((s) => s.title == 'My Services');
      _index = vis.contains(start) ? start : vis.first;
    }
    final section = sections[_index];
    final body = section.builder(_open);

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            SizedBox(
              width: 240,
              child: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(12, 16, 12, 16),
                      child: _Logo(showName: true),
                    ),
                    for (final i in vis)
                      ListTile(
                        leading: Icon(sections[i].icon),
                        title: Text(tr(sections[i].title)),
                        selected: i == _index,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24)),
                        selectedTileColor: Theme.of(context)
                            .colorScheme
                            .secondaryContainer,
                        onTap: () => _open(i),
                      ),
                  ],
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: Scaffold(
                appBar: AppBar(
                    title: Text(tr(section.title)),
                    actions: const [RegionClock()]),
                body: body,
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
          title: Text(tr(section.title)),
          actions: const [RegionClock()]),
      drawer: NavigationDrawer(
        selectedIndex: vis.indexOf(_index),
        onDestinationSelected: (p) {
          Navigator.pop(context);
          _open(vis[p]);
        },
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(28, 20, 16, 12),
            child: _Logo(showName: true),
          ),
          for (final i in vis)
            NavigationDrawerDestination(
              icon: Icon(sections[i].icon),
              label: Text(tr(sections[i].title)),
            ),
        ],
      ),
      body: body,
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({this.showName = false});
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final mark = CircleAvatar(
      backgroundColor: Brand.saffron,
      child: const Text('M',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
    );
    if (!showName) return mark;
    return Row(children: [
      mark,
      const SizedBox(width: 12),
      Flexible(
        child: Text('Meghna Marketing',
            style: Theme.of(context).textTheme.titleMedium,
            overflow: TextOverflow.ellipsis),
      ),
    ]);
  }
}
