import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/config.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../services/geo_api.dart';
import '../services/location.dart';
import '../services/navigator.dart';
import '../services/cloud.dart';
import '../services/compass.dart';
import '../services/road_warner.dart';
import '../widgets/map_pins.dart';
import '../widgets/spot_sheet.dart';
import 'chat_screen.dart';
import 'place_editor.dart';
import 'search_screen.dart';

/// Ecranul principal: harta, căutarea, traseele și navigația.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  static final GlobalKey<MapScreenState> globalKey = GlobalKey<MapScreenState>();

  @override
  State<MapScreen> createState() => MapScreenState();
}

class MapScreenState extends State<MapScreen> with TickerProviderStateMixin {
  final _map = MapController();
  bool _ready = false;
  bool _follow = true;

  Spot? _target;
  List<RouteOption> _options = [];
  final List<Spot> _stops = [];
  String _mode = 'car';
  int _chosen = 0;
  bool _loadingRoutes = false;

  List<Incident> _incidents = [];
  List<Spot> _pois = [];
  PoiCategory? _poiCat;
  String _poiQuery = '';
  Timer? _incTimer;
  Timer? _cameraDebounce;

  LocationHub get loc => LocationHub.i;
  TurnByTurn get nav => TurnByTurn.i;

  static const _fallbackCenter = LatLng(48.8586, 8.2073); // Rastatt

  @override
  void initState() {
    super.initState();
    loc.addListener(_onLocation);
    nav.addListener(_onNav);
    Store.i.addListener(_rebuild);
    Cloud.i.addListener(_rebuild);
    CompassHub.i.retain();
    CompassHub.i.addListener(_onCompass);
    _incTimer = Timer.periodic(const Duration(minutes: 3), (_) => _loadIncidents());
  }

  @override
  void dispose() {
    loc.removeListener(_onLocation);
    nav.removeListener(_onNav);
    Store.i.removeListener(_rebuild);
    Cloud.i.removeListener(_rebuild);
    CompassHub.i.removeListener(_onCompass);
    CompassHub.i.release();
    _incTimer?.cancel();
    _cameraDebounce?.cancel();
    _camAnim?.dispose();
    super.dispose();
  }

  /// Straturile hărții se recalculează doar când se schimbă datele, nu la fiecare secundă de GPS.
  bool _dirty = true;
  List<Polyline> _cachedLines = const [];
  List<Marker> _cachedMarkers = const [];
  Object? _lastRoute;
  bool _lastActive = false;

  void _rebuild() {
    _dirty = true;
    if (mounted) setState(() {});
  }

  @override
  void setState(VoidCallback fn) {
    _dirty = true;
    super.setState(fn);
  }

  void _onNav() {
    if (!mounted) return;
    if (!identical(nav.route, _lastRoute) || nav.active != _lastActive) {
      _lastRoute = nav.route;
      _lastActive = nav.active;
      _rebuild();
    }
  }

  void _onLocation() {
    if (!mounted) return;
    final here = loc.here;
    if (here != null && _ready && (_follow || nav.active)) {
      final z = nav.active ? _navZoom() : math.max(_map.camera.zoom, 14.0);
      if (nav.active && loc.heading >= 0) {
        _animateCamera(_ahead(here, loc.heading), z, -loc.heading);
      } else {
        _animateCamera(here, z, _map.camera.rotation);
      }
    }
  }

  AnimationController? _camAnim;
  bool _compassMode = false;

  /// Modul busolă: harta se rotește după direcția telefonului.
  void _onCompass() {
    if (!_compassMode || nav.active || !_ready) return;
    _map.rotate(-CompassHub.i.heading);
  }

