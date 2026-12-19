import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/theme.dart';
import '../services/location.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _name = TextEditingController(text: AppConfig.driverName);
  late final _key = TextEditingController(text: AppConfig.prefs.getString('tomtom_key') ?? '');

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
        _section('Hărți și trafic'),
        TextField(
          controller: _key,
          decoration: InputDecoration(
            labelText: 'Cheie TomTom',
            hintText: AppConfig.hasTomTom ? 'Activă' : 'Lipește cheia aici',
            prefixIcon: Icon(Icons.key_rounded, color: AppConfig.hasTomTom ? HM.crew : HM.jam),
          ),
          onChanged: (v) => setState(() => AppConfig.tomtomKey = v),
        ),
        const SizedBox(height: 8),
        Text(
          AppConfig.hasTomTom
              ? 'Trafic live, incidente, căutare și trasee TomTom sunt active.'
              : 'Fără cheie, aplicația folosește hărți OpenStreetMap, fără trafic live.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 30),
        Center(child: Text('HartaMea 0.1', style: Theme.of(context).textTheme.bodySmall)),
      ]),
    );
  }
}
