import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/config.dart';
import 'core/models.dart';
import 'core/store.dart';
import 'core/theme.dart';
import 'services/location.dart';
import 'services/road_warner.dart';
import 'screens/map_screen.dart';
import 'screens/onboarding.dart';
import 'screens/places_screen.dart';
import 'screens/rides_screen.dart';
import 'screens/settings_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.init();
  Store.i.load();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: HM.surface,
  ));
  runApp(const HartaMeaApp());
}

class HartaMeaApp extends StatefulWidget {
  const HartaMeaApp({super.key});
  @override
  State<HartaMeaApp> createState() => _HartaMeaAppState();
}

class _HartaMeaAppState extends State<HartaMeaApp> {
  bool _onboarded = AppConfig.onboarded;

  @override
  void initState() {
    super.initState();
    RoadWarner.i.start();
    if (_onboarded) LocationHub.i.start();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HartaMea',
      debugShowCheckedModeBanner: false,
      theme: HM.dark(),
      home: _onboarded ? const Shell() : Onboarding(onDone: () => setState(() => _onboarded = true)),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  void _toMap() => setState(() => _tab = 0);

  @override
  Widget build(BuildContext context) {
    final pages = [
      MapScreen(key: MapScreen.globalKey),
      RidesScreen(onShow: (Ride r) {
        _toMap();
        WidgetsBinding.instance.addPostFrameCallback((_) => MapScreen.globalKey.currentState?.focus(r.from.point, zoom: 11));
      }),
      PlacesScreen(onShow: (SavedPlace p) {
        _toMap();
        WidgetsBinding.instance.addPostFrameCallback(
            (_) => MapScreen.globalKey.currentState?.planTo(Spot(p.name, p.address, p.point)));
      }),
      const SettingsScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (k) => setState(() => _tab = k),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map_rounded), label: 'Hartă'),
          NavigationDestination(icon: Icon(Icons.route_outlined), selectedIcon: Icon(Icons.route_rounded), label: 'Curse'),
          NavigationDestination(
              icon: Icon(Icons.bookmark_border_rounded), selectedIcon: Icon(Icons.bookmark_rounded), label: 'Locuri'),
          NavigationDestination(icon: Icon(Icons.tune_rounded), selectedIcon: Icon(Icons.tune_rounded), label: 'Setări'),
        ],
      ),
    );
  }
}