  void _openCompass() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListenableBuilder(
                listenable: CompassHub.i,
                builder: (_, __) {
                  final h = CompassHub.i.heading;
                  return Column(children: [
                    Text('${h.round()}° ${CompassHub.cardinal(h)}',
                        style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: -1)),
                    const SizedBox(height: 12),
                    CompassDial(heading: h, size: 230),
                  ]);
                },
              ),
              if (!CompassHub.i.available)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Telefonul nu are senzor de busolă.', style: TextStyle(color: HM.alert)),
                ),
              const SizedBox(height: 14),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Harta se rotește după telefon', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Vezi încotro ești întors, ca pe o busolă'),
                value: _compassMode,
                onChanged: (v) {
                  set(() => _compassMode = v);
                  if (!v && _ready) _map.rotate(0);
                },
              ),
              OutlinedButton.icon(
                onPressed: () {
                  set(() => _compassMode = false);
                  if (_ready) _map.rotate(0);
                  Navigator.pop(ctx);
                },
                icon: const Icon(Icons.north_rounded),
                label: const Text('Nordul sus'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// Mișcare lină a camerei, în loc de salturi.
  void _animateCamera(LatLng to, double zoom, double rotation, {int ms = 950}) {
    if (!_ready) return;
    _camAnim?.stop();
    _camAnim?.dispose();
    final from = _map.camera.center;
    final z0 = _map.camera.zoom;
    final r0 = _map.camera.rotation;
    var dr = rotation - r0;
    while (dr > 180) {
      dr -= 360;
    }
    while (dr < -180) {
      dr += 360;
    }
    final c = AnimationController(vsync: this, duration: Duration(milliseconds: ms));
    _camAnim = c;
    final curve = CurvedAnimation(parent: c, curve: Curves.easeOutCubic);
    c.addListener(() {
      final t = curve.value;
      _map.moveAndRotate(
        LatLng(from.latitude + (to.latitude - from.latitude) * t, from.longitude + (to.longitude - from.longitude) * t),
        z0 + (zoom - z0) * t,
        r0 + dr * t,
      );
    });
    c.forward();
  }

  double _navZoom() {
    if (nav.mode != 'car') return 17.2;
    final v = loc.speedKmh;
    if (v > 100) return 14.2;
    if (v > 60) return 15.2;
    return 16.4;
  }

  /// Ținem mașina în treimea de jos a ecranului în timpul navigației.
  LatLng _ahead(LatLng p, double heading) {
    final d = loc.speedKmh > 60 ? 260.0 : 120.0;
    return const Distance().offset(p, d, heading);
  }

  // ------------------------------------------------------------ acțiuni publice

  void focus(LatLng p, {double zoom = 15}) {
    _follow = false;
    if (_ready) _map.move(p, zoom);
  }

  Future<void> planTo(Spot s) async {
    setState(() {
      _target = s;
      _options = [];
      _chosen = 0;
      _stops.clear();
      _mode = 'car';
    });
    focus(s.point);
  }

  // ------------------------------------------------------------ trasee

  Future<void> _computeRoutes() async {
    final t = _target;
    final here = loc.here;
    if (t == null) return;
    if (here == null) {
      _toast('Aștept locația GPS…');
      return;
    }
    setState(() => _loadingRoutes = true);
    final opts = await GeoApi.routes(here, t.point, heading: loc.heading, via: _stops.map((e) => e.point).toList(), mode: _mode);
    if (!mounted) return;
    setState(() {
      _options = opts;
      _chosen = 0;
      _loadingRoutes = false;
    });
    if (opts.isEmpty) {
      _toast('Nu am putut calcula traseul. Verifică internetul.');
      return;
    }
    final all = opts.expand((o) => o.points).toList();
    _follow = false;
    _map.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(all),
      padding: const EdgeInsets.fromLTRB(40, 140, 40, 330),
    ));
  }

  Future<void> _startNav() async {
    final t = _target;
    if (t == null || _options.isEmpty) return;
    HapticFeedback.mediumImpact();
    _follow = true;
    await nav.start(t, _options[_chosen], via: [..._stops], mode: _mode);
    setState(() {
      _options = [];
    });
  }

  void _endNav() {
    nav.stop();
    _map.rotate(0);
    setState(() {
      _target = null;
    });
  }

  void _clearTarget() {
    setState(() {
      _target = null;
      _options = [];
    });
  }

  /// Fișa unui loc: Pornește / Adaugă oprire / Salvează.
  Future<void> openSpot(Spot s) async {
    final canStop = nav.active || _target != null;
    final action = await SpotSheet.show(context, s, canAddStop: canStop);
    if (!mounted || action == null) return;
    switch (action) {
      case SpotAction.go:
        if (nav.active) nav.stop();
        await planTo(s);
        await _computeRoutes();
        if (_options.isNotEmpty) await _startNav();
      case SpotAction.stop:
        await addStop(s);
      case SpotAction.save:
        await PlaceEditor.open(
            context, SavedPlace(id: newId(), name: s.name, address: s.address, point: s.point, by: AppConfig.driverName));
    }
  }

  Future<void> addStop(Spot s) async {
    if (nav.active) {
      final ok = await nav.addStop(s);
      _toast(ok ? 'Oprire adăugată: ${s.name}' : 'Nu am putut adăuga oprirea.');
      return;
    }
    if (_target == null) {
      await planTo(s);
      await _computeRoutes();
      return;
    }
    setState(() => _stops.add(s));
    await _computeRoutes();
    _toast('Oprire adăugată: ${s.name}');
  }

  bool _tapBusy = false;

  /// Atingi un magazin, o benzinărie... pe hartă: se deschide fișa lui.
  Future<void> _tapMap(LatLng p) async {
    if (_tapBusy || nav.active) return;
    _tapBusy = true;
    try {
      final poi = await GeoApi.poiAt(p);
      if (!mounted) return;
      if (poi != null) {
        await openSpot(poi);
      }
    } finally {
      _tapBusy = false;
    }
  }

  // ------------------------------------------------------------ trafic & POI

  Future<void> _loadIncidents() async {
    if (!_ready || !AppConfig.incidentsOn || !AppConfig.hasTomTom || _map.camera.zoom < 8.5) {
      if (_incidents.isNotEmpty) setState(() => _incidents = []);
      return;
    }
    final b = _map.camera.visibleBounds;
    final inc = await GeoApi.incidents(b.southWest, b.northEast);
    if (mounted) setState(() => _incidents = inc);
  }

  Future<void> _searchAround(String q) async {
    final center = loc.here ?? (_ready ? _map.camera.center : _fallbackCenter);
    setState(() {
      _poiCat = null;
      _poiQuery = q;
      _pois = [];
      _target = null;
      _options = [];
    });
    final res = await GeoApi.searchAround(q, center);
    if (!mounted) return;
    setState(() => _pois = res);
    if (res.isEmpty) {
      _toast('Nimic găsit pentru „$q” în jur.');
      return;
    }
    _follow = false;
    _map.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds.fromPoints([...res.take(25).map((e) => e.point), center]),
      padding: const EdgeInsets.fromLTRB(50, 170, 50, 150),
    ));
  }

  void _resultsList() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
          child: ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: _pois.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, k) {
              final p = _pois[k];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(Icons.place_rounded, color: HM.info),
                title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  [if (p.openNow == true) 'Deschis', if (p.openNow == false) 'Închis', p.address].where((e) => e.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: p.distanceMeters == null ? null : Text(fmtDistance(p.distanceMeters!)),
                onTap: () {
                  Navigator.pop(ctx);
                  openSpot(p);
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _showCategory(PoiCategory c) async {
    if (_poiCat == c) {
      setState(() {
        _poiCat = null;
        _pois = [];
      });
      return;
    }
    setState(() {
      _poiCat = c;
      _poiQuery = '';
    });
    List<Spot> res;
    final route = nav.active ? nav.route : (_options.isNotEmpty ? _options[_chosen] : null);
    if (route != null) {
      res = await GeoApi.alongRoute(c, route.points);
    } else {
      final center = _ready ? _map.camera.center : (loc.here ?? _fallbackCenter);
      res = await GeoApi.nearbyCategory(c, center);
    }
    if (!mounted || _poiCat != c) return;
    setState(() => _pois = res);
    if (res.isEmpty) {
      _toast('Nimic găsit în zonă.');
    } else if (!nav.active) {
      _follow = false;
      _map.fitCamera(CameraFit.bounds(
        bounds: LatLngBounds.fromPoints([...res.map((e) => e.point), if (loc.here != null) loc.here!]),
        padding: const EdgeInsets.fromLTRB(50, 170, 50, 120),
      ));
    }
  }

  // ------------------------------------------------------------ raportare

  Future<void> _report(LatLng p) async {
    HapticFeedback.selectionClick();
    final choice = await showModalBottomSheet<Object>(
      context: context,
      builder: (ctx) => _ReportSheet(point: p),
    );
    if (!mounted || choice == null) return;
    if (choice is AlertKind) {
      Store.i.addAlert(RoadAlert(
        id: newId(),
        kind: choice,
        point: p,
        by: AppConfig.driverName,
        at: DateTime.now(),
      ));
      _toast('${choice.label} raportat. Dispare singur după ${_hours(choice.lifetime)}.');
    } else if (choice == 'place') {
      final addr = await GeoApi.reverse(p);
      if (!mounted) return;
      await PlaceEditor.open(context, SavedPlace(id: newId(), name: '', address: addr, point: p, by: AppConfig.driverName));
    } else if (choice == 'go') {
      final addr = await GeoApi.reverse(p);
      await planTo(Spot(addr.isEmpty ? 'Punct pe hartă' : addr, '', p));
      await _computeRoutes();
    }
  }

  String _hours(Duration d) => d.inHours >= 48 ? '${d.inDays} zile' : (d.inHours == 1 ? 'o oră' : '${d.inHours} ore');

  void _toast(String s) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s)));
  }

  // ------------------------------------------------------------ UI

  String _tilesKey = '';
  List<Widget> _tilesCache = const [];

  /// Straturile de hartă se creează o singură dată pe stil, ca să nu se reîncarce.
  List<Widget> _tiles() {
    final k = '${AppConfig.effectiveStyle}|${AppConfig.trafficOn}|${AppConfig.hasTomTom}';
    if (k != _tilesKey) {
      _tilesKey = k;
      _tilesCache = _tileLayers();
    }
    return _tilesCache;
  }

  List<Widget> _tileLayers() {
    final key = AppConfig.tomtomKey;
    final style = AppConfig.effectiveStyle;
    final layers = <Widget>[];
    if (key.isNotEmpty) {
      // Plăci de 512 px: de două ori mai clare pe ecranele de telefon, la același număr de descărcări.
      const hd = TileDisplay.fadeIn(duration: Duration(milliseconds: 90));
      if (style == 'sat') {
        layers.add(TileLayer(
          urlTemplate: 'https://api.tomtom.com/map/1/tile/sat/main/{z}/{x}/{y}.jpg?key=$key',
          userAgentPackageName: 'com.hartamea.hartamea',
          maxNativeZoom: 19,
          keepBuffer: 4,
          panBuffer: 1,
          tileDisplay: hd,
        ));
        layers.add(TileLayer(
          urlTemplate: 'https://api.tomtom.com/map/1/tile/hybrid/main/{z}/{x}/{y}.png?key=$key&tileSize=512',
          userAgentPackageName: 'com.hartamea.hartamea',
          tileDimension: 512,
          zoomOffset: -1,
          maxNativeZoom: 21,
          keepBuffer: 4,
          panBuffer: 1,
          tileDisplay: hd,
        ));
      } else {
        layers.add(TileLayer(
          urlTemplate:
              'https://api.tomtom.com/map/1/tile/basic/${style == 'night' ? 'night' : 'main'}/{z}/{x}/{y}.png?key=$key&tileSize=512',
          userAgentPackageName: 'com.hartamea.hartamea',
          tileDimension: 512,
          zoomOffset: -1,
          maxNativeZoom: 21,
          keepBuffer: 4,
          panBuffer: 1,
          tileDisplay: hd,
        ));
      }
      if (AppConfig.trafficOn) {
        layers.add(TileLayer(
          urlTemplate:
              'https://api.tomtom.com/traffic/map/4/tile/flow/${style == 'night' ? 'relative0-dark' : 'relative0'}/{z}/{x}/{y}.png?key=$key&thickness=8&tileSize=512',
          userAgentPackageName: 'com.hartamea.hartamea',
          tileDimension: 512,
          zoomOffset: -1,
          maxNativeZoom: 21,
          keepBuffer: 4,
          panBuffer: 1,
          tileDisplay: hd,
        ));
      }
    } else {
      layers.add(TileLayer(
        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        userAgentPackageName: 'com.hartamea.hartamea',
        maxNativeZoom: 19,
        tileBuilder: style == 'day' ? null : darkModeTileBuilder,
      ));
    }
    return layers;
  }

  List<Polyline> _lines() {
    final out = <Polyline>[];
    for (final r in Store.i.rides) {
      if (r.path.length > 1) {
        out.add(Polyline(
          points: r.path,
          strokeWidth: 6,
          color: HM.crew,
          borderStrokeWidth: 2.5,
          borderColor: const Color(0xFF0B6B3A),
        ));
      }
    }
    if (!nav.active) {
      for (var k = 0; k < _options.length; k++) {
        if (k == _chosen) continue;
        out.add(Polyline(
          points: _options[k].points,
          strokeWidth: 6,
          color: HM.altRoute,
          borderStrokeWidth: 2,
          borderColor: HM.asphalt,
        ));
      }
      if (_options.isNotEmpty) out.add(_routeLine(_options[_chosen].points, _mode, 7));
    } else if (nav.route != null) {
      out.add(_routeLine(nav.route!.points, nav.mode, 9));
    }
    return out;
  }

  /// Pe jos: buline albastre ca în Google Maps. Cu mașina: linie plină.
  Polyline _routeLine(List<LatLng> pts, String mode, double w) {
    if (mode == 'pedestrian') {
      return Polyline(
        points: pts,
        strokeWidth: w,
        color: HM.info,
        pattern: StrokePattern.dotted(spacingFactor: 1.6),
      );
    }
    return Polyline(points: pts, strokeWidth: w, color: HM.signal, borderStrokeWidth: w / 3, borderColor: HM.signalDeep);
  }

  List<Marker> _markers() {
    final m = <Marker>[];
    for (final r in Store.i.rides) {
      m.add(Marker(
        point: r.from.point,
        width: 150,
        height: 66,
        alignment: Alignment.topCenter,
        child: RideFlag(title: fmtClock(r.when), subtitle: r.driver.isEmpty ? 'Start' : r.driver, start: true),
      ));
      m.add(Marker(
        point: r.to.point,
        width: 150,
        height: 66,
        alignment: Alignment.topCenter,
        child: RideFlag(title: r.to.name, subtitle: 'Predare', start: false),
      ));
    }
    for (final p in Store.i.places) {
      m.add(Marker(
        point: p.point,
        width: 40,
        height: 46,
        alignment: Alignment.topCenter,
        child: GestureDetector(onTap: () => _openPlace(p), child: const PlacePin()),
      ));
    }
    if (_ready && _map.camera.zoom >= 8.5) {
      for (final i in _visibleIncidents()) {
        m.add(Marker(
          point: i.point,
          width: 22,
          height: 22,
          child: GestureDetector(onTap: () => _showIncident(i), child: RoundBadge(icon: i.icon, color: i.color, size: 22)),
        ));
      }
    }
    for (final a in Store.i.alerts) {
      m.add(Marker(
        point: a.point,
        width: 28,
        height: 28,
        child: GestureDetector(onTap: () => _showAlert(a), child: RoundBadge(icon: a.kind.icon, color: a.kind.color, size: 28)),
      ));
    }
    for (final s in _pois) {
      m.add(Marker(
        point: s.point,
        width: 26,
        height: 26,
        child: GestureDetector(
          onTap: () => openSpot(s),
          child: RoundBadge(icon: _poiCat != null ? poiIcon(_poiCat!.icon) : Icons.place_rounded, color: HM.info, size: 26),
        ),
      ));
    }
    for (final mem in Cloud.i.members.values) {
      if (mem.point == null || mem.age > const Duration(hours: 12)) continue;
      m.add(Marker(
        point: mem.point!,
        width: 120,
        height: 72,
        alignment: Alignment.center,
        child: GestureDetector(onTap: () => _openMember(mem), child: MemberPin(m: mem, style: AppConfig.vehicle)),
      ));
    }
    final stops = nav.active ? nav.stops : _stops;
    for (var k = 0; k < stops.length; k++) {
      m.add(Marker(
        point: stops[k].point,
        width: 26,
        height: 26,
        child: Container(
          decoration: BoxDecoration(color: HM.signal, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
          alignment: Alignment.center,
          child: Text('${k + 1}', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 12)),
        ),
      ));
    }
    if (_target != null && !nav.active) {
      m.add(Marker(
        point: _target!.point,
        width: 44,
        height: 52,
        alignment: Alignment.topCenter,
        child: const DestinationPin(),
      ));
    }
    if (nav.active && nav.destination != null) {
      m.add(Marker(point: nav.destination!.point, width: 44, height: 52, alignment: Alignment.topCenter, child: const DestinationPin()));
    }
    return m;
  }

  void _openMember(Member mem) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Initials(name: mem.name, color: mem.live ? HM.crew : HM.textDim, size: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(mem.name, style: Theme.of(ctx).textTheme.headlineSmall),
                  Text(
                    [
                      mem.live ? (mem.speedKmh > 8 ? 'în mers, ${mem.speedKmh.round()} km/h' : 'oprit') : 'văzut acum ${mem.age.inMinutes < 60 ? '${mem.age.inMinutes} min' : '${mem.age.inHours} h'}',
                      if (loc.here != null) '${fmtDistance(meters(loc.here!, mem.point!))} de tine',
                    ].join(' · '),
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ]),
              ),
            ]),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await Cloud.i.ring(mem.uid);
                    _toast('L-ai strigat pe ${mem.name}.');
                  },
                  icon: const Icon(Icons.notifications_active_rounded, color: HM.jam),
                  label: const Text('Clopoțel'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    ChatScreen.open(context, chat: Cloud.i.chatWith(mem.uid), title: mem.name, otherUid: mem.uid);
                  },
                  icon: const Icon(Icons.chat_bubble_rounded, color: HM.signal),
                  label: const Text('Mesaj'),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                planTo(Spot(mem.name, 'Coleg', mem.point!)).then((_) => _computeRoutes());
              },
              icon: const Icon(Icons.navigation_rounded),
              label: const Text('Du-mă la el'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            ),
          ]),
        ),
      ),
    );
  }

  /// Cel mult 40 de incidente, cele mai apropiate de centru sau de traseu.
  List<Incident> _visibleIncidents() {
    if (_incidents.isEmpty) return const [];
    final route = nav.active ? nav.route : (_options.isNotEmpty ? _options[_chosen] : null);
    Iterable<Incident> list = _incidents;
    if (route != null && route.points.length > 1) {
      final step = math.max(1, route.points.length ~/ 200);
      final sample = [for (var k = 0; k < route.points.length; k += step) route.points[k]];
      list = list.where((i) => sample.any((p) => meters(p, i.point) < 400));
    }
    final c = _map.camera.center;
    final sorted = list.toList()..sort((a, b) => meters(c, a.point).compareTo(meters(c, b.point)));
    return sorted.take(40).toList();
  }

  void _openPlace(SavedPlace p) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => PlaceCard(
        place: p,
        onGo: () {
          Navigator.pop(ctx);
          planTo(Spot(p.name, p.address, p.point)).then((_) => _computeRoutes());
        },
        onEdit: () {
          Navigator.pop(ctx);
          PlaceEditor.open(context, p);
        },
      ),
    );
  }

  void _showIncident(Incident i) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            RoundBadge(icon: i.icon, color: i.color, size: 40),
            const SizedBox(width: 14),
            Expanded(child: Text(i.title, style: Theme.of(ctx).textTheme.titleLarge)),
          ]),
          const SizedBox(height: 14),
          if (i.from.isNotEmpty || i.to.isNotEmpty) Text('${i.from}  →  ${i.to}', style: Theme.of(ctx).textTheme.bodyMedium),
          if (i.delaySeconds > 0) ...[
            const SizedBox(height: 6),
            Text('Întârziere: +${fmtDuration(i.delaySeconds)}', style: const TextStyle(color: HM.jam, fontWeight: FontWeight.w700)),
          ],
        ]),
      ),
    );
  }

  void _showAlert(RoadAlert a) {
    final ago = DateTime.now().difference(a.at).inMinutes;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            RoundBadge(icon: a.kind.icon, color: a.kind.color, size: 40),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a.kind.label, style: Theme.of(ctx).textTheme.titleLarge),
                Text(
                  '${a.by.isEmpty ? 'Raportat' : 'De la ${a.by}'} · acum ${ago < 60 ? '$ago min' : '${ago ~/ 60} h'}',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ]),
            ),
          ]),
          if (a.note.isNotEmpty) ...[const SizedBox(height: 12), Text(a.note)],
          const SizedBox(height: 18),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  Store.i.removeAlert(a.id);
                  Navigator.pop(ctx);
                },
                icon: const Icon(Icons.check_rounded),
                label: const Text('Nu mai e acolo'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  Future<void> _openLayers() async {
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Widget style(String id, String label, IconData icon) {
          final on = AppConfig.mapStyle == id;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                AppConfig.mapStyle = id;
                set(() {});
                setState(() {});
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 78,
                decoration: BoxDecoration(
                  color: on ? HM.signal.withValues(alpha: 0.14) : HM.surfaceHigh,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: on ? HM.signal : HM.line, width: on ? 1.6 : 1),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, color: on ? HM.signal : HM.textDim),
                  const SizedBox(height: 6),
                  Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: on ? HM.signal : HM.text)),
                ]),
              ),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 26),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Hartă', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 14),
            Row(children: [
              style('auto', 'Automat', Icons.brightness_auto_rounded),
              const SizedBox(width: 10),
              style('night', 'Noapte', Icons.dark_mode_rounded),
              const SizedBox(width: 10),
              style('day', 'Zi', Icons.light_mode_rounded),
              const SizedBox(width: 10),
              style('sat', 'Satelit', Icons.satellite_alt_rounded),
            ]),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Trafic live'),
              subtitle: const Text('Culori pe drumuri: verde, galben, roșu'),
              value: AppConfig.trafficOn,
              onChanged: (v) {
                AppConfig.trafficOn = v;
                set(() {});
                setState(() {});
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Incidente TomTom'),
              subtitle: const Text('Accidente, lucrări, drumuri închise'),
              value: AppConfig.incidentsOn,
              onChanged: (v) {
                AppConfig.incidentsOn = v;
                set(() {});
                _loadIncidents();
              },
            ),
            if (!AppConfig.hasTomTom)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Adaugă cheia TomTom în Setări ca să pornești traficul.',
                    style: TextStyle(color: HM.jam, fontSize: 12.5)),
              ),
          ]),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final navigating = nav.active;
    HM.lightMap = AppConfig.effectiveStyle != 'night';
    if (_dirty) {
      _cachedLines = _lines();
      _cachedMarkers = _markers();
      _dirty = false;
    }
    return Scaffold(
      body: Stack(children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: loc.here ?? _fallbackCenter,
            initialZoom: 13,
            minZoom: 3,
            maxZoom: 20,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all,
              pinchZoomThreshold: 0.2,
              rotationThreshold: 18,
            ),
            backgroundColor: HM.asphalt,
            onMapReady: () {
              _ready = true;
              _loadIncidents();
            },
            onLongPress: (_, p) => _report(p),
            onTap: (_, p) => _tapMap(p),
            onPositionChanged: (camera, hasGesture) {
              if (hasGesture && _follow && !navigating) setState(() => _follow = false);
              _cameraDebounce?.cancel();
              _cameraDebounce = Timer(const Duration(milliseconds: 900), _loadIncidents);
            },
          ),
          children: [
            ..._tiles(),
            PolylineLayer(polylines: _cachedLines),
            MarkerLayer(markers: _cachedMarkers, rotate: true),
            ListenableBuilder(
              listenable: Listenable.merge([loc, CompassHub.i]),
              builder: (_, __) => loc.here == null
                  ? const SizedBox.shrink()
                  : MarkerLayer(markers: [
                      Marker(
                        point: loc.here!,
                        width: 64,
                        height: 64,
                        child: MePuck(
                          heading: (loc.speedKmh > 6 && loc.heading >= 0) ? loc.heading : CompassHub.i.heading,
                          navigating: nav.active,
                          style: AppConfig.vehicle,
                        ),
                      ),
                    ]),
            ),
            RichAttributionWidget(
              alignment: AttributionAlignment.bottomLeft,
              showFlutterMapAttribution: false,
              attributions: [
                TextSourceAttribution(AppConfig.hasTomTom ? '© TomTom' : '© OpenStreetMap'),
              ],
            ),
          ],
        ),

        // Bara de sus
        if (!navigating)
          Positioned(
            left: 14,
            right: 14,
            top: top + 10,
            child: Column(children: [
              _SearchPill(
                onTap: () async {
                  final s = await SearchScreen.pick(context);
                  if (s == null) return;
                  if (s.category == '__query__') {
                    await _searchAround(s.name);
                  } else {
                    await planTo(s);
                    await _computeRoutes();
                  }
                },
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: poiCategories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, k) {
                    final c = poiCategories[k];
                    final on = _poiCat == c;
                    return _Chip(label: c.label, icon: poiIcon(c.icon), on: on, onTap: () => _showCategory(c));
                  },
                ),
              ),
            ]),
          ),

        if (navigating)
          Positioned(
            left: 12,
            right: 12,
            top: top + 8,
            child: ListenableBuilder(listenable: nav, builder: (_, __) => _NavBanner(nav: nav)),
          ),

        Positioned(
          left: 12,
          right: 12,
          top: top + (navigating ? 112 : 122),
          child: ListenableBuilder(
            listenable: RoadWarner.i,
            builder: (_, __) {
              final w = RoadWarner.i;
              if (w.askAbout != null) return _AskCard(h: w.askAbout!);
              if (w.current != null) return _HazardCard(h: w.current!, onClose: w.dismiss);
              return const SizedBox.shrink();
            },
          ),
        ),

        // Butoane dreapta
        Positioned(
          right: 14,
          bottom: (_target != null && !navigating) ? 352 : (navigating ? 140 : 28),
          child: Column(children: [
            Material(
              color: HM.panel,
              elevation: 8,
              shadowColor: HM.panelShadow,
              shape: CircleBorder(side: BorderSide(color: HM.panelLine)),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _openCompass,
                child: SizedBox(
                  width: 50,
                  height: 50,
                  child: Center(
                    child: StreamBuilder<MapEvent>(
                      stream: _map.mapEventStream,
                      builder: (_, __) => CompassNeedle(mapRotation: _ready ? _map.camera.rotation : 0),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            _RoundBtn(icon: Icons.layers_rounded, onTap: _openLayers),
            const SizedBox(height: 10),
            _RoundBtn(
              icon: Icons.campaign_rounded,
              color: HM.jam,
              onTap: () => _report(loc.here ?? (_ready ? _map.camera.center : _fallbackCenter)),
            ),
            const SizedBox(height: 10),
            _RoundBtn(
              icon: _follow ? Icons.navigation_rounded : Icons.my_location_rounded,
              color: _follow ? HM.signal : HM.text,
              onTap: () {
                setState(() => _follow = true);
                if (loc.here != null) _map.move(loc.here!, math.max(_map.camera.zoom, 15));
                if (!navigating) _map.rotate(0);
              },
            ),
          ]),
        ),

        Positioned(
          left: 14,
          bottom: navigating ? 140 : 28,
          child: ListenableBuilder(
            listenable: loc,
            builder: (_, __) => loc.speedKmh > 3 ? _Speed(kmh: loc.speedKmh) : const SizedBox.shrink(),
          ),
        ),

        if (_pois.isNotEmpty && _target == null && !navigating)
          Positioned(
            left: 12,
            right: 80,
            bottom: 26,
            child: Material(
              color: HM.panel,
              elevation: 8,
              shadowColor: HM.panelShadow,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: _resultsList,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Row(children: [
                    Icon(Icons.list_rounded, color: HM.info),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${_pois.length} rezultate${_poiQuery.isNotEmpty ? ' · $_poiQuery' : (_poiCat != null ? ' · ${_poiCat!.label}' : '')}',
                        style: TextStyle(fontWeight: FontWeight.w800, color: HM.panelText),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: HM.panelDim),
                      onPressed: () => setState(() {
                        _pois = [];
                        _poiCat = null;
                        _poiQuery = '';
                      }),
                    ),
                  ]),
                ),
              ),
            ),
          ),

        // Panouri de jos
        if (_target != null && !navigating)
          Align(
            alignment: Alignment.bottomCenter,
            child: _RoutePanel(
              target: _target!,
              options: _options,
              chosen: _chosen,
              loading: _loadingRoutes,
              onChoose: (k) => setState(() => _chosen = k),
              mode: _mode,
              onMode: (m) {
                setState(() => _mode = m);
                _computeRoutes();
              },
              onRoutes: _computeRoutes,
              onStart: _startNav,
              onClose: _clearTarget,
              onSave: () => PlaceEditor.open(
                context,
                SavedPlace(id: newId(), name: _target!.name, address: _target!.address, point: _target!.point, by: AppConfig.driverName),
              ),
            ),
          ),

        if (navigating)
          Align(
            alignment: Alignment.bottomCenter,
            child: ListenableBuilder(listenable: nav, builder: (_, __) => _NavFooter(nav: nav, onEnd: _endNav)),
          ),
      ]),
    );
  }
}

