import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pages/admin_extra.dart';
import 'pages/auth.dart';
import 'pages/shell.dart';
import 'backend.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseBackend.init();
  final prefs = await SharedPreferences.getInstance();
  final store = HubStore(prefs, SupabaseBackend());
  final start = store.init();
  runApp(SchoolHubApp(store: store, starting: start));
}

class SchoolHubApp extends StatefulWidget {
  const SchoolHubApp({super.key, required this.store, required this.starting});
  final HubStore store;
  final Future<void> starting;

  @override
  State<SchoolHubApp> createState() => _SchoolHubAppState();
}

class _SchoolHubAppState extends State<SchoolHubApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Pull the latest records whenever the app comes back to the foreground.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.store.refresh();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'SchoolHub',
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: widget.store.themeMode,
          home: AppEntry(store: widget.store, starting: widget.starting),
        ),
      );
}

/// A short branded launch screen, followed by the correct app state.
class AppEntry extends StatefulWidget {
  const AppEntry({super.key, required this.store, required this.starting});
  final HubStore store;
  final Future<void> starting;

  @override
  State<AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<AppEntry> {
  Timer? _timer;
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1150), () {
      if (mounted) setState(() => _showSplash = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    if (_showSplash || store.state == SessionState.booting) return const _SchoolHubSplash();
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (!store.configured) return const ConfigMissingPage();
        switch (store.state) {
          case SessionState.booting:
            return const _SchoolHubSplash();
          case SessionState.signedOut:
            return LoginPage(store: store);
          case SessionState.needsSchool:
            return CompleteSetupPage(store: store);
          case SessionState.ready:
            if (store.needsNewPassword) return NewPasswordPage(store: store);
            if (store.needsConsent) return ConsentPage(store: store);
            return ShellPage(key: ValueKey(store.current!.id), store: store);
        }
        return LoginPage(store: store);
      },
    );
  }
}

/// A short branded launch screen, followed by the correct app state.
class _SchoolHubSplash extends StatelessWidget {
  const _SchoolHubSplash();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(gradient: brandGradient),
          child: Stack(
            children: [
              Positioned(
                top: -95,
                right: -70,
                child: _GlowCircle(size: 270, color: Colors.white),
              ),
              Positioned(
                bottom: -125,
                left: -85,
                child: _GlowCircle(size: 310, color: accentGold),
              ),
              SafeArea(
                child: Center(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: .88, end: 1),
                    duration: const Duration(milliseconds: 850),
                    curve: Curves.easeOutBack,
                    builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Logo(kind: LogoKind.white, height: 112),
                        const SizedBox(height: 25),
                        Text(
                          'SCHOOL MANAGEMENT, SIMPLIFIED',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: tint(Colors.white, .84),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2.0,
                          ),
                        ),
                        const SizedBox(height: 34),
                        SizedBox(
                          width: 25,
                          height: 25,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            valueColor: AlwaysStoppedAnimation<Color>(tint(Colors.white, .9)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 24,
                left: 0,
                right: 0,
                child: Text(
                  'A better way to run your school',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: tint(Colors.white, .65), fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      );
}

class _GlowCircle extends StatelessWidget {
  const _GlowCircle({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: tint(color, .055),
          ),
        ),
      );
}
