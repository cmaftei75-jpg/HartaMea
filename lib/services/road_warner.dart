import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../core/config.dart';
import '../core/models.dart';
import '../core/store.dart';
import 'geo_api.dart';
import 'location.dart';
import 'navigator.dart';

/// Un pericol în față: alertă de la colegi sau incident TomTom.
class Hazard {
  final String id;
  final String label;
  final LatLng point;
  final AlertKind kind;
  final RoadAlert? alert;
  final Incident? incident;
  double distance;
  Hazard({required this.id, required this.label, required this.point, required this.kind, this.alert, this.incident, this.distance = 0});
}

/// Avertizor în stil Blitzer/Waze: urmărește ce e în fața ta și te anunță
/// cu voce și vibrație pe măsură ce te apropii, cu metrii rămași.
class RoadWarner extends ChangeNotifier {
  RoadWarner._();
  static final RoadWarner i = RoadWarner._();

  Hazard? current;
  Hazard? askAbout; // "Mai e acolo?" după ce ai trecut de o alertă
  final Map<String, int> _stage = {}; // 0 nimic, 1 departe, 2 aproape, 3 trecut
  List<Incident> _incidents = [];
  LatLng? _lastFetch;
  DateTime _lastFetchAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _askTimer;
  int _lastBucket = -2;

  void start() {
    LocationHub.i.addListener(_tick);
  }

  void _tick() {
    final here = LocationHub.i.here;
    if (here == null) return;
    _maybeFetch(here);
    final speed = LocationHub.i.speedKmh;
    final heading = LocationHub.i.heading;

    final hazards = <Hazard>[
      for (final a in Store.i.alerts)
        if (!a.expired) Hazard(id: 'a-${a.id}', label: a.kind.label, point: a.point, kind: a.kind, alert: a),
      for (final inc in _incidents)
        Hazard(
          id: 'i-${inc.point.latitude.toStringAsFixed(4)}-${inc.point.longitude.toStringAsFixed(4)}-${inc.category}',
          label: inc.title.split(' · ').first,
          point: inc.point,
          kind: _kindOf(inc.category),
          incident: inc,
        ),
    ];

    final far = speed > 90 ? 1200.0 : (speed > 50 ? 700.0 : 400.0);
    final near = speed > 90 ? 450.0 : (speed > 50 ? 250.0 : 150.0);

    Hazard? best;
    for (final h in hazards) {
      h.distance = meters(here, h.point);
      if (h.distance > far + 300) {
        if ((_stage[h.id] ?? 0) >= 3) _stage.remove(h.id); // reset când te depărtezi mult
        continue;
      }
      if (!_isAhead(here, heading, h)) {
        // Tocmai am trecut pe lângă ea?
        final st = _stage[h.id] ?? 0;
        if (st >= 1 && st < 3 && h.distance < 250) {
          _stage[h.id] = 3;
          if (h.alert != null) _ask(h);
        }
        continue;
      }
      if (best == null || h.distance < best.distance) best = h;
    }

    if (best != null && speed > 12) {
      final st = _stage[best.id] ?? 0;
      if (best.distance <= near && st < 2) {
        _stage[best.id] = 2;
        _announce(best, urgent: true);
      } else if (best.distance <= far && st < 1) {
        _stage[best.id] = 1;
        _announce(best, urgent: false);
      }
    }
    final show = (best != null && (_stage[best.id] ?? 0) >= 1) ? best : null;
    final bucket = show == null ? -1 : (show.distance / 10).round();
    if (show?.id != current?.id || bucket != _lastBucket) {
      _lastBucket = bucket;
      current = show;
      notifyListeners();
    }
  }

  bool _isAhead(LatLng here, double heading, Hazard h) {
    final nav = TurnByTurn.i;
    final r = nav.route;
    if (nav.active && r != null) {
      // Pe traseu, în fața mea: un punct al traseului de după poziția mea e lângă pericol.
      final step = r.points.length > 600 ? 3 : 1;
      for (var k = 0; k < r.points.length; k += step) {
        if (meters(r.points[k], h.point) < 60) {
          final b = const Distance().bearing(here, h.point);
          return heading < 0 || _angleDiff(b, heading) < 100;
        }
      }
      return false;
    }
    if (heading < 0) return h.distance < 300;
    final b = const Distance().bearing(here, h.point);
    final tolerance = h.distance < 200 ? 50.0 : 28.0;
    return _angleDiff(b, heading) < tolerance;
  }

  double _angleDiff(double a, double b) {
    var d = (a - b).abs() % 360;
    if (d > 180) d = 360 - d;
    return d;
  }

  Future<void> _announce(Hazard h, {required bool urgent}) async {
    if (urgent) {
      HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(milliseconds: 160));
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.mediumImpact();
    }
    final dist = _spoken(h.distance);
    final what = h.label.toLowerCase();
    await TurnByTurn.i.say(urgent ? 'Atenție! $what, $dist.' : '$what în față, peste $dist.');
  }

  String _spoken(double m) {
    if (m >= 1000) return '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} kilometri';
    return '${((m / 50).round() * 50).clamp(50, 950)} de metri';
  }

  void _ask(Hazard h) {
    askAbout = h;
    notifyListeners();
    _askTimer?.cancel();
    _askTimer = Timer(const Duration(seconds: 10), () {
      askAbout = null;
      notifyListeners();
    });
  }

  void answer(bool stillThere) {
    final h = askAbout;
    askAbout = null;
    _askTimer?.cancel();
    if (h?.alert != null) {
      if (stillThere) {
        // Confirmat: reînnoim ora, ca să mai stea pe hartă.
        final a = h!.alert!;
        Store.i.removeAlert(a.id);
        Store.i.addAlert(RoadAlert(id: a.id, kind: a.kind, point: a.point, note: a.note, by: a.by, at: DateTime.now()));
      } else {
        Store.i.removeAlert(h!.alert!.id);
      }
    }
    notifyListeners();
  }

  void dismiss() {
    if (current != null) _stage[current!.id] = 3;
    current = null;
    notifyListeners();
  }

  Future<void> _maybeFetch(LatLng here) async {
    if (!AppConfig.hasTomTom || !AppConfig.incidentsOn) return;
    final moved = _lastFetch == null ? 1e9 : meters(_lastFetch!, here);
    if (moved < 8000 && DateTime.now().difference(_lastFetchAt) < const Duration(minutes: 4)) return;
    _lastFetch = here;
    _lastFetchAt = DateTime.now();
    final list = await GeoApi.incidents(
      LatLng(here.latitude - 0.18, here.longitude - 0.27),
      LatLng(here.latitude + 0.18, here.longitude + 0.27),
    );
    // Doar ce încetinește real traficul sau e periculos.
    _incidents = list.where((x) => x.magnitude >= 2 || const {1, 3, 5, 7, 8, 14}.contains(x.category)).toList();
  }

  AlertKind _kindOf(int cat) => switch (cat) {
        1 => AlertKind.accident,
        6 => AlertKind.jam,
        7 || 8 => AlertKind.closed,
        _ => AlertKind.hazard,
      };
}
