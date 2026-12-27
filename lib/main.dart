import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'firebase_options.dart';
import 'screens/auth_screens.dart';

import 'screens/dashboard_screen.dart';
import 'screens/health_check_screen.dart';
import 'screens/sales_screen.dart';
import 'screens/services_screen.dart';
import 'screens/connect_screen.dart';
import 'screens/app_lock_screens.dart';
import 'screens/local_seo_screen.dart';
import 'screens/team_screen.dart';
import 'screens/my_tasks_screen.dart';
import 'screens/growth_screens.dart';
import 'screens/restaurant_hub.dart';
import 'screens/help_bot.dart';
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
    // On our own Firebase web address, Google sign-in runs on the same
    // address as the app. Phones block the cross-site way, which sent people
    // straight back to the login screen.
    var opts = DefaultFirebaseOptions.currentPlatform;
    if (kIsWeb && const {'meghna-marketing.web.app', 'meghna-marketing.firebaseapp.com'}.contains(Uri.base.host)) {
      opts = opts.copyWith(authDomain: Uri.base.host);
    }
    await Firebase.initializeApp(options: opts);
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

/// Lets the help button open its window from anywhere.
final appNavigatorKey = GlobalKey<NavigatorState>();

Stream<User?> _authChanges() {
  try {
    return FirebaseAuth.instance.authStateChanges();
  } catch (_) {
    return const Stream.empty();
  }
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
        navigatorKey: appNavigatorKey,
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
          // Keep text readable but stop very large phone font settings
          // from breaking layouts.
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(minScaleFactor: 0.9, maxScaleFactor: 1.3)),
            child: Stack(children: [
              Positioned.fill(
                  child: ThemedBackground(child: child ?? const SizedBox())),
              // Help assistant on the sign-in screens (inside the app it is
              // in the top bar).
              StreamBuilder<User?>(
                stream: _authChanges(),
                builder: (context, snap) => snap.data == null
                    ? Positioned(
                        right: 16,
                        bottom: 24,
                        child: SafeArea(
                            child: HelpButton(navigatorKey: appNavigatorKey)),
                      )
                    : const SizedBox.shrink(),
              ),
            ]),
          ),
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
  AppSection('Dashboard', Icons.dashboard_outlined, (open) => DashboardScreen(
      onOpen: (t) => open(sections.indexWhere((s) => s.title == t)))),
  AppSection('Customers', Icons.groups_outlined,
      (_) => const CustomersScreen()),
  AppSection('Client Health', Icons.monitor_heart_outlined, (open) => ClientHealthScreen(
      onOpenCustomers: () => open(sections.indexWhere((s) => s.title == 'Customers')))),
  AppSection('Leads', Icons.person_search_outlined,
      (_) => const LeadsScreen()),
  AppSection('My Tasks', Icons.task_alt, (_) => const MyTasksScreen()),
  AppSection('Team', Icons.badge_outlined, (_) => const TeamScreen()),
  AppSection('Health Check', Icons.health_and_safety_outlined,
      (_) => const HealthCheckScreen()),
  AppSection('Sales Coach', Icons.record_voice_over_outlined,
      (_) => const SalesScreen()),
  AppSection('Groups', Icons.store_mall_directory_outlined,
      (_) => const GroupsScreen()),
  AppSection('Proposals', Icons.request_quote_outlined,
      (_) => const ProposalsScreen()),
  AppSection('Pricing', Icons.price_change_outlined,
      (_) => const PricingScreen()),
  AppSection('Reports', Icons.insert_chart_outlined,
      (_) => const ReportsHubScreen()),
  AppSection('Meghna Grill', Icons.restaurant_outlined,
      (_) => const RestaurantHubScreen()),
  // Client screens.
  AppSection('My Services', Icons.checklist_outlined,
      (_) => const MyServicesScreen()),
  AppSection('Local SEO', Icons.travel_explore,
      (_) => const LocalSeoScreen()),
  AppSection('Content Calendar', Icons.calendar_month_outlined,
      (_) => const PlanGate(feature: 'social', child: ContentCalendarScreen())),
  AppSection('Messages', Icons.chat_bubble_outline, (_) => const ChatScreen()),
  AppSection('Monthly Report', Icons.summarize_outlined,
      (_) => const MonthlyReportScreen()),
  AppSection('Review QR Card', Icons.qr_code_2,
      (_) => const ReviewCardScreen()),
  AppSection('Listings', Icons.list_alt, (_) => const ListingsScreen()),
  AppSection('Profile Editor', Icons.edit_note,
      (_) => const ProfileEditorScreen()),
  AppSection('Online Orders', Icons.delivery_dining_outlined,
      (_) => const PlanGate(feature: 'sales', child: OnlineOrdersScreen())),
  AppSection('Reviews', Icons.reviews_outlined, (_) => const ReviewsScreen()),
  AppSection('Customer Feedback', Icons.sentiment_satisfied_alt,
      (_) => const FeedbackScreen()),
  AppSection('Website Tools', Icons.web_outlined,
      (_) => const PlanGate(feature: 'website', child: WebsiteToolsScreen())),
  AppSection('My Customers', Icons.local_offer_outlined,
      (_) => const PlanGate(feature: 'customers', child: CustomerListScreen())),
  AppSection('Seasonal Campaigns', Icons.celebration_outlined,
      (_) => const PlanGate(feature: 'customers', child: SeasonalCampaignsScreen())),
  AppSection('Map Grid', Icons.grid_on, (_) => const PlanGate(feature: 'reachMap', child: MapGridScreen())),
  AppSection('Tracked links', Icons.add_link, (_) => const ResultsLinksScreen()),
  AppSection('AI Search', Icons.auto_awesome, (_) => const PlanGate(feature: 'aiSearch', child: AiSearchScreen())),
  AppSection('Competitors', Icons.leaderboard_outlined,
      (_) => const PlanGate(feature: 'competitors', child: CompetitorWatchScreen())),
  AppSection('Ask AI', Icons.auto_awesome, (_) => const AssistantScreen()),
  AppSection('Enquiries', Icons.inbox_outlined, (_) => const EnquiriesScreen()),
  AppSection('Articles', Icons.article_outlined, (_) => const ArticlesScreen()),
  AppSection('Posters', Icons.photo_filter_outlined, (_) => const PosterMakerScreen()),
  AppSection('Plans', Icons.workspace_premium_outlined, (_) => const PlansScreen()),
  AppSection('Agents', Icons.groups_2_outlined, (_) => const AgentsScreen()),
  AppSection('Connect Accounts', Icons.link,
      (_) => const ConnectAccountsScreen()),
  // Everyone.
  AppSection('My Profile', Icons.person_outline,
      (_) => const ProfileScreen()),
  AppSection('Theme', Icons.palette_outlined,
      (_) => const ThemePickerScreen()),
  AppSection('App Lock', Icons.lock_outline,
      (_) => const AppLockSettingsScreen()),
  AppSection('Language & Clock', Icons.translate,
      (_) => const LanguageClockScreen()),
];

