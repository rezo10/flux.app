import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// flutter_dotenv kaldırıldı — credentials supabase_client.dart'ta hardcode
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timeago/timeago.dart' as timeago;

import 'app_router.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/reset_password_screen.dart';
import 'features/home/main_scaffold.dart';
import 'features/splash/animated_splash_screen.dart';
import 'services/notification_service.dart';
import 'supabase_client.dart';
import 'theme.dart';
import 'widgets/flux_logo.dart';

Future<void> main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  // 1. Supabase — kritik, beklenecek
  await initSupabase();

  // 2. Logo Precache — paralel, beklenecek (hızlı)
  if (!kIsWeb) {
    rootBundle.load(kFluxLogoAssetPath).catchError((_) => ByteData(0));
  }

  // Setup timeago localization
  timeago.setLocaleMessages('tr', timeago.TrMessages());
  timeago.setDefaultLocale('tr');

  // 3. Firebase & Bildirim — arka planda başlat, runApp'i BLOKLAMA
  if (!kIsWeb) {
    Firebase.initializeApp().then((_) {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      return NotificationService.instance.initialize();
    }).catchError((e) {
      debugPrint('Firebase/Notification init error: $e');
    });
  }

  // Supabase hazır → hemen çalıştır
  runApp(buildApp());
}

/// Kök widget — çıkış yapınca uygulamayı yeniden başlatmak için (runApp(buildApp())).
Widget buildApp() => const ProviderScope(child: FluxApp());

/// Auth state ile giriş/çıkış ekranı seçilir; StreamBuilder signOut sonrası otomatik LoginScreen gösterir.
/// Native splash kullanılıyor, ekstra AnimatedSplashPage kaldırıldı (premium UX).
class FluxApp extends StatefulWidget {
  const FluxApp({super.key});

  @override
  State<FluxApp> createState() => _FluxAppState();
}

class _FluxAppState extends State<FluxApp> {
  StreamSubscription<AuthState>? _authSubscription;
  StreamSubscription<Uri>? _deepLinkSubscription;
  bool _isRecoveryFlow = false;

