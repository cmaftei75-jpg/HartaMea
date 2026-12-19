import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/theme.dart';
import '../services/cloud.dart';
import '../services/location.dart';
import '../widgets/map_pins.dart';
import '../services/navigator.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _name = TextEditingController(text: AppConfig.driverName);
  late final _team = TextEditingController(text: AppConfig.teamCode);

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
        child: Text(t.toUpperCase(),
            style: const TextStyle(fontSize: 11.5, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: HM.textDim)),
      );

  Widget _switch(String title, String sub, bool v, ValueChanged<bool> on) => Card(
        child: SwitchListTile(
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(sub, style: const TextStyle(color: HM.textDim, fontSize: 12.5)),
          value: v,
          onChanged: (x) => setState(() => on(x)),
        ),
      );

  Future<void> _pickVoice() async {
    final voices = await TurnByTurn.i.romanianVoices();
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: voices.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(28),
                  child: Text(
                    'Nu am găsit voci românești. Instalează „Servicii Google de redare vocală” din Play Store, '
                    'apoi în Setări telefon → Accesibilitate → Redare text în vorbire, alege Google și descarcă limba română.',
                  ),
                )
              : ListView(shrinkWrap: true, children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Text('Atinge o voce ca s-o asculți', style: TextStyle(color: HM.textDim)),
                  ),
                  for (var k = 0; k < voices.length; k++)
                    ListTile(
                      leading: Icon(
                        AppConfig.voiceName == voices[k]['name'] ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                        color: HM.signal,
                      ),
                      title: Text('Vocea ${k + 1}${(voices[k]['name'] ?? '').contains('network') ? ' · naturală' : ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(voices[k]['name'] ?? '', style: const TextStyle(color: HM.textDim, fontSize: 12)),
                      onTap: () async {
                        await TurnByTurn.i.useVoice(voices[k]['name']!, voices[k]['locale']!);
                        await TurnByTurn.i.speakNow('Peste 300 de metri, virați la dreapta.');
                        if (mounted) setState(() {});
                        if (ctx.mounted) (ctx as Element).markNeedsBuild();
                      },
                    ),
                ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Setări')),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 40), children: [
        _section('Profil'),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Numele tău', prefixIcon: Icon(Icons.person_rounded, color: HM.signal)),
          onChanged: (v) => AppConfig.driverName = v,
        ),
        _section('Navigație'),
        _switch('Ghidaj vocal', 'Instrucțiuni în română, viraj cu viraj', AppConfig.voiceOn, (v) => AppConfig.voiceOn = v),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.record_voice_over_rounded, color: HM.signal),
            title: const Text('Vocea navigației', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(AppConfig.voiceName.isEmpty ? 'Automat (vocea Google)' : AppConfig.voiceName,
                style: const TextStyle(color: HM.textDim, fontSize: 12.5)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickVoice,
          ),
        ),
        const SizedBox(height: 8),
        _switch('Evită taxele de drum', 'Vignete, autostrăzi cu plată', AppConfig.avoidTolls, (v) => AppConfig.avoidTolls = v),
        const SizedBox(height: 8),
        _switch('Evită autostrăzile', '', AppConfig.avoidMotorways, (v) => AppConfig.avoidMotorways = v),
        const SizedBox(height: 8),
        _switch('Evită feriboturile', '', AppConfig.avoidFerries, (v) => AppConfig.avoidFerries = v),
        _section('Fundal'),
        _switch(
          'Merge și cu aplicația închisă',
          'Păstrează locația activă, cu o mică notificare',
          AppConfig.backgroundOn,
          (v) {
            AppConfig.backgroundOn = v;
            LocationHub.i.start();
          },
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.verified_user_rounded, color: HM.crew),
            title: const Text('Permisiuni', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Locație tot timpul, notificări', style: TextStyle(color: HM.textDim, fontSize: 12.5)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => LocationHub.i.askPermissions().then((_) => LocationHub.i.start()),
          ),
        ),
        _section('Echipa'),
        TextField(
          controller: _team,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Cod echipă',
            hintText: 'ex: SOFERI-RA',
            prefixIcon: Icon(Icons.groups_rounded, color: HM.crew),
          ),
          onSubmitted: (v) {
            AppConfig.teamCode = v;
            Cloud.i.connect();
            setState(() {});
          },
        ),
        const SizedBox(height: 8),
        ListenableBuilder(
          listenable: Cloud.i,
          builder: (context, _) => Text(
            Cloud.i.online
                ? 'Conectat la echipa ${AppConfig.teamCode} · ${Cloud.i.members.length} colegi'
                : (Cloud.i.error.isNotEmpty
                    ? 'Nu mă pot conecta: ${Cloud.i.error.length > 120 ? Cloud.i.error.substring(0, 120) : Cloud.i.error}'
                    : 'Scrie același cod ca și colegii tăi și apasă Enter. Doar cine știe codul vă vede.'),
            style: TextStyle(color: Cloud.i.online ? HM.crew : HM.textDim, fontSize: 12.5),
          ),
        ),
        _section('Cum apari pe hartă'),
        SizedBox(
          height: 96,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final v in const [('dot', 'Punct'), ('car', 'Mașină'), ('van', 'Dubă'), ('truck', 'Camion'), ('carrier', 'Transportor')])
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: GestureDetector(
                  onTap: () => setState(() => AppConfig.vehicle = v.$1),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 84,
                    decoration: BoxDecoration(
                      color: AppConfig.vehicle == v.$1 ? HM.signal.withValues(alpha: 0.14) : HM.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppConfig.vehicle == v.$1 ? HM.signal : HM.line, width: AppConfig.vehicle == v.$1 ? 1.6 : 1),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      SizedBox(width: 48, height: 48, child: FittedBox(child: MePuck(heading: 0, navigating: false, style: v.$1))),
                      const SizedBox(height: 4),
                      Text(v.$2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 30),
        Center(child: Text('HartaMea 0.3', style: Theme.of(context).textTheme.bodySmall)),
      ]),
    );
  }
}