/// Screens everyone has.
const commonSections = {'My Profile', 'Theme', 'App Lock', 'Language & Clock'};

/// The owner's agency screens.
const ownerSections = {
  'Dashboard',
  'Customers',
  'Client Health',
  'Leads',
  'My Tasks',
  'Team',
  'Health Check',
  'Sales Coach',
  'Groups',
  'Proposals',
  'Pricing',
  'Reports',
  'Agents',
  'Meghna Grill',
};

/// Screens a client can open (their own business only).
const clientSections = {
  'My Services',
  'Local SEO',
  'Content Calendar',
  'Messages',
  'Monthly Report',
  'Review QR Card',
  'Listings',
  'Profile Editor',
  'Online Orders',
  'Reviews',
  'Customer Feedback',
  'Website Tools',
  'My Customers',
  'Seasonal Campaigns',
  'Map Grid',
  'AI Search',
  'Competitors',
  'Connect Accounts',
  'Plans',
  'Ask AI',
  'Posters',
  'Enquiries',
  'Articles',
};

/// Team members (managers and staff) work on clients from Customers.
const teamSections = {'Customers', 'My Tasks'};

List<int> visibleIndexes() {
  watchLaunch();
  final admin = isAdmin();
  final team = TeamService.instance.isTeam;
  final allowed = admin
      ? ownerSections
      : team
          ? teamSections
          : clientSections;
  return [
    for (var i = 0; i < sections.length; i++)
      if ((allowed.contains(sections[i].title) ||
              commonSections.contains(sections[i].title)) &&
          (sections[i].title != 'Plans' || paymentsLive.value))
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

  final _scaffold = GlobalKey<ScaffoldState>();

  /// Main screens for the bottom bar on phones (the rest are under "More").
  List<int> _quick(List<int> vis) {
    final admin = isAdmin();
    final team = TeamService.instance.isTeam;
    final names = admin
        ? const ['Dashboard', 'Customers', 'Leads', 'Meghna Grill']
        : team
            ? const ['Customers', 'My Tasks']
            : const ['My Services', 'Local SEO', 'Messages', 'Monthly Report'];
    return [
      for (final n in names)
        if (vis.contains(sections.indexWhere((s) => s.title == n)))
          sections.indexWhere((s) => s.title == n)
    ];
  }

  Future<void> _logout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will need to sign in again next time.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Log out')),
        ],
      ),
    );
    if (ok == true) await FirebaseAuth.instance.signOut();
  }

  /// Centres content on big screens so lines don't get too long.
  Widget _fit(Widget child) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // Phone < 700, tablet / iPad 700-1099, laptop and desktop 1100+.
    final wide = width >= 700;
    final menuWidth = width >= 1100 ? 250.0 : 210.0;
    final vis = visibleIndexes();
    if (!vis.contains(_index)) {
      // Never show a screen this person isn't allowed to see.
      final start = sections.indexWhere((s) => s.title == 'My Services');
      _index = vis.contains(start) ? start : vis.first;
    }
    final section = sections[_index];
    final body = _fit(section.builder(_open));

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            SizedBox(
              width: menuWidth,
              child: SafeArea(
                right: false,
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
                        title: Text(tr(sections[i].title),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        selected: i == _index,
                        dense: width < 1100,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24)),
                        selectedTileColor: Theme.of(context)
                            .colorScheme
                            .secondaryContainer,
                        onTap: () => _open(i),
                      ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.logout),
                      title: const Text('Log out'),
                      dense: width < 1100,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24)),
                      onTap: () => _logout(context),
                    ),
                  ],
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: Scaffold(
                appBar: AppBar(
                    title: Text(tr(section.title),
                        overflow: TextOverflow.ellipsis),
                    actions: [
                      // Help assistant is for clients only.
                      if (!isAdmin() && !TeamService.instance.isTeam)
                        IconButton(
                            tooltip: 'Help',
                            icon: const Icon(Icons.support_agent),
                            onPressed: () => showHelpBot(context)),
                      const AlertsBell(),
                      const RegionClock(),
                    ]),
                body: SafeArea(left: false, child: body),
              ),
            ),
          ],
        ),
      );
    }

    final quick = _quick(vis);
    final inQuick = quick.indexOf(_index);
    return Scaffold(
      key: _scaffold,
      appBar: AppBar(
          title: Text(tr(section.title), overflow: TextOverflow.ellipsis),
          actions: [
                      // Help assistant is for clients only.
                      if (!isAdmin() && !TeamService.instance.isTeam)
                        IconButton(
                            tooltip: 'Help',
                            icon: const Icon(Icons.support_agent),
                            onPressed: () => showHelpBot(context)),
                      const AlertsBell(),
                      const RegionClock(),
                    ]),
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
          const Divider(indent: 28, endIndent: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Log out'),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28)),
              onTap: () {
                Navigator.pop(context);
                _logout(context);
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
      body: SafeArea(top: false, bottom: false, child: body),
      // Bottom bar for one-thumb use on phones.
      bottomNavigationBar: quick.isEmpty
          ? null
          : NavigationBar(
              height: 64,
              labelBehavior:
                  NavigationDestinationLabelBehavior.onlyShowSelected,
              selectedIndex: inQuick >= 0 ? inQuick : quick.length,
              onDestinationSelected: (p) {
                if (p == quick.length) {
                  _scaffold.currentState?.openDrawer();
                } else {
                  _open(quick[p]);
                }
              },
              destinations: [
                for (final i in quick)
                  NavigationDestination(
                    icon: Icon(sections[i].icon),
                    label: tr(sections[i].title),
                  ),
                const NavigationDestination(
                    icon: Icon(Icons.menu), label: 'More'),
              ],
            ),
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
