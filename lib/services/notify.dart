import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Notificări locale: clopoțelul de la colegi și mesajele noi.
class Notify {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static void Function(String payload)? onTap;

  static Future<void> init() async {
    if (_ready) return;
    try {
      await _plugin.initialize(
        const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
        onDidReceiveNotificationResponse: (r) => onTap?.call(r.payload ?? ''),
      );
      _ready = true;
    } catch (e) {
      debugPrint('notify init: $e');
    }
  }

  static int _id = 100;

  static Future<void> bell(String from, {String payload = ''}) async {
    await init();
    try {
      await _plugin.show(
        _id++,
        '$from te strigă!',
        'Atinge ca să-i răspunzi.',
        NotificationDetails(
          android: AndroidNotificationDetails(
            'bell',
            'Clopoțel de la colegi',
            channelDescription: 'Când un coleg te strigă din HartaMea',
            importance: Importance.max,
            priority: Priority.max,
            playSound: true,
            enableVibration: true,
            vibrationPattern: Int64List.fromList([0, 400, 200, 400, 200, 700]),
            category: AndroidNotificationCategory.call,
            fullScreenIntent: true,
            ticker: 'Clopoțel',
          ),
        ),
        payload: payload,
      );
    } catch (e) {
      debugPrint('notify bell: $e');
    }
  }

  static Future<void> message(String from, String text, {String payload = ''}) async {
    await init();
    try {
      await _plugin.show(
        _id++,
        from,
        text,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'chat',
            'Mesaje',
            channelDescription: 'Mesaje de la colegi',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            enableVibration: true,
          ),
        ),
        payload: payload,
      );
    } catch (e) {
      debugPrint('notify msg: $e');
    }
  }
}
