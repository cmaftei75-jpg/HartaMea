import 'package:shared_preferences/shared_preferences.dart';

/// Chei și setări. Cheia TomTom vine din build (secret GitHub) sau din Setări.
class AppConfig {
  static const String _buildKey = String.fromEnvironment('TOMTOM_KEY');

  static late SharedPreferences prefs;

  static Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
  }

  static String get tomtomKey {
    final saved = prefs.getString('tomtom_key') ?? '';
    if (saved.trim().isNotEmpty) return saved.trim();
    return _buildKey.trim();
  }

  static set tomtomKey(String v) => prefs.setString('tomtom_key', v.trim());

  static bool get hasTomTom => tomtomKey.isNotEmpty;

  static String get driverName => prefs.getString('driver_name') ?? '';
  static set driverName(String v) => prefs.setString('driver_name', v.trim());

  static bool get onboarded => prefs.getBool('onboarded') ?? false;
  static set onboarded(bool v) => prefs.setBool('onboarded', v);

  static bool get voiceOn => prefs.getBool('voice_on') ?? true;
  static set voiceOn(bool v) => prefs.setBool('voice_on', v);

  static bool get backgroundOn => prefs.getBool('background_on') ?? true;
  static set backgroundOn(bool v) => prefs.setBool('background_on', v);

  static bool get trafficOn => prefs.getBool('traffic_on') ?? true;
  static set trafficOn(bool v) => prefs.setBool('traffic_on', v);

  static bool get incidentsOn => prefs.getBool('incidents_on') ?? true;
  static set incidentsOn(bool v) => prefs.setBool('incidents_on', v);

  /// 'night', 'day', 'sat'
  static String get mapStyle => prefs.getString('map_style') ?? 'night';
  static set mapStyle(String v) => prefs.setString('map_style', v);

  static bool get avoidTolls => prefs.getBool('avoid_tolls') ?? false;
  static set avoidTolls(bool v) => prefs.setBool('avoid_tolls', v);

  static bool get avoidFerries => prefs.getBool('avoid_ferries') ?? false;
  static set avoidFerries(bool v) => prefs.setBool('avoid_ferries', v);

  static bool get avoidMotorways => prefs.getBool('avoid_motorways') ?? false;
  static set avoidMotorways(bool v) => prefs.setBool('avoid_motorways', v);
}
