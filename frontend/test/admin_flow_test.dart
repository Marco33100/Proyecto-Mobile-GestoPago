import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:gestopago_app/models/login_session.dart';
import 'package:gestopago_app/screens/admin_search_page.dart';
import 'package:gestopago_app/screens/reconciliation_page.dart';
import 'package:gestopago_app/screens/register_page.dart';
import 'package:gestopago_app/screens/management_page.dart';
import 'package:gestopago_app/services/admin_api_service.dart';
import 'package:gestopago_app/services/auth_api_service.dart';
import 'package:gestopago_app/services/payment_api_service.dart';
import 'package:gestopago_app/theme.dart';
import 'package:gestopago_app/widgets/responsive.dart';

LoginSession session({String role = 'EJECUTIVO'}) => LoginSession(
  accessToken: 'test-token',
  tokenType: 'Bearer',
  expiresAt: DateTime.utc(2030),
  userId: 'operator-two',
  email: 'operator@example.com',
  identifier: 'operator',
  fullName: 'Operador',
  rol: role,
);

http.Response ok(Map<String, dynamic> data) => http.Response(
  jsonEncode({'codigo': 1, 'datos': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

AdminApiService api(http.Client client, {String role = 'EJECUTIVO'}) {
  final user = session(role: role);
  return AdminApiService(PaymentApiService(client, user), user);
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'menú de gestión móvil muestra las cuatro secciones sin errores visuales',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = MockClient((_) async => ok({}));
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: gestopagoTheme(),
          home: ManagementPage(
            session: session(),
            authApi: AuthApiService(client),
            api: api(client),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Clientes'), findsOneWidget);
      expect(find.text('Usuarios'), findsOneWidget);
      expect(find.text('Cuentas bancarias'), findsOneWidget);
      expect(find.text('Conciliación'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'editar cliente conserva CURP y RFC y no envía saldo ni contraseña',
    (tester) async {
      Map<String, dynamic>? sent;
      final client = MockClient((request) async {
        expect(request.method, 'PUT');
        expect(request.url.path, '/api/clientes');
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return ok({'id': 7});
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: gestopagoTheme(),
          home: RegisterPage(
            authApi: AuthApiService(client),
            session: session(),
            adminApi: api(client),
            initialClient: const {
              'id': 7,
              'nombre': 'Ana',
              'apellidoPaterno': 'Martinez',
              'apellidoMaterno': 'Lopez',
              'fechaNacimiento': '1990-01-01',
              'curp': 'MALM900101HDFRPR01',
              'rfc': 'MALM900101AB1',
              'nacionalidad': 'Mexicana',
              'correo': 'ana@example.com',
              'telefonoMovil': '5512345678',
              'sexo': 'FEMENINO',
              'estadoCivil': 'SOLTERO',
              'ocupacion': 'Ingeniera',
              'empresa': 'Empresa',
              'ingresoMensual': 15000.50,
              'domicilio': {
                'calle': 'Reforma',
                'numeroExterior': '12',
                'colonia': 'Centro',
                'municipio': 'Cuauhtemoc',
                'estado': 'CDMX',
                'codigoPostal': '01234',
                'pais': 'Mexico',
              },
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('curp')))
            .enabled,
        isFalse,
      );
      await tapVisible(tester, find.text('Continuar'));
      await tapVisible(tester, find.text('Continuar'));
      expect(find.byKey(const ValueKey('contrasena')), findsNothing);
      await tapVisible(tester, find.text('Guardar cambios').last);
      expect(sent?['id'], 7);
      final data = sent?['datos'] as Map<String, dynamic>;
      expect(data['nombre'], 'Ana');
      expect(data.keys, isNot(contains('curp')));
      expect(data.keys, isNot(contains('rfc')));
      expect(data.keys, isNot(contains('contrasena')));
      expect(data.keys, isNot(contains('saldo')));
      expect(data.keys, isNot(contains('id')));
    },
  );

  testWidgets('propuesta usa datos originales del caso y exige evidencia', (
    tester,
  ) async {
    Map<String, dynamic>? sent;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/consulta')) {
        return ok({'estado': 'PROPUESTA', 'propuestoPor': 'operator-two'});
      }
      sent = jsonDecode(request.body) as Map<String, dynamic>;
      return ok({'propuestaId': sent!['propuestaId']});
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: gestopagoTheme(),
        home: ProposalCreatePage(
          api: api(client),
          payment: const {
            'pagoId': 'payment',
            'versionPago': 4,
            'upc': 'ABC1234567',
            'monto': 10,
          },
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
      final finder = find.byKey(ValueKey('proposal-${field.key}'));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.enterText(finder, field.value);
    }
    await tapVisible(tester, find.text('Registrar propuesta'));
    expect(sent, isNull);
    await tapVisible(tester, find.byType(CheckboxListTile));
    await tapVisible(tester, find.text('Registrar propuesta'));
    expect(sent, isNull);
    await tapVisible(tester, find.text('Confirmar'));
    expect(sent?['pagoId'], 'payment');
    expect(sent?['versionPago'], 4);
    expect(sent?['upc'], 'ABC1234567');
    expect(sent?['monto'], '10');
    expect(sent?['propuestaId'], matches(r'^[0-9a-f-]{36}$'));
    expect(find.text('Revisar propuesta'), findsWidgets);
  });

  test('conserva mensajes públicos de conflicto sin reintentar', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response(
        jsonEncode({
          'codigo': '02',
          'mensaje': 'Saldo disponible insuficiente para realizar el pago.',
        }),
        409,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);
    await expectLater(
      PaymentApiService(client, session()).request('/api/pagos/preparar', {}),
      throwsA(
        isA<PaymentFailure>()
            .having((e) => e.status, 'status', 409)
            .having(
              (e) => e.message,
              'mensaje',
              contains('Saldo disponible insuficiente'),
            ),
      ),
    );
    expect(calls, 1);
  });

  test(
    'sanitiza fallos internos y conserva estado HTTP de respuestas HTML',
    () async {
      for (final body in [
        '<html>SQL password trace</html>',
        jsonEncode({'codigo': '02', 'mensaje': 'SQL password trace'}),
      ]) {
        final client = MockClient((_) async => http.Response(body, 503));
        addTearDown(client.close);
        await expectLater(
          PaymentApiService(
            client,
            session(),
          ).request('/api/pagos/consulta', {}),
          throwsA(
            isA<PaymentFailure>()
                .having((e) => e.status, 'status', 503)
                .having(
                  (e) => e.message,
                  'sin detalles internos',
                  isNot(contains('SQL')),
                ),
          ),
        );
      }
    },
  );

  test(
    'una respuesta pendiente conserva el estado y no provoca otro envío',
    () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response(
          jsonEncode({
            'codigo': '02',
            'datos': {'estado': 'REVISION', 'pagoId': 'p'},
          }),
          202,
        );
      });
      addTearDown(client.close);
      final data = await PaymentApiService(
        client,
        session(),
      ).request('/api/pagos/autorizar', {});
      expect(data['estado'], 'REVISION');
      expect(calls, 1);
    },
  );

  test(
    'cliente no puede invocar acciones administrativas desde el adaptador',
    () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return ok({});
      });
      addTearDown(client.close);
      await expectLater(
        api(client, role: 'CLIENTE').search('usuarios', {}, 0),
        throwsA(isA<PaymentFailure>()),
      );
      expect(calls, 0);
    },
  );

  test(
    'búsqueda paginada envía criterios por DTO y estado vacío es válido',
    () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/clientes/consulta');
        expect(request.headers['Authorization'], 'Bearer test-token');
        expect(jsonDecode(request.body), {
          'nombre': 'Ana',
          'pagina': 2,
          'tamanio': 20,
        });
        return http.Response(
          '{"codigo":0,"mensaje":"No se encontraron datos"}',
          200,
        );
      });
      addTearDown(client.close);
      final result = await api(client).search('clientes', {'nombre': 'Ana'}, 2);
      expect(result.items, isEmpty);
      expect(result.last, isTrue);
    },
  );

  test(
    'desactivar cuenta usa PATCH y una sola identificación sin saldo',
    () async {
      final client = MockClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/api/cuentas');
        expect(jsonDecode(request.body), {
          'numeroCuenta': 'CTA-TEST',
          'cambios': {'activa': false},
        });
        return ok({'activa': false});
      });
      addTearDown(client.close);
      await api(client).setAccountActive('CTA-TEST', false);
    },
  );

  Future<void> openDetail(
    WidgetTester tester,
    http.Client client,
    bool active, {
    bool accountActive = false,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: gestopagoTheme(),
      home: ClientDetailPage(
        client: {
          'id': 7,
          'nombre': 'Ana',
          'activo': active,
          'cuentas': [
            {'numeroCuenta': 'CTA-TEST', 'activa': accountActive},
          ],
        },
        api: api(client),
        authApi: AuthApiService(client),
      ),
    ),
  );

  testWidgets('cliente inactivo solo ofrece reactivar al cliente', (
    tester,
  ) async {
    http.Request? sent;
    final client = MockClient((request) async {
      sent = request;
      return ok({'id': 7, 'activo': true});
    });
    addTearDown(client.close);
    await openDetail(tester, client, false);
    expect(find.text('Reactivar cuenta'), findsNothing);
    await tapVisible(tester, find.text('Reactivar cliente'));
    expect(sent, isNull);
    await tapVisible(tester, find.text('Confirmar'));
    expect(sent!.method, 'POST');
    expect(sent!.url.path, '/api/clientes/reactivar');
    expect(jsonDecode(sent!.body), {'id': 7});
  });

  testWidgets('un error al desactivar se ve donde está el botón', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({'codigo': 2, 'mensaje': 'Conflicto de prueba'}),
        409,
      ),
    );
    addTearDown(client.close);
    await openDetail(tester, client, true, accountActive: true);
    await tapVisible(tester, find.text('Desactivar cliente y cuentas'));
    await tapVisible(tester, find.text('Confirmar'));
    final notice = find.descendant(
      of: find.byType(SnackBar),
      matching: find.text('Conflicto de prueba'),
    );
    expect(tester.getCenter(notice).dy, inInclusiveRange(0, 844));
  });

  testWidgets('asignar saldo confirma el monto y reintenta sin duplicar', (
    tester,
  ) async {
    final sent = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      expect(request.url.path, '/api/cuentas/saldo/asignar');
      sent.add(jsonDecode(request.body) as Map<String, dynamic>);
      return sent.length == 1 ? http.Response('{}', 503) : ok({'activa': true});
    });
    addTearDown(client.close);
    await openDetail(tester, client, true, accountActive: true);

    Future<void> assign(String amount) async {
      await tapVisible(tester, find.text('Asignar saldo'));
      await tester.enterText(
        find.byKey(const ValueKey('assign-amount')),
        amount,
      );
      await tapVisible(tester, find.text('Continuar'));
    }

    await assign('0');
    expect(
      find.text('Escribe un monto mayor que cero, por ejemplo 150.50'),
      findsOneWidget,
    );
    await tapVisible(tester, find.text('Volver'));

    await assign('150.5');
    expect(find.textContaining(r'$150.50 MXN'), findsOneWidget);
    expect(sent, isEmpty);
    await tapVisible(tester, find.text('Confirmar'));
    await assign('150.50');
    await tapVisible(tester, find.text('Confirmar'));

    expect(sent, hasLength(2));
    expect(sent[0]['numeroCuenta'], 'CTA-TEST');
    expect(sent[0]['monto'], '150.5');
    expect(sent[1]['solicitudId'], sent[0]['solicitudId']);
  });

  testWidgets('no se puede salir mientras se envía el saldo', (tester) async {
    final response = Completer<http.Response>();
    final client = MockClient((_) => response.future);
    addTearDown(client.close);
    await openDetail(tester, client, true, accountActive: true);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    // Con una ruta debajo, como al abrir la ficha desde el listado.
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              tester.widget<ClientDetailPage>(find.byType(ClientDetailPage)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Asignar saldo'));
    await tester.enterText(find.byKey(const ValueKey('assign-amount')), '10');
    await tapVisible(tester, find.text('Continuar'));
    await tester.tap(find.text('Confirmar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await navigator.maybePop();
    await tester.pump(const Duration(seconds: 1));
    expect(navigator.canPop(), isTrue);
    response.complete(ok({'activa': true}));
    await tester.pumpAndSettle();
    expect(navigator.canPop(), isFalse);
    expect(find.textContaining('Saldo asignado'), findsOneWidget);
  });

  testWidgets('el diálogo de saldo cabe con teclado en teléfono chico', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = MockClient((_) async => ok({}));
    addTearDown(client.close);
    await openDetail(tester, client, true, accountActive: true);
    await tapVisible(tester, find.text('Asignar saldo'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('cuenta inactiva de cliente activo se puede reactivar', (
    tester,
  ) async {
    http.Request? sent;
    final client = MockClient((request) async {
      sent = request;
      return ok({'activa': true});
    });
    addTearDown(client.close);
    await openDetail(tester, client, true);
    await tapVisible(tester, find.text('Reactivar cuenta'));
    await tapVisible(tester, find.text('Confirmar'));
    expect(sent!.method, 'PATCH');
    expect(jsonDecode(sent!.body), {
      'numeroCuenta': 'CTA-TEST',
      'cambios': {'activa': true},
    });
  });

  testWidgets('usuarios pagina conservando los filtros aplicados', (
    tester,
  ) async {
    final bodies = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      bodies.add(body);
      return ok({
        'contenido': [
          {'nombre': 'Ana', 'correo': 'ana@example.com', 'activo': true},
        ],
        'pagina': body['pagina'],
        'ultima': body['pagina'] == 1,
        'totalElementos': 21,
      });
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: gestopagoTheme(),
        home: AdminSearchPage(
          section: 'usuarios',
          api: api(client),
          authApi: AuthApiService(client),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('filter-nombre')), 'Ana');
    await tapVisible(tester, find.text('Buscar'));
    await tapVisible(tester, find.text('Siguiente'));
    expect(bodies.last, {'nombre': 'Ana', 'pagina': 1, 'tamanio': 20});
    expect(tester.takeException(), isNull);
  });

  testWidgets('conciliación vacía no ofrece resolver un pago inexistente', (
    tester,
  ) async {
    final client = MockClient((_) async => http.Response('{"codigo":0}', 200));
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: gestopagoTheme(),
        home: ReconciliationPage(api: api(client)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No hay pagos en revisión.'), findsOneWidget);
    // Con una sola página no se muestra el paginado.
    expect(find.byType(PaginationBar), findsNothing);
    expect(find.text('Registrar propuesta'), findsNothing);
  });

  Map<String, dynamic> proposal(String owner) => {
    'propuestaId': 'proposal',
    'pagoId': 'payment',
    'estado': 'PROPUESTA',
    'resultado': 'APLICADO',
    'propuestoPor': owner,
    'venceEn': '2030-01-01',
    'detalle': {
      'upc': 'ABC1234567',
      'monto': 10,
      'folioProveedor': 'folio',
      'evidenciaProveedor': 'Evidencia oficial confirmada por proveedor',
      'motivo': 'Verificación del resultado',
    },
  };

  testWidgets('el proponente no puede aprobar su propia propuesta', (
    tester,
  ) async {
    final client = MockClient((_) async => ok(proposal('operator-two')));
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: gestopagoTheme(),
        home: ProposalReviewPage(api: api(client), proposalId: 'proposal'),
      ),
    );
    await tester.pumpAndSettle();
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Aprobar resolución'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets(
    'aprobar exige evidencia y confirmación; timeout obliga a consultar',
    (tester) async {
      var decisions = 0;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/aprobar')) {
          decisions++;
          expect(jsonDecode(request.body), {
            'propuestaId': 'proposal',
            'observacion': 'Resultado verificado oficialmente',
          });
          throw http.ClientException('offline');
        }
        return ok(proposal('operator-one'));
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: gestopagoTheme(),
          home: ProposalReviewPage(api: api(client), proposalId: 'proposal'),
        ),
      );
      await tester.pumpAndSettle();
      final observation = find.byKey(const ValueKey('decision-observation'));
      await tester.ensureVisible(observation);
      await tester.pumpAndSettle();
      await tester.enterText(observation, 'Resultado verificado oficialmente');
      await tapVisible(tester, find.text('Aprobar resolución'));
      expect(decisions, 0);
      await tapVisible(tester, find.byType(CheckboxListTile));
      await tapVisible(tester, find.text('Aprobar resolución'));
      expect(decisions, 0);
      await tapVisible(tester, find.text('Confirmar'));
      expect(decisions, 1);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Aprobar resolución'),
            )
            .onPressed,
        isNull,
      );
      await tapVisible(tester, find.text('Actualizar propuesta'));
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Aprobar resolución'),
            )
            .onPressed,
        isNotNull,
      );
      expect(decisions, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('conciliación sin acceso explica la causa del 403', (
    tester,
  ) async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({'codigo': '02', 'mensaje': 'No autorizado'}),
        403,
      ),
    );
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(home: ReconciliationPage(api: api(client))),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No tienes acceso a la conciliación'),
      findsOneWidget,
    );
  });
}
