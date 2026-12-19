import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:latlong2/latlong.dart';

import '../core/config.dart';
import '../core/models.dart';
import 'geo_api.dart';
import 'location.dart';

/// Ghidaj viraj cu viraj, cu voce și recalculare când ieși de pe traseu.
class TurnByTurn extends ChangeNotifier {
  TurnByTurn._();
  static final TurnByTurn i = TurnByTurn._();

  final FlutterTts _tts = FlutterTts();
  bool _ttsReady = false;

  Spot? destination;
  RouteOption? route;
  bool active = false;
  int nextIdx = 1;
  double distToNext = 0;
  double remaining = 0;
  int remainingSeconds = 0;
  bool rerouting = false;
  int _offCount = 0;
  int _progressIdx = 0;
  final Set<String> _spoken = {};
  Timer? _trafficTimer;

  Maneuver? get next =>
      route != null && nextIdx < route!.maneuvers.length ? route!.maneuvers[nextIdx] : null;

  Future<void> _initTts() async {
    if (_ttsReady) return;
    try {
      await _tts.setLanguage('ro-RO');
      await _tts.setSpeechRate(0.5);
      await _tts.awaitSpeakCompletion(false);
    } catch (_) {}
    _ttsReady = true;
  }

  Future<void> say(String text) async {
    if (!AppConfig.voiceOn || text.isEmpty) return;
    await _initTts();
    try {
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> start(Spot dest, RouteOption r) async {
    destination = dest;
    route = r;
    active = true;
    nextIdx = r.maneuvers.length > 1 ? 1 : 0;
    _progressIdx = 0;
    _spoken.clear();
    _offCount = 0;
    remaining = r.lengthMeters;
    remainingSeconds = r.travelSeconds;
    LocationHub.i.addListener(_onMove);
    notifyListeners();
    await say('Pornim spre ${dest.name}. Durata estimată ${_spokenDuration(r.travelSeconds)}.');
    _trafficTimer?.cancel();
    // La 5 minute verificăm dacă traficul a schimbat ceva.
    _trafficTimer = Timer.periodic(const Duration(minutes: 5), (_) => _refreshTraffic());
  }

  void stop() {
    active = false;
    route = null;
    destination = null;
    LocationHub.i.removeListener(_onMove);
    _trafficTimer?.cancel();
    notifyListeners();
  }

  void _onMove() {
    final here = LocationHub.i.here;
    final r = route;
    if (!active || here == null || r == null || r.points.length < 2) return;

    // Unde sunt pe traseu? căutăm cel mai apropiat punct, înainte de poziția anterioară.
    var best = _progressIdx;
    var bestD = double.infinity;
    final end = math.min(r.points.length, _progressIdx + 400);
    for (var k = math.max(0, _progressIdx - 5); k < end; k++) {
      final d = meters(here, r.points[k]);
      if (d < bestD) {
        bestD = d;
        best = k;
      }
    }
    _progressIdx = best;
    final done = r.cumulative[best];
    remaining = math.max(0, r.lengthMeters - done);
    remainingSeconds = r.lengthMeters > 0 ? (r.travelSeconds * remaining / r.lengthMeters).round() : 0;

    // Ieșit de pe traseu?
    if (bestD > 60) {
      _offCount++;
      if (_offCount >= 3 && !rerouting) _reroute(here);
    } else {
      _offCount = 0;
    }

    // Următoarea manevră.
    while (nextIdx < r.maneuvers.length && r.maneuvers[nextIdx].offsetMeters <= done + 12) {
      nextIdx++;
    }
    final m = next;
    if (m != null) {
      distToNext = math.max(0, m.offsetMeters - done);
      final key500 = '$nextIdx-far';
      final key100 = '$nextIdx-near';
      if (distToNext < 600 && distToNext > 250 && !_spoken.contains(key500)) {
        _spoken.add(key500);
        say('Peste ${_spokenDistance(distToNext)}, ${_lower(m.text)}');
      } else if (distToNext <= 90 && !_spoken.contains(key100)) {
        _spoken.add(key100);
        say(m.text);
      }
    }

    if (remaining < 35) {
      say('Ați ajuns la destinație.');
      stop();
      return;
    }
    notifyListeners();
  }

  Future<void> _reroute(LatLng here) async {
    final dest = destination;
    if (dest == null) return;
    rerouting = true;
    notifyListeners();
    final opts = await GeoApi.routes(here, dest.point, heading: LocationHub.i.heading);
    rerouting = false;
    if (opts.isNotEmpty && active) {
      route = opts.first;
      nextIdx = route!.maneuvers.length > 1 ? 1 : 0;
      _progressIdx = 0;
      _offCount = 0;
      _spoken.clear();
      say('Traseu recalculat.');
    }
    notifyListeners();
  }

  Future<void> _refreshTraffic() async {
    final here = LocationHub.i.here;
    final dest = destination;
    if (!active || here == null || dest == null || !AppConfig.hasTomTom) return;
    final opts = await GeoApi.routes(here, dest.point, heading: LocationHub.i.heading);
    if (opts.isEmpty || !active) return;
    final best = opts.first;
    if (best.travelSeconds + 180 < remainingSeconds) {
      final saved = remainingSeconds - best.travelSeconds;
      route = best;
      nextIdx = best.maneuvers.length > 1 ? 1 : 0;
      _progressIdx = 0;
      _spoken.clear();
      say('Am găsit un drum mai rapid, economisiți ${_spokenDuration(saved)}.');
      notifyListeners();
    }
  }

  String _lower(String s) => s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

  String _spokenDistance(double m) {
    if (m >= 1000) return '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} kilometri';
    final r = (m / 50).round() * 50;
    return '$r de metri';
  }

  String _spokenDuration(int s) {
    final m = (s / 60).round();
    if (m < 60) return '$m minute';
    final h = m ~/ 60, r = m % 60;
    final hs = h == 1 ? 'o oră' : '$h ore';
    return r == 0 ? hs : '$hs și $r minute';
  }
}
