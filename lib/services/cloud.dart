import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../core/config.dart';
import '../core/models.dart';
import '../core/store.dart';
import 'geo_api.dart';
import 'location.dart';
import 'notify.dart';

/// Legătura cu colegii prin Firebase: poziții live, curse, alerte,
/// locuri, chat și clopoțel. Totul stă sub teams/{codul echipei}.
class Cloud extends ChangeNotifier {
  Cloud._();
  static final Cloud i = Cloud._();

  static const _options = FirebaseOptions(
    apiKey: 'AIzaSyAQNfYynmBVjVmtlYo173UQP7teC_rd8xA',
    appId: '1:940867601396:android:a79ffb5b2c4b1cf1caafa1',
    messagingSenderId: '940867601396',
    projectId: 'hartamea2',
    storageBucket: 'hartamea2.firebasestorage.app',
  );

  bool ready = false;
  String error = '';
  String uid = '';
  final Map<String, Member> members = {};
  final List<ChatMessage> messages = [];
  final Map<String, DateTime> lastRead = {};

  final List<StreamSubscription> _subs = [];
  DateTime _since = DateTime.now();
  LatLng? _lastSent;
  DateTime _lastSentAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// O singură echipă pentru toți cei care instalează aplicația.
  String get team => 'HARTAMEA';
  bool get online => ready && team.isNotEmpty;

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> col(String name) => _db.collection('teams').doc(team).collection(name);

