import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/config.dart';
import 'core/models.dart';
import 'core/store.dart';
import 'core/theme.dart';
import 'services/location.dart';
import 'services/cloud.dart';
import 'services/notify.dart';
import 'services/road_warner.dart';
import 'screens/team_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/map_screen.dart';
import 'screens/onboarding.dart';
import 'screens/places_screen.dart';
import 'screens/rides_screen.dart';
import 'screens/settings_screen.dart';

final navKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Memorie mare pentru plăcile hărții: zoom și mutări fără re-descărcare.
  PaintingBinding.instance.imageCache
    ..maximumSize = 3000
    ..maximumSizeBytes = 400 << 20;
  await AppConfig.init();
  await AppConfig.prefs.remove('tomtom_key');
  Store.i.load();
  await Notify.init();
  Cloud.i.init();
  Notify.onTap = (payload) {
    if (!payload.startsWith('chat:')) return;
    final chat = payload.substring(5);
    String title = 'Chat comun';
    String? other;
    if (chat != 'group') {
      other = chat.split('_').firstWhere((u) => u != Cloud.i.uid, orElse: () => '');
      title = Cloud.i.members[other]?.name ?? 'Coleg';
    }
    navKey.currentState?.push(MaterialPageRoute(builder: (_) => ChatScreen(chat: chat, title: title, otherUid: other)));
  };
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
      navigatorKey: navKey,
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
      TeamScreen(onLocate: (Member m) {
        _toMap();
        WidgetsBinding.instance.addPostFrameCallback((_) => MapScreen.globalKey.currentState?.focus(m.point!, zoom: 15));
      }),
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
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups_rounded), label: 'Echipa'),
          NavigationDestination(icon: Icon(Icons.route_outlined), selectedIcon: Icon(Icons.route_rounded), label: 'Curse'),
          NavigationDestination(
              icon: Icon(Icons.bookmark_border_rounded), selectedIcon: Icon(Icons.bookmark_rounded), label: 'Locuri'),
          NavigationDestination(icon: Icon(Icons.tune_rounded), selectedIcon: Icon(Icons.tune_rounded), label: 'Setări'),
        ],
      ),
    );
  }
}
