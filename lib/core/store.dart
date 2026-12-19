import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../services/cloud.dart';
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
    alerts.removeWhere((x) => x.id == a.id);
    alerts.add(a);
    _save('alerts', alerts);
    Cloud.i.put('alerts', a.id, a.toJson());
  }

  void removeAlert(String id) {
    alerts.removeWhere((a) => a.id == id);
    _save('alerts', alerts);
    Cloud.i.remove('alerts', id);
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
    Cloud.i.put('places', p.id, p.toJson());
  }

  void removePlace(String id) {
    places.removeWhere((p) => p.id == id);
    _save('places', places);
    Cloud.i.remove('places', id);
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
    Cloud.i.put('rides', r.id, r.toJson());
  }

  void removeRide(String id) {
    rides.removeWhere((r) => r.id == id);
    _save('rides', rides);
    Cloud.i.remove('rides', id);
  }

  // Date venite de la echipă (Firebase) — înlocuiesc lista locală.
  void setRemoteRides(List<Ride> list) {
    rides
      ..clear()
      ..addAll(list.where((r) => r.when.isAfter(DateTime.now().subtract(const Duration(hours: 18)))));
    rides.sort((a, b) => a.when.compareTo(b.when));
    _save('rides', rides);
  }

  void setRemoteAlerts(List<RoadAlert> list) {
    alerts
      ..clear()
      ..addAll(list);
    _save('alerts', alerts);
  }

  void setRemotePlaces(List<SavedPlace> list) {
    places
      ..clear()
      ..addAll(list);
    _save('places', places);
  }

  // Recente
  void addRecent(Spot s) {
    recents.removeWhere((r) => r.name == s.name && r.address == s.address);
    recents.insert(0, s);
    if (recents.length > 12) recents.removeLast();
    _save('recents', recents);
  }
}