  Future<void> init() async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: _options);
      try {
        final auth = FirebaseAuth.instance;
        final user = auth.currentUser ?? (await auth.signInAnonymously()).user;
        uid = user?.uid ?? '';
      } catch (e) {
        debugPrint('auth: $e');
      }
      // Fără autentificare: un id fix al telefonului.
      if (uid.isEmpty) {
        uid = AppConfig.prefs.getString('device_id') ?? newId();
        AppConfig.prefs.setString('device_id', uid);
      }
      ready = true;
      error = '';
    } catch (e) {
      error = '$e';
      ready = false;
      debugPrint('cloud init: $e');
    }
    notifyListeners();
    if (ready) {
      LocationHub.i.addListener(_onMove);
      connect();
    }
  }

  /// (Re)pornește ascultarea pentru echipa curentă.
  void connect() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    members.clear();
    messages.clear();
    _since = DateTime.now().subtract(const Duration(seconds: 5));
    if (!online) {
      notifyListeners();
      return;
    }
    _register();

    _subs.add(col('members').snapshots().listen((snap) {
      members.clear();
      for (final d in snap.docs) {
        if (d.id == uid) continue;
        final m = d.data();
        final lat = (m['lat'] as num?)?.toDouble();
        final lon = (m['lon'] as num?)?.toDouble();
        members[d.id] = Member(
          uid: d.id,
          name: (m['name'] ?? 'Coleg').toString(),
          point: lat != null && lon != null ? LatLng(lat, lon) : null,
          heading: ((m['heading'] ?? -1) as num).toDouble(),
          speedKmh: ((m['speed'] ?? 0) as num).toDouble(),
          at: (m['at'] as Timestamp?)?.toDate(),
        );
      }
      notifyListeners();
    }, onError: _err));

    _subs.add(col('rides').snapshots().listen((snap) {
      Store.i.setRemoteRides(snap.docs.map((d) => Ride.fromJson(d.data())).toList());
    }, onError: _err));

    _subs.add(col('alerts').snapshots().listen((snap) {
      Store.i.setRemoteAlerts(snap.docs.map((d) => RoadAlert.fromJson(d.data())).where((a) => !a.expired).toList());
    }, onError: _err));

    _subs.add(col('places').snapshots().listen((snap) {
      Store.i.setRemotePlaces(snap.docs.map((d) => SavedPlace.fromJson(d.data())).toList());
    }, onError: _err));

    // Mesaje din ultimele 3 zile.
    _subs.add(col('messages')
        .where('at', isGreaterThan: Timestamp.fromDate(DateTime.now().subtract(const Duration(days: 3))))
        .snapshots()
        .listen((snap) {
      for (final ch in snap.docChanges) {
        if (ch.type != DocumentChangeType.added) continue;
        final m = ch.doc.data();
        if (m == null) continue;
        final msg = ChatMessage(
          id: ch.doc.id,
          chat: (m['chat'] ?? 'group').toString(),
          from: (m['from'] ?? '').toString(),
          fromName: (m['fromName'] ?? '').toString(),
          text: (m['text'] ?? '').toString(),
          at: (m['at'] as Timestamp?)?.toDate() ?? DateTime.now(),
        );
        if (messages.any((x) => x.id == msg.id)) continue;
        messages.add(msg);
        final forMe = msg.chat == 'group' || msg.chat.split('_').contains(uid);
        if (forMe && msg.from != uid && msg.at.isAfter(_since)) {
          Notify.message(msg.chat == 'group' ? '${msg.fromName} · Echipa' : msg.fromName, msg.text, payload: 'chat:${msg.chat}');
        }
      }
      messages.sort((a, b) => a.at.compareTo(b.at));
      notifyListeners();
    }, onError: _err));

    // Clopoțel: cineva m-a strigat.
    _subs.add(col('pings').where('to', isEqualTo: uid).snapshots().listen((snap) {
      for (final ch in snap.docChanges) {
        if (ch.type != DocumentChangeType.added) continue;
        final m = ch.doc.data() ?? {};
        final at = (m['at'] as Timestamp?)?.toDate() ?? DateTime.now();
        if (DateTime.now().difference(at) < const Duration(minutes: 10)) {
          Notify.bell((m['fromName'] ?? 'Un coleg').toString(), payload: 'chat:${chatWith((m['from'] ?? '').toString())}');
        }
        ch.doc.reference.delete().catchError((_) {});
      }
    }, onError: _err));

    notifyListeners();
  }

  void _err(Object e) {
    error = '$e';
    debugPrint('cloud: $e');
    notifyListeners();
  }

  Future<void> _register() async {
    try {
      await col('members').doc(uid).set({'name': AppConfig.driverName, 'joined': FieldValue.serverTimestamp()}, SetOptions(merge: true));
      _lastSent = null;
      _onMove();
      // Ce aveam salvat doar pe telefon urcă la echipă.
      for (final r in Store.i.rides) {
        put('rides', r.id, r.toJson());
      }
      for (final p in Store.i.places) {
        put('places', p.id, p.toJson());
      }
      for (final a in Store.i.alerts) {
        put('alerts', a.id, a.toJson());
      }
    } catch (e) {
      _err(e);
    }
  }

  void _onMove() {
    if (!online) return;
    final p = LocationHub.i.here;
    if (p == null) return;
    final moved = _lastSent == null ? 1e9 : meters(_lastSent!, p);
    final since = DateTime.now().difference(_lastSentAt);
    if (moved < 40 && since < const Duration(seconds: 45)) return;
    if (since < const Duration(seconds: 8)) return;
    _lastSent = p;
    _lastSentAt = DateTime.now();
    col('members').doc(uid).set({
      'name': AppConfig.driverName,
      'lat': p.latitude,
      'lon': p.longitude,
      'heading': LocationHub.i.heading,
      'speed': LocationHub.i.speedKmh,
      'at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)).catchError((e) => _err(e));
  }

  // -------------------------------------------------------------- scrieri

  void put(String collection, String id, Map<String, dynamic> data) {
    if (!online) return;
    col(collection).doc(id).set(data).catchError((e) => _err(e));
  }

  void remove(String collection, String id) {
    if (!online) return;
    col(collection).doc(id).delete().catchError((e) => _err(e));
  }

  String chatWith(String other) {
    if (other.isEmpty) return 'group';
    final a = [uid, other]..sort();
    return a.join('_');
  }

  Future<void> send(String chat, String text) async {
    if (!online || text.trim().isEmpty) return;
    await col('messages').add({
      'chat': chat,
      'from': uid,
      'fromName': AppConfig.driverName,
      'text': text.trim(),
      'at': FieldValue.serverTimestamp(),
    });
  }

  Future<void> ring(String toUid) async {
    if (!online) return;
    await col('pings').add({
      'to': toUid,
      'from': uid,
      'fromName': AppConfig.driverName,
      'at': FieldValue.serverTimestamp(),
    });
  }

  List<ChatMessage> thread(String chat) => messages.where((m) => m.chat == chat).toList();

  int unread(String chat) {
    final since = lastRead[chat] ?? _since;
    return messages.where((m) => m.chat == chat && m.from != uid && m.at.isAfter(since)).length;
  }

  void markRead(String chat) {
    lastRead[chat] = DateTime.now();
    notifyListeners();
  }
}
