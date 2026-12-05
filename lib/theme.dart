import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One colour style a customer can pick.
class AppThemeOption {
  const AppThemeOption({
    required this.id,
    required this.name,
    required this.description,
    required this.brightness,
    required this.primary,
    required this.accent,
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.onSurface,
    required this.onPrimary,
  });

  final String id;
  final String name;
  final String description;
  final Brightness brightness;
  final Color primary;
  final Color accent;
  final Color background;
  final Color surface;
  final Color surfaceHigh;
  final Color onSurface;
  final Color onPrimary;
}

/// The five themes. The first one (Premium Gold) is the default.
const appThemes = [
  AppThemeOption(
    id: 'premium',
    name: 'Premium Gold',
    description: 'Deep charcoal with gold. Elegant and rich.',
    brightness: Brightness.dark,
    primary: Color(0xFFC9A14A),
    accent: Color(0xFFE8CC85),
    background: Color(0xFF111111),
    surface: Color(0xFF1A1918),
    surfaceHigh: Color(0xFF242220),
    onSurface: Color(0xFFEDE6D8),
    onPrimary: Color(0xFF1A1407),
  ),
  AppThemeOption(
    id: 'saffron',
    name: 'Classic Saffron',
    description: 'Warm ivory with saffron orange. Bright and friendly.',
    brightness: Brightness.light,
    primary: Color(0xFFD9701C),
    accent: Color(0xFF8A3B12),
    background: Color(0xFFFFF8F0),
    surface: Color(0xFFFFFBF6),
    surfaceHigh: Color(0xFFFCEBDB),
    onSurface: Color(0xFF2B1A0E),
    onPrimary: Colors.white,
  ),
  AppThemeOption(
    id: 'navy',
    name: 'Royal Navy',
    description: 'Midnight navy with champagne. Calm and professional.',
    brightness: Brightness.dark,
    primary: Color(0xFFD8C08E),
    accent: Color(0xFFF1E3C2),
    background: Color(0xFF0B1426),
    surface: Color(0xFF111D33),
    surfaceHigh: Color(0xFF18263F),
    onSurface: Color(0xFFE6EAF2),
    onPrimary: Color(0xFF14110A),
  ),
  AppThemeOption(
    id: 'emerald',
    name: 'Emerald Garden',
    description: 'Fresh cream with deep emerald green. Natural and clean.',
    brightness: Brightness.light,
    primary: Color(0xFF1F6E4F),
    accent: Color(0xFF0F3D2C),
    background: Color(0xFFF6F7F1),
    surface: Color(0xFFFBFCF8),
    surfaceHigh: Color(0xFFE4EEE6),
    onSurface: Color(0xFF15231C),
    onPrimary: Colors.white,
  ),
  AppThemeOption(
    id: 'rose',
    name: 'Rose Blush',
    description: 'Soft blush pink with rose gold. Modern and stylish.',
    brightness: Brightness.light,
    primary: Color(0xFFB76E79),
    accent: Color(0xFF7A3E48),
    background: Color(0xFFFFF5F6),
    surface: Color(0xFFFFFAFA),
    surfaceHigh: Color(0xFFF8E3E6),
    onSurface: Color(0xFF2E1A1D),
    onPrimary: Colors.white,
  ),
];

AppThemeOption themeById(String id) =>
    appThemes.firstWhere((t) => t.id == id, orElse: () => appThemes.first);

