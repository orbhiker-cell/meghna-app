import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved connection settings for the meghna-marketing GitHub setup.
///
/// The app only holds ONE key: a GitHub fine-grained token limited to the
/// marketing repo. All the other API keys (Google, Meta, TikTok, delivery
/// apps) stay as secrets inside GitHub, where the automations use them.
class AppConfig extends ChangeNotifier {
  AppConfig._();
  static final AppConfig instance = AppConfig._();

  static const _kToken = 'gh_token';
  static const _kOwner = 'gh_owner';
  static const _kRepo = 'gh_repo';
  static const _kReports = 'reports_path';

  String token = '';
  String owner = 'orbhiker-cell';
  String repo = 'meghna-marketing';
  String reportsPath = 'reports';

  bool get isConnected => token.isNotEmpty;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    token = p.getString(_kToken) ?? '';
    owner = p.getString(_kOwner) ?? owner;
    repo = p.getString(_kRepo) ?? repo;
    reportsPath = p.getString(_kReports) ?? reportsPath;
    notifyListeners();
  }

  Future<void> save({
    required String token,
    required String owner,
    required String repo,
    required String reportsPath,
  }) async {
    this.token = token.trim();
    this.owner = owner.trim();
    this.repo = repo.trim();
    this.reportsPath = reportsPath.trim();
    final p = await SharedPreferences.getInstance();
    await p.setString(_kToken, this.token);
    await p.setString(_kOwner, this.owner);
    await p.setString(_kRepo, this.repo);
    await p.setString(_kReports, this.reportsPath);
    notifyListeners();
  }

  Future<void> disconnect() async {
    token = '';
    final p = await SharedPreferences.getInstance();
    await p.remove(_kToken);
    notifyListeners();
  }
}
