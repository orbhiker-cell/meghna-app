import 'dart:async';
import 'dart:ui' as ui;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// One language the app can show.
class AppLanguage {
  const AppLanguage(this.code, this.name, this.english);
  final String code; // e.g. 'ta'
  final String name; // in its own script, e.g. 'தமிழ்'
  final String english; // e.g. 'Tamil'
}

/// The most used world languages, plus the main languages of
/// India and the UK's biggest communities.
const appLanguages = <AppLanguage>[
  AppLanguage('en', 'English', 'English'),
  AppLanguage('hi', 'हिन्दी', 'Hindi'),
  AppLanguage('ta', 'தமிழ்', 'Tamil'),
  AppLanguage('te', 'తెలుగు', 'Telugu'),
  AppLanguage('ml', 'മലയാളം', 'Malayalam'),
  AppLanguage('bn', 'বাংলা', 'Bengali'),
  AppLanguage('ur', 'اردو', 'Urdu'),
  AppLanguage('pa', 'ਪੰਜਾਬੀ', 'Punjabi'),
  AppLanguage('gu', 'ગુજરાતી', 'Gujarati'),
  AppLanguage('es', 'Español', 'Spanish'),
  AppLanguage('fr', 'Français', 'French'),
  AppLanguage('pt', 'Português', 'Portuguese'),
  AppLanguage('ar', 'العربية', 'Arabic'),
  AppLanguage('zh', '中文', 'Chinese'),
  AppLanguage('ru', 'Русский', 'Russian'),
  AppLanguage('pl', 'Polski', 'Polish'),
];

/// Friendly country/city names for the world clock.
const zoneNames = {
  'Europe/London': 'UK · London',
  'Asia/Kolkata': 'India',
  'Asia/Colombo': 'Sri Lanka',
  'Asia/Dhaka': 'Bangladesh',
  'Asia/Karachi': 'Pakistan',
  'Asia/Dubai': 'UAE · Dubai',
  'Asia/Singapore': 'Singapore',
  'Asia/Kuala_Lumpur': 'Malaysia',
  'Asia/Shanghai': 'China',
  'Asia/Tokyo': 'Japan',
  'Australia/Sydney': 'Australia · Sydney',
  'Europe/Paris': 'France',
  'Europe/Berlin': 'Germany',
  'Europe/Madrid': 'Spain',
  'Europe/Warsaw': 'Poland',
  'Europe/Istanbul': 'Turkey',
  'Africa/Lagos': 'Nigeria',
  'Africa/Johannesburg': 'South Africa',
  'America/New_York': 'USA · New York',
  'America/Chicago': 'USA · Chicago',
  'America/Los_Angeles': 'USA · Los Angeles',
  'America/Toronto': 'Canada · Toronto',
  'America/Sao_Paulo': 'Brazil',
};

String zoneName(String z) => zoneNames[z] ?? z.split('/').last.replaceAll('_', ' ');

/// Short label for the top bar, e.g. "UK", "India".
String zoneShort(String z) => zoneName(z).split(' · ').first;

/// Time zones offered in the clock picker (Auto uses the device's own).
const appTimeZones = <String>[
  'Europe/London',
  'Asia/Kolkata',
  'Asia/Colombo',
  'Asia/Dhaka',
  'Asia/Karachi',
  'Asia/Dubai',
  'Asia/Singapore',
  'Asia/Kuala_Lumpur',
  'Asia/Shanghai',
  'Asia/Tokyo',
  'Australia/Sydney',
  'Europe/Paris',
  'Europe/Berlin',
  'Europe/Madrid',
  'Europe/Warsaw',
  'Europe/Istanbul',
  'Africa/Lagos',
  'Africa/Johannesburg',
  'America/New_York',
  'America/Chicago',
  'America/Los_Angeles',
  'America/Toronto',
  'America/Sao_Paulo',
];

/// Remembers the chosen language and clock on this device.
/// "Auto" follows the phone/laptop's own language and region.
class LanguageController extends ChangeNotifier {
  LanguageController._();
  static final instance = LanguageController._();

  String? _chosen; // null = auto
  String? _zone; // null = auto (device time)
  bool _use24h = false;
  List<String> _world = const ['Europe/London', 'Asia/Kolkata', 'Asia/Dubai'];

  /// Extra countries shown side by side (world clock). At least 3.
  List<String> get worldZones => _world;

