import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'theme.dart';

Map<String, dynamic> ll(LatLng p) => {'lat': p.latitude, 'lon': p.longitude};
LatLng llFrom(dynamic m) => LatLng((m['lat'] as num).toDouble(), (m['lon'] as num).toDouble());

String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

/// Un rezultat de căutare / un punct cu nume.
class Spot {
  final String name;
  final String address;
  final LatLng point;
  final String category;
  final double? distanceMeters;
  final String phone;
  final String url;
  final String hours;
  final bool? openNow;
  const Spot(this.name, this.address, this.point,
      {this.category = '', this.distanceMeters, this.phone = '', this.url = '', this.hours = '', this.openNow});

  Map<String, dynamic> toJson() => {'name': name, 'address': address, 'p': ll(point), 'cat': category};
  factory Spot.fromJson(Map<String, dynamic> j) =>
      Spot(j['name'] ?? '', j['address'] ?? '', llFrom(j['p']), category: j['cat'] ?? '');
}

enum AlertKind { jam, police, accident, closed, hazard, camera }

extension AlertKindX on AlertKind {
  String get label => switch (this) {
        AlertKind.jam => 'Ștau',
        AlertKind.police => 'Poliție',
        AlertKind.accident => 'Accident',
        AlertKind.closed => 'Drum închis',
        AlertKind.hazard => 'Pericol',
        AlertKind.camera => 'Radar',
      };
  IconData get icon => switch (this) {
        AlertKind.jam => Icons.traffic_rounded,
        AlertKind.police => Icons.local_police_rounded,
        AlertKind.accident => Icons.car_crash_rounded,
        AlertKind.closed => Icons.block_rounded,
        AlertKind.hazard => Icons.warning_amber_rounded,
        AlertKind.camera => Icons.speed_rounded,
      };
  Color get color => switch (this) {
        AlertKind.jam => HM.jam,
        AlertKind.police => HM.info,
        AlertKind.accident => HM.alert,
        AlertKind.closed => HM.alert,
        AlertKind.hazard => HM.jam,
        AlertKind.camera => HM.info,
      };
  Duration get lifetime => switch (this) {
        AlertKind.jam => const Duration(hours: 2),
        AlertKind.police => const Duration(hours: 1),
        AlertKind.accident => const Duration(hours: 3),
        AlertKind.closed => const Duration(hours: 24),
        AlertKind.hazard => const Duration(hours: 3),
        AlertKind.camera => const Duration(days: 30),
      };
}

class RoadAlert {
  final String id;
  final AlertKind kind;
  final LatLng point;
  final String note;
  final String by;
  final DateTime at;
  RoadAlert({required this.id, required this.kind, required this.point, this.note = '', this.by = '', required this.at});

  bool get expired => DateTime.now().isAfter(at.add(kind.lifetime));

  Map<String, dynamic> toJson() =>
      {'id': id, 'kind': kind.name, 'p': ll(point), 'note': note, 'by': by, 'at': at.toIso8601String()};
  factory RoadAlert.fromJson(Map<String, dynamic> j) => RoadAlert(
        id: j['id'],
        kind: AlertKind.values.firstWhere((k) => k.name == j['kind'], orElse: () => AlertKind.hazard),
        point: llFrom(j['p']),
        note: j['note'] ?? '',
        by: j['by'] ?? '',
        at: DateTime.parse(j['at']),
      );
}

