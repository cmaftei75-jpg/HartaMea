import 'dart:async';

import 'package:flutter/material.dart';

import 'package:latlong2/latlong.dart';

import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../services/geo_api.dart';
import '../services/location.dart';

/// Căutare adrese și locuri. Returnează un [Spot].
class SearchScreen extends StatefulWidget {
  final String hint;
  const SearchScreen({super.key, this.hint = 'Unde mergi?'});

  static Future<Spot?> pick(BuildContext context, {String hint = 'Unde mergi?'}) =>
      Navigator.of(context).push<Spot>(MaterialPageRoute(builder: (_) => SearchScreen(hint: hint)));

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<Spot> _results = [];
  bool _loading = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      if (q.trim().length < 2) {
        setState(() => _results = []);
        return;
      }
      setState(() => _loading = true);
      final r = await GeoApi.search(q, near: LocationHub.i.here);
      if (!mounted || _ctrl.text != q) return;
      setState(() {
        _results = r;
        _loading = false;
      });
    });
  }

  void _choose(Spot s) {
    Store.i.addRecent(s);
    Navigator.of(context).pop(s);
  }

  @override
  Widget build(BuildContext context) {
    final saved = Store.i.places;
    final recents = Store.i.recents;
    final showingDefault = _ctrl.text.trim().length < 2;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: TextField(
            controller: _ctrl,
            autofocus: true,
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            onSubmitted: (q) {
              if (q.trim().length < 2) return;
              Navigator.of(context).pop(Spot(q.trim(), '', const LatLng(0, 0), category: '__query__'));
            },
            decoration: InputDecoration(
              hintText: widget.hint,
              prefixIcon: const Icon(Icons.search_rounded, color: HM.textDim),
              suffixIcon: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : (_ctrl.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _ctrl.clear();
                            _onChanged('');
                          })),
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          if (showingDefault && LocationHub.i.here != null)
            _Row(
              icon: Icons.my_location_rounded,
              color: HM.signal,
              title: 'Locația mea',
              subtitle: 'Unde sunt acum',
              onTap: () => _choose(Spot('Locația mea', '', LocationHub.i.here!)),
            ),
          if (showingDefault)
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 10, 8, 4),
              child: Text(
                'Nu găsești un loc? În Google Maps apasă Distribuie → Copiază linkul și lipește-l aici. '
                'Merg și coordonate, ex: 48.3537, 11.7861.',
                style: TextStyle(color: HM.textDim, fontSize: 12.5),
              ),
            ),
          if (showingDefault && saved.isNotEmpty) ...[
            const _Header('Locuri salvate'),
            ...saved.map((p) => _Row(
                  icon: Icons.bookmark_rounded,
                  color: HM.info,
                  title: p.name,
                  subtitle: p.address.isEmpty ? (p.hours.isEmpty ? '' : 'Program: ${p.hours}') : p.address,
                  onTap: () => _choose(Spot(p.name, p.address, p.point)),
                )),
          ],
          if (showingDefault && recents.isNotEmpty) ...[
            const _Header('Recente'),
            ...recents.map((s) => _Row(
                  icon: Icons.history_rounded,
                  color: HM.textDim,
                  title: s.name,
                  subtitle: s.address,
                  onTap: () => _choose(s),
                )),
          ],
          if (!showingDefault)
            _Row(
              icon: Icons.manage_search_rounded,
              color: HM.info,
              title: 'Caută „${_ctrl.text.trim()}” în jur',
              subtitle: 'Toate rezultatele pe hartă',
              onTap: () => Navigator.of(context).pop(Spot(_ctrl.text.trim(), '', const LatLng(0, 0), category: '__query__')),
            ),
          if (!showingDefault)
            ..._results.map((s) => _Row(
                  icon: Icons.place_rounded,
                  color: HM.signal,
                  title: s.name,
                  subtitle: s.address,
                  trailing: s.distanceMeters != null ? fmtDistance(s.distanceMeters!) : null,
                  onTap: () => _choose(s),
                )),
          if (!showingDefault && !_loading && _results.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Nimic găsit. Încearcă altă scriere.', style: TextStyle(color: HM.textDim))),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 18, 8, 6),
        child: Text(text.toUpperCase(),
            style: const TextStyle(fontSize: 11.5, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: HM.textDim)),
      );
}

class _Row extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? trailing;
  final VoidCallback onTap;
  const _Row(
      {required this.icon, required this.color, required this.title, required this.subtitle, this.trailing, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
              if (subtitle.isNotEmpty)
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
          if (trailing != null) Text(trailing!, style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    );
  }
}
