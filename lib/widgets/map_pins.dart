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

/// Eu pe hartă: punct cu săgeată sau o mașinuță văzută de sus, după preferință.
class MePuck extends StatelessWidget {
  final double heading;
  final bool navigating;
  final String style;
  final Color color;
  const MePuck({super.key, required this.heading, required this.navigating, this.style = 'dot', this.color = HM.signal});
  @override
  Widget build(BuildContext context) {
    final hasHeading = heading >= 0;
    if (style != 'dot') {
      return Transform.rotate(
        angle: (hasHeading ? heading : 0) * math.pi / 180,
        child: CustomPaint(size: const Size(64, 64), painter: VehiclePainter(style, color)),
      );
    }
    return Stack(alignment: Alignment.center, children: [
      Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.13)),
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
                child: Icon(Icons.navigation_rounded, size: 20, color: color),
              )
            : Center(
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                ),
              ),
      ),
    ]);
  }
}

/// Vehicule mici, văzute de sus: mașină, dubă, camion, transportor auto.
class VehiclePainter extends CustomPainter {
  final String style;
  final Color color;
  VehiclePainter(this.style, this.color);

  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2, cy = s.height / 2;
    final body = Paint()..color = color;
    final dark = Paint()..color = const Color(0xFF1B2430);
    final glass = Paint()..color = const Color(0xFF9FC6E8);
    final edge = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);

    RRect rr(double w, double h, double y, double r) =>
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, cy + y), width: w, height: h), Radius.circular(r));

    switch (style) {
      case 'truck':
        // remorcă
        c.drawRRect(rr(18, 34, 7, 2).shift(const Offset(1, 2)), shadow);
        c.drawRRect(rr(17, 30, 8, 2), Paint()..color = const Color(0xFFE9EDF2));
        c.drawRRect(rr(17, 30, 8, 2), edge..color = const Color(0xFF8D97A5));
        // cabină
        c.drawRRect(rr(16, 11, -14, 3), body);
        c.drawRRect(rr(12, 4, -17, 1.5), glass);
        c.drawRRect(rr(16, 11, -14, 3), edge..color = Colors.white);
      case 'van':
        c.drawRRect(rr(17, 34, 0, 4).shift(const Offset(1, 2)), shadow);
        c.drawRRect(rr(16, 32, 0, 4), body);
        c.drawRRect(rr(12, 5, -11, 2), glass);
        c.drawRRect(rr(12, 18, 4, 2), Paint()..color = color.withValues(alpha: 0.75));
        c.drawRRect(rr(16, 32, 0, 4), edge);
      case 'carrier':
        // transportor auto cu mașini pe platformă
        c.drawRRect(rr(18, 40, 2, 2).shift(const Offset(1, 2)), shadow);
        c.drawRRect(rr(16, 10, -15, 3), body);
        c.drawRRect(rr(12, 4, -18, 1.5), glass);
        c.drawRRect(rr(17, 28, 6, 1.5), dark);
        c.drawRRect(rr(11, 10, 0, 3), Paint()..color = const Color(0xFFE9EDF2));
        c.drawRRect(rr(11, 10, 13, 3), Paint()..color = const Color(0xFF8D97A5));
        c.drawRRect(rr(16, 10, -15, 3), edge);
      default: // car
        c.drawRRect(rr(15, 28, 0, 6).shift(const Offset(1, 2)), shadow);
        c.drawRRect(rr(14, 27, 0, 6), body);
        c.drawRRect(rr(11, 6, -6, 2.5), glass); // parbriz
        c.drawRRect(rr(10, 7, 2, 2), Paint()..color = color.withValues(alpha: 0.7)); // plafon
        c.drawRRect(rr(10, 3.5, 8.5, 1.5), glass..color = const Color(0xFF6E8DA8)); // lunetă
        c.drawRRect(rr(14, 27, 0, 6), edge);
    }
  }

  @override
  bool shouldRepaint(covariant VehiclePainter old) => old.style != style || old.color != color;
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