/// Loc salvat: curte Mosolf, dealer, gară... cu program și note.
class SavedPlace {
  final String id;
  String name;
  String address;
  LatLng point;
  String hours;
  String transit;
  String notes;
  String by;
  SavedPlace({
    required this.id,
    required this.name,
    required this.point,
    this.address = '',
    this.hours = '',
    this.transit = '',
    this.notes = '',
    this.by = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'p': ll(point),
        'hours': hours,
        'transit': transit,
        'notes': notes,
        'by': by,
      };
  factory SavedPlace.fromJson(Map<String, dynamic> j) => SavedPlace(
        id: j['id'],
        name: j['name'] ?? '',
        address: j['address'] ?? '',
        point: llFrom(j['p']),
        hours: j['hours'] ?? '',
        transit: j['transit'] ?? '',
        notes: j['notes'] ?? '',
        by: j['by'] ?? '',
      );
}

/// O cursă: de la A la B, la o anumită oră.
class Ride {
  final String id;
  Spot from;
  Spot to;
  DateTime when;
  String note;
  String driver;
  String owner;
  List<LatLng> path;
  double lengthMeters;
  int durationSeconds;
  Ride({
    required this.id,
    required this.from,
    required this.to,
    required this.when,
    this.note = '',
    this.driver = '',
    this.owner = '',
    this.path = const [],
    this.lengthMeters = 0,
    this.durationSeconds = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'from': from.toJson(),
        'to': to.toJson(),
        'when': when.toIso8601String(),
        'note': note,
        'driver': driver,
        'owner': owner,
        'path': path.map(ll).toList(),
        'len': lengthMeters,
        'dur': durationSeconds,
      };
  factory Ride.fromJson(Map<String, dynamic> j) => Ride(
        id: j['id'],
        from: Spot.fromJson(Map<String, dynamic>.from(j['from'])),
        to: Spot.fromJson(Map<String, dynamic>.from(j['to'])),
        when: DateTime.parse(j['when']),
        note: j['note'] ?? '',
        driver: j['driver'] ?? '',
        owner: j['owner'] ?? '',
        path: ((j['path'] as List?) ?? []).map(llFrom).toList(),
        lengthMeters: ((j['len'] ?? 0) as num).toDouble(),
        durationSeconds: ((j['dur'] ?? 0) as num).toInt(),
      );
}

/// O manevră din ghidaj: "Virați la dreapta pe Kaiserstraße".
class Maneuver {
  final String text;
  final LatLng point;
  final double offsetMeters;
  final String kind;
  const Maneuver(this.text, this.point, this.offsetMeters, {this.kind = ''});
}

/// Un incident de trafic oficial (TomTom).
class Incident {
  final LatLng point;
  final String title;
  final String from;
  final String to;
  final int delaySeconds;
  final int category;
  final int magnitude;
  const Incident(this.point, this.title,
      {this.from = '', this.to = '', this.delaySeconds = 0, this.category = 0, this.magnitude = 0});

  IconData get icon => switch (category) {
        1 => Icons.car_crash_rounded,
        2 || 10 => Icons.foggy,
        3 || 11 => Icons.warning_amber_rounded,
        4 || 5 => Icons.ac_unit_rounded,
        6 => Icons.traffic_rounded,
        7 || 8 => Icons.block_rounded,
        9 => Icons.construction_rounded,
        14 => Icons.car_repair_rounded,
        _ => Icons.report_rounded,
      };

  Color get color => switch (magnitude) {
        4 => HM.alert,
        3 => HM.alert,
        2 => HM.jam,
        1 => HM.jam,
        _ => HM.textDim,
      };
}

class RouteOption {
  final List<LatLng> points;
  final double lengthMeters;
  final int travelSeconds;
  final int trafficDelaySeconds;
  final List<Maneuver> maneuvers;
  final List<double> cumulative;
  final bool hasTraffic;
  final String label;

  RouteOption({
    required this.points,
    required this.lengthMeters,
    required this.travelSeconds,
    required this.trafficDelaySeconds,
    required this.maneuvers,
    required this.cumulative,
    required this.hasTraffic,
    this.label = '',
  });

  DateTime get arrival => DateTime.now().add(Duration(seconds: travelSeconds));
}

/// Un coleg din echipă, cu poziția lui live.
class Member {
  final String uid;
  final String name;
  final LatLng? point;
  final double heading;
  final double speedKmh;
  final DateTime? at;
  const Member({required this.uid, required this.name, this.point, this.heading = -1, this.speedKmh = 0, this.at});

  Duration get age => at == null ? const Duration(days: 999) : DateTime.now().difference(at!);
  bool get live => age < const Duration(minutes: 10);
}

class ChatMessage {
  final String id;
  final String chat;
  final String from;
  final String fromName;
  final String text;
  final DateTime at;
  const ChatMessage({required this.id, required this.chat, required this.from, required this.fromName, required this.text, required this.at});
}
