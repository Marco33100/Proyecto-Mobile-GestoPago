import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestopago_app/main.dart';
import 'package:gestopago_app/models/login_session.dart';
import 'package:gestopago_app/screens/admin_search_page.dart';
import 'package:gestopago_app/screens/home_page.dart';
import 'package:gestopago_app/screens/login_page.dart';
import 'package:gestopago_app/screens/reconciliation_page.dart';
import 'package:gestopago_app/services/admin_api_service.dart';
import 'package:gestopago_app/services/auth_api_service.dart';
import 'package:gestopago_app/services/payment_api_service.dart';
import 'package:gestopago_app/storage/session_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

LoginSession testSession({String rol = 'CLIENTE'}) => LoginSession(
  accessToken: 'token-prueba',
  tokenType: 'Bearer',
  expiresAt: DateTime.now().add(const Duration(hours: 1)),
  userId: 'usuario',
  email: 'uno@example.com',
  identifier: 'uno@example.com',
  fullName: 'Marco Martinez',
  rol: rol,
);

class FakeSessionStore implements SessionStore {
  LoginSession? session;
  bool failRead = false;
  bool failClear = false;
  int clears = 0;
  @override
  Future<LoginSession?> current() async {
    if (failRead) throw StateError('Almacenamiento no disponible');
    return session;
  }

  @override
  Future<void> save(LoginSession value) async => session = value;
  @override
  Future<void> clear() async {
    clears++;
    if (failClear) throw StateError('Almacenamiento no disponible');
    session = null;
  }
}