  String? get chosenCode => _chosen;
  String? get zone => _zone;
  bool get use24h => _use24h;

  /// Language actually in use.
  String get code => _chosen ?? deviceCode;

  /// Device language if the app has it, otherwise English.
  String get deviceCode {
    final c = ui.PlatformDispatcher.instance.locale.languageCode;
    return appLanguages.any((l) => l.code == c) ? c : 'en';
  }

  Locale get locale => Locale(code);
  bool get isRtl => code == 'ar' || code == 'ur';

  Future<void> load() async {
    try {
      tzdata.initializeTimeZones();
    } catch (_) {}
    try {
      await initializeDateFormatting();
    } catch (_) {}
    final p = await SharedPreferences.getInstance();
    _chosen = p.getString('lang');
    _zone = p.getString('clockZone');
    // Default to 24-hour clock outside the UK/US style regions.
    final country = ui.PlatformDispatcher.instance.locale.countryCode ?? '';
    _use24h = p.getBool('clock24') ??
        !const {'GB', 'US', 'IN', 'AU', 'CA', 'PK', 'BD', 'LK', ''}
            .contains(country);
    final w = p.getStringList('worldZones');
    if (w != null && w.isNotEmpty) _world = w;
    _applyToLogin();
  }

  Future<void> setWorldZones(List<String> zones) async {
    _world = zones.take(6).toList();
    final p = await SharedPreferences.getInstance();
    await p.setStringList('worldZones', _world);
    notifyListeners();
  }

  /// Time now in any zone.
  DateTime nowIn(String zone) {
    try {
      return tz.TZDateTime.now(tz.getLocation(zone));
    } catch (_) {
      return DateTime.now();
    }
  }

  Future<void> setLanguage(String? code) async {
    _chosen = code;
    final p = await SharedPreferences.getInstance();
    code == null ? await p.remove('lang') : await p.setString('lang', code);
    _applyToLogin();
    notifyListeners();
  }

  Future<void> setZone(String? zone) async {
    _zone = zone;
    final p = await SharedPreferences.getInstance();
    zone == null
        ? await p.remove('clockZone')
        : await p.setString('clockZone', zone);
    notifyListeners();
  }

  Future<void> set24h(bool v) async {
    _use24h = v;
    final p = await SharedPreferences.getInstance();
    await p.setBool('clock24', v);
    notifyListeners();
  }

  /// Login emails and SMS codes in the same language.
  void _applyToLogin() {
    try {
      FirebaseAuth.instance.setLanguageCode(code);
    } catch (_) {}
  }

  /// Current time in the chosen region (or the device's own).
  DateTime now() {
    if (_zone != null) {
      try {
        return tz.TZDateTime.now(tz.getLocation(_zone!));
      } catch (_) {}
    }
    return DateTime.now();
  }

  /// Any stored time, shown in the chosen region.
  DateTime inZone(DateTime t) {
    if (_zone != null) {
      try {
        return tz.TZDateTime.from(t, tz.getLocation(_zone!));
      } catch (_) {}
    }
    return t.toLocal();
  }

  String zoneLabel() {
    if (_zone != null) {
      final city = _zone!.split('/').last.replaceAll('_', ' ');
      return '$city ${_offset(now().timeZoneOffset)}';
    }
    final n = DateTime.now();
    return '${n.timeZoneName} ${_offset(n.timeZoneOffset)}';
  }

  static String _offset(Duration d) {
    final sign = d.isNegative ? '-' : '+';
    final m = d.inMinutes.abs();
    final h = (m ~/ 60).toString();
    final mm = (m % 60).toString().padLeft(2, '0');
    return mm == '00' ? 'UTC$sign$h' : 'UTC$sign$h:$mm';
  }

  String _loc() =>
      DateFormat.localeExists(code) ? code : 'en'; // intl fallback

  String formatTime(DateTime t) =>
      (_use24h ? DateFormat.Hm(_loc()) : DateFormat.jm(_loc())).format(t);

  String formatDate(DateTime t) => DateFormat.yMMMEd(_loc()).format(t);

  /// Date and time together, in the chosen region and language.
  String formatDateTime(DateTime t) {
    final z = inZone(t);
    return '${DateFormat.yMMMd(_loc()).format(z)} ${formatTime(z)}';
  }
}

/// Translate a menu title or short label. Falls back to English.
String tr(String english) {
  final code = LanguageController.instance.code;
  if (code == 'en') return english;
  return _t[english]?[code] ?? english;
}