  @override
  void initState() {
    super.initState();
    _isRecoveryFlow = _detectRecoveryFlow();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      authState,
    ) {
      if (authState.event != AuthChangeEvent.passwordRecovery) return;
      final nav = appNavigatorKey.currentState;
      if (nav == null || !nav.mounted) return;
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => const ResetPasswordScreen(),
        ),
      );
      if (mounted) {
        setState(() => _isRecoveryFlow = true);
      }
    });

    // Native deep link dinleyicisi (fluxapp:// scheme)
    if (!kIsWeb) {
      _initDeepLinks();
    }
  }

  Future<void> _initDeepLinks() async {
    final appLinks = AppLinks();

    // Uygulama kapalıyken gelip açan link
    try {
      final initialLink = await appLinks.getInitialLink();
      if (initialLink != null) {
        _handleDeepLink(initialLink);
      }
    } catch (_) {}

    // Uygulama açıkken gelen link
    _deepLinkSubscription = appLinks.uriLinkStream.listen(
      _handleDeepLink,
      onError: (_) {},
    );
  }

  void _handleDeepLink(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();

    // fluxapp://reset-password → şifre sıfırlama ekranı
    if (scheme == 'fluxapp' && host == 'reset-password') {
      // Supabase token'ları URL'de gelebilir; önce session'a dönüştür
      _processAuthUri(uri, openResetScreen: true);
      return;
    }

    // fluxapp://auth-callback → e-posta doğrulama tamamlandı, ana sayfaya geç
    if (scheme == 'fluxapp' && host == 'auth-callback') {
      _processAuthUri(uri, openResetScreen: false);
      return;
    }

    // https://flux-app.app/post/<id> → ilgili post'a git (gelecekte)
    if ((scheme == 'https' || scheme == 'http') &&
        host == 'flux-app.app' &&
        path.startsWith('/post/')) {
      // şu an için sadece uygulamayı aç (post detay sayfası implemente edilirse buraya eklenecek)
      _navigateToHome();
    }
  }

  Future<void> _processAuthUri(Uri uri, {required bool openResetScreen}) async {
    try {
      // PKCE: "code" query param varsa session'a çevir
      final code = uri.queryParameters['code'];
      if (code != null && code.isNotEmpty) {
        await supabase.auth.exchangeCodeForSession(code);
      }
    } catch (_) {}

    if (!mounted) return;
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;

    if (openResetScreen) {
      nav.push(
        MaterialPageRoute<void>(builder: (_) => const ResetPasswordScreen()),
      );
    } else {
      _navigateToHome();
    }
  }

  void _navigateToHome() {
    if (supabase.auth.currentSession == null) return;
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    nav.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const MainScaffold()),
      (_) => false,
    );
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _deepLinkSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = snapshot.hasData
            ? snapshot.data!.session
            : supabase.auth.currentSession;
        return MaterialApp(
          navigatorKey: appNavigatorKey,
          title: 'FLUX',
          debugShowCheckedModeBanner: false,
          theme: buildFluxTheme(),
          home: _AuthGate(
            key: ValueKey(session?.user.id ?? 'out'),
            session: session,
            forceResetScreen: _isRecoveryFlow,
          ),
        );
      },
    );
  }

  bool _detectRecoveryFlow() {
    if (!kIsWeb) return false;
    final uri = Uri.base;
    final query = uri.queryParameters;

    final frag = uri.fragment;
    final fragmentParams = <String, String>{};
    if (frag.isNotEmpty) {
      final normalized = frag.startsWith('/') ? frag.substring(1) : frag;
      final idx = normalized.indexOf('?');
      if (idx >= 0 && idx < normalized.length - 1) {
        final q = normalized.substring(idx + 1);
        fragmentParams.addAll(Uri.splitQueryString(q));
      } else if (normalized.contains('=')) {
        fragmentParams.addAll(Uri.splitQueryString(normalized));
      }
    }

    bool has(Map<String, String> p, String key, [String? value]) {
      if (!p.containsKey(key)) return false;
      if (value == null) return true;
      return p[key]?.toLowerCase() == value.toLowerCase();
    }

    // Supabase recovery links can be query-based, fragment-based, or code-based.
    return has(query, 'type', 'recovery') ||
        has(fragmentParams, 'type', 'recovery') ||
        has(query, 'access_token') ||
        has(fragmentParams, 'access_token') ||
        has(query, 'refresh_token') ||
        has(fragmentParams, 'refresh_token') ||
        has(query, 'code') ||
        has(fragmentParams, 'code') ||
        has(query, 'token_hash') ||
        has(fragmentParams, 'token_hash');
  }
}

/// Auth gate: oturum varsa MainScaffold, yoksa LoginScreen. Native splash sonrası direkt gösteriliyor.
class _AuthGate extends StatefulWidget {
  final Session? session;
  final bool forceResetScreen;

  const _AuthGate({
    super.key,
    required this.session,
    required this.forceResetScreen,
  });

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  static bool _hasBeenLoggedIn = false;
  bool _showSplash = true; // Two-Stage Splash animasyonunu başlat!

  @override
  void initState() {
    super.initState();
    if (widget.session != null) _hasBeenLoggedIn = true;
  }

  @override
  Widget build(BuildContext context) {
    if (_showSplash) {
      return AnimatedSplashScreen(
        onReady: () {
          if (mounted) {
            setState(() => _showSplash = false);
          }
        },
      );
    }
    
    final session = widget.session;
    if (widget.forceResetScreen) return const ResetPasswordScreen();
    if (session != null) _hasBeenLoggedIn = true;
    // Çıkış sonrası session null → doğrudan giriş ekranı
    if (session == null && _hasBeenLoggedIn) return const LoginScreen();
    return session == null ? const LoginScreen() : const MainScaffold();
  }
}
