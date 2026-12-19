import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'config.dart';
import 'models.dart';

/// Datele aplicației. Acum se țin pe telefon; în pasul următor se
/// sincronizează cu colegii prin Firebase, fără să se schimbe ecranele.
class Store extends ChangeNotifier {
  Store._();
  static final Store i = Store._();

  final List<RoadAlert> alerts = [];
  final List<SavedPlace> places = [];
  final List<Ride> rides = [];
  final List<Spot> recents = [];

  void load() {
    alerts
      ..clear()
      ..addAll(_list('alerts').map(RoadAlert.fromJson).where((a) => !a.expired));
    places
      ..clear()
      ..addAll(_list('places').map(SavedPlace.fromJson));
    rides
      ..clear()
      ..addAll(_list('rides').map(Ride.fromJson));
    rides.sort((a, b) => a.when.compareTo(b.when));
    recents
      ..clear()
      ..addAll(_list('recents').map(Spot.fromJson));
    notifyListeners();
  }

  Iterable<Map<String, dynamic>> _list(String key) {
    final raw = AppConfig.prefs.getString(key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map));
    } catch (_) {
      return const [];
    }
  }

  void _save(String key, List<dynamic> items) {
    AppConfig.prefs.setString(key, jsonEncode(items.map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  // Alerte
  void addAlert(RoadAlert a) {
    alerts.add(a);
    _save('alerts', alerts);
  }

  void removeAlert(String id) {
    alerts.removeWhere((a) => a.id == id);
    _save('alerts', alerts);
  }

  void pruneAlerts() {
    final before = alerts.length;
    alerts.removeWhere((a) => a.expired);
    if (alerts.length != before) _save('alerts', alerts);
  }

  // Locuri
  void upsertPlace(SavedPlace p) {
    final idx = places.indexWhere((x) => x.id == p.id);
    if (idx >= 0) {
      places[idx] = p;
    } else {
      places.add(p);
    }
    _save('places', places);
  }

  void removePlace(String id) {
    places.removeWhere((p) => p.id == id);
    _save('places', places);
  }

  // Curse
  void upsertRide(Ride r) {
    final idx = rides.indexWhere((x) => x.id == r.id);
    if (idx >= 0) {
      rides[idx] = r;
    } else {
      rides.add(r);
    }
    rides.sort((a, b) => a.when.compareTo(b.when));
    _save('rides', rides);
  }

  void removeRide(String id) {
    rides.removeWhere((r) => r.id == id);
    _save('rides', rides);
  }

  // Recente
  void addRecent(Spot s) {
    recents.removeWhere((r) => r.name == s.name && r.address == s.address);
    recents.insert(0, s);
    if (recents.length > 12) recents.removeLast();
    _save('recents', recents);
  }
}