/// Small live clock for the top bar: time in the chosen region.
class RegionClock extends StatefulWidget {
  const RegionClock({super.key});

  @override
  State<RegionClock> createState() => _RegionClockState();
}

class _RegionClockState extends State<RegionClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lc = LanguageController.instance;
    final n = lc.now();
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final style = Theme.of(context).textTheme.titleSmall;
    final small = Theme.of(context).textTheme.labelSmall;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => const SafeArea(child: WorldClockList(padding: 16)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.schedule, size: 18),
          const SizedBox(width: 4),
          Text(lc.formatTime(n), style: style),
          if (wide)
            for (final z in lc.worldZones) ...[
              const SizedBox(width: 12),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(zoneShort(z), style: small),
                  Text(lc.formatTime(lc.nowIn(z)), style: style),
                ],
              ),
            ],
        ]),
      ),
    );
  }
}

/// Clocks for every chosen country, with the zone and UTC offset.
class WorldClockList extends StatelessWidget {
  const WorldClockList({super.key, this.padding = 0});
  final double padding;

  @override
  Widget build(BuildContext context) {
    final lc = LanguageController.instance;
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: lc,
      builder: (context, _) => ListView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.all(padding),
        children: [
          Text(tr('Clock'), style: t.titleMedium),
          for (final z in lc.worldZones)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.public),
              title: Text(zoneName(z)),
              subtitle: Text('$z · ${LanguageController._offset(lc.nowIn(z).timeZoneOffset)}'
                  ' · ${lc.formatDate(lc.nowIn(z))}'),
              trailing: Text(lc.formatTime(lc.nowIn(z)), style: t.titleLarge),
            ),
        ],
      ),
    );
  }
}