/// Builds the full Flutter theme for one option.
ThemeData buildTheme(AppThemeOption o) {
  final dark = o.brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: o.primary,
    brightness: o.brightness,
  ).copyWith(
    primary: o.primary,
    onPrimary: o.onPrimary,
    secondary: o.accent,
    surface: o.surface,
    onSurface: o.onSurface,
    surfaceContainerHighest: o.surfaceHigh,
    primaryContainer: Color.alphaBlend(
        o.primary.withValues(alpha: dark ? 0.22 : 0.16), o.surface),
    onPrimaryContainer: dark ? o.accent : o.accent,
    secondaryContainer: Color.alphaBlend(
        o.primary.withValues(alpha: dark ? 0.16 : 0.12), o.surface),
    onSecondaryContainer: dark ? o.accent : o.accent,
    outline: o.primary.withValues(alpha: 0.4),
    outlineVariant: o.primary.withValues(alpha: 0.2),
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: o.background,
  );
  final body = GoogleFonts.interTextTheme(base.textTheme)
      .apply(bodyColor: o.onSurface, displayColor: o.onSurface);
  TextStyle serif(TextStyle? s) =>
      GoogleFonts.playfairDisplay(textStyle: s, fontWeight: FontWeight.w600);
  final text = body.copyWith(
    displaySmall: serif(body.displaySmall),
    headlineLarge: serif(body.headlineLarge),
    headlineMedium: serif(body.headlineMedium),
    headlineSmall: serif(body.headlineSmall),
    titleLarge: serif(body.titleLarge),
    titleMedium:
        body.titleMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.2),
  );
  final headerColor = dark ? o.accent : o.accent;
  final line = o.primary.withValues(alpha: dark ? 0.18 : 0.22);

  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: o.background,
      foregroundColor: headerColor,
      surfaceTintColor: Colors.transparent,
      centerTitle: true,
      elevation: 0,
      titleTextStyle: GoogleFonts.playfairDisplay(
          fontSize: 22, color: headerColor, fontWeight: FontWeight.w600),
    ),
    cardTheme: CardThemeData(
      color: o.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: line),
      ),
    ),
    drawerTheme: DrawerThemeData(backgroundColor: o.surface),
    navigationDrawerTheme: NavigationDrawerThemeData(
      backgroundColor: o.surface,
      indicatorColor: o.primary.withValues(alpha: 0.22),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: dark ? o.accent : o.primary,
      selectedColor: dark ? o.accent : o.accent,
      selectedTileColor: o.primary.withValues(alpha: 0.16),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: o.primary,
        foregroundColor: o.onPrimary,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle:
            GoogleFonts.inter(fontWeight: FontWeight.w600, letterSpacing: 0.3),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: dark ? o.accent : o.primary,
        side: BorderSide(color: o.primary.withValues(alpha: 0.6)),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: dark ? o.accent : o.primary),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: o.surfaceHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: o.primary, width: 1.5),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: o.surfaceHigh,
      selectedColor: o.primary.withValues(alpha: 0.28),
      side: BorderSide(color: o.primary.withValues(alpha: 0.3)),
      labelStyle: GoogleFonts.inter(color: o.onSurface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    dividerTheme: DividerThemeData(color: line),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: o.surfaceHigh,
      contentTextStyle: GoogleFonts.inter(color: o.onSurface),
      behavior: SnackBarBehavior.floating,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: o.primary),
  );
}

/// Kept for older code: the default Premium Gold theme.
class PremiumTheme {
  static ThemeData dark() => buildTheme(appThemes.first);
}

/// Remembers which theme this person picked (on this device and in their
/// account, so it follows them to other devices).
class ThemeController extends ChangeNotifier {
  ThemeController._();
  static final ThemeController instance = ThemeController._();

  static const _key = 'app_theme';
  String id = appThemes.first.id;

  AppThemeOption get current => themeById(id);
  ThemeData get theme => buildTheme(current);

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      id = themeById(p.getString(_key) ?? id).id;
    } catch (_) {}
    notifyListeners();
  }

  /// Picks up the theme saved in the person's account, if any.
  Future<void> loadFromAccount() async {
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u == null) return;
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(u.uid)
          .get();
      final saved = snap.data()?['theme'];
      if (saved is String && saved != id) {
        id = themeById(saved).id;
        final p = await SharedPreferences.getInstance();
        await p.setString(_key, id);
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> select(String newId) async {
    id = themeById(newId).id;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, id);
    } catch (_) {}
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(u.uid)
            .set({'theme': id}, SetOptions(merge: true));
      }
    } catch (_) {}
  }
}

// ---------------------------------------------------------------- Picker

class ThemePickerScreen extends StatefulWidget {
  const ThemePickerScreen({super.key});

  @override
  State<ThemePickerScreen> createState() => _ThemePickerScreenState();
}

class _ThemePickerScreenState extends State<ThemePickerScreen> {
  final _c = ThemeController.instance;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    _c.loadFromAccount();
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Choose your theme', style: t.headlineSmall),
        const SizedBox(height: 4),
        const Text('Pick the look you like. It changes straight away and is '
            'saved to your account.'),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth > 900 ? 3 : c.maxWidth > 560 ? 2 : 1;
          final w = (c.maxWidth - (cols - 1) * 12) / cols;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final o in appThemes)
              SizedBox(width: w, child: _ThemeCard(option: o)),
          ]);
        }),
      ],
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.option});
  final AppThemeOption option;

  @override
  Widget build(BuildContext context) {
    final c = ThemeController.instance;
    final selected = c.id == option.id;
    final scheme = Theme.of(context).colorScheme;
    final isDefault = option.id == appThemes.first.id;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: () => c.select(option.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Mini preview of the theme.
            Container(
              height: 96,
              color: option.background,
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Container(
                  width: 44,
                  decoration: BoxDecoration(
                    color: option.surface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                          height: 10, width: 90, color: option.accent),
                      const SizedBox(height: 8),
                      Container(
                        height: 26,
                        decoration: BoxDecoration(
                          color: option.surfaceHigh,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 16,
                        width: 70,
                        decoration: BoxDecoration(
                          color: option.primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ],
                  ),
                ),
              ]),
            ),
            ListTile(
              title: Text(isDefault ? '${option.name} (default)' : option.name),
              subtitle: Text(option.description),
              trailing: Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                color: selected ? scheme.primary : scheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
