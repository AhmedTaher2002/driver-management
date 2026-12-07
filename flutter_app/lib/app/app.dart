import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/lock_screen.dart';
import '../l10n/app_localizations.dart';
import 'auth_controller.dart';
import 'router.dart';
import 'session.dart';
import 'theme.dart';

class FleetApp extends StatefulWidget {
  const FleetApp({super.key, required this.session, required this.auth});

  final AppSession session;
  final AuthController auth;

  @override
  State<FleetApp> createState() => _FleetAppState();
}

class _FleetAppState extends State<FleetApp> with WidgetsBindingObserver {
  late final GoRouter _router = buildRouter(widget.session);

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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Leaving the app locks it: a phone handed to someone else must not open on
    // the settlement screen.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      widget.auth.lock();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppSessionScope(
      session: widget.session,
      child: ListenableBuilder(
        listenable: Listenable.merge([widget.session, widget.auth]),
        builder: (context, _) => MaterialApp.router(
          builder: (context, child) => Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => widget.auth.noteActivity(),
            child: widget.auth.locked
                ? LockScreen(auth: widget.auth)
                : (child ?? const SizedBox.shrink()),
          ),
          debugShowCheckedModeBanner: false,
          title: 'Fleet Manager',
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: widget.session.themeMode,
          locale: widget.session.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          routerConfig: _router,
        ),
      ),
    );
  }
}
