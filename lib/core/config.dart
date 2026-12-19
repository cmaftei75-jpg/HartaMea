import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Chei și setări. Cheia TomTom vine din build (secret GitHub) sau din Setări.
class AppConfig {
  static const String _buildKey = String.fromEnvironment('TOMTOM_KEY');

  static late SharedPreferences prefs;

  static Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
  }

  // Cheia proprie a aplicației, inclusă direct ca să nu trebuiască introdusă.
  static const String _bundled = 'WktPeThZcTBkRGFtbWRReGhHMzhsa0FtN1VjeWo1dlg=';

  static String get tomtomKey {
    if (_buildKey.trim().isNotEmpty) return _buildKey.trim();
    return String.fromCharCodes(base64.decode(_bundled).reversed);
  }

  static bool get keyIsCustom => (prefs.getString('tomtom_key') ?? '').trim().isNotEmpty;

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

  /// 'auto', 'night', 'day', 'sat'
  static String get mapStyle => prefs.getString('map_style2') ?? 'auto';
  static set mapStyle(String v) => prefs.setString('map_style2', v);

  /// Ziua: hartă albă. Noaptea: întunecată. Ore aproximative pentru Germania.
  static bool get isNightNow {
    const sunrise = [8.2, 7.6, 6.7, 6.6, 5.7, 5.3, 5.5, 6.2, 7.0, 7.8, 7.6, 8.2];
    const sunset = [16.8, 17.6, 18.4, 20.2, 21.0, 21.5, 21.4, 20.6, 19.5, 18.4, 16.8, 16.4];
    final n = DateTime.now();
    final h = n.hour + n.minute / 60;
    return h < sunrise[n.month - 1] || h > sunset[n.month - 1];
  }

  static String get effectiveStyle {
    final s = mapStyle;
    if (s == 'auto') return isNightNow ? 'night' : 'day';
    return s;
  }

  /// Codul echipei: doar cine îl știe vede colegii, cursele și chatul.
  static String get teamCode => (prefs.getString('team_code') ?? '').trim().toUpperCase();
  static set teamCode(String v) => prefs.setString('team_code', v.trim().toUpperCase());

  /// Cum apar eu și colegii pe hartă: 'dot', 'car', 'van', 'truck', 'carrier'.
  static String get vehicle => prefs.getString('vehicle') ?? 'car';
  static set vehicle(String v) => prefs.setString('vehicle', v);

  static String get voiceName => prefs.getString('voice_name') ?? '';
  static set voiceName(String v) => prefs.setString('voice_name', v);

  static bool get avoidTolls => prefs.getBool('avoid_tolls') ?? false;
  static set avoidTolls(bool v) => prefs.setBool('avoid_tolls', v);

  static bool get avoidFerries => prefs.getBool('avoid_ferries') ?? false;
  static set avoidFerries(bool v) => prefs.setBool('avoid_ferries', v);

  static bool get avoidMotorways => prefs.getBool('avoid_motorways') ?? false;
  static set avoidMotorways(bool v) => prefs.setBool('avoid_motorways', v);
}
