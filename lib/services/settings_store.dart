import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Small settings kept on the phone. Call load() once when the app starts.
class SettingsStore extends ChangeNotifier {
  SettingsStore._();
  static final SettingsStore instance = SettingsStore._();

  SharedPreferences? _prefs;

  String name = 'Alex Carter';
  String email = 'alex@pricesphere.com';
  String defaultMall = 'Walmart';

  Future<SharedPreferences> get _p async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<void> load() async {
    final p = await _p;
    name = p.getString('settings_name') ?? name;
    email = p.getString('settings_email') ?? email;
    defaultMall = p.getString('settings_mall') ?? defaultMall;
    notifyListeners();
  }

  Future<void> setName(String v) async {
    name = v;
    await (await _p).setString('settings_name', v);
    notifyListeners();
  }

  Future<void> setEmail(String v) async {
    email = v;
    await (await _p).setString('settings_email', v);
    notifyListeners();
  }

  Future<void> setDefaultMall(String v) async {
    defaultMall = v;
    await (await _p).setString('settings_mall', v);
    notifyListeners();
  }
}
