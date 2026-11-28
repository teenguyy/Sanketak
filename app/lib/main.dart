import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'models.dart';
import 'screens/alert_screen.dart';
import 'screens/alerts_screen.dart';
import 'screens/home_screen.dart';
import 'screens/intro_screen.dart';
import 'screens/login_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/setup_screen.dart';
import 'screens/trips_screen.dart';
import 'ui/kit.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: C.bg,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  await Api.instance.init();
  runApp(const SanketakApp());
}

class SanketakApp extends StatefulWidget {
  const SanketakApp({super.key});
  @override
  State<SanketakApp> createState() => _SanketakAppState();
}

class _SanketakAppState extends State<SanketakApp> {
  AppUser? _user;
  bool _checking = true;
  bool _introSeen = true;

  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    AppUser? user;
    try {
      user = await Api.instance.session();
    } catch (_) {
      user = null;
    }
    final seen = await IntroScreen.seen();
    if (mounted) {
      setState(() {
        _user = user;
        _introSeen = seen;
        _checking = false;
      });
    }
  }

  Future<void> _loggedIn(AppUser u) async {
    final seen = await IntroScreen.seen();
    if (mounted) {
      setState(() {
        _user = u;
        _introSeen = seen;
      });
    }
  }

  Future<void> _logout() async {
    await Api.instance.logout();
    if (mounted) setState(() => _user = null);
  }

  @override
  Widget build(BuildContext context) {
    final Widget home = _checking
        ? const _Splash()
        : _user == null
            ? LoginScreen(onLoggedIn: _loggedIn)
            : !_introSeen
                ? IntroScreen(
                    key: const ValueKey('intro'),
                    name: _user!.displayName,
                    onDone: () => setState(() => _introSeen = true),
                  )
                : HomeShell(key: ValueKey(_user!.id), user: _user!, onLogout: _logout);
    return MaterialApp(
      title: 'Sanketak',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: AnimatedSwitcher(duration: const Duration(milliseconds: 350), child: home),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: BrandMark(size: 64)),
    );
  }
}

/// Signed-in app: loads the vehicle, keeps its live data fresh and opens the
/// accident screen automatically when a crash or fall comes in.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.user, required this.onLogout});
  final AppUser user;
  final Future<void> Function() onLogout;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;
  Device? _device;
  List<Device> _devices = const [];
  bool _loading = true;
  static const _selectedKey = 'selected_device';
  String? _error;

  final ValueNotifier<Dashboard?> _dash = ValueNotifier(null);
  Timer? _poll;
  bool _foreground = true;
  int? _alertShownFor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDevice();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _dash.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _refresh();
  }

  /// Picks the vehicle remembered on this phone (or the first one).
  Future<Device?> _pick(List<Device> devices) async {
    if (devices.isEmpty) return null;
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getInt(_selectedKey);
    return devices.firstWhere((d) => d.id == id, orElse: () => devices.first);
  }

  Future<void> _loadDevice() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final devices = await Api.instance.myDevices();
      final picked = await _pick(devices);
      if (!mounted) return;
      setState(() {
        _devices = devices;
        _device = picked;
      });
      if (_device != null) _startPolling();
    } on ApiException catch (e) {
      if (e.isUnauthenticated) {
        await widget.onLogout();
        return;
      }
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Check your internet connection and try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Switch the vehicle every screen shows (remembered on this phone).
  Future<void> _selectDevice(int id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_selectedKey, id);
    final next = _devices.firstWhere((d) => d.id == id, orElse: () => _devices.first);
    if (!mounted) return;
    setState(() {
      _device = next;
      _tab = 0;
      _alertShownFor = null;
    });
    _dash.value = null;
    _startPolling();
  }

  void _startPolling() {
    _poll?.cancel();
    _refresh();
    // The website gets pushed updates; the app checks every 3 s while it is open.
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_foreground) _refresh();
    });
  }

  Future<void> _refresh() async {
    final device = _device;
    if (device == null) return;
    try {
      final d = await Api.instance.dashboard(device.id);
      if (!mounted) return;
      _dash.value = d;
      _maybeOpenAlert(d);
    } on ApiException catch (e) {
      if (e.isUnauthenticated) await widget.onLogout();
    } catch (_) {
      // Offline for a moment: keep showing the last data.
    }
  }

  void _maybeOpenAlert(Dashboard d) {
    final a = d.openAlert;
    if (a == null || !a.isAccident || !a.isOpen || _alertShownFor == a.id) return;
    _alertShownFor = a.id;
    HapticFeedback.heavyImpact();
    Navigator.of(context).push(PageRouteBuilder(
      fullscreenDialog: true,
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (_, __, ___) => AlertScreen(dashboard: _dash, alertId: a.id, onRefresh: _refresh),
      transitionsBuilder: (_, anim, __, child) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(scale: Tween(begin: 1.04, end: 1.0).animate(anim), child: child),
      ),
    ));
  }

  Future<void> _deviceChanged() async {
    try {
      final devices = await Api.instance.myDevices();
      Device? current;
      for (final d in devices) {
        if (d.id == _device?.id) current = d;
      }
      if (mounted && devices.isNotEmpty) {
        setState(() {
          _devices = devices;
          _device = current ?? devices.first;
        });
      }
    } catch (_) {}
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: C.text, strokeWidth: 2.5)));
    }
    if (_error != null) {
      return Scaffold(body: Center(child: ErrorRetry(message: _error!, onRetry: _loadDevice)));
    }
    if (_device == null) {
      return SetupScreen(onCreated: _loadDevice, onLogout: widget.onLogout);
    }
    final device = _device!;
    final pages = [
      HomeScreen(key: ValueKey('home-${device.id}'), dashboard: _dash, onRefresh: _refresh, onOpenAlert: () {
        _alertShownFor = null;
        final d = _dash.value;
        if (d != null) _maybeOpenAlert(d);
      }),
      TripsScreen(key: ValueKey('trips-${device.id}'), deviceId: device.id, speedLimit: device.speedLimitKmh),
      AlertsScreen(key: ValueKey('alerts-${device.id}'), deviceId: device.id),
      SettingsScreen(
        key: ValueKey('settings-${device.id}'),
        user: widget.user,
        device: device,
        devices: _devices,
        onSelectDevice: _selectDevice,
        onLogout: widget.onLogout,
        onChanged: _deviceChanged,
      ),
    ];

    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: _NavBar(index: _tab, onTap: (i) {
        HapticFeedback.selectionClick();
        setState(() => _tab = i);
      }),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;

  static const _items = [
    (Icons.speed_rounded, 'Live'),
    (Icons.route_rounded, 'Trips'),
    (Icons.notifications_none_rounded, 'Alerts'),
    (Icons.tune_rounded, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: C.card, border: Border(top: BorderSide(color: C.line))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(children: [
            for (var i = 0; i < _items.length; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: index == i ? C.soft : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(_items[i].$1, size: 23, color: index == i ? C.text : C.faint),
                      const SizedBox(height: 3),
                      Text(_items[i].$2,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: index == i ? FontWeight.w700 : FontWeight.w500,
                            color: index == i ? C.text : C.faint,
                          )),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