// ======================================================================== widgets

class _SearchPill extends StatelessWidget {
  final VoidCallback onTap;
  _SearchPill({required this.onTap});
  @override
  Widget build(BuildContext context) {
    final name = AppConfig.driverName;
    return Material(
      color: HM.panel,
      elevation: 10,
      shadowColor: HM.panelShadow,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          height: 56,
          padding: EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: HM.panelLine)),
          child: Row(children: [
            Icon(Icons.search_rounded, color: HM.signal),
            SizedBox(width: 12),
            Expanded(
              child: Text('Unde mergi?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: HM.panelDim)),
            ),
            Initials(name: name.isEmpty ? '?' : name, color: HM.signal, size: 34),
          ]),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool on;
  final VoidCallback onTap;
  _Chip({required this.label, required this.icon, required this.on, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: on ? HM.info : HM.panel.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? HM.info : HM.panelLine),
        ),
        child: Row(children: [
          Icon(icon, size: 16, color: on ? Colors.black : HM.info),
          SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? Colors.black : HM.panelText)),
        ]),
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color? color;
  _RoundBtn({required this.icon, required this.onTap, this.color});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: HM.panel,
      elevation: 8,
      shadowColor: HM.panelShadow,
      shape: CircleBorder(side: BorderSide(color: HM.panelLine)),
      child: InkWell(
        customBorder: CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 50, height: 50, child: Icon(icon, color: color ?? HM.panelText)),
      ),
    );
  }
}

