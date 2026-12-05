import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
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

/// The five ready-made themes. The first one (Premium Gold) is the default.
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

/// Colours offered for the customer's own theme.
const customColors = [
  Color(0xFFC9A14A), // gold
  Color(0xFFD9701C), // saffron
  Color(0xFFE53935), // red
  Color(0xFFD81B60), // pink
  Color(0xFF8E24AA), // purple
  Color(0xFF3949AB), // indigo
  Color(0xFF1E88E5), // blue
  Color(0xFF00897B), // teal
  Color(0xFF43A047), // green
  Color(0xFF6D4C41), // brown
];

/// Builds the customer's own theme from a colour and light/dark.
AppThemeOption customOption(Color c, bool dark) => AppThemeOption(
      id: 'custom',
      name: 'My own theme',
      description: 'Your colour, light or dark, with your own photo.',
      brightness: dark ? Brightness.dark : Brightness.light,
      primary: c,
      accent: dark
          ? Color.lerp(c, Colors.white, 0.45)!
          : Color.lerp(c, Colors.black, 0.35)!,
      background: dark ? const Color(0xFF121212) : const Color(0xFFFAFAFA),
      surface: dark ? const Color(0xFF1B1B1B) : Colors.white,
      surfaceHigh: dark
          ? Color.alphaBlend(c.withValues(alpha: 0.08), const Color(0xFF242424))
          : Color.alphaBlend(c.withValues(alpha: 0.08), const Color(0xFFF4F4F4)),
      onSurface: dark ? const Color(0xFFEDEDED) : const Color(0xFF1C1C1C),
      onPrimary: c.computeLuminance() > 0.45 ? Colors.black : Colors.white,
    );

AppThemeOption themeById(String id) =>
    appThemes.firstWhere((t) => t.id == id, orElse: () => appThemes.first);

/// Builds the full Flutter theme. With a background photo, the page
/// background becomes see-through and cards are slightly transparent.
ThemeData buildTheme(AppThemeOption o, {bool photo = false}) {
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
    onPrimaryContainer: o.accent,
    secondaryContainer: Color.alphaBlend(
        o.primary.withValues(alpha: dark ? 0.16 : 0.12), o.surface),
    onSecondaryContainer: o.accent,
    outline: o.primary.withValues(alpha: 0.4),
    outlineVariant: o.primary.withValues(alpha: 0.2),
  );

  final cardColor = photo ? o.surfaceHigh.withValues(alpha: 0.88) : o.surfaceHigh;
  final panelColor = photo ? o.surface.withValues(alpha: 0.9) : o.surface;
  final barColor = photo ? o.background.withValues(alpha: 0.55) : o.background;

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: photo ? Colors.transparent : o.background,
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
    titleMedium: body.titleMedium
        ?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.2),
  );
  final line = o.primary.withValues(alpha: dark ? 0.18 : 0.22);

  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: barColor,
      foregroundColor: o.accent,
      surfaceTintColor: Colors.transparent,
      centerTitle: true,
      elevation: 0,
      titleTextStyle: GoogleFonts.playfairDisplay(
          fontSize: 22, color: o.accent, fontWeight: FontWeight.w600),
    ),
    cardTheme: CardThemeData(
      color: cardColor,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: line),
      ),
    ),
    drawerTheme: DrawerThemeData(backgroundColor: panelColor),
    navigationDrawerTheme: NavigationDrawerThemeData(
      backgroundColor: panelColor,
      indicatorColor: o.primary.withValues(alpha: 0.22),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: dark ? o.accent : o.primary,
      selectedColor: o.accent,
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
      fillColor: cardColor,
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
      backgroundColor: cardColor,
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

/// Remembers the chosen theme, the customer's own colour and their
/// background photo. Theme and colours are also saved to their account;
/// the photo stays on this device.
class ThemeController extends ChangeNotifier {
  ThemeController._();
  static final ThemeController instance = ThemeController._();

  static const _kTheme = 'app_theme';
  static const _kColor = 'custom_color';
  static const _kDark = 'custom_dark';
  static const _kPhoto = 'bg_photo';
  static const _kDim = 'bg_dim';

  String id = appThemes.first.id;
  Color customColor = customColors.first;
  bool customDark = true;
  Uint8List? photo;
  double dim = 0.55;

  AppThemeOption get current =>
      id == 'custom' ? customOption(customColor, customDark) : themeById(id);
  ThemeData get theme => buildTheme(current, photo: photo != null);

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final saved = p.getString(_kTheme) ?? id;
      id = saved == 'custom' ? 'custom' : themeById(saved).id;
      final c = p.getInt(_kColor);
      if (c != null) customColor = Color(c);
      customDark = p.getBool(_kDark) ?? customDark;
      dim = p.getDouble(_kDim) ?? dim;
      final b64 = p.getString(_kPhoto);
      if (b64 != null && b64.isNotEmpty) photo = base64Decode(b64);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> loadFromAccount() async {
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u == null) return;
      final d = (await FirebaseFirestore.instance
              .collection('users')
              .doc(u.uid)
              .get())
          .data();
      if (d == null) return;
      var changed = false;
      final t = d['theme'];
      if (t is String && t != id) {
        id = t == 'custom' ? 'custom' : themeById(t).id;
        changed = true;
      }
      final c = d['themeColor'];
      if (c is int && c != customColor.toARGB32()) {
        customColor = Color(c);
        changed = true;
      }
      final dk = d['themeDark'];
      if (dk is bool && dk != customDark) {
        customDark = dk;
        changed = true;
      }
      if (changed) {
        await _saveLocal();
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _saveLocal() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kTheme, id);
      await p.setInt(_kColor, customColor.toARGB32());
      await p.setBool(_kDark, customDark);
      await p.setDouble(_kDim, dim);
    } catch (_) {}
  }

  Future<void> _saveAccount() async {
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u == null) return;
      await FirebaseFirestore.instance.collection('users').doc(u.uid).set({
        'theme': id,
        'themeColor': customColor.toARGB32(),
        'themeDark': customDark,
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> select(String newId) async {
    id = newId == 'custom' ? 'custom' : themeById(newId).id;
    notifyListeners();
    await _saveLocal();
    await _saveAccount();
  }

  Future<void> setCustom({Color? color, bool? dark}) async {
    if (color != null) customColor = color;
    if (dark != null) customDark = dark;
    id = 'custom';
    notifyListeners();
    await _saveLocal();
    await _saveAccount();
  }

  Future<void> setDim(double v) async {
    dim = v;
    notifyListeners();
    await _saveLocal();
  }

  /// Opens the photo picker. Returns an error message, or null when done.
  Future<String?> pickPhoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 70,
      );
      if (file == null) return null; // Cancelled.
      final bytes = await file.readAsBytes();
      if (bytes.lengthInBytes > 2500000) {
        return 'That photo is too large. Please choose a smaller one.';
      }
      photo = bytes;
      notifyListeners();
      final p = await SharedPreferences.getInstance();
      await p.setString(_kPhoto, base64Encode(bytes));
      return null;
    } catch (e) {
      return 'Could not use that photo: $e';
    }
  }

  Future<void> removePhoto() async {
    photo = null;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_kPhoto);
    } catch (_) {}
  }
}

