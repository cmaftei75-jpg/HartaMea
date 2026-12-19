import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../services/location.dart';
import '../services/geo_api.dart';
import 'place_editor.dart';
import 'search_screen.dart';

class PlacesScreen extends StatelessWidget {
  final void Function(SavedPlace) onShow;
  const PlacesScreen({super.key, required this.onShow});

  Future<void> _add(BuildContext context) async {
    final s = await SearchScreen.pick(context, hint: 'Caută locul (ex: Mosolf, gară…)');
    if (s == null || !context.mounted) return;
    await PlaceEditor.open(context, SavedPlace(id: newId(), name: s.name, address: s.address, point: s.point));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Locuri')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context),
        backgroundColor: HM.signal,
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add_location_alt_rounded),
        label: const Text('Loc nou', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([Store.i, LocationHub.i]),
        builder: (context, _) {
          final here = LocationHub.i.here;
          final list = [...Store.i.places];
          if (here != null) list.sort((a, b) => meters(here, a.point).compareTo(meters(here, b.point)));
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.warehouse_rounded, size: 54, color: HM.line),
                  const SizedBox(height: 16),
                  Text('Niciun loc salvat', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(
                    'Salvează curțile de predare, dealerii și gările, cu program, autobuze și note. '
                    'Sau ține apăsat pe hartă oriunde.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ]),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 100),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, k) {
              final p = list[k];
              return Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(HM.radius),
                  onTap: () => onShow(p),
                  onLongPress: () => PlaceEditor.open(context, p),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(color: HM.info.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(14)),
                        child: const Icon(Icons.warehouse_rounded, color: HM.info),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.name, style: Theme.of(context).textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                          if (p.hours.isNotEmpty)
                            Text(p.hours, style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis)
                          else if (p.address.isNotEmpty)
                            Text(p.address, style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ]),
                      ),
                      if (here != null)
                        Text(fmtDistance(meters(here, p.point)),
                            style: const TextStyle(color: HM.textDim, fontWeight: FontWeight.w700, fontSize: 12.5)),
                    ]),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
