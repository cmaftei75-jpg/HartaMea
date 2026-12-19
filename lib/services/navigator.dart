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
  List<Spot> stops = [];
  String mode = 'car';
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
    _ttsReady = true;
    try {
      // Motorul Google (același folosit de Google Maps), dacă e pe telefon.
      final engines = await _tts.getEngines;
      if (engines is List && engines.contains('com.google.android.tts')) {
        await _tts.setEngine('com.google.android.tts');
      }
      await _tts.setLanguage('ro-RO');
      await _tts.setSpeechRate(0.52);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(false);
      final voice = await bestVoice();
      if (voice != null) await _tts.setVoice(voice);
    } catch (_) {}
  }

  /// Vocile românești disponibile pe telefon (ale motorului Google).
  Future<List<Map<String, String>>> romanianVoices() async {
    try {
      final v = await _tts.getVoices;
      if (v is! List) return [];
      return v
          .map((e) => Map<String, String>.from((e as Map).map((k, val) => MapEntry('$k', '$val'))))
          .where((m) => (m['locale'] ?? '').toLowerCase().replaceAll('_', '-').startsWith('ro'))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, String>?> bestVoice() async {
    final list = await romanianVoices();
    if (list.isEmpty) return null;
    final chosen = AppConfig.voiceName;
    if (chosen.isNotEmpty) {
      for (final v in list) {
        if (v['name'] == chosen) return {'name': v['name']!, 'locale': v['locale']!};
      }
    }
    // Vocile "network" sunt cele naturale, ca în Google Maps.
    list.sort((a, b) {
      int q(Map<String, String> m) {
        final n = (m['name'] ?? '').toLowerCase();
        if (n.contains('network')) return 0;
        if (n.contains('local')) return 1;
        return 2;
      }

      return q(a).compareTo(q(b));
    });
    return {'name': list.first['name']!, 'locale': list.first['locale']!};
  }

  Future<void> useVoice(String name, String locale) async {
    AppConfig.voiceName = name;
    try {
      await _tts.setVoice({'name': name, 'locale': locale});
    } catch (_) {}
  }

  Future<void> speakNow(String text) async {
    await _initTts();
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> say(String text) async {
    if (!AppConfig.voiceOn || text.isEmpty) return;
    await _initTts();
    try {
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> start(Spot dest, RouteOption r, {List<Spot> via = const [], String mode = 'car'}) async {
    this.mode = mode;
    destination = dest;
    stops = [...via];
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

  /// Adaugă o oprire pe drum și recalculează traseul.
  Future<bool> addStop(Spot s) async {
    final here = LocationHub.i.here;
    final dest = destination;
    if (!active || here == null || dest == null) return false;
    final via = [...stops, s];
    final opts = await GeoApi.routes(here, dest.point, heading: LocationHub.i.heading, via: via.map((e) => e.point).toList(), mode: mode);
    if (opts.isEmpty || !active) return false;
    stops = via;
    route = opts.first;
    nextIdx = route!.maneuvers.length > 1 ? 1 : 0;
    _progressIdx = 0;
    _spoken.clear();
    say('Am adăugat oprirea ${s.name}.');
    notifyListeners();
    return true;
  }

  void stop() {
    active = false;
    route = null;
    destination = null;
    stops = [];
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
    if (bestD > (mode == 'car' ? 60 : 35)) {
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

    // Am ajuns la o oprire intermediară?
    if (stops.isNotEmpty && meters(here, stops.first.point) < 45) {
      final s = stops.removeAt(0);
      say('Ați ajuns la ${s.name}.');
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
    final opts = await GeoApi.routes(here, dest.point, heading: LocationHub.i.heading, via: stops.map((s) => s.point).toList(), mode: mode);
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
    final opts = await GeoApi.routes(here, dest.point, heading: LocationHub.i.heading, via: stops.map((s) => s.point).toList(), mode: mode);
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