/// Puts the background photo (if any) behind every screen.
class ThemedBackground extends StatelessWidget {
  const ThemedBackground({super.key, required this.child});
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = ThemeController.instance;
    final bytes = c.photo;
    if (bytes == null) return child ?? const SizedBox.shrink();
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true),
        ColoredBox(color: c.current.background.withValues(alpha: c.dim)),
        if (child != null) child!,
      ],
    );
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
  bool _picking = false;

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

  Future<void> _pick() async {
    setState(() => _picking = true);
    final err = await _c.pickPhoto();
    if (!mounted) return;
    setState(() => _picking = false);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Choose your theme', style: t.headlineSmall),
        const SizedBox(height: 4),
        const Text('Pick a look, or make your own. Changes show straight away.'),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth > 900 ? 3 : c.maxWidth > 560 ? 2 : 1;
          final w = (c.maxWidth - (cols - 1) * 12) / cols;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final o in appThemes)
              SizedBox(width: w, child: _ThemeCard(option: o)),
            SizedBox(
              width: w,
              child: _ThemeCard(
                  option: customOption(_c.customColor, _c.customDark)),
            ),
          ]);
        }),

        // ----------------------------------------------- Own theme
        const SizedBox(height: 28),
        Text('Make your own', style: t.titleLarge),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Your colour'),
                const SizedBox(height: 10),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final col in customColors)
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _c.setCustom(color: col),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: col,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _c.id == 'custom' &&
                                    _c.customColor.toARGB32() ==
                                        col.toARGB32()
                                ? scheme.onSurface
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                ]),
                const SizedBox(height: 16),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                        value: false,
                        icon: Icon(Icons.light_mode_outlined),
                        label: Text('Light')),
                    ButtonSegment(
                        value: true,
                        icon: Icon(Icons.dark_mode_outlined),
                        label: Text('Dark')),
                  ],
                  selected: {_c.customDark},
                  onSelectionChanged: (s) => _c.setCustom(dark: s.first),
                ),
              ],
            ),
          ),
        ),

        // ----------------------------------------------- Background photo
        const SizedBox(height: 28),
        Text('Background photo', style: t.titleLarge),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Upload your own picture, such as your restaurant '
                    'or a favourite dish. It shows behind every screen, '
                    'with any theme.'),
                const SizedBox(height: 12),
                if (_c.photo != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 140,
                      width: double.infinity,
                      child: Image.memory(_c.photo!, fit: BoxFit.cover),
                    ),
                  ),
                const SizedBox(height: 12),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  FilledButton.icon(
                    onPressed: _picking ? null : _pick,
                    icon: const Icon(Icons.upload_outlined),
                    label: Text(_c.photo == null
                        ? 'Upload a photo'
                        : 'Change photo'),
                  ),
                  if (_c.photo != null)
                    OutlinedButton.icon(
                      onPressed: _c.removePhoto,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Remove photo'),
                    ),
                ]),
                if (_c.photo != null) ...[
                  const SizedBox(height: 16),
                  const Text('Make the photo lighter or darker so text stays '
                      'easy to read'),
                  Slider(
                    value: _c.dim,
                    min: 0.1,
                    max: 0.9,
                    divisions: 8,
                    label: '${(_c.dim * 100).round()}%',
                    onChanged: _c.setDim,
                  ),
                ],
                const SizedBox(height: 4),
                Text('The photo is saved on this device only.',
                    style: t.bodySmall),
              ],
            ),
          ),
        ),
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
                      Container(height: 10, width: 90, color: option.accent),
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
              title:
                  Text(isDefault ? '${option.name} (default)' : option.name),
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