/// Un coleg pe hartă: vehiculul lui și numele dedesubt.
class MemberPin extends StatelessWidget {
  final Member m;
  final String style;
  const MemberPin({super.key, required this.m, required this.style});
  @override
  Widget build(BuildContext context) {
    final c = m.live ? HM.crew : HM.textDim;
    final first = m.name.trim().split(RegExp(r'\s+')).first;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: 44,
        height: 44,
        child: style == 'dot'
            ? Center(child: Initials(name: m.name, color: c, size: 32))
            : FittedBox(child: MePuck(heading: m.heading, navigating: false, style: style, color: c)),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: HM.asphalt.withValues(alpha: 0.88), borderRadius: BorderRadius.circular(8)),
        child: Text(first, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w800)),
      ),
    ]);
  }
}


/// Cadranul busolei, desenat de mână: gradații, N/E/S/V și acul.
class CompassDial extends StatelessWidget {
  final double heading;
  final double size;
  const CompassDial({super.key, required this.heading, this.size = 240});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _DialPainter(heading)),
      );
}

class _DialPainter extends CustomPainter {
  final double heading;
  _DialPainter(this.heading);

  @override
  void paint(Canvas c, Size s) {
    final r = s.width / 2;
    final ctr = Offset(r, r);
    c.drawCircle(ctr, r, Paint()..color = HM.surfaceHigh);
    c.drawCircle(ctr, r - 1, Paint()
      ..color = HM.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);
    c.save();
    c.translate(r, r);
    c.rotate(-heading * math.pi / 180);
    for (var d = 0; d < 360; d += 5) {
      final major = d % 30 == 0;
      final len = major ? 14.0 : 7.0;
      final a = d * math.pi / 180;
      final o = Offset(math.sin(a), -math.cos(a));
      c.drawLine(o * (r - 6), o * (r - 6 - len), Paint()
        ..color = d == 0 ? HM.alert : (major ? HM.text : HM.textDim)
        ..strokeWidth = major ? 2.2 : 1.2);
    }
    const labels = {0: 'N', 90: 'E', 180: 'S', 270: 'V'};
    labels.forEach((deg, txt) {
      final a = deg * math.pi / 180;
      final o = Offset(math.sin(a), -math.cos(a)) * (r - 40);
      final tp = TextPainter(
        text: TextSpan(
            text: txt,
            style: TextStyle(color: deg == 0 ? HM.alert : HM.text, fontSize: r * 0.16, fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr,
      )..layout();
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(heading * math.pi / 180);
      tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
      c.restore();
    });
    c.restore();
    // Acul fix (direcția telefonului), sus
    final needle = Path()
      ..moveTo(r, 10)
      ..lineTo(r - 9, 30)
      ..lineTo(r + 9, 30)
      ..close();
    c.drawPath(needle, Paint()..color = HM.signal);
    c.drawCircle(ctr, 5, Paint()..color = HM.signal);
  }

  @override
  bool shouldRepaint(covariant _DialPainter old) => old.heading != heading;
}

/// Butonul mic de busolă de pe hartă: acul roșu arată nordul.
class CompassNeedle extends StatelessWidget {
  final double mapRotation;
  const CompassNeedle({super.key, required this.mapRotation});
  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: mapRotation * math.pi / 180,
        child: CustomPaint(size: const Size(26, 26), painter: _NeedlePainter()),
      );
}

class _NeedlePainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final north = Path()
      ..moveTo(w / 2, 0)
      ..lineTo(w / 2 + 5, h / 2)
      ..lineTo(w / 2 - 5, h / 2)
      ..close();
    final south = Path()
      ..moveTo(w / 2, h)
      ..lineTo(w / 2 + 5, h / 2)
      ..lineTo(w / 2 - 5, h / 2)
      ..close();
    c.drawPath(north, Paint()..color = HM.alert);
    c.drawPath(south, Paint()..color = HM.panelDim);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
