import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/theme.dart';
import '../services/cloud.dart';
import '../services/location.dart';

class Onboarding extends StatefulWidget {
  final VoidCallback onDone;
  const Onboarding({super.key, required this.onDone});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  final _name = TextEditingController(text: AppConfig.driverName);
  final _team = TextEditingController(text: AppConfig.teamCode);
  bool _busy = false;

  Future<void> _go() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Scrie-ți numele, ca să te recunoască colegii.')));
      return;
    }
    setState(() => _busy = true);
    AppConfig.driverName = _name.text;
    if (_team.text.trim().isNotEmpty) {
      AppConfig.teamCode = _team.text;
      Cloud.i.connect();
    }
    await LocationHub.i.askPermissions();
    await LocationHub.i.start();
    AppConfig.onboarded = true;
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    Widget perk(IconData i, String t, String s) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: HM.signal.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(12)),
              child: Icon(i, color: HM.signal, size: 21),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                Text(s, style: const TextStyle(color: HM.textDim, fontSize: 13)),
              ]),
            ),
          ]),
        );
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(26, 40, 26, 30), children: [
          Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: HM.signal, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.alt_route_rounded, color: Colors.black, size: 28),
            ),
            const SizedBox(width: 12),
            const Text('HartaMea', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -0.8)),
          ]),
          const SizedBox(height: 26),
          const Text('Drumul tău și al colegilor, pe aceeași hartă.',
              style: TextStyle(fontSize: 30, height: 1.12, fontWeight: FontWeight.w900, letterSpacing: -1)),
          const SizedBox(height: 30),
          perk(Icons.navigation_rounded, 'Navigație cu trafic live', 'Trasee pe drum, variante, timp real de sosire.'),
          perk(Icons.campaign_rounded, 'Alerte de pe drum', 'Ștau, poliție, accidente, drumuri închise.'),
          perk(Icons.warehouse_rounded, 'Locuri cu program', 'Curți de predare, autobuze, note pentru colegi.'),
          perk(Icons.route_rounded, 'Cursele voastre', 'Vezi cine trece pe lângă tine și cine te poate lua.'),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Numele tău', prefixIcon: Icon(Icons.person_rounded, color: HM.signal)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _team,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Cod echipă (de la colegi)',
              hintText: 'ex: SOFERI-RA',
              prefixIcon: Icon(Icons.groups_rounded, color: HM.crew),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _go,
            child: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.black))
                : const Text('Pornește'),
          ),
          const SizedBox(height: 12),
          const Text(
            'Aplicația îți cere locația „tot timpul” ca să meargă și cu ecranul închis, plus notificările.',
            textAlign: TextAlign.center,
            style: TextStyle(color: HM.textDim, fontSize: 12),
          ),
        ]),
      ),
    );
  }
}
