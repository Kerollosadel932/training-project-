import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:settings_screen/main.dart' show AppSettings, SettingsScreen;
import 'package:shared_preferences/shared_preferences.dart';

import 'core/app_services.dart';
import 'core/constants/app_strings.dart';
import 'core/routes/app_routes.dart';
import 'core/theme/app_theme.dart';
import 'data/models/auth_user.dart';
import 'services/tts_service.dart';
import 'widgets/app_nav_bar.dart';

class GuidePathApp extends StatefulWidget {
  const GuidePathApp({
    super.key,
    this.settings,
    this.services,
  });

  final AppSettings? settings;
  final AppServices? services;

  @override
  State<GuidePathApp> createState() => _GuidePathAppState();
}

class _GuidePathAppState extends State<GuidePathApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final ValueNotifier<int> _repaintTick = ValueNotifier<int>(0);
  late final AppServices _services;
  late final bool _ownsTts;
  late final Future<AppSettings> _settingsFuture;
  late final Map<String, WidgetBuilder> _routes;
  AppSettings? _listeningSettings;
  StreamSubscription<AuthUser?>? _authSubscription;
  String? _boundUid;

  static const Set<String> _publicRoutes = {
    AppRoutes.splash,
    AppRoutes.auth,
    AppRoutes.forgotPassword,
  };

  void _attachSettingsListener(AppSettings settings) {
    if (_listeningSettings == settings) return;
    _listeningSettings?.removeListener(_onSettingsChanged);
    _listeningSettings = settings;
    settings.addListener(_onSettingsChanged);
  }

  void _onSettingsChanged() {
    if (mounted) {
      _repaintTick.value++;
    }
  }

  @override
  void initState() {
    super.initState();
    final AppSettings? initialSettings =
        widget.settings ?? widget.services?.settings;
    if (widget.services != null) {
      _services = widget.services!;
      _ownsTts = false;
      if (initialSettings != null) {
        _services.settings = initialSettings;
        _services.tts.attachSettings(initialSettings);
      }
    } else {
      _ownsTts = true;
      _services = AppServices(
        tts: TtsService(settings: initialSettings),
        settings: initialSettings,
      );
    }

    if (initialSettings != null) {
      _attachSettingsListener(initialSettings);
    }

    _settingsFuture = initialSettings != null
        ? Future<AppSettings>.value(initialSettings)
        : SharedPreferences.getInstance().then((prefs) {
            final AppSettings loaded = AppSettings(prefs);
            _services.settings ??= loaded;
            _services.tts.attachSettings(_services.settings);
            _attachSettingsListener(_services.settings!);
            _onSettingsChanged();
            return _services.settings!;
          });

    _authSubscription =
        _services.auth.authStateChanges.listen((AuthUser? user) {
      final String? previousUid = _boundUid;
      final String? nextUid = user?.id;
      if (nextUid == previousUid) return;
      _boundUid = nextUid;
      if (nextUid != null) {
        unawaited(_services.bindUser(nextUid));
      } else {
        unawaited(_services.clearUser());
        if (previousUid != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _navigatorKey.currentState?.pushNamedAndRemoveUntil(
              AppRoutes.auth,
              (route) => false,
            );
          });
        }
      }
    });

    final Map<String, WidgetBuilder> rawRoutes = AppRoutes.buildRoutes(
      initialSettings,
      (_) => FutureBuilder<AppSettings>(
        future: _settingsFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return SettingsScreen(
            settings: snapshot.data!,
            bottomNavigationBar:
                const AppNavBar(currentTab: AppNavTab.settings),
          );
        },
      ),
    );
    _routes = rawRoutes.map((String name, WidgetBuilder builder) {
      if (_publicRoutes.contains(name)) {
        return MapEntry(name, builder);
      }
      return MapEntry(
        name,
        (BuildContext context) => _ProtectedRouteGuard(
          child: builder(context),
        ),
      );
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _listeningSettings?.removeListener(_onSettingsChanged);
    if (_ownsTts) {
      _services.tts.dispose();
    }
    _repaintTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: _services,
      child: ValueListenableBuilder<int>(
        valueListenable: _repaintTick,
        builder: (context, _, __) => _buildMaterialApp(_services.settings),
      ),
    );
  }

  Widget _buildMaterialApp(AppSettings? settings) {
    final bool highContrast = settings?.contrast ?? false;
    final bool darkMode = settings?.darkMode ?? false;
    final double scale =
        settings == null ? 1.0 : (AppSettings.textScales[settings.size] ?? 1.0);

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      theme: highContrast ? AppTheme.highContrast : AppTheme.light,
      darkTheme: highContrast ? AppTheme.highContrastDark : AppTheme.dark,
      themeMode: darkMode ? ThemeMode.dark : ThemeMode.light,
      initialRoute: AppRoutes.splash,
      routes: _routes,
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        final double systemScale = MediaQuery.textScalerOf(context).scale(1.0);
        final double effectiveScale =
            systemScale > 1.0 ? math.max(systemScale, scale) : scale;
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(effectiveScale),
          ),
          child: child,
        );
      },
    );
  }
}

/// Prevents unauthenticated users from viewing protected routes.
class _ProtectedRouteGuard extends StatefulWidget {
  const _ProtectedRouteGuard({required this.child});

  final Widget child;

  @override
  State<_ProtectedRouteGuard> createState() => _ProtectedRouteGuardState();
}

class _ProtectedRouteGuardState extends State<_ProtectedRouteGuard> {
  Future<bool>? _authCheckFuture;
  bool _redirectScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _authCheckFuture ??= AppScope.of(context).auth.isLoggedIn();
  }

  void _redirectToAuth() {
    if (_redirectScheduled) return;
    _redirectScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.auth,
        (route) => false,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _authCheckFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data != true) {
          _redirectToAuth();
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return widget.child;
      },
    );
  }
}