class _Speed extends StatelessWidget {
  final double kmh;
  _Speed({required this.kmh});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 62,
      height: 62,
      decoration: BoxDecoration(
        color: HM.panel,
        shape: BoxShape.circle,
        border: Border.all(color: HM.panelLine, width: 1.2),
        boxShadow: [BoxShadow(color: HM.panelShadow, blurRadius: 12)],
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('${kmh.round()}', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, height: 1)),
        Text('km/h', style: TextStyle(fontSize: 10, color: HM.panelDim, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class _RoutePanel extends StatelessWidget {
  final Spot target;
  final List<RouteOption> options;
  final int chosen;
  final bool loading;
  final ValueChanged<int> onChoose;
  final String mode;
  final ValueChanged<String> onMode;
  final VoidCallback onRoutes;
  final VoidCallback onStart;
  final VoidCallback onClose;
  final VoidCallback onSave;
  _RoutePanel({
    required this.target,
    required this.options,
    required this.chosen,
    required this.loading,
    required this.onChoose,
    required this.mode,
    required this.onMode,
    required this.onRoutes,
    required this.onStart,
    required this.onClose,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Container(
      margin: EdgeInsets.fromLTRB(10, 0, 10, 10),
      padding: EdgeInsets.fromLTRB(18, 16, 18, 16 + bottom * 0.3),
      decoration: BoxDecoration(
        color: HM.panel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: HM.panelLine),
        boxShadow: [BoxShadow(color: Colors.black87, blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(target.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleLarge?.copyWith(color: HM.panelText)),
              if (target.address.isNotEmpty)
                Text(target.address, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: HM.panelDim)),
            ]),
          ),
          IconButton(onPressed: onSave, icon: Icon(Icons.bookmark_add_outlined, color: HM.panelText), tooltip: 'Salvează locul'),
          IconButton(onPressed: onClose, icon: Icon(Icons.close_rounded, color: HM.panelText)),
        ]),
        SizedBox(height: 10),
        Row(children: [
          for (final m in [('car', Icons.directions_car_rounded, 'Mașină'), ('pedestrian', Icons.directions_walk_rounded, 'Pe jos'), ('bicycle', Icons.directions_bike_rounded, 'Bicicletă')])
            Padding(
              padding: EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => onMode(m.$1),
                child: AnimatedContainer(
                  duration: Duration(milliseconds: 150),
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: mode == m.$1 ? HM.signal : HM.panelHigh,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(m.$2, size: 18, color: mode == m.$1 ? Colors.black : HM.panelText),
                    SizedBox(width: 6),
                    Text(m.$3, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: mode == m.$1 ? Colors.black : HM.panelText)),
                  ]),
                ),
              ),
            ),
        ]),
        SizedBox(height: 12),
        if (loading)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 22),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (options.isEmpty)
          FilledButton.icon(
            onPressed: onRoutes,
            icon: Icon(Icons.alt_route_rounded),
            label: Text('Arată traseele'),
            style: FilledButton.styleFrom(minimumSize: Size.fromHeight(52)),
          )
        else ...[
          SizedBox(
            height: 102,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: options.length,
              separatorBuilder: (_, __) => SizedBox(width: 10),
              itemBuilder: (_, k) => _RouteCard(option: options[k], selected: k == chosen, onTap: () => onChoose(k)),
            ),
          ),
          SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onStart,
            icon: Icon(Icons.navigation_rounded),
            label: Text('Pornește'),
            style: FilledButton.styleFrom(minimumSize: Size.fromHeight(54)),
          ),
        ],
      ]),
    );
  }
}

