import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;

import 'config/http_client_factory.dart';
import 'storage/session_store_factory.dart';
import 'storage/session_store.dart';
import 'models/login_session.dart';
import 'screens/home_page.dart';
import 'screens/login_page.dart';
import 'services/auth_api_service.dart';
import 'theme.dart';
import 'widgets/brand_wordmark.dart';
import 'widgets/paper_background.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GestopagoApp());
}

class GestopagoApp extends StatefulWidget {
  const GestopagoApp({super.key});

  @override
  State<GestopagoApp> createState() => _GestopagoAppState();
}

class _GestopagoAppState extends State<GestopagoApp> {
  late final http.Client _httpClient;
  late final AuthApiService _authApi;

  @override
  void initState() {
    super.initState();
    _httpClient = createHttpClient();
    _authApi = AuthApiService(_httpClient);
  }

  @override
  void dispose() {
    _httpClient.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gestopago',
      debugShowCheckedModeBanner: false,
      theme: gestopagoTheme(),
      // Textos propios de Flutter (calendario, tooltips) en español.
      locale: const Locale('es', 'MX'),
      supportedLocales: const [Locale('es', 'MX')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: SessionGate(authApi: _authApi),
    );
  }
}

class SessionGate extends StatefulWidget {
  const SessionGate({
    super.key,
    required this.authApi,
    this.sessionStore,
    // shortcut: pregunta cada 3 s por pantalla abierta; pasar a avisos del
    // servidor (SSE) si hay muchos usuarios a la vez.
    this.sessionCheckInterval = const Duration(seconds: 3),
  });

  final AuthApiService authApi;
  final SessionStore? sessionStore;

  /// Cada cuánto se confirma que la sesión no se abrió en otro dispositivo.
  final Duration sessionCheckInterval;

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> with WidgetsBindingObserver {
  LoginSession? _session;
  bool _loading = true;
  bool _loggingOut = false;
  bool _checking = false;
  Timer? _sessionTimer;

  late final SessionStore _store =
      widget.sessionStore ?? createSessionStore(widget.authApi);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restoreSession();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sessionTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkSession();
  }

  void _setSession(LoginSession? session) {
    setState(() => _session = session);
    _sessionTimer?.cancel();
    _sessionTimer = session == null
        ? null
        : Timer.periodic(widget.sessionCheckInterval, (_) => _checkSession());
    // Las pantallas y modales abiertos encima taparían el login.
    if (session == null) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  /// Si otro dispositivo tomó la sesión (o expiró), vuelve al login y avisa.
  Future<void> _checkSession() async {
    final session = _session;
    if (session == null || _checking || _loggingOut) return;
    _checking = true;
    try {
      final ended = await widget.authApi.endedSession(session);
      if (ended == null || !mounted || _session != session) return;
      try {
        // Con otra cuenta, lo guardado ya es de la sesión nueva: no se borra.
        if (!ended.otherAccount) await _store.clear();
      } catch (_) {
        // La sesión ya no sirve en el servidor; se sale de todos modos.
      }
      if (!mounted) return;
      _setSession(null);
      _showNotice(ended.message);
    } finally {
      _checking = false;
    }
  }

  Future<void> _restoreSession() async {
    try {
      final session = await _store.current();
      if (mounted) _setSession(session);
    } catch (_) {
      _showNotice(
        'No fue posible recuperar la sesion local. Inicia sesion nuevamente.',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    final session = _session;
    final warnings = <String>[];
    try {
      if (session != null) await widget.authApi.logout(session);
    } catch (_) {
      warnings.add(
        'No se pudo confirmar el cierre en el servidor. La sesion remota podria seguir activa.',
      );
    }
    try {
      await _store.clear();
    } catch (_) {
      warnings.add(
        'No fue posible borrar la sesion guardada en el dispositivo.',
      );
    } finally {
      if (mounted) {
        _loggingOut = false;
        _setSession(null);
        if (warnings.isNotEmpty) _showNotice(warnings.join(' '));
      }
    }
  }

  void _showNotice(String message) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            duration: const Duration(seconds: 8),
            showCloseIcon: true,
          ),
        );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: PaperBackground(
          child: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BrandWordmark(centered: true),
                  SizedBox(height: 26),
                  CircularProgressIndicator(
                    semanticsLabel: 'Restaurando sesión',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final session = _session;
    if (session != null) {
      return HomePage(
        session: session,
        onLogout: _logout,
        authApi: widget.authApi,
        isLoggingOut: _loggingOut,
      );
    }
    return LoginPage(
      authApi: widget.authApi,
      sessionStore: _store,
      onAuthenticated: _setSession,
    );
  }
}
