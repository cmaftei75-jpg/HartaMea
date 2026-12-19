import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/config.dart';

/// Poziția mea, live. Pe Android rulează ca serviciu în prim-plan,
/// cu o mică notificare permanentă, ca să meargă și cu aplicația închisă.
class LocationHub extends ChangeNotifier {
  LocationHub._();
  static final LocationHub i = LocationHub._();

  LatLng? here;
  double heading = -1;
  double speedKmh = 0;
  double accuracy = 0;
  bool granted = false;
  StreamSubscription<Position>? _sub;

  Future<bool> askPermissions({bool background = true}) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      await Geolocator.openLocationSettings();
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    granted = p == LocationPermission.always || p == LocationPermission.whileInUse;
    if (granted) {
      await Permission.notification.request();
      if (background && p != LocationPermission.always) {
        // Android cere separat "Permite tot timpul".
        await Permission.locationAlways.request();
      }
    }
    notifyListeners();
    return granted;
  }

  Future<void> start() async {
    if (!granted) {
      final p = await Geolocator.checkPermission();
      granted = p == LocationPermission.always || p == LocationPermission.whileInUse;
      if (!granted) return;
    }
    await _sub?.cancel();
    final LocationSettings settings;
    if (defaultTargetPlatform == TargetPlatform.android) {
      settings = AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 3,
        intervalDuration: const Duration(seconds: 1),
        foregroundNotificationConfig: AppConfig.backgroundOn
            ? const ForegroundNotificationConfig(
                notificationTitle: 'HartaMea e activă',
                notificationText: 'Colegii te văd pe hartă. Atinge pentru a deschide.',
                enableWakeLock: true,
                setOngoing: true,
              )
            : null,
      );
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      settings = AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 3,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: AppConfig.backgroundOn,
      );
    } else {
      settings = const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 3);
    }
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) _apply(last);
    } catch (_) {}
    _sub = Geolocator.getPositionStream(locationSettings: settings).listen(_apply, onError: (_) {});
  }

  void _apply(Position p) {
    here = LatLng(p.latitude, p.longitude);
    if (p.heading >= 0 && p.speed > 1.2) heading = p.heading;
    speedKmh = p.speed < 0 ? 0 : p.speed * 3.6;
    accuracy = p.accuracy;
    notifyListeners();
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }
}