class _RouteCard extends StatelessWidget {
  final RouteOption option;
  final bool selected;
  final VoidCallback onTap;
  _RouteCard({required this.option, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final delay = option.trafficDelaySeconds;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Duration(milliseconds: 160),
        width: 150,
        padding: EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? HM.signal.withValues(alpha: 0.13) : HM.panelHigh,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? HM.signal : HM.panelLine, width: selected ? 1.6 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(fmtDuration(option.travelSeconds),
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: selected ? HM.signal : HM.panelText, letterSpacing: -0.4)),
          SizedBox(height: 2),
          Text('${fmtDistance(option.lengthMeters)} · sosire ${fmtClock(option.arrival)}', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: HM.panelDim)),
          Spacer(),
          if (!option.hasTraffic)
            Text(option.label, style: TextStyle(fontSize: 11.5, color: HM.panelDim))
          else if (delay > 60)
            Text('+${fmtDuration(delay)} din trafic', style: TextStyle(fontSize: 11.5, color: HM.jam, fontWeight: FontWeight.w700))
          else
            Text('drum liber', style: TextStyle(fontSize: 11.5, color: HM.crew, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}

class _NavBanner extends StatelessWidget {
  final TurnByTurn nav;
  _NavBanner({required this.nav});
  @override
  Widget build(BuildContext context) {
    final m = nav.next;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: HM.signal,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: HM.panelShadow, blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Row(children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(16)),
          child: Icon(maneuverIcon(m?.kind ?? '', m?.text ?? ''), color: Colors.black, size: 34),
        ),
        SizedBox(width: 14),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nav.rerouting ? 'Recalculez…' : fmtDistance(nav.distToNext),
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.black, letterSpacing: -0.6, height: 1.05)),
            SizedBox(height: 2),
            Text(m?.text ?? 'Continuați pe traseu',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.black87)),
          ]),
        ),
      ]),
    );
  }
}

