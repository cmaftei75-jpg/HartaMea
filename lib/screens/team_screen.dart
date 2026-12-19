import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../services/cloud.dart';
import '../services/geo_api.dart';
import '../services/location.dart';
import '../widgets/map_pins.dart';
import 'chat_screen.dart';

/// Echipa: colegii, chatul de grup, clopoțelul și cine te poate lua.
class TeamScreen extends StatelessWidget {
  final void Function(Member) onLocate;
  const TeamScreen({super.key, required this.onLocate});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Echipa')),
      body: ListenableBuilder(
        listenable: Listenable.merge([Cloud.i, Store.i]),
        builder: (context, _) {
          final c = Cloud.i;
          if (!c.online) return _NotConnected();
          final here = LocationHub.i.here;
          final list = c.members.values.toList()
            ..sort((a, b) {
              if (a.live != b.live) return a.live ? -1 : 1;
              if (here != null && a.point != null && b.point != null) {
                return meters(here, a.point!).compareTo(meters(here, b.point!));
              }
              return a.name.compareTo(b.name);
            });
          final pickups = _pickups(here);
          return ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 30), children: [
            _GroupTile(unread: c.unread('group')),
            if (pickups.isNotEmpty) ...[
              const _H('Trec pe lângă tine'),
              ...pickups.map((r) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.hail_rounded, color: HM.crew),
                      title: Text('${r.driver} · ${fmtClock(r.when)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text('${r.from.name} → ${r.to.name}', maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.chat_bubble_outline_rounded),
                      onTap: () {
                        final m = c.members[r.owner];
                        if (m != null) {
                          ChatScreen.open(context, chat: c.chatWith(m.uid), title: m.name, otherUid: m.uid);
                        }
                      },
                    ),
                  )),
            ],
            _H('Colegi (${list.length})'),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Încă nu e nimeni. Dă-le colegilor aplicația și același cod de echipă.',
                  style: TextStyle(color: HM.textDim),
                ),
              ),
            ...list.map((m) => _MemberTile(m: m, onLocate: () => onLocate(m))),
          ]);
        },
      ),
    );
  }

  /// Cursele colegilor care trec la mai puțin de 5 km de mine, în următoarele 12 ore.
  List<Ride> _pickups(dynamic here) {
    if (here == null) return const [];
    final now = DateTime.now();
    return Store.i.rides.where((r) {
      if (r.owner == Cloud.i.uid || r.driver == AppConfig.driverName) return false;
      if (r.when.isBefore(now.subtract(const Duration(hours: 2))) || r.when.isAfter(now.add(const Duration(hours: 12)))) {
        return false;
      }
      final pts = r.path.isEmpty ? [r.from.point, r.to.point] : r.path;
      return pts.any((p) => meters(here, p) < 5000);
    }).toList();
  }
}

class _H extends StatelessWidget {
  final String t;
  const _H(this.t);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(t.toUpperCase(),
            style: const TextStyle(fontSize: 11.5, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: HM.textDim)),
      );
}

class _GroupTile extends StatelessWidget {
  final int unread;
  const _GroupTile({required this.unread});
  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(color: HM.signal, borderRadius: BorderRadius.circular(14)),
          child: const Icon(Icons.forum_rounded, color: Colors.black),
        ),
        title: Text('Chat echipa ${AppConfig.teamCode}', style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: const Text('Toți colegii', style: TextStyle(color: HM.textDim)),
        trailing: unread > 0 ? _Badge(unread) : const Icon(Icons.chevron_right_rounded),
        onTap: () => ChatScreen.open(context, chat: 'group', title: 'Echipa ${AppConfig.teamCode}'),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final int n;
  const _Badge(this.n);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: HM.signal, borderRadius: BorderRadius.circular(10)),
        child: Text('$n', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900)),
      );
}

class _MemberTile extends StatelessWidget {
  final Member m;
  final VoidCallback onLocate;
  const _MemberTile({required this.m, required this.onLocate});

  String _status() {
    final here = LocationHub.i.here;
    final parts = <String>[];
    if (m.live) {
      parts.add(m.speedKmh > 8 ? 'în mers · ${m.speedKmh.round()} km/h' : 'oprit');
    } else {
      final a = m.age;
      parts.add(a.inHours < 1 ? 'acum ${a.inMinutes} min' : (a.inDays < 1 ? 'acum ${a.inHours} h' : 'offline'));
    }
    if (here != null && m.point != null) parts.add(fmtDistance(meters(here, m.point!)));
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final c = Cloud.i;
    final chat = c.chatWith(m.uid);
    final unread = c.unread(chat);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(children: [
            Stack(children: [
              Initials(name: m.name, color: m.live ? HM.crew : HM.textDim, size: 46),
              if (m.live)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(color: HM.crew, shape: BoxShape.circle, border: Border.all(color: HM.surface, width: 2.5)),
                  ),
                ),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                Text(_status(), style: const TextStyle(color: HM.textDim, fontSize: 12.5)),
              ]),
            ),
            IconButton(
              tooltip: 'Clopoțel',
              icon: const Icon(Icons.notifications_active_rounded, color: HM.jam),
              onPressed: () async {
                await c.ring(m.uid);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('L-ai strigat pe ${m.name}. Îi sună telefonul.')));
                }
              },
            ),
            Stack(children: [
              IconButton(
                tooltip: 'Mesaj',
                icon: const Icon(Icons.chat_bubble_rounded, color: HM.signal),
                onPressed: () => ChatScreen.open(context, chat: chat, title: m.name, otherUid: m.uid),
              ),
              if (unread > 0) Positioned(right: 4, top: 4, child: _Badge(unread)),
            ]),
            if (m.point != null)
              IconButton(tooltip: 'Pe hartă', icon: const Icon(Icons.my_location_rounded, color: HM.crew), onPressed: onLocate),
          ]),
        ),
      ),
    );
  }
}

class _NotConnected extends StatefulWidget {
  @override
  State<_NotConnected> createState() => _NotConnectedState();
}

class _NotConnectedState extends State<_NotConnected> {
  final _code = TextEditingController(text: AppConfig.teamCode);

  @override
  Widget build(BuildContext context) {
    final err = Cloud.i.error;
    return ListView(padding: const EdgeInsets.all(28), children: [
      const Icon(Icons.groups_rounded, size: 60, color: HM.crew),
      const SizedBox(height: 16),
      const Text('Intră în echipă', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      const Text(
        'Alege un cod și dă-l colegilor. Toți cei cu același cod se văd pe hartă, își scriu și se pot striga.',
        textAlign: TextAlign.center,
        style: TextStyle(color: HM.textDim),
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _code,
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(labelText: 'Cod echipă', hintText: 'ex: SOFERI-RA', prefixIcon: Icon(Icons.key_rounded)),
      ),
      const SizedBox(height: 14),
      FilledButton(
        onPressed: () async {
          if (_code.text.trim().length < 4) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Codul trebuie să aibă minim 4 caractere.')));
            return;
          }
          AppConfig.teamCode = _code.text;
          if (!Cloud.i.ready) await Cloud.i.init();
          Cloud.i.connect();
        },
        child: const Text('Intră'),
      ),
      if (err.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text('Eroare: ${err.length > 200 ? err.substring(0, 200) : err}', style: const TextStyle(color: HM.alert, fontSize: 12)),
      ],
    ]);
  }
}
