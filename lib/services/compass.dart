import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Busola telefonului: magnetometru + accelerometru, cu compensare de înclinare.
class CompassHub extends ChangeNotifier {
  CompassHub._();
  static final CompassHub i = CompassHub._();

  /// Direcția spre care e îndreptat telefonul, 0 = nord, în grade.
  double heading = 0;
  bool available = true;

  List<double>? _g;
  double _sx = 0, _sy = 1; // medie pe vectori, ca să nu sară la 0/360
  StreamSubscription? _a, _m;
  int _listeners = 0;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  void retain() {
    _listeners++;
    if (_a != null) return;
    try {
      _a = accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen((e) {
        final g = _g;
        _g = g == null ? [e.x, e.y, e.z] : [g[0] * 0.8 + e.x * 0.2, g[1] * 0.8 + e.y * 0.2, g[2] * 0.8 + e.z * 0.2];
      }, onError: (_) => available = false);
      _m = magnetometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen(_onMag, onError: (_) {
        available = false;
        notifyListeners();
      });
    } catch (_) {
      available = false;
    }
  }

  void release() {
    _listeners = math.max(0, _listeners - 1);
    if (_listeners == 0) {
      _a?.cancel();
      _m?.cancel();
      _a = null;
      _m = null;
    }
  }

  void _onMag(MagnetometerEvent e) {
    final g = _g;
    if (g == null) return;
    final ax = g[0], ay = g[1], az = g[2];
    final ex = e.x, ey = e.y, ez = e.z;
    var hx = ey * az - ez * ay;
    var hy = ez * ax - ex * az;
    var hz = ex * ay - ey * ax;
    final nh = math.sqrt(hx * hx + hy * hy + hz * hz);
    if (nh < 0.1) return; // aproape de un câmp magnetic puternic
    hx /= nh;
    hy /= nh;
    hz /= nh;
    final na = math.sqrt(ax * ax + ay * ay + az * az);
    final nax = ax / na, nay = ay / na, naz = az / na;
    final my = naz * hx - nax * hz;
    final az0 = math.atan2(hy, my); // radiani
    // Netezire
    _sx = _sx * 0.82 + math.sin(az0) * 0.18;
    _sy = _sy * 0.82 + math.cos(az0) * 0.18;
    var deg = math.atan2(_sx, _sy) * 180 / math.pi;
    if (deg < 0) deg += 360;
    final now = DateTime.now();
    if ((deg - heading).abs() > 1.2 && now.difference(_last).inMilliseconds > 60) {
      heading = deg;
      _last = now;
      notifyListeners();
    }
  }

  static String cardinal(double d) {
    const names = ['N', 'NE', 'E', 'SE', 'S', 'SV', 'V', 'NV'];
    return names[((d + 22.5) % 360 ~/ 45)];
  }
}