class _NavFooter extends StatelessWidget {
  final TurnByTurn nav;
  final VoidCallback onEnd;
  _NavFooter({required this.nav, required this.onEnd});
  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final eta = DateTime.now().add(Duration(seconds: nav.remainingSeconds));
    return Container(
      margin: EdgeInsets.fromLTRB(10, 0, 10, 10 + bottom * 0.3),
      padding: EdgeInsets.fromLTRB(20, 14, 12, 14),
      decoration: BoxDecoration(
        color: HM.panel,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: HM.panelLine),
        boxShadow: [BoxShadow(color: Colors.black87, blurRadius: 20)],
      ),
      child: Row(children: [
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(fmtClock(eta), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: HM.crew, letterSpacing: -0.5)),
            Text('${fmtDuration(nav.remainingSeconds)} · ${fmtDistance(nav.remaining)}',
                style: TextStyle(color: HM.panelDim, fontWeight: FontWeight.w600)),
          ]),
        ),
        IconButton(
          onPressed: () {
            AppConfig.voiceOn = !AppConfig.voiceOn;
            (context as Element).markNeedsBuild();
          },
          icon: Icon(AppConfig.voiceOn ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: HM.panelText),
        ),
        SizedBox(width: 4),
        FilledButton(
          onPressed: onEnd,
          style: FilledButton.styleFrom(backgroundColor: HM.alert, foregroundColor: Colors.white, minimumSize: Size(86, 50)),
          child: Text('Stop'),
        ),
      ]),
    );
  }
}

