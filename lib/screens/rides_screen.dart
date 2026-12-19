import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../services/cloud.dart';
import '../services/geo_api.dart';
import 'search_screen.dart';

/// Cursele mele: A → B, cu ora. Pe hartă apar ca linii verzi.
class RidesScreen extends StatelessWidget {
  final void Function(Ride) onShow;
  const RidesScreen({super.key, required this.onShow});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Curse')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => RideEditor.open(context),
        backgroundColor: HM.signal,
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Cursă nouă', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListenableBuilder(
        listenable: Store.i,
        builder: (context, _) {
          final rides = Store.i.rides;
          if (rides.isEmpty) {
            return const _Empty(
              icon: Icons.route_rounded,
              title: 'Nicio cursă încă',
              text: 'Pune de unde iei mașina și unde o duci. Colegii o să vadă pe hartă cine trece pe lângă ei.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 100),
            itemCount: rides.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, k) => _RideTile(ride: rides[k], onShow: () => onShow(rides[k])),
          );
        },
      ),
    );
  }
}

class _RideTile extends StatelessWidget {
  final Ride ride;
  final VoidCallback onShow;
  const _RideTile({required this.ride, required this.onShow});

  @override
  Widget build(BuildContext context) {
    final w = ride.when;
    const days = ['Lu', 'Ma', 'Mi', 'Jo', 'Vi', 'Sâ', 'Du'];
    final today = DateTime.now();
    final isToday = w.year == today.year && w.month == today.month && w.day == today.day;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(HM.radius),
        onTap: onShow,
        onLongPress: () => RideEditor.open(context, ride: ride),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 56,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: (isToday ? HM.signal : HM.surfaceHigh).withValues(alpha: isToday ? 0.15 : 1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(children: [
                Text(isToday ? 'Azi' : days[w.weekday - 1],
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: isToday ? HM.signal : HM.textDim)),
                Text(fmtClock(w), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Stop(color: HM.crew, hollow: true, text: ride.from.name),
                Padding(
                  padding: const EdgeInsets.only(left: 4.5),
                  child: Container(width: 2, height: 12, color: HM.line),
                ),
                _Stop(color: HM.crew, hollow: false, text: ride.to.name),
                if (ride.lengthMeters > 0) ...[
                  const SizedBox(height: 6),
                  Text('${fmtDistance(ride.lengthMeters)} · ${fmtDuration(ride.durationSeconds)}${ride.note.isEmpty ? '' : ' · ${ride.note}'}',
                      style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: HM.textDim),
          ]),
        ),
      ),
    );
  }
}

class _Stop extends StatelessWidget {
  final Color color;
  final bool hollow;
  final String text;
  const _Stop({required this.color, required this.hollow, required this.text});
  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: hollow ? Colors.transparent : color,
            border: Border.all(color: color, width: 2.4),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
      ]);
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  const _Empty({required this.icon, required this.title, required this.text});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 54, color: HM.line),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      );
}

class RideEditor extends StatefulWidget {
  final Ride? ride;
  const RideEditor({super.key, this.ride});

  static Future<void> open(BuildContext context, {Ride? ride}) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => RideEditor(ride: ride), fullscreenDialog: true));

  @override
  State<RideEditor> createState() => _RideEditorState();
}

class _RideEditorState extends State<RideEditor> {
  Spot? _from;
  Spot? _to;
  late DateTime _when;
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.ride;
    _from = r?.from;
    _to = r?.to;
    _when = r?.when ?? DateTime.now().add(const Duration(hours: 1));
    _note.text = r?.note ?? '';
  }

  Future<void> _pickTime() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 60)),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
    if (t == null) return;
    setState(() => _when = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _save() async {
    if (_from == null || _to == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Alege de unde și până unde.')));
      return;
    }
    setState(() => _saving = true);
    final routes = await GeoApi.routes(_from!.point, _to!.point);
    final best = routes.isNotEmpty ? routes.first : null;
    // Păstrăm traseul ușor: maxim ~300 de puncte.
    var path = best?.points ?? [_from!.point, _to!.point];
    if (path.length > 300) {
      final step = (path.length / 300).ceil();
      path = [for (var k = 0; k < path.length; k += step) path[k], path.last];
    }
    Store.i.upsertRide(Ride(
      id: widget.ride?.id ?? newId(),
      from: _from!,
      to: _to!,
      when: _when,
      note: _note.text.trim(),
      driver: AppConfig.driverName,
      owner: Cloud.i.uid,
      path: path,
      lengthMeters: best?.lengthMeters ?? 0,
      durationSeconds: best?.travelSeconds ?? 0,
    ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    Widget pick(String label, Spot? s, bool start, VoidCallback onTap) => Card(
          child: ListTile(
            onTap: onTap,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            leading: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: start ? Colors.transparent : HM.crew,
                border: Border.all(color: HM.crew, width: 2.6),
              ),
            ),
            title: Text(s?.name ?? label,
                style: TextStyle(fontWeight: FontWeight.w700, color: s == null ? HM.textDim : HM.text)),
            subtitle: s != null && s.address.isNotEmpty ? Text(s.address, maxLines: 1, overflow: TextOverflow.ellipsis) : null,
          ),
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.ride == null ? 'Cursă nouă' : 'Editează cursa'),
        actions: [
          if (widget.ride != null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: HM.alert),
              onPressed: () {
                Store.i.removeRide(widget.ride!.id);
                Navigator.pop(context);
              },
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        pick('De unde iei mașina?', _from, true, () async {
          final s = await SearchScreen.pick(context, hint: 'Punctul A');
          if (s != null) setState(() => _from = s);
        }),
        const SizedBox(height: 10),
        pick('Unde o predai?', _to, false, () async {
          final s = await SearchScreen.pick(context, hint: 'Punctul B');
          if (s != null) setState(() => _to = s);
        }),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            onTap: _pickTime,
            leading: const Icon(Icons.event_rounded, color: HM.signal),
            title: Text(
              '${_when.day.toString().padLeft(2, '0')}.${_when.month.toString().padLeft(2, '0')}.${_when.year}  ·  ${fmtClock(_when)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text('Când pleci'),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Notă (opțional)',
            hintText: 'ex: am loc pentru un coleg, BMW X3',
            prefixIcon: Icon(Icons.sticky_note_2_rounded, color: HM.textDim),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.black))
              : const Text('Salvează cursa'),
        ),
      ]),
    );
  }
}
