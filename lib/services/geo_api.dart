import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../core/config.dart';
import '../core/models.dart';

const _dist = Distance();

double meters(LatLng a, LatLng b) => _dist.as(LengthUnit.Meter, a, b);

List<double> cumulativeOf(List<LatLng> pts) {
  final out = <double>[0];
  for (var k = 1; k < pts.length; k++) {
    out.add(out.last + meters(pts[k - 1], pts[k]));
  }
  return out;
}

/// Categoriile de puncte de interes pe care le oferă TomTom gratuit.
class PoiCategory {
  final String label;
  final int id;
  final String icon;
  const PoiCategory(this.label, this.id, this.icon);
}

const poiCategories = <PoiCategory>[
  PoiCategory('Benzinării', 7311, 'fuel'),
  PoiCategory('Încărcare EV', 7309, 'ev'),
  PoiCategory('Parcări', 7369, 'parking'),
  PoiCategory('Gări', 7380, 'train'),
  PoiCategory('Stații bus', 9942, 'bus'),
  PoiCategory('Parcări camioane', 7358, 'truck'),
  PoiCategory('Spălătorii auto', 9155, 'wash'),
  PoiCategory('Service auto', 7310, 'repair'),
  PoiCategory('Dealeri auto', 9910, 'dealer'),
  PoiCategory('Restaurante', 7315, 'food'),
  PoiCategory('Hoteluri', 7314, 'hotel'),
  PoiCategory('Farmacii', 7326, 'pharmacy'),
];

class GeoApi {
  static const _ua = {'User-Agent': 'HartaMea/0.1 (Android; colegi)'};

  static String get _key => AppConfig.tomtomKey;

