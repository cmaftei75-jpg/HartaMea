import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';

/// Adaugă sau editează un loc: curte de predare, dealer, gară...
class PlaceEditor extends StatefulWidget {
  final SavedPlace place;
  const PlaceEditor({super.key, required this.place});

  static Future<void> open(BuildContext context, SavedPlace p) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlaceEditor(place: p), fullscreenDialog: true));

  @override
  State<PlaceEditor> createState() => _PlaceEditorState();
}

class _PlaceEditorState extends State<PlaceEditor> {
  late final _name = TextEditingController(text: widget.place.name);
  late final _addr = TextEditingController(text: widget.place.address);
  late final _hours = TextEditingController(text: widget.place.hours);
  late final _transit = TextEditingController(text: widget.place.transit);
  late final _notes = TextEditingController(text: widget.place.notes);

  bool get _exists => Store.i.places.any((p) => p.id == widget.place.id);

  void _save() {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Dă-i un nume locului.')));
      return;
    }
    final p = widget.place
      ..name = _name.text.trim()
      ..address = _addr.text.trim()
      ..hours = _hours.text.trim()
      ..transit = _transit.text.trim()
      ..notes = _notes.text.trim();
    Store.i.upsertPlace(p);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    Widget field(TextEditingController c, String label, IconData icon, {String? hint, int lines = 1}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: c,
            minLines: lines,
            maxLines: lines == 1 ? 1 : 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: label, hintText: hint, prefixIcon: Icon(icon, color: HM.info)),
          ),
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(_exists ? 'Editează locul' : 'Loc nou'),
        actions: [
          if (_exists)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: HM.alert),
              onPressed: () {
                Store.i.removePlace(widget.place.id);
                Navigator.pop(context);
              },
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        field(_name, 'Nume', Icons.label_rounded, hint: 'ex: Mosolf Kippenheim'),
        field(_addr, 'Adresă', Icons.place_rounded),
        field(_hours, 'Program', Icons.schedule_rounded, hint: 'ex: L–V 07:00–16:30, Sâ închis'),
        field(_transit, 'Transport în comun', Icons.directions_bus_rounded,
            hint: 'ex: bus 105 din gară, la :15 și :45', lines: 2),
        field(_notes, 'Note pentru colegi', Icons.sticky_note_2_rounded,
            hint: 'ex: cheia la poarta 3, sună la interfon', lines: 3),
        const SizedBox(height: 8),
        FilledButton(onPressed: _save, child: const Text('Salvează')),
      ]),
    );
  }
}
