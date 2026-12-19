import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/theme.dart';

IconData poiIcon(String id) => switch (id) {
      'fuel' => Icons.local_gas_station_rounded,
      'ev' => Icons.ev_station_rounded,
      'parking' => Icons.local_parking_rounded,
      'train' => Icons.train_rounded,
      'bus' => Icons.directions_bus_rounded,
      'truck' => Icons.local_shipping_rounded,
      'wash' => Icons.local_car_wash_rounded,
      'repair' => Icons.build_rounded,
      'dealer' => Icons.directions_car_filled_rounded,
      'food' => Icons.restaurant_rounded,
      'hotel' => Icons.hotel_rounded,
      'pharmacy' => Icons.local_pharmacy_rounded,
      _ => Icons.place_rounded,
    };

IconData maneuverIcon(String kind, String text) {
  final k = kind.toUpperCase();
  final t = text.toLowerCase();
  if (k.contains('ROUNDABOUT') || k.contains('ROTARY') || t.contains('giratoriu')) return Icons.roundabout_right_rounded;
  if (k.contains('ARRIVE') || t.contains('ajuns')) return Icons.flag_rounded;
  if (k.contains('U_TURN') || k.contains('UTURN') || t.contains('întoarce')) return Icons.u_turn_left_rounded;
  if (k.contains('SHARP_LEFT') || k == 'TURN_LEFT' || (t.contains('stânga') && !t.contains('ușor'))) return Icons.turn_left_rounded;
  if (k.contains('SHARP_RIGHT') || k == 'TURN_RIGHT' || (t.contains('dreapta') && !t.contains('ușor'))) return Icons.turn_right_rounded;
  if (k.contains('BEAR_LEFT') || k.contains('KEEP_LEFT') || t.contains('ușor la stânga')) return Icons.turn_slight_left_rounded;
  if (k.contains('BEAR_RIGHT') || k.contains('KEEP_RIGHT') || t.contains('ușor la dreapta')) return Icons.turn_slight_right_rounded;
  if (k.contains('MOTORWAY') || k.contains('EXIT') || t.contains('ieși')) return Icons.fork_right_rounded;
  return Icons.straight_rounded;
}

class RoundBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const RoundBadge({super.key, required this.icon, required this.color, this.size = 34});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: HM.asphalt,
        shape: BoxShape.circle,
        border: Border.all(color: color, width: size < 26 ? 1.6 : 2.2),
      ),
      child: Icon(icon, color: color, size: size * 0.55),
    );
  }
}

class RideDot extends StatelessWidget {
  final bool start;
  const RideDot({super.key, required this.start});
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: start ? HM.asphalt : HM.crew,
        shape: BoxShape.circle,
        border: Border.all(color: HM.crew, width: 3),
      ),
    );
  }
}

/// Pin în formă de picătură, desenat de mână.
class _DropPainter extends CustomPainter {
  final Color fill;
  final Color ring;
  _DropPainter(this.fill, this.ring);
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final r = w / 2;
    final path = Path()
      ..moveTo(w / 2, h)
      ..quadraticBezierTo(w * 0.12, h * 0.62, w * 0.06, r)
      ..arcTo(Rect.fromCircle(center: Offset(r, r), radius: r * 0.94), math.pi, math.pi, false)
      ..quadraticBezierTo(w * 0.88, h * 0.62, w / 2, h)
      ..close();
    c.drawShadow(path, Colors.black, 4, false);
    c.drawPath(path, Paint()..color = fill);
    c.drawPath(
        path,
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(covariant _DropPainter old) => old.fill != fill;
}

class DestinationPin extends StatelessWidget {
  const DestinationPin({super.key});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 52,
      child: CustomPaint(
        painter: _DropPainter(HM.signal, HM.signalDeep),
        child: const Align(
          alignment: Alignment(0, -0.38),
          child: Icon(Icons.flag_rounded, size: 20, color: Colors.black),
        ),
      ),
    );
  }
}

class PlacePin extends StatelessWidget {
  const PlacePin({super.key});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 46,
      child: CustomPaint(
        painter: _DropPainter(HM.surface, HM.info),
        child: const Align(
          alignment: Alignment(0, -0.38),
          child: Icon(Icons.warehouse_rounded, size: 18, color: HM.info),
        ),
      ),
    );
  }
}

/// Eu pe hartă: săgeată cu halou, orientată după direcția de mers.
class MePuck extends StatelessWidget {
  final double heading;
  final bool navigating;
  const MePuck({super.key, required this.heading, required this.navigating});
  @override
  Widget build(BuildContext context) {
    final hasHeading = heading >= 0;
    return Stack(alignment: Alignment.center, children: [
      Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(shape: BoxShape.circle, color: HM.signal.withValues(alpha: 0.13)),
      ),
      Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: HM.asphalt,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
        ),
        child: hasHeading
            ? Transform.rotate(
                angle: heading * math.pi / 180,
                child: const Icon(Icons.navigation_rounded, size: 20, color: HM.signal),
              )
            : Center(
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: HM.signal),
                ),
              ),
      ),
    ]);
  }
}

class Initials extends StatelessWidget {
  final String name;
  final Color color;
  final double size;
  const Initials({super.key, required this.name, required this.color, this.size = 36});
  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    final ini = parts.isEmpty ? '?' : parts.take(2).map((e) => e[0].toUpperCase()).join();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: HM.asphalt,
        border: Border.all(color: color, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(ini, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: size * 0.36)),
    );
  }
}

class PlaceCard extends StatelessWidget {
  final SavedPlace place;
  final VoidCallback onGo;
  final VoidCallback onEdit;
  const PlaceCard({super.key, required this.place, required this.onGo, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    Widget row(IconData i, String label, String v) => v.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(i, size: 20, color: HM.info),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label.toUpperCase(),
                      style: const TextStyle(fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.w800, color: HM.textDim)),
                  const SizedBox(height: 2),
                  Text(v),
                ]),
              ),
            ]),
          );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(place.name, style: Theme.of(context).textTheme.headlineSmall),
          if (place.address.isNotEmpty) Text(place.address, style: Theme.of(context).textTheme.bodySmall),
          row(Icons.schedule_rounded, 'Program', place.hours),
          row(Icons.directions_bus_rounded, 'Transport', place.transit),
          row(Icons.sticky_note_2_rounded, 'Note', place.notes),
          if (place.by.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('Adăugat de ${place.by}', style: Theme.of(context).textTheme.bodySmall),
            ),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: onEdit, icon: const Icon(Icons.edit_rounded), label: const Text('Editează'))),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton.icon(onPressed: onGo, icon: const Icon(Icons.navigation_rounded), label: const Text('Du-mă acolo')),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Eticheta unei curse pe hartă: ora/șoferul la start, destinația la final.
class RideFlag extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool start;
  const RideFlag({super.key, required this.title, required this.subtitle, required this.start});
  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        constraints: const BoxConstraints(maxWidth: 150),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: start ? HM.crew : HM.asphalt,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: HM.crew, width: 2),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: start ? Colors.black : HM.crew, height: 1.1)),
          Text(subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: start ? Colors.black87 : HM.textDim, height: 1.1)),
        ]),
      ),
      Container(width: 2, height: 8, color: HM.crew),
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: start ? HM.asphalt : HM.crew,
          border: Border.all(color: HM.crew, width: 3),
        ),
      ),
    ]);
  }
}