/// Screen to choose the language and the clock.
class LanguageClockScreen extends StatelessWidget {
  const LanguageClockScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lc = LanguageController.instance;
    return ListenableBuilder(
      listenable: lc,
      builder: (context, _) {
        final dev = appLanguages.firstWhere((l) => l.code == lc.deviceCode);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  Text(lc.formatTime(lc.now()),
                      style: Theme.of(context).textTheme.displaySmall),
                  const SizedBox(height: 4),
                  Text('${lc.formatDate(lc.now())}\n${lc.zoneLabel()}',
                      textAlign: TextAlign.center),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Text(tr('Clock'), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              value: lc.zone,
              isExpanded: true,
              decoration: InputDecoration(
                  labelText: tr('Time zone'),
                  border: const OutlineInputBorder()),
              items: [
                DropdownMenuItem(
                    value: null, child: Text(tr('Auto (this device)'))),
                for (final z in appTimeZones)
                  DropdownMenuItem(
                      value: z,
                      child: Text(z.split('/').last.replaceAll('_', ' '))),
              ],
              onChanged: lc.setZone,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('24-hour clock')),
              value: lc.use24h,
              onChanged: lc.set24h,
            ),
            const Divider(height: 32),
            Text('World clock (at least 3 countries)',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text('Shown in the top bar on big screens. Tap the clock '
                'on a phone to see them all.'),
            const WorldClockList(),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final z in appTimeZones)
                FilterChip(
                  label: Text(zoneName(z)),
                  selected: lc.worldZones.contains(z),
                  onSelected: (on) {
                    final list = [...lc.worldZones];
                    if (on) {
                      if (list.length >= 6) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Up to 6 countries.')));
                        return;
                      }
                      list.add(z);
                    } else {
                      if (list.length <= 3) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text('Keep at least 3 countries.')));
                        return;
                      }
                      list.remove(z);
                    }
                    lc.setWorldZones(list);
                  },
                ),
            ]),
            const Divider(height: 32),
            Text(tr('Language'),
                style: Theme.of(context).textTheme.titleMedium),
            RadioListTile<String?>(
              value: null,
              groupValue: lc.chosenCode,
              onChanged: lc.setLanguage,
              title: Text(tr('Auto (this device)')),
              subtitle: Text('${dev.name} · ${dev.english}'),
            ),
            for (final l in appLanguages)
              RadioListTile<String?>(
                value: l.code,
                groupValue: lc.chosenCode,
                onChanged: lc.setLanguage,
                title: Text(l.name),
                subtitle: l.name == l.english ? null : Text(l.english),
              ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Translations of menu titles and short labels.
// Order: hi ta te ml bn ur pa gu es fr pt ar zh ru pl
const _codes = [
  'hi', 'ta', 'te', 'ml', 'bn', 'ur', 'pa', 'gu',
  'es', 'fr', 'pt', 'ar', 'zh', 'ru', 'pl'
];

Map<String, String> _row(List<String> v) =>
    {for (var i = 0; i < _codes.length; i++) _codes[i]: v[i]};

final Map<String, Map<String, String>> _t = {
  'Dashboard': _row(['डैशबोर्ड', 'டாஷ்போர்டு', 'డాష్‌బోర్డ్', 'ഡാഷ്‌ബോർഡ്', 'ড্যাশবোর্ড', 'ڈیش بورڈ', 'ਡੈਸ਼ਬੋਰਡ', 'ડેશબોર્ડ', 'Panel', 'Tableau de bord', 'Painel', 'لوحة التحكم', '仪表板', 'Панель', 'Pulpit']),
  'Approvals': _row(['मंज़ूरियाँ', 'ஒப்புதல்கள்', 'ఆమోదాలు', 'അംഗീകാരങ്ങൾ', 'অনুমোদন', 'منظوریاں', 'ਮਨਜ਼ੂਰੀਆਂ', 'મંજૂરીઓ', 'Aprobaciones', 'Validations', 'Aprovações', 'الموافقات', '审批', 'Одобрения', 'Zatwierdzenia']),
  'Automations': _row(['ऑटोमेशन', 'தானியக்கங்கள்', 'ఆటోమేషన్లు', 'ഓട്ടോമേഷനുകൾ', 'অটোমেশন', 'آٹومیشن', 'ਆਟੋਮੇਸ਼ਨ', 'ઓટોમેશન', 'Automatizaciones', 'Automatisations', 'Automações', 'الأتمتة', '自动化', 'Автоматизация', 'Automatyzacje']),
  'Reports': _row(['रिपोर्ट', 'அறிக்கைகள்', 'నివేదికలు', 'റിപ്പോർട്ടുകൾ', 'রিপোর্ট', 'رپورٹس', 'ਰਿਪੋਰਟਾਂ', 'રિપોર્ટ્સ', 'Informes', 'Rapports', 'Relatórios', 'التقارير', '报告', 'Отчёты', 'Raporty']),
  'Health Check': _row(['हेल्थ चेक', 'நிலை சோதனை', 'ఆరోగ్య తనిఖీ', 'ഹെൽത്ത് ചെക്ക്', 'স্বাস্থ্য পরীক্ষা', 'ہیلتھ چیک', 'ਹੈਲਥ ਚੈੱਕ', 'હેલ્થ ચેક', 'Revisión', 'Bilan de santé', 'Verificação', 'فحص الحالة', '健康检查', 'Проверка', 'Kontrola']),
  'Google Profile': _row(['गूगल प्रोफ़ाइल', 'கூகுள் சுயவிவரம்', 'గూగుల్ ప్రొఫైల్', 'ഗൂഗിൾ പ്രൊഫൈൽ', 'গুগল প্রোফাইল', 'گوگل پروفائل', 'ਗੂਗਲ ਪ੍ਰੋਫਾਈਲ', 'ગૂગલ પ્રોફાઇલ', 'Perfil de Google', 'Profil Google', 'Perfil do Google', 'ملف Google', 'Google 商家资料', 'Профиль Google', 'Profil Google']),
  'Reviews': _row(['समीक्षाएँ', 'மதிப்புரைகள்', 'సమీక్షలు', 'അവലോകനങ്ങൾ', 'রিভিউ', 'جائزے', 'ਸਮੀਖਿਆਵਾਂ', 'સમીક્ષાઓ', 'Reseñas', 'Avis', 'Avaliações', 'التقييمات', '评价', 'Отзывы', 'Opinie']),
  'Maps Tracker': _row(['मैप्स ट्रैकर', 'மேப்ஸ் கண்காணிப்பு', 'మ్యాప్స్ ట్రాకర్', 'മാപ്‌സ് ട്രാക്കർ', 'ম্যাপস ট্র্যাকার', 'میپس ٹریکر', 'ਮੈਪਸ ਟ੍ਰੈਕਰ', 'મેપ્સ ટ્રેકર', 'Seguimiento en Maps', 'Suivi Maps', 'Rastreio no Maps', 'متتبع الخرائط', '地图排名', 'Позиции в Картах', 'Pozycje w Mapach']),
  'Social Autopilot': _row(['सोशल ऑटोपायलट', 'சமூக ஊடக தானியங்கி', 'సోషల్ ఆటోపైలట్', 'സോഷ്യൽ ഓട്ടോപൈലറ്റ്', 'সোশ্যাল অটোপাইলট', 'سوشل آٹو پائلٹ', 'ਸੋਸ਼ਲ ਆਟੋਪਾਇਲਟ', 'સોશિયલ ઓટોપાયલટ', 'Redes en automático', 'Réseaux automatiques', 'Redes no automático', 'النشر التلقائي', '社媒自动发布', 'Автопостинг', 'Autopilot social']),
  'Delivery Booster': _row(['डिलीवरी बूस्टर', 'டெலிவரி மேம்பாடு', 'డెలివరీ బూస్టర్', 'ഡെലിവറി ബൂസ്റ്റർ', 'ডেলিভারি বুস্টার', 'ڈیلیوری بوسٹر', 'ਡਿਲਿਵਰੀ ਬੂਸਟਰ', 'ડિલિવરી બૂસ્ટર', 'Impulso de entregas', 'Boost livraison', 'Impulso de entregas', 'تعزيز التوصيل', '外卖提升', 'Доставка+', 'Dostawy+']),
  'WhatsApp Orders': _row(['व्हाट्सऐप ऑर्डर', 'வாட்ஸ்அப் ஆர்டர்கள்', 'వాట్సాప్ ఆర్డర్లు', 'വാട്‌സ്ആപ്പ് ഓർഡറുകൾ', 'হোয়াটসঅ্যাপ অর্ডার', 'واٹس ایپ آرڈرز', 'ਵਟਸਐਪ ਆਰਡਰ', 'વોટ્સએપ ઓર્ડર', 'Pedidos WhatsApp', 'Commandes WhatsApp', 'Pedidos WhatsApp', 'طلبات واتساب', 'WhatsApp 订单', 'Заказы WhatsApp', 'Zamówienia WhatsApp']),
  'Weekly Report': _row(['साप्ताहिक रिपोर्ट', 'வாராந்திர அறிக்கை', 'వారపు నివేదిక', 'പ്രതിവാര റിപ്പോർട്ട്', 'সাপ্তাহিক রিপোর্ট', 'ہفتہ وار رپورٹ', 'ਹਫ਼ਤਾਵਾਰੀ ਰਿਪੋਰਟ', 'સાપ્તાહિક રિપોર્ટ', 'Informe semanal', 'Rapport hebdo', 'Relatório semanal', 'التقرير الأسبوعي', '周报', 'Недельный отчёт', 'Raport tygodniowy']),
  'Sales Coach': _row(['सेल्स कोच', 'விற்பனை பயிற்சி', 'సేల్స్ కోచ్', 'സെയിൽസ് കോച്ച്', 'সেলস কোচ', 'سیلز کوچ', 'ਸੇਲਜ਼ ਕੋਚ', 'સેલ્સ કોચ', 'Coach de ventas', 'Coach ventes', 'Coach de vendas', 'مدرب المبيعات', '销售教练', 'Тренер продаж', 'Trener sprzedaży']),
  'My Profile': _row(['मेरी प्रोफ़ाइल', 'என் சுயவிவரம்', 'నా ప్రొఫైల్', 'എന്റെ പ്രൊഫൈൽ', 'আমার প্রোফাইল', 'میری پروفائل', 'ਮੇਰੀ ਪ੍ਰੋਫਾਈਲ', 'મારી પ્રોફાઇલ', 'Mi perfil', 'Mon profil', 'Meu perfil', 'ملفي', '我的资料', 'Мой профиль', 'Mój profil']),
  'Settings': _row(['सेटिंग्स', 'அமைப்புகள்', 'సెట్టింగ్‌లు', 'ക്രമീകരണങ്ങൾ', 'সেটিংস', 'ترتیبات', 'ਸੈਟਿੰਗਾਂ', 'સેટિંગ્સ', 'Ajustes', 'Paramètres', 'Configurações', 'الإعدادات', '设置', 'Настройки', 'Ustawienia']),
  'My Services': _row(['मेरी सेवाएँ', 'என் சேவைகள்', 'నా సేవలు', 'എന്റെ സേവനങ്ങൾ', 'আমার সেবা', 'میری خدمات', 'ਮੇਰੀਆਂ ਸੇਵਾਵਾਂ', 'મારી સેવાઓ', 'Mis servicios', 'Mes services', 'Meus serviços', 'خدماتي', '我的服务', 'Мои услуги', 'Moje usługi']),
  'Theme': _row(['थीम', 'தீம்', 'థీమ్', 'തീം', 'থিম', 'تھیم', 'ਥੀਮ', 'થીમ', 'Tema', 'Thème', 'Tema', 'المظهر', '主题', 'Тема', 'Motyw']),
  'Connect Accounts': _row(['खाते जोड़ें', 'கணக்குகளை இணை', 'ఖాతాలను కనెక్ట్ చేయండి', 'അക്കൗണ്ടുകൾ ബന്ധിപ്പിക്കുക', 'অ্যাকাউন্ট যুক্ত করুন', 'اکاؤنٹس جوڑیں', 'ਖਾਤੇ ਜੋੜੋ', 'એકાઉન્ટ જોડો', 'Conectar cuentas', 'Connecter les comptes', 'Conectar contas', 'ربط الحسابات', '连接账户', 'Подключить аккаунты', 'Połącz konta']),
  'Local SEO': _row(['लोकल SEO', 'உள்ளூர் SEO', 'లోకల్ SEO', 'ലോക്കൽ SEO', 'লোকাল SEO', 'لوکل SEO', 'ਲੋਕਲ SEO', 'લોકલ SEO', 'SEO local', 'SEO local', 'SEO local', 'SEO المحلي', '本地 SEO', 'Локальное SEO', 'Lokalne SEO']),
  'App Lock': _row(['ऐप लॉक', 'ஆப் பூட்டு', 'యాప్ లాక్', 'ആപ്പ് ലോക്ക്', 'অ্যাপ লক', 'ایپ لاک', 'ਐਪ ਲਾਕ', 'એપ લૉક', 'Bloqueo de app', 'Verrouillage', 'Bloqueio do app', 'قفل التطبيق', '应用锁', 'Блокировка', 'Blokada aplikacji']),
  'My Tasks': _row(['मेरे काम', 'என் பணிகள்', 'నా పనులు', 'എന്റെ ജോലികൾ', 'আমার কাজ', 'میرے کام', 'ਮੇਰੇ ਕੰਮ', 'મારાં કામ', 'Mis tareas', 'Mes tâches', 'Minhas tarefas', 'مهامي', '我的任务', 'Мои задачи', 'Moje zadania']),
  'Team': _row(['टीम', 'குழு', 'బృందం', 'ടീം', 'দল', 'ٹیم', 'ਟੀਮ', 'ટીમ', 'Equipo', 'Équipe', 'Equipe', 'الفريق', '团队', 'Команда', 'Zespół']),
  'Customers': _row(['ग्राहक', 'வாடிக்கையாளர்கள்', 'కస్టమర్లు', 'ഉപഭോക്താക്കൾ', 'গ্রাহক', 'گاہک', 'ਗਾਹਕ', 'ગ્રાહકો', 'Clientes', 'Clients', 'Clientes', 'العملاء', '客户', 'Клиенты', 'Klienci']),
  'Language & Clock': _row(['भाषा और घड़ी', 'மொழி & கடிகாரம்', 'భాష & గడియారం', 'ഭാഷയും ക്ലോക്കും', 'ভাষা ও ঘড়ি', 'زبان اور گھڑی', 'ਭਾਸ਼ਾ ਅਤੇ ਘੜੀ', 'ભાષા અને ઘડિયાળ', 'Idioma y hora', 'Langue et heure', 'Idioma e hora', 'اللغة والساعة', '语言和时间', 'Язык и время', 'Język i czas']),
  'Messages': _row(['संदेश', 'செய்திகள்', 'సందేశాలు', 'സന്ദേശങ്ങൾ', 'বার্তা', 'پیغامات', 'ਸੁਨੇਹੇ', 'સંદેશા', 'Mensajes', 'Messages', 'Mensagens', 'الرسائل', '消息', 'Сообщения', 'Wiadomości']),
  'Content Calendar': _row(['कंटेंट कैलेंडर', 'உள்ளடக்க நாட்காட்டி', 'కంటెంట్ క్యాలెండర్', 'കണ്ടന്റ് കലണ്ടർ', 'কনটেন্ট ক্যালেন্ডার', 'مواد کیلنڈر', 'ਸਮੱਗਰੀ ਕੈਲੰਡਰ', 'કન્ટેન્ટ કેલેન્ડર', 'Calendario de contenido', 'Calendrier de contenu', 'Calendário de conteúdo', 'تقويم المحتوى', '内容日历', 'Контент-план', 'Kalendarz treści']),
  'Monthly Report': _row(['मासिक रिपोर्ट', 'மாதாந்திர அறிக்கை', 'నెలవారీ నివేదిక', 'പ്രതിമാസ റിപ്പോർട്ട്', 'মাসিক রিপোর্ট', 'ماہانہ رپورٹ', 'ਮਹੀਨਾਵਾਰ ਰਿਪੋਰਟ', 'માસિક રિપોર્ટ', 'Informe mensual', 'Rapport mensuel', 'Relatório mensal', 'التقرير الشهري', '月度报告', 'Отчёт за месяц', 'Raport miesięczny']),
  'Review QR Card': _row(['रिव्यू QR कार्ड', 'மதிப்புரை QR அட்டை', 'రివ్యూ QR కార్డ్', 'റിവ്യൂ QR കാർഡ്', 'রিভিউ QR কার্ড', 'ریویو QR کارڈ', 'ਰਿਵਿਊ QR ਕਾਰਡ', 'રિવ્યૂ QR કાર્ડ', 'Tarjeta QR de reseñas', 'Carte QR avis', 'Cartão QR de avaliações', 'بطاقة QR للتقييم', '评价二维码卡', 'QR-карта отзывов', 'Karta QR opinii']),
  'Leads': _row(['लीड्स', 'வாய்ப்புகள்', 'లీడ్స్', 'ലീഡുകൾ', 'লিড', 'لیڈز', 'ਲੀਡਾਂ', 'લીડ્સ', 'Contactos', 'Prospects', 'Contatos', 'العملاء المحتملون', '潜在客户', 'Лиды', 'Leady']),
  'Language': _row(['भाषा', 'மொழி', 'భాష', 'ഭാഷ', 'ভাষা', 'زبان', 'ਭਾਸ਼ਾ', 'ભાષા', 'Idioma', 'Langue', 'Idioma', 'اللغة', '语言', 'Язык', 'Język']),
  'Clock': _row(['घड़ी', 'கடிகாரம்', 'గడియారం', 'ക്ലോക്ക്', 'ঘড়ি', 'گھڑی', 'ਘੜੀ', 'ઘડિયાળ', 'Reloj', 'Horloge', 'Relógio', 'الساعة', '时钟', 'Часы', 'Zegar']),
  'Time zone': _row(['समय क्षेत्र', 'நேர மண்டலம்', 'టైమ్ జోన్', 'സമയ മേഖല', 'সময় অঞ্চল', 'ٹائم زون', 'ਸਮਾਂ ਖੇਤਰ', 'સમય ઝોન', 'Zona horaria', 'Fuseau horaire', 'Fuso horário', 'المنطقة الزمنية', '时区', 'Часовой пояс', 'Strefa czasowa']),
  'Auto (this device)': _row(['ऑटो (यह डिवाइस)', 'தானாக (இந்த சாதனம்)', 'ఆటో (ఈ పరికరం)', 'ഓട്ടോ (ഈ ഉപകരണം)', 'অটো (এই ডিভাইস)', 'آٹو (یہ ڈیوائس)', 'ਆਟੋ (ਇਹ ਡਿਵਾਈਸ)', 'ઓટો (આ ઉપકરણ)', 'Automático (este dispositivo)', 'Auto (cet appareil)', 'Automático (este aparelho)', 'تلقائي (هذا الجهاز)', '自动（本设备）', 'Авто (это устройство)', 'Auto (to urządzenie)']),
  '24-hour clock': _row(['24 घंटे की घड़ी', '24 மணி நேர கடிகாரம்', '24 గంటల గడియారం', '24 മണിക്കൂർ ക്ലോക്ക്', '২৪ ঘণ্টার ঘড়ি', '24 گھنٹے کی گھڑی', '24 ਘੰਟੇ ਦੀ ਘੜੀ', '24 કલાકની ઘડિયાળ', 'Reloj de 24 horas', 'Format 24 h', 'Relógio de 24 horas', 'نظام 24 ساعة', '24 小时制', '24-часовой формат', 'Zegar 24-godzinny']),
};