class _ReportSheet extends StatelessWidget {
  final LatLng point;
  const _ReportSheet({required this.point});
  @override
  Widget build(BuildContext context) {
    Widget tile(AlertKind k) => InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.pop(context, k),
          child: Container(
            decoration: BoxDecoration(
              color: k.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: k.color.withValues(alpha: 0.35)),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(k.icon, color: k.color, size: 30),
              const SizedBox(height: 6),
              Text(k.label, style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Raportează aici', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text('Colegii văd alerta pe hartă.', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.15,
          children: AlertKind.values.map(tile).toList(),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => Navigator.pop(context, 'place'),
              icon: const Icon(Icons.bookmark_add_rounded, color: HM.info),
              label: const Text('Salvează loc'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => Navigator.pop(context, 'go'),
              icon: const Icon(Icons.directions_rounded, color: HM.signal),
              label: const Text('Du-mă aici'),
            ),
          ),
        ]),
      ]),
    );
  }
}


class _HazardCard extends StatelessWidget {
  final Hazard h;
  final VoidCallback onClose;
  const _HazardCard({required this.h, required this.onClose});
  @override
  Widget build(BuildContext context) {
    final c = h.kind.color;
    final progress = (1 - (h.distance / 1200)).clamp(0.05, 1.0);
    return Material(
      color: HM.panel,
      elevation: 10,
      shadowColor: HM.panelShadow,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: c, width: 2)),
        child: Row(children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            child: Icon(h.kind.icon, color: Colors.black, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: HM.panelText)),
              Text(fmtDistance(h.distance),
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: c, letterSpacing: -0.6, height: 1.1)),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: progress, minHeight: 5, color: c, backgroundColor: HM.panelHigh),
              ),
            ]),
          ),
          IconButton(onPressed: onClose, icon: Icon(Icons.close_rounded, color: HM.panelDim)),
        ]),
      ),
    );
  }
}

class _AskCard extends StatelessWidget {
  final Hazard h;
  const _AskCard({required this.h});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: HM.panel,
      elevation: 10,
      shadowColor: HM.panelShadow,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          RoundBadge(icon: h.kind.icon, color: h.kind.color, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Text('${h.label} mai e acolo?', style: TextStyle(fontWeight: FontWeight.w800, color: HM.panelText, fontSize: 15)),
          ),
          TextButton(
            onPressed: () => RoadWarner.i.answer(false),
            child: const Text('Nu', style: TextStyle(fontWeight: FontWeight.w800, color: HM.alert)),
          ),
          FilledButton(
            onPressed: () => RoadWarner.i.answer(true),
            style: FilledButton.styleFrom(minimumSize: const Size(64, 42)),
            child: const Text('Da'),
          ),
        ]),
      ),
    );
  }
}