void main() {
  testWidgets('fallo al restaurar la sesion siempre termina la carga', (
    tester,
  ) async {
    final store = FakeSessionStore()..failRead = true;
    final client = MockClient((_) async => http.Response('', 204));
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: SessionGate(authApi: AuthApiService(client), sessionStore: store),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.textContaining('No fue posible recuperar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'logout revoca en API antes de borrar la credencial y evita doble envio',
    (tester) async {
      final store = FakeSessionStore()..session = testSession();
      final response = Completer<http.Response>();
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        expect(request.url.path, '/api/auth/logout');
        expect(request.headers['Authorization'], 'Bearer token-prueba');
        expect(store.clears, 0);
        return response.future;
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: SessionGate(
            authApi: AuthApiService(client),
            sessionStore: store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsOneWidget);
      await tester.tap(find.text('Cuenta'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.widget<HomePage>(find.byType(HomePage)).isLoggingOut,
        isTrue,
      );
      // Incluso si otra acción solicita el cierre mientras la API responde,
      // SessionGate debe conservar una sola revocación en curso.
      unawaited(tester.widget<HomePage>(find.byType(HomePage)).onLogout());
      await tester.pump();
      expect(requests, 1);
      response.complete(http.Response('', 204));
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(store.session, isNull);
      expect(store.clears, 1);
    },
  );

  testWidgets(
    'sin red limpia local y avisa que no confirmo revocacion remota',
    (tester) async {
      final store = FakeSessionStore()..session = testSession();
      final client = MockClient(
        (_) async => throw const SocketException('offline'),
      );
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: SessionGate(
            authApi: AuthApiService(client),
            sessionStore: store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cuenta'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(store.session, isNull);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(
        find.textContaining('La sesion remota podria seguir activa'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'fallo al borrar la credencial no deja al usuario atrapado en inicio',
    (tester) async {
      final store = FakeSessionStore()
        ..session = testSession()
        ..failClear = true;
      final client = MockClient((_) async => http.Response('', 204));
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: SessionGate(
            authApi: AuthApiService(client),
            sessionStore: store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cuenta'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.textContaining('No fue posible borrar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'si otro dispositivo toma la sesion vuelve al login y explica por que',
    (tester) async {
      final store = FakeSessionStore()..session = testSession();
      var replaced = false;
      final client = MockClient((request) async {
        expect(request.url.path, '/api/auth/sesion');
        expect(request.headers['Authorization'], 'Bearer token-prueba');
        return replaced
            ? http.Response(
                '{"codigo":2,"mensaje":"x","datos":{"plataforma":"WEB"}}',
                401,
              )
            : http.Response('{"codigo":1,"datos":{}}', 200);
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: SessionGate(
            authApi: AuthApiService(client),
            sessionStore: store,
            sessionCheckInterval: const Duration(seconds: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsOneWidget, reason: 'sigue vigente');

      // Con una pantalla y un modal abiertos encima, el login no debe quedar tapado.
      final home = tester.element(find.byType(HomePage));
      unawaited(
        Navigator.of(home).push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Pantalla encima')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(
        showDialog<void>(
          context: home,
          builder: (_) => const AlertDialog(content: Text('Modal encima')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Modal encima'), findsOneWidget);

      replaced = true;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.text('Pantalla encima'), findsNothing);
      expect(find.text('Modal encima'), findsNothing);
      expect(store.session, isNull);
      expect(
        find.text(
          'Tu sesión se cerró porque iniciaste sesión en la plataforma web.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'una respuesta que llega al cerrarse la sesion no quita el login',
    (tester) async {
      final store = FakeSessionStore()..session = testSession(rol: 'EJECUTIVO');
      var replaced = false;
      final client = MockClient(
        (_) async => replaced
            ? http.Response('{"codigo":2,"datos":{"plataforma":"WEB"}}', 401)
            : http.Response('{"codigo":1,"datos":{}}', 200),
      );
      addTearDown(client.close);
      final answer = Completer<http.Response>();
      final actions = MockClient((_) => answer.future);
      addTearDown(actions.close);
      final user = testSession(rol: 'EJECUTIVO');
      await tester.pumpWidget(
        MaterialApp(
          home: SessionGate(
            authApi: AuthApiService(client),
            sessionStore: store,
            sessionCheckInterval: const Duration(seconds: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(
        Navigator.of(tester.element(find.byType(HomePage))).push(
          MaterialPageRoute<void>(
            builder: (_) => ClientDetailPage(
              client: const {'id': 7, 'nombre': 'Ana', 'activo': false},
              api: AdminApiService(PaymentApiService(actions, user), user),
              authApi: AuthApiService(client),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Reactivar cliente'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reactivar cliente'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      replaced = true;
      while (store.session != null) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      // La pantalla todavía se está cerrando cuando contesta el servidor.
      answer.complete(http.Response('{"codigo":1,"datos":{"id":7}}', 200));
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'una propuesta que llega al cerrarse la sesion no tapa el login',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final user = testSession(rol: 'EJECUTIVO');
      final store = FakeSessionStore()..session = user;
      var replaced = false;
      final client = MockClient(
        (_) async => replaced
            ? http.Response('{"codigo":2,"datos":{"plataforma":"WEB"}}', 401)
            : http.Response('{"codigo":1,"datos":{}}', 200),
      );
      addTearDown(client.close);
      final answer = Completer<http.Response>();
      final actions = MockClient((_) => answer.future);
      addTearDown(actions.close);
      await tester.pumpWidget(
        MaterialApp(
          home: SessionGate(
            authApi: AuthApiService(client),
            sessionStore: store,
            sessionCheckInterval: const Duration(seconds: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(
        Navigator.of(tester.element(find.byType(HomePage))).push(
          MaterialPageRoute<void>(
            builder: (_) => ProposalCreatePage(
              api: AdminApiService(PaymentApiService(actions, user), user),
              payment: const {
                'pagoId': 'p',
                'versionPago': 4,
                'upc': 'ABC1234567',
                'monto': 10,
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final field in {
        'idTransaccion': '123',
        'autorizacion': '456',
        'folioProveedor': 'folio',
        'evidenciaProveedor': 'Evidencia oficial verificada con el proveedor',
        'motivo': 'Confirmación oficial del pago',
      }.entries) {
        await tester.enterText(
          find.byKey(ValueKey('proposal-${field.key}')),
          field.value,
        );
      }
      for (final target in [
        find.byType(CheckboxListTile),
        find.text('Registrar propuesta').last,
        find.text('Confirmar'),
      ]) {
        await tester.ensureVisible(target);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(target);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      replaced = true;
      while (store.session != null) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      answer.complete(
        http.Response('{"codigo":1,"datos":{"propuestaId":"x"}}', 200),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(ProposalReviewPage), findsNothing);
    },
  );

  testWidgets('otra cuenta en el mismo navegador cierra la pantalla anterior', (
    tester,
  ) async {
    final store = FakeSessionStore()..session = testSession();
    var other = false;
    final client = MockClient(
      (_) async => http.Response(
        '{"codigo":1,"datos":{"id":"${other ? 'otro' : 'usuario'}"}}',
        200,
      ),
    );
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: SessionGate(
          authApi: AuthApiService(client),
          sessionStore: store,
          sessionCheckInterval: const Duration(seconds: 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsOneWidget, reason: 'misma cuenta');

    other = true;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.textContaining('otra cuenta'), findsOneWidget);
    expect(store.clears, 0, reason: 'lo guardado es de la cuenta nueva');
  });

  testWidgets('sin red la revision periodica no cierra la sesion', (
    tester,
  ) async {
    final store = FakeSessionStore()..session = testSession();
    final client = MockClient(
      (_) async => throw const SocketException('offline'),
    );
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: SessionGate(
          authApi: AuthApiService(client),
          sessionStore: store,
          sessionCheckInterval: const Duration(seconds: 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsOneWidget);
    expect(store.session, isNotNull);
  });

  test(
    'logout ya revocado acepta 401, pero error servidor no se oculta',
    () async {
      final expired = MockClient((_) async => http.Response('', 401));
      final offline = MockClient(
        (_) async => http.Response('<html>proxy</html>', 503),
      );
      addTearDown(expired.close);
      addTearDown(offline.close);
      await AuthApiService(expired).logout(testSession());
      await expectLater(
        AuthApiService(offline).logout(testSession()),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 503)),
      );
    },
  );

  test('JSON con tipos incorrectos se convierte en error controlado', () async {
    final client = MockClient(
      (_) async => http.Response(
        '{"accessToken":42,"expiresAt":"2026-10-03","user":{}}',
        200,
      ),
    );
    addTearDown(client.close);
    await expectLater(
      AuthApiService(
        client,
      ).login(email: 'uno@example.com', password: 'Segura123!'),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'INVALID_RESPONSE'),
      ),
    );
  });

  test('timeout aplica tambien al cierre de sesion', () async {
    final response = Completer<http.Response>();
    final client = MockClient((_) => response.future);
    addTearDown(client.close);
    await expectLater(
      AuthApiService(
        client,
        requestTimeout: const Duration(milliseconds: 5),
      ).logout(testSession()),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'CONNECTION_TIMEOUT'),
      ),
    );
    response.complete(http.Response('', 204));
  });
}