  static Future<Map<String, dynamic>?> _get(Uri uri) async {
    try {
      final r = await http.get(uri, headers: _ua).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------- căutare

  static Future<List<Spot>> search(String query, {LatLng? near}) async {
    final q = query.trim();
    if (q.length < 2) return [];

    // 1) Coordonate lipite direct: "48.35, 11.78"
    final coord = RegExp(r'^\s*(-?\d{1,2}\.\d+)\s*[,; ]\s*(-?\d{1,3}\.\d+)\s*$').firstMatch(q);
    if (coord != null) {
      final p = LatLng(double.parse(coord.group(1)!), double.parse(coord.group(2)!));
      final addr = await reverse(p);
      return [Spot(addr.isEmpty ? 'Punct ${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}' : addr, 'Coordonate', p)];
    }

    // 2) Link de Google Maps (Distribuie → Copiază linkul)
    if (q.contains('goo.gl') || q.contains('google.') || q.contains('maps.app')) {
      final s = await _fromGoogleLink(q);
      if (s != null) return [s];
    }

    // 3) Căutăm în paralel: TomTom + OpenStreetMap (Photon + Nominatim)
    final futures = <Future<List<Spot>>>[
      if (AppConfig.hasTomTom) _tomtomSearch(q, near, radius: near != null ? 200000 : null),
      if (AppConfig.hasTomTom && near != null) _tomtomSearch(q, near, europe: true),
      _photon(q, near: near),
      _nominatim(q, near: near),
    ];
    final all = await Future.wait(futures);
    return _rank(q, all.expand((e) => e).toList(), near).take(15).toList();
  }

  static String _norm(String s) {
    const map = {'ă': 'a', 'â': 'a', 'î': 'i', 'ș': 's', 'ş': 's', 'ț': 't', 'ţ': 't', 'ä': 'a', 'ö': 'o', 'ü': 'u', 'ß': 'ss', 'é': 'e', 'è': 'e'};
    final low = s.toLowerCase();
    final b = StringBuffer();
    for (final ch in low.split('')) {
      final c = map[ch] ?? ch;
      if (RegExp(r'[a-z0-9]').hasMatch(c)) b.write(c);
    }
    return b.toString();
  }

  /// Ca la Google: întâi ce se potrivește cu ce ai scris, apoi ce e mai aproape de tine.
  static List<Spot> _rank(String q, List<Spot> items, LatLng? near) {
    final tokens = q.split(RegExp(r'[\s,]+')).map(_norm).where((t) => t.isNotEmpty).toList();
    final joined = _norm(q);
    final scored = <(Spot, double, double)>[];
    for (final s in items) {
      final name = _norm(s.name);
      final hay = name + _norm(s.address) + _norm(s.category);
      var hit = 0;
      for (final t in tokens) {
        if (hay.contains(t)) hit++;
      }
      var score = tokens.isEmpty ? 0.0 : hit / tokens.length;
      if (name == joined) score += 1;
      if (name.contains(joined) || joined.contains(name) && name.length > 3) score += 0.5;
      if (score < 0.5) continue;
      final d = near == null ? 0.0 : meters(near, s.point);
      // Departe de tot = penalizat; peste 400 km doar dacă nu e altceva.
      if (near != null && d > 400000) score -= 0.6;
      final dup = scored.any((x) =>
          meters(x.$1.point, s.point) < 60 || (_norm(x.$1.name) == name && meters(x.$1.point, s.point) < 400));
      if (!dup) scored.add((s, score, d));
    }
    // Ca la Google Maps: dacă există ceva în apropiere, ce e la sute de km dispare.
    if (near != null && scored.any((x) => x.$3 < 300000)) {
      scored.removeWhere((x) => x.$3 >= 300000);
    }
    scored.sort((a, b) {
      // Potrivire foarte slabă merge la coadă; altfel decide distanța.
      final wa = a.$2 >= 0.99 ? 0 : 1, wb = b.$2 >= 0.99 ? 0 : 1;
      if (wa != wb) return wa.compareTo(wb);
      return a.$3.compareTo(b.$3);
    });
    return scored
        .map((x) => Spot(x.$1.name, x.$1.address, x.$1.point,
            category: x.$1.category,
            distanceMeters: near == null ? null : x.$3,
            phone: x.$1.phone,
            url: x.$1.url,
            hours: x.$1.hours,
            openNow: x.$1.openNow))
        .toList();
  }

  /// Apeși „Caută”: toate locurile de felul ăsta din jur (ex: toate McDonald's).
  static Future<List<Spot>> searchAround(String query, LatLng center) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    final res = <Spot>[];
    if (AppConfig.hasTomTom) {
      for (final radius in [25000, 80000]) {
        final j = await _get(Uri.https('api.tomtom.com', '/search/2/search/${Uri.encodeComponent(q)}.json', {
          'key': _key,
          'lat': '${center.latitude}',
          'lon': '${center.longitude}',
          'radius': '$radius',
          'limit': '60',
          'language': 'de-DE',
          'idxSet': 'POI,PAD,Addr,Str',
          'openingHours': 'nextSevenDays',
        }));
        if (j != null) res.addAll(_tomtomResults(j));
        if (res.length >= 5) break;
      }
    }
    if (res.length < 5) res.addAll(await _photon(q, near: center));
    final ranked = _rank(q, res, center);
    return ranked.where((s) => (s.distanceMeters ?? 0) < 120000).take(60).toList();
  }

  static Future<List<Spot>> _tomtomSearch(String q, LatLng? near, {int? radius, bool europe = false}) async {
    final params = {
      'key': _key,
      'limit': '10',
      'language': 'de-DE',
      'typeahead': 'true',
      'idxSet': 'POI,PAD,Addr,Str,Geo,XStr',
      'openingHours': 'nextSevenDays',
      if (near != null) 'lat': '${near.latitude}',
      if (near != null) 'lon': '${near.longitude}',
      if (near != null && radius != null) 'radius': '$radius',
      if (europe) 'countrySet': 'DE,RO,AT,CH,FR,IT,NL,BE,LU,PL,CZ,HU,DK,ES,SK,SI,HR,MD,BG',
    };
    final j = await _get(Uri.https('api.tomtom.com', '/search/2/search/${Uri.encodeComponent(q)}.json', params));
    return j == null ? [] : _tomtomResults(j);
  }

  static Future<List<Spot>> _nominatim(String q, {LatLng? near}) async {
    try {
      final params = {
        'q': q,
        'format': 'jsonv2',
        'limit': '8',
        'addressdetails': '1',
        'accept-language': 'de,ro,en',
        if (near != null) 'viewbox': '${near.longitude - 3},${near.latitude + 2},${near.longitude + 3},${near.latitude - 2}',
      };
      final r = await http
          .get(Uri.https('nominatim.openstreetmap.org', '/search', params), headers: _ua)
          .timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) return [];
      final list = jsonDecode(utf8.decode(r.bodyBytes)) as List;
      return list.map((e) {
        final m = e as Map;
        final display = (m['display_name'] ?? '').toString();
        final name = (m['name'] ?? '').toString();
        final parts = display.split(', ');
        return Spot(
          name.isNotEmpty ? name : parts.first,
          parts.skip(1).take(4).join(', '),
          LatLng(double.parse(m['lat'].toString()), double.parse(m['lon'].toString())),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  /// Deschide linkul scurt de Google Maps și scoate coordonatele din adresa finală.
  static Future<Spot?> _fromGoogleLink(String text) async {
    final m = RegExp(r'https?://\S+').firstMatch(text);
    if (m == null) return null;
    var url = m.group(0)!;
    try {
      final client = http.Client();
      for (var hop = 0; hop < 6; hop++) {
        final req = http.Request('GET', Uri.parse(url))..followRedirects = false;
        req.headers.addAll(_ua);
        final res = await client.send(req).timeout(const Duration(seconds: 10));
        final loc = res.headers['location'];
        if (res.isRedirect && loc != null) {
          url = Uri.parse(url).resolve(loc).toString();
          continue;
        }
        break;
      }
      client.close();
    } catch (_) {}
    String decoded;
    try {
      decoded = Uri.decodeFull(url);
    } catch (_) {
      decoded = url;
    }
    LatLng? p;
    String name = '';
    final bang = RegExp(r'!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)').firstMatch(decoded);
    final at = RegExp(r'@(-?\d+\.\d+),(-?\d+\.\d+)').firstMatch(decoded);
    final qq = RegExp(r'[?&](?:q|query|ll|destination)=(-?\d+\.\d+),\s*(-?\d+\.\d+)').firstMatch(decoded);
    final hit = bang ?? qq ?? at;
    if (hit != null) p = LatLng(double.parse(hit.group(1)!), double.parse(hit.group(2)!));
    final place = RegExp(r'/place/([^/@]+)').firstMatch(decoded);
    if (place != null) name = place.group(1)!.replaceAll('+', ' ');
    if (p == null) {
      if (name.isNotEmpty) {
        final r = await search(name);
        return r.isNotEmpty ? r.first : null;
      }
      return null;
    }
    if (name.isEmpty) name = await reverse(p);
    return Spot(name.isEmpty ? 'Locație din Google Maps' : name, 'Din Google Maps', p);
  }

  static Future<List<Spot>> nearbyCategory(PoiCategory cat, LatLng near, {int radius = 15000}) async {
    if (!AppConfig.hasTomTom) return _photon(cat.label, near: near);
    final j = await _get(Uri.https('api.tomtom.com', '/search/2/nearbySearch/.json', {
      'key': _key,
      'lat': '${near.latitude}',
      'lon': '${near.longitude}',
      'radius': '$radius',
      'categorySet': '${cat.id}',
      'limit': '25',
      'openingHours': 'nextSevenDays',
      'language': 'de-DE',
    }));
    if (j == null) return [];
    return _tomtomResults(j);
  }

  /// Ce e exact unde ai apăsat pe hartă (magazin, benzinărie...).
  static Future<Spot?> poiAt(LatLng p) async {
    if (AppConfig.hasTomTom) {
      final j = await _get(Uri.https('api.tomtom.com', '/search/2/nearbySearch/.json', {
        'key': _key,
        'lat': '${p.latitude}',
        'lon': '${p.longitude}',
        'radius': '70',
        'limit': '3',
        'language': 'de-DE',
        'openingHours': 'nextSevenDays',
      }));
      if (j != null) {
        final r = _tomtomResults(j);
        if (r.isNotEmpty) return r.first;
      }
    }
    return null;
  }

  /// Caută de-a lungul traseului (ex: benzinării pe drum).
  static Future<List<Spot>> alongRoute(PoiCategory cat, List<LatLng> route) async {
    if (!AppConfig.hasTomTom || route.length < 2) return [];
    final step = math.max(1, route.length ~/ 120);
    final pts = <Map<String, double>>[];
    for (var k = 0; k < route.length; k += step) {
      pts.add({'lat': route[k].latitude, 'lon': route[k].longitude});
    }
    pts.add({'lat': route.last.latitude, 'lon': route.last.longitude});
    try {
      final uri = Uri.https('api.tomtom.com', '/search/2/searchAlongRoute/${Uri.encodeComponent(cat.label)}.json', {
        'key': _key,
        'maxDetourTime': '600',
        'categorySet': '${cat.id}',
        'limit': '20',
      });
      final r = await http
          .post(uri,
              headers: {..._ua, 'Content-Type': 'application/json'},
              body: jsonEncode({
                'route': {'points': pts}
              }))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return [];
      return _tomtomResults(jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>);
    } catch (_) {
      return [];
    }
  }

  static List<Spot> _tomtomResults(Map<String, dynamic> j) {
    final res = (j['results'] as List?) ?? [];
    return res.map((e) {
      final m = Map<String, dynamic>.from(e as Map);
      final poi = m['poi'] as Map?;
      final addr = (m['address'] as Map?) ?? {};
      final pos = m['position'] as Map;
      final free = (addr['freeformAddress'] ?? '') as String;
      final name = (poi?['name'] as String?) ?? free;
      final cats = (poi?['categories'] as List?)?.cast<String>() ?? const [];
      final brands = (poi?['brands'] as List?) ?? const [];
      final hours = _openingHours(poi?['openingHours'] as Map?);
      return Spot(
        name,
        poi != null ? free : '${addr['municipality'] ?? ''} ${addr['country'] ?? ''}'.trim(),
        LatLng((pos['lat'] as num).toDouble(), (pos['lon'] as num).toDouble()),
        category: cats.isNotEmpty ? cats.first : (brands.isNotEmpty ? '${(brands.first as Map)['name']}' : ''),
        distanceMeters: (m['dist'] as num?)?.toDouble(),
        phone: (poi?['phone'] ?? '').toString(),
        url: (poi?['url'] ?? '').toString(),
        hours: hours.$1,
        openNow: hours.$2,
      );
    }).toList();
  }

  /// Programul de azi din TomTom: ("07:00–22:00", deschis acum?)
  static (String, bool?) _openingHours(Map? oh) {
    if (oh == null) return ('', null);
    final ranges = (oh['timeRanges'] as List?) ?? const [];
    if (ranges.isEmpty) return ('', null);
    final now = DateTime.now();
    String hm(Map t) => '${'${t['hour']}'.padLeft(2, '0')}:${'${t['minute']}'.padLeft(2, '0')}';
    DateTime dt(Map t) {
      final d = t['date'].toString().split('-');
      return DateTime(int.parse(d[0]), int.parse(d[1]), int.parse(d[2]), t['hour'] as int, t['minute'] as int);
    }

    bool? open = false;
    String today = '';
    for (final r in ranges) {
      final m = r as Map;
      final s = m['startTime'] as Map, e = m['endTime'] as Map;
      try {
        final a = dt(s), b = dt(e);
        if (a.day == now.day && a.month == now.month) today = today.isEmpty ? '${hm(s)}–${hm(e)}' : '$today, ${hm(s)}–${hm(e)}';
        if (now.isAfter(a) && now.isBefore(b)) {
          open = true;
          if (b.difference(a).inHours >= 23) today = 'Non-stop';
        }
      } catch (_) {
        open = null;
      }
    }
    return (today, open);
  }

  static Future<List<Spot>> _photon(String q, {LatLng? near}) async {
    final j = await _get(Uri.https('photon.komoot.io', '/api/', {
      'q': q,
      'limit': '15',
      'location_bias_scale': '0.6',
      'zoom': '12',
      if (near != null) 'lat': '${near.latitude}',
      if (near != null) 'lon': '${near.longitude}',
    }));
    if (j == null) return [];
    final feats = (j['features'] as List?) ?? [];
    return feats.map((f) {
      final p = Map<String, dynamic>.from((f as Map)['properties'] as Map);
      final c = (f['geometry'] as Map)['coordinates'] as List;
      final street = [p['street'], p['housenumber']].where((e) => e != null).join(' ');
      final city = [p['postcode'], p['city'] ?? p['town'] ?? p['village']].where((e) => e != null).join(' ');
      final addr = [street, city, p['country']].where((e) => e != null && '$e'.isNotEmpty).join(', ');
      return Spot((p['name'] ?? street).toString(), addr,
          LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()));
    }).where((s) => s.name.isNotEmpty).toList();
  }

  static Future<String> reverse(LatLng p) async {
    if (AppConfig.hasTomTom) {
      final j = await _get(Uri.https(
          'api.tomtom.com', '/search/2/reverseGeocode/${p.latitude},${p.longitude}.json', {'key': _key, 'language': 'de-DE'}));
      final a = (j?['addresses'] as List?);
      if (a != null && a.isNotEmpty) {
        return ((a.first as Map)['address'] as Map)['freeformAddress']?.toString() ?? '';
      }
    }
    final j = await _get(Uri.https('photon.komoot.io', '/reverse', {'lat': '${p.latitude}', 'lon': '${p.longitude}'}));
    final f = (j?['features'] as List?);
    if (f == null || f.isEmpty) return '';
    final pr = (f.first as Map)['properties'] as Map;
    return [
      [pr['street'], pr['housenumber']].where((e) => e != null).join(' '),
      [pr['postcode'], pr['city']].where((e) => e != null).join(' ')
    ].where((e) => e.isNotEmpty).join(', ');
  }

  // ---------------------------------------------------------------- trasee

  /// mode: 'car', 'pedestrian', 'bicycle'
  /// Mai puține puncte pe traseu = hartă mai fluidă (păstrăm unul la ~10 m).
  static List<LatLng> _thin(List<LatLng> pts) {
    if (pts.length < 400) return pts;
    final out = <LatLng>[pts.first];
    for (var k = 1; k < pts.length - 1; k++) {
      if (meters(out.last, pts[k]) >= 10) out.add(pts[k]);
    }
    out.add(pts.last);
    return out;
  }

  static Future<List<RouteOption>> routes(LatLng from, LatLng to,
      {double? heading, List<LatLng> via = const [], String mode = 'car'}) async {
    if (AppConfig.hasTomTom) {
      final r = await _tomtomRoutes(from, to, 'en-GB', heading, via, mode);
      if (r != null && r.isNotEmpty) return r;
    }
    return _osrmRoutes(from, to, via, mode);
  }

  static Future<List<RouteOption>?> _tomtomRoutes(
      LatLng a, LatLng b, String lang, double? heading, List<LatLng> via, String mode) async {
    final car = mode == 'car';
    final avoid = <String>[
      if (AppConfig.avoidTolls) 'avoid=tollRoads',
      if (AppConfig.avoidFerries) 'avoid=ferries',
      if (AppConfig.avoidMotorways) 'avoid=motorways',
    ];
    final base = 'https://api.tomtom.com/routing/1/calculateRoute/'
        '${[a, ...via, b].map((p) => '${p.latitude},${p.longitude}').join(':')}/json';
    final q = [
      'key=$_key',
      'traffic=$car',
      'travelMode=$mode',
      'maxAlternatives=${via.isEmpty ? 2 : 0}',
      'instructionsType=coded',
      'language=$lang',
      'routeRepresentation=polyline',
      'computeTravelTimeFor=all',
      if (car) 'sectionType=traffic',
      if (car && heading != null && heading >= 0) 'vehicleHeading=${heading.round() % 360}',
      if (car) ...avoid,
    ].join('&');
    final j = await _get(Uri.parse('$base?$q'));
    if (j == null) return null;
    final routes = (j['routes'] as List?) ?? [];
    final out = <RouteOption>[];
    for (var idx = 0; idx < routes.length; idx++) {
      final r = Map<String, dynamic>.from(routes[idx] as Map);
      final sum = r['summary'] as Map;
      final pts = <LatLng>[];
      for (final leg in (r['legs'] as List)) {
        for (final p in ((leg as Map)['points'] as List)) {
          pts.add(LatLng(((p as Map)['latitude'] as num).toDouble(), (p['longitude'] as num).toDouble()));
        }
      }
      final instr = ((r['guidance'] as Map?)?['instructions'] as List?) ?? [];
      final man = instr.map((e) {
        final m = e as Map;
        final pt = m['point'] as Map;
        return Maneuver(
          _roInstruction(m),
          LatLng((pt['latitude'] as num).toDouble(), (pt['longitude'] as num).toDouble()),
          ((m['routeOffsetInMeters'] ?? 0) as num).toDouble(),
          kind: (m['maneuver'] ?? '').toString(),
        );
      }).toList();
      final thin = _thin(pts);
      out.add(RouteOption(
        points: thin,
        lengthMeters: ((sum['lengthInMeters'] ?? 0) as num).toDouble(),
        travelSeconds: ((sum['travelTimeInSeconds'] ?? 0) as num).toInt(),
        trafficDelaySeconds: ((sum['trafficDelayInSeconds'] ?? 0) as num).toInt(),
        maneuvers: man,
        cumulative: cumulativeOf(thin),
        hasTraffic: car,
        label: idx == 0 ? 'Cel mai rapid' : 'Alternativă $idx',
      ));
    }
    return out;
  }

  /// Instrucțiunile de ghidaj, compuse în română din codurile TomTom.
  static String _roInstruction(Map m) {
    final code = (m['maneuver'] ?? '').toString();
    final street = (m['street'] ?? '').toString();
    final numbers = ((m['roadNumbers'] as List?) ?? const []).map((e) => '$e').where((e) => e.isNotEmpty).toList();
    final sign = (m['signpostText'] ?? '').toString();
    final exitNo = (m['exitNumber'] ?? '').toString();
    final rExit = (m['roundaboutExitNumber'] as num?)?.toInt();
    final road = [if (numbers.isNotEmpty) numbers.join('/'), if (street.isNotEmpty) street].join(' ');
    final pe = road.isEmpty ? '' : ' pe $road';
    final spre = sign.isEmpty ? '' : ' spre $sign';
    String nth(int n) => switch (n) {
          1 => 'prima',
          2 => 'a doua',
          3 => 'a treia',
          4 => 'a patra',
          5 => 'a cincea',
          _ => 'a $n-a',
        };
    final iesire = rExit != null && rExit > 0 ? ', ${nth(rExit)} ieșire' : '';
    return switch (code) {
      'DEPART' => 'Porniți$pe',
      'ARRIVE' => 'Ați ajuns la destinație',
      'ARRIVE_LEFT' => 'Destinația este pe stânga',
      'ARRIVE_RIGHT' => 'Destinația este pe dreapta',
      'WAYPOINT_REACHED' => 'Ați ajuns la oprire',
      'WAYPOINT_LEFT' => 'Oprirea este pe stânga',
      'WAYPOINT_RIGHT' => 'Oprirea este pe dreapta',
      'STRAIGHT' || 'FOLLOW' => 'Mergeți înainte$pe',
      'KEEP_RIGHT' => 'Țineți dreapta$pe$spre',
      'KEEP_LEFT' => 'Țineți stânga$pe$spre',
      'BEAR_RIGHT' => 'Virați ușor la dreapta$pe',
      'BEAR_LEFT' => 'Virați ușor la stânga$pe',
      'TURN_RIGHT' => 'Virați la dreapta$pe',
      'TURN_LEFT' => 'Virați la stânga$pe',
      'SHARP_RIGHT' => 'Virați strâns la dreapta$pe',
      'SHARP_LEFT' => 'Virați strâns la stânga$pe',
      'MAKE_UTURN' || 'TRY_MAKE_UTURN' => 'Întoarceți$pe',
      'ENTER_MOTORWAY' || 'ENTER_FREEWAY' || 'ENTER_HIGHWAY' || 'ENTRANCE_RAMP' => 'Intrați pe autostradă$pe$spre',
      'TAKE_EXIT' => 'Luați ieșirea${exitNo.isEmpty ? '' : ' $exitNo'}$spre',
      'MOTORWAY_EXIT_RIGHT' => 'Ieșiți pe dreapta${exitNo.isEmpty ? '' : ', ieșirea $exitNo'}$spre',
      'MOTORWAY_EXIT_LEFT' => 'Ieșiți pe stânga${exitNo.isEmpty ? '' : ', ieșirea $exitNo'}$spre',
      'ROUNDABOUT_CROSS' => 'În sensul giratoriu, mergeți înainte$iesire$pe',
      'ROUNDABOUT_RIGHT' => 'În sensul giratoriu, ieșiți la dreapta$iesire$pe',
      'ROUNDABOUT_LEFT' => 'În sensul giratoriu, ieșiți la stânga$iesire$pe',
      'ROUNDABOUT_BACK' => 'În sensul giratoriu, întoarceți$iesire',
      'TAKE_FERRY' => 'Urcați pe feribot',
      'SWITCH_PARALLEL_ROAD' => 'Treceți pe drumul paralel$pe',
      'SWITCH_MAIN_ROAD' => 'Treceți pe drumul principal$pe',
      _ => road.isEmpty ? 'Continuați' : 'Continuați$pe',
    };
  }

  static Future<List<RouteOption>> _osrmRoutes(LatLng a, LatLng b, List<LatLng> via, String mode) async {
    final path = [a, ...via, b].map((p) => '${p.longitude},${p.latitude}').join(';');
    final uri = mode == 'car'
        ? Uri.https('router.project-osrm.org', '/route/v1/driving/$path')
        : Uri.https('routing.openstreetmap.de', '/routed-${mode == 'bicycle' ? 'bike' : 'foot'}/route/v1/driving/$path');
    final j = await _get(uri.replace(queryParameters: {
      'alternatives': via.isEmpty ? '2' : 'false',
      'overview': 'full',
      'geometries': 'geojson',
      'steps': 'true',
    }));
    if (j == null) return [];
    final routes = (j['routes'] as List?) ?? [];
    final out = <RouteOption>[];
    for (var idx = 0; idx < routes.length; idx++) {
      final r = routes[idx] as Map;
      final coords = (r['geometry'] as Map)['coordinates'] as List;
      final pts = coords.map((c) => LatLng(((c as List)[1] as num).toDouble(), (c[0] as num).toDouble())).toList();
      final cum = cumulativeOf(pts);
      final man = <Maneuver>[];
      var offset = 0.0;
      for (final leg in (r['legs'] as List)) {
        for (final s in ((leg as Map)['steps'] as List)) {
          final st = s as Map;
          final m = st['maneuver'] as Map;
          final loc = m['location'] as List;
          man.add(Maneuver(
            _osrmText((m['type'] ?? '').toString(), (m['modifier'] ?? '').toString(), (st['name'] ?? '').toString()),
            LatLng((loc[1] as num).toDouble(), (loc[0] as num).toDouble()),
            offset,
            kind: (m['type'] ?? '').toString(),
          ));
          offset += ((st['distance'] ?? 0) as num).toDouble();
        }
      }
      out.add(RouteOption(
        points: pts,
        lengthMeters: ((r['distance'] ?? 0) as num).toDouble(),
        travelSeconds: ((r['duration'] ?? 0) as num).toInt(),
        trafficDelaySeconds: 0,
        maneuvers: man,
        cumulative: cum,
        hasTraffic: false,
        label: idx == 0 ? 'Cel mai rapid' : 'Alternativă $idx',
      ));
    }
    return out;
  }

  static String _osrmText(String type, String mod, String road) {
    final on = road.isNotEmpty ? ' pe $road' : '';
    final dir = switch (mod) {
      'left' => 'la stânga',
      'right' => 'la dreapta',
      'slight left' => 'ușor la stânga',
      'slight right' => 'ușor la dreapta',
      'sharp left' => 'brusc la stânga',
      'sharp right' => 'brusc la dreapta',
      'uturn' => 'întoarceți',
      _ => 'înainte',
    };
    return switch (type) {
      'depart' => 'Porniți$on',
      'arrive' => 'Ați ajuns la destinație',
      'roundabout' || 'rotary' => 'Intrați în sensul giratoriu$on',
      'merge' => 'Încadrați-vă $dir$on',
      'on ramp' => 'Luați bretelele de acces $dir$on',
      'off ramp' => 'Ieșiți $dir$on',
      'fork' => 'Țineți $dir$on',
      'continue' || 'new name' => 'Continuați$on',
      _ => mod == 'uturn' ? 'Întoarceți$on' : 'Virați $dir$on',
    };
  }

  // ---------------------------------------------------------------- trafic

  static Future<List<Incident>> incidents(LatLng sw, LatLng ne) async {
    if (!AppConfig.hasTomTom) return [];
    // TomTom acceptă zone de max ~10.000 km²; strângem la nevoie.
    var s = sw, n = ne;
    final area = meters(LatLng(s.latitude, s.longitude), LatLng(s.latitude, n.longitude)) *
        meters(LatLng(s.latitude, s.longitude), LatLng(n.latitude, s.longitude)) /
        1e6;
    if (area > 9000) {
      final c = LatLng((s.latitude + n.latitude) / 2, (s.longitude + n.longitude) / 2);
      s = LatLng(c.latitude - 0.4, c.longitude - 0.6);
      n = LatLng(c.latitude + 0.4, c.longitude + 0.6);
    }
    const fields =
        '{incidents{type,geometry{type,coordinates},properties{iconCategory,magnitudeOfDelay,events{description},from,to,delay}}}';
    final j = await _get(Uri.https('api.tomtom.com', '/traffic/services/5/incidentDetails', {
      'key': _key,
      'bbox': '${s.longitude},${s.latitude},${n.longitude},${n.latitude}',
      'fields': fields,
      'language': 'en-GB',
      'timeValidityFilter': 'present',
    }));
    final list = (j?['incidents'] as List?) ?? [];
    final out = <Incident>[];
    for (final e in list) {
      final m = e as Map;
      final g = m['geometry'] as Map;
      final coords = g['coordinates'] as List;
      List first;
      if (g['type'] == 'Point') {
        first = coords;
      } else {
        first = coords.isNotEmpty ? coords.first as List : const [0, 0];
      }
      final pr = m['properties'] as Map;
      final ev = (pr['events'] as List?) ?? [];
      final cat = ((pr['iconCategory'] ?? 0) as num).toInt();
      out.add(Incident(
        LatLng((first[1] as num).toDouble(), (first[0] as num).toDouble()),
        _incidentTitle(cat, ev.isNotEmpty ? ((ev.first as Map)['description'] ?? '').toString() : ''),
        from: (pr['from'] ?? '').toString(),
        to: (pr['to'] ?? '').toString(),
        delaySeconds: ((pr['delay'] ?? 0) as num).toInt(),
        category: cat,
        magnitude: ((pr['magnitudeOfDelay'] ?? 0) as num).toInt(),
      ));
    }
    return out;
  }

  static String _incidentTitle(int cat, String desc) {
    final ro = switch (cat) {
      1 => 'Accident',
      2 => 'Ceață',
      3 => 'Condiții periculoase',
      4 => 'Ploaie',
      5 => 'Polei',
      6 => 'Ambuteiaj',
      7 => 'Bandă închisă',
      8 => 'Drum închis',
      9 => 'Lucrări',
      10 => 'Vânt',
      11 => 'Inundație',
      14 => 'Vehicul defect',
      _ => 'Incident',
    };
    return desc.isEmpty ? ro : '$ro · $desc';
  }
}
