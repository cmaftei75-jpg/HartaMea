import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/theme.dart';
import '../services/geo_api.dart';
import '../services/location.dart';
import '../services/navigator.dart';
import 'map_pins.dart';

enum SpotAction { go, stop, save }

/// Fișa unui loc, ca în Google Maps: ce e, program, cât faci, cât te abați.
class SpotSheet extends StatefulWidget {
  final Spot spot;
  final bool canAddStop;
  const SpotSheet({super.key, required this.spot, required this.canAddStop});

  static Future<SpotAction?> show(BuildContext context, Spot s, {required bool canAddStop}) =>
      showModalBottomSheet<SpotAction>(
        context: context,
        isScrollControlled: true,
        builder: (_) => SpotSheet(spot: s, canAddStop: canAddStop),
      );

  @override
  State<SpotSheet> createState() => _SpotSheetState();
}

class _SpotSheetState extends State<SpotSheet> {
  RouteOption? _direct;
  int? _detourSeconds;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _calc();
  }

  Future<void> _calc() async {
    final here = LocationHub.i.here;
    if (here == null) {
      setState(() => _loading = false);
      return;
    }
    final direct = await GeoApi.routes(here, widget.spot.point, heading: LocationHub.i.heading);
    int? detour;
    final nav = TurnByTurn.i;
    if (nav.active && nav.destination != null) {
      final via = [...nav.stops.map((s) => s.point), widget.spot.point];
      final withStop = await GeoApi.routes(here, nav.destination!.point, heading: LocationHub.i.heading, via: via, mode: nav.mode);
      if (withStop.isNotEmpty) detour = withStop.first.travelSeconds - nav.remainingSeconds;
    }
    if (!mounted) return;
    setState(() {
      _direct = direct.isNotEmpty ? direct.first : null;
      _detourSeconds = detour;
      _loading = false;
    });
  }

  String _categoryLabel(String c) {
    final x = c.toLowerCase();
    if (x.contains('petrol') || x.contains('fuel') || x.contains('gas')) return 'Benzinărie';
    if (x.contains('charging') || x.contains('electric')) return 'Stație de încărcare';
    if (x.contains('parking')) return 'Parcare';
    if (x.contains('railway') || x.contains('train')) return 'Gară';
    if (x.contains('restaurant') || x.contains('fast food') || x.contains('café') || x.contains('cafe')) return 'Restaurant / cafenea';
    if (x.contains('hotel') || x.contains('motel')) return 'Cazare';
    if (x.contains('repair') || x.contains('garage')) return 'Service auto';
    if (x.contains('dealer')) return 'Dealer auto';
    if (x.contains('shop') || x.contains('market') || x.contains('store')) return 'Magazin';
    if (x.contains('pharmacy')) return 'Farmacie';
    return c.isEmpty ? '' : c[0].toUpperCase() + c.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.spot;
    final cat = _categoryLabel(s.category);
    final navigating = TurnByTurn.i.active;
    Widget info(IconData i, String text, {Color color = HM.textDim, FontWeight w = FontWeight.w500}) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(children: [
            Icon(i, size: 18, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(color: color == HM.textDim ? HM.text : color, fontWeight: w))),
          ]),
        );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            RoundBadge(icon: _iconFor(cat), color: HM.info, size: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.name, style: Theme.of(context).textTheme.headlineSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                if (cat.isNotEmpty) Text(cat, style: const TextStyle(color: HM.info, fontWeight: FontWeight.w700)),
              ]),
            ),
          ]),
          const SizedBox(height: 6),
          if (s.address.isNotEmpty) info(Icons.place_outlined, s.address),
          if (s.openNow != null || s.hours.isNotEmpty)
            info(
              Icons.schedule_rounded,
              [
                if (s.openNow == true) 'Deschis acum',
                if (s.openNow == false) 'Închis acum',
                if (s.hours.isNotEmpty) 'azi ${s.hours}',
              ].join(' · '),
              color: s.openNow == false ? HM.alert : HM.crew,
              w: FontWeight.w700,
            ),
          if (s.phone.isNotEmpty) info(Icons.call_outlined, s.phone),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: HM.surfaceHigh, borderRadius: BorderRadius.circular(16)),
            child: _loading
                ? const SizedBox(height: 44, child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)))
                : Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_direct == null ? '—' : fmtDuration(_direct!.travelSeconds),
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: HM.signal)),
                        Text(
                          _direct == null
                              ? 'Fără traseu'
                              : '${fmtDistance(_direct!.lengthMeters)} · sosire ${fmtClock(_direct!.arrival)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ]),
                    ),
                    if (_detourSeconds != null)
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(
                          _detourSeconds! <= 60 ? '+1 min' : '+${fmtDuration(_detourSeconds!)}',
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: HM.jam),
                        ),
                        Text('abatere de la traseu', style: Theme.of(context).textTheme.bodySmall),
                      ]),
                  ]),
          ),
          const SizedBox(height: 16),
          Row(children: [
            IconButton.outlined(
              onPressed: () => Navigator.pop(context, SpotAction.save),
              icon: const Icon(Icons.bookmark_add_outlined),
              style: IconButton.styleFrom(minimumSize: const Size(52, 52), side: const BorderSide(color: HM.line)),
            ),
            const SizedBox(width: 10),
            if (widget.canAddStop) ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, SpotAction.stop),
                  icon: const Icon(Icons.add_location_alt_rounded, color: HM.signal),
                  label: const Text('Adaugă oprire'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: FilledButton.icon(
                onPressed: () => Navigator.pop(context, SpotAction.go),
                icon: const Icon(Icons.navigation_rounded),
                label: Text(navigating ? 'Mergi aici' : 'Pornește'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  IconData _iconFor(String cat) => switch (cat) {
        'Benzinărie' => poiIcon('fuel'),
        'Stație de încărcare' => poiIcon('ev'),
        'Parcare' => poiIcon('parking'),
        'Gară' => poiIcon('train'),
        'Restaurant / cafenea' => poiIcon('food'),
        'Cazare' => poiIcon('hotel'),
        'Service auto' => poiIcon('repair'),
        'Dealer auto' => poiIcon('dealer'),
        'Magazin' => Icons.storefront_rounded,
        'Farmacie' => poiIcon('pharmacy'),
        _ => Icons.place_rounded,
      };
}
