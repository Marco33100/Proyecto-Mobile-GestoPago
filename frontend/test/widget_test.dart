import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestopago_app/models/login_session.dart';
import 'package:gestopago_app/screens/home_page.dart';
import 'package:gestopago_app/screens/login_page.dart';
import 'package:gestopago_app/screens/register_page.dart';
import 'package:gestopago_app/services/auth_api_service.dart';
import 'package:gestopago_app/validation/cliente_validators.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

bool isCatalog(http.Request request) =>
    request.url.path.startsWith('/api/catalogos/');

LoginSession session({String rol = 'EJECUTIVO'}) => LoginSession(
  accessToken: 'token-prueba',
  tokenType: 'Bearer',
  expiresAt: DateTime.now().add(const Duration(hours: 1)),
  userId: 'id-ejecutivo',
  email: 'ejecutivo@example.com',
  identifier: 'ejecutivo@example.com',
  fullName: 'Ejecutivo',
  rol: rol,
);

Future<void> fillForm(
  WidgetTester tester, {
  String password = 'Segura123!',
}) async {
  final values = {
    'nombre': '  Marco     Antonio  ',
    'apellidoPaterno': 'Martinez',
    'apellidoMaterno': 'Lopez',
    'fechaNacimiento': '1990-01-01',
    'curp': 'MALM900101HDFRPR01',
    'rfc': 'MALM900101AB1',
    'nacionalidad': 'Mexicana',
    'correo': '  MARCO@example.com ',
    'telefonoMovil': '5512345678',
    'calle': 'Reforma',
    'numeroExterior': '12',
    'colonia': 'Centro',
    'municipio': 'Cuauhtemoc',
    'estado': 'CDMX',
    'codigoPostal': '01234',
    'pais': 'Mexico',
    'ocupacion': 'Ingeniero',
    'empresa': 'Empresa',
    'ingresoMensual': '15000.50',
    'contrasena': password,
    'confirmarContrasena': password,
  };
  for (final field in values.entries) {
    if (field.key == 'correo' || field.key == 'ocupacion') {
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
    }
    final finder = find.byKey(ValueKey(field.key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    if (field.key == 'fechaNacimiento') {
      await chooseBirthDate(tester);
    } else {
      await tester.enterText(finder, field.value);
    }
  }
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Registrar cliente').last);
  await tester.pumpAndSettle();
  await tester.pumpAndSettle();
}

Future<void> chooseBirthDate(WidgetTester tester) async {
  final field = find.byKey(const ValueKey('fechaNacimiento'));
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  final dialog = tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
  final years = find.descendant(
    of: find.byType(YearPicker),
    matching: find.byType(Scrollable),
  );
  await tester.scrollUntilVisible(
    find.text('1990'),
    -300,
    scrollable: years.first,
    maxScrolls: 30,
  );
  await tester.tap(find.text('1990'));
  await tester.pumpAndSettle();
  for (var month = dialog.initialDate!.month; month > 1; month--) {
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text('1'));
  await tester.tap(find.text('Seleccionar'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'calendario sin hora, solo adultos y cancelar conserva la fecha',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var requests = 0;
      final client = MockClient((request) async {
        if (isCatalog(request)) return http.Response('{}', 404);
        requests++;
        return http.Response('{}', 500);
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: RegisterPage(
            session: session(),
            authApi: AuthApiService(client),
          ),
        ),
      );
      final finder = find.byKey(const ValueKey('fechaNacimiento'));
      var field = tester.widget<TextFormField>(finder);
      final input = tester.widget<TextField>(
        find.descendant(of: finder, matching: find.byType(TextField)),
      );
      expect(input.readOnly, isTrue);
      expect(input.enableInteractiveSelection, isFalse);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
      var dialog = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(dialog.initialEntryMode, DatePickerEntryMode.calendarOnly);
      expect(dialog.lastDate, ClienteValidators.latestBirthDate());
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(field.controller!.text, isEmpty);

      await chooseBirthDate(tester);
      field = tester.widget<TextFormField>(finder);
      expect(field.controller!.text, '1990-01-01');
      await tester.tap(finder);
      await tester.pumpAndSettle();
      dialog = tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
      expect(dialog.initialDate, DateTime(1990, 1, 1));
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(field.controller!.text, '1990-01-01');
      expect(requests, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('calendario funciona en horizontal sin abrir dos dialogos', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = MockClient((_) async => http.Response('{}', 500));
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: RegisterPage(session: session(), authApi: AuthApiService(client)),
      ),
    );
    final field = find.byKey(const ValueKey('fechaNacimiento'));
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.tap(field);
    // Segunda activacion antes de que la primera apertura termine.
    tester
        .widget<TextField>(
          find.descendant(of: field, matching: find.byType(TextField)),
        )
        .onTap!();
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('login rechaza datos largos antes de llamar API', (tester) async {
    var requests = 0;
    final client = MockClient((request) async {
      if (isCatalog(request)) return http.Response('{}', 404);
      requests++;
      return http.Response('{}', 500);
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          authApi: AuthApiService(client),
          onAuthenticated: (_) {},
        ),
      ),
    );
    await tester.enterText(
      find.byType(TextFormField).at(0),
      '${'a' * 255}@b.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'A' * 73);
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pump();
    expect(requests, 0);
    expect(
      find.text('El correo no puede superar 254 caracteres'),
      findsOneWidget,
    );
    expect(
      find.text('La contrasena no puede superar 72 caracteres'),
      findsOneWidget,
    );
  });
  testWidgets('login abre el registro publico de cuenta', (tester) async {
    final client = MockClient((_) async => http.Response('{}', 500));
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          authApi: AuthApiService(client),
          onAuthenticated: (_) {},
        ),
      ),
    );
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Iniciar sesión'), findsOneWidget);
    final signup = find.text('¿No tienes cuenta? Crear cuenta');
    await tester.ensureVisible(signup);
    await tester.tap(signup);
    await tester.pumpAndSettle();
    expect(find.byType(RegisterPage), findsOneWidget);
    expect(find.text('Crea tu cuenta'), findsOneWidget);
    expect(find.text('Continuar'), findsOneWidget);
  });

  testWidgets('con catalogos, nacionalidad, pais y ocupacion son listas', (
    tester,
  ) async {
    final client = MockClient(
      (request) async => isCatalog(request)
          ? http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'codigo': 1,
                  'mensaje': 'ok',
                  'datos': {
                    'paises': ['Argentina', 'México'],
                    'nacionalidades': ['Argentina', 'Mexicana'],
                    'ocupaciones': ['Docente', 'Otro'],
                  },
                }),
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            )
          : http.Response('{}', 500),
    );
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: RegisterPage(session: null, authApi: AuthApiService(client)),
      ),
    );
    await tester.pumpAndSettle();
    final nationality = find.byKey(const ValueKey('nacionalidad'));
    expect(
      tester.widget<DropdownButtonFormField<String>>(nationality),
      isNotNull,
    );
    expect(find.text('Mexicana'), findsOneWidget);
  });

  test('registro sin sesion usa la ruta publica sin token', () async {
    late http.Request sent;
    final client = MockClient((request) async {
      sent = request;
      return http.Response(
        '{"codigo":1,"mensaje":"ok","datos":{"cuentas":[]}}',
        201,
      );
    });
    addTearDown(client.close);
    final message = await AuthApiService(
      client,
    ).registerClient(session: null, payload: {});
    expect(sent.url.path, '/api/clientes/registro');
    expect(sent.headers.containsKey('Authorization'), isFalse);
    expect(message, contains('Inicia sesión'));
  });

  testWidgets(
    'solo ejecutivo ve accion de alta, cliente no puede abrir formulario',
    (tester) async {
      final client = MockClient((_) async => http.Response('{}', 500));
      addTearDown(client.close);
      final api = AuthApiService(client);
      await tester.pumpWidget(
        MaterialApp(
          home: HomePage(
            session: session(rol: 'CLIENTE'),
            authApi: api,
            onLogout: () async {},
          ),
        ),
      );
      expect(find.text('Registrar cliente'), findsNothing);
      await tester.pumpWidget(
        MaterialApp(
          home: RegisterPage(
            session: session(rol: 'CLIENTE'),
            authApi: api,
          ),
        ),
      );
      expect(find.byType(TextFormField), findsNothing);
      expect(find.textContaining('Solo un ejecutivo'), findsOneWidget);
    },
  );

  testWidgets('el codigo postal rellena la direccion y ofrece sus colonias', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var fails = false;
    final slow = Completer<void>();
    final client = MockClient((request) async {
      final code = request.url.pathSegments.last;
      if (code == '11111') await slow.future;
      if (code == 'registro' || fails) return http.Response('{}', 503);
      if (code == '99999') return http.Response('{"codigo":0}', 200);
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'codigo': 1,
            'datos': {
              'estado': 'Ciudad de México',
              'municipio': code == '11111' ? 'Tardío' : 'Cuauhtémoc',
              'colonias': code == '06700'
                  ? ['Roma Norte']
                  : ['Centro', 'Guerrero'],
            },
          }),
        ),
        200,
      );
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: RegisterPage(
          session: session(),
          authApi: AuthApiService(client),
          initialClient: const {
            'id': 1,
            'nombre': 'Ana',
            'apellidoPaterno': 'Ruiz',
            'apellidoMaterno': 'Paz',
            'fechaNacimiento': '1990-01-01',
            'curp': 'MALM900101HDFRPR01',
            'rfc': 'MALM900101AB1',
            'nacionalidad': 'Mexicana',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    Future<void> type(String code) async {
      await tester.enterText(find.byKey(const ValueKey('codigoPostal')), code);
      await tester.pumpAndSettle();
    }

    String value(String key) => tester
        .widget<TextFormField>(find.byKey(ValueKey(key)))
        .controller!
        .text;
    final list = find.byType(DropdownButtonFormField<String>);
    final neighborhood = find.byKey(const ValueKey('colonia'));

    await type('0670');
    expect(value('municipio'), isEmpty, reason: 'aun no son 5 digitos');
    await type('06700');
    expect(value('municipio'), 'Cuauhtémoc');
    expect(value('estado'), 'Ciudad de México');
    expect(list, findsOneWidget);
    expect(find.text('Roma Norte'), findsOneWidget, reason: 'unica opcion');

    await type('06000');
    expect(find.text('Roma Norte'), findsNothing, reason: 'es otra lista');
    await tester.tap(neighborhood);
    await tester.pumpAndSettle();
    expect(find.text('Guerrero'), findsWidgets);
    await tester.tap(find.text('Otra (escribirla)').last);
    await tester.pumpAndSettle();
    await tester.enterText(neighborhood, 'Colonia nueva');
    expect(value('colonia'), 'Colonia nueva');

    await type('99999');
    expect(find.textContaining('No encontramos este código'), findsOneWidget);
    expect(list, findsNothing);
    fails = true;
    await type('06001');
    expect(find.textContaining('No se pudo consultar'), findsOneWidget);
    fails = false;

    // Una respuesta lenta de un código anterior no pisa la del actual.
    await tester.enterText(find.byKey(const ValueKey('codigoPostal')), '11111');
    await tester.pump();
    await type('06000');
    slow.complete();
    await tester.pumpAndSettle();
    expect(value('municipio'), 'Cuauhtémoc');
    expect(tester.takeException(), isNull);
  });

  testWidgets('el error sale al escribir y solo en ese campo', (tester) async {
    final client = MockClient((_) async => http.Response('{}', 404));
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: RegisterPage(session: session(), authApi: AuthApiService(client)),
      ),
    );
    Future<void> type(String key, String text) async {
      final field = find.byKey(ValueKey(key));
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.enterText(field, text);
      await tester.pumpAndSettle();
    }

    const short = 'Escribe al menos 2 letras';
    await type('nombre', 'A');
    expect(find.text(short), findsOneWidget);
    await type('apellidoPaterno', 'L');
    expect(find.text(short), findsNWidgets(2));
    await type('nombre', 'Al');
    await type('apellidoPaterno', 'Li');
    expect(find.text(short), findsNothing);
  });

  testWidgets('la confirmacion se revisa al cambiar la contrasena', (
    tester,
  ) async {
    final client = MockClient((_) async => http.Response('{}', 404));
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: RegisterPage(session: session(), authApi: AuthApiService(client)),
      ),
    );
    await fillForm(tester);
    final mismatch = find.text('Las contraseñas no coinciden');
    expect(mismatch, findsNothing);
    final password = find.byKey(const ValueKey('contrasena'));
    await tester.ensureVisible(password);
    await tester.pumpAndSettle();
    await tester.enterText(password, 'Otra1234!');
    await tester.pumpAndSettle();
    expect(mismatch, findsOneWidget);
  });

  testWidgets('contrasena debil no llama API; nombres se normalizan', (
    tester,
  ) async {
    var requests = 0;
    final client = MockClient((request) async {
      if (isCatalog(request)) return http.Response('{}', 404);
      requests++;
      return http.Response('{}', 500);
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: RegisterPage(session: session(), authApi: AuthApiService(client)),
      ),
    );
    await fillForm(tester, password: 'Segura123');
    await tester.tap(find.text('Registrar cliente').last);
    await tester.pump();
    expect(requests, 0);
    expect(find.text('Incluye un caracter especial'), findsOneWidget);
    await tester.tap(find.text('Atrás'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Atrás'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('nombre')))
          .controller!
          .text,
      'Marco Antonio',
    );
  });

  testWidgets(
    'alta completa usa clientes, token ejecutivo y no reemplaza su sesion',
    (tester) async {
      final response = Completer<http.Response>();
      var requests = 0;
      Map<String, dynamic>? payload;
      final client = MockClient((request) async {
        if (isCatalog(request)) return http.Response('{}', 404);
        requests++;
        expect(request.url.path, '/api/clientes');
        expect(request.headers['Authorization'], 'Bearer token-prueba');
        payload = jsonDecode(request.body) as Map<String, dynamic>;
        return response.future;
      });
      addTearDown(client.close);
      final api = AuthApiService(client);
      await tester.pumpWidget(
        MaterialApp(
          home: HomePage(
            session: session(),
            authApi: api,
            onLogout: () async {},
          ),
        ),
      );
      await tester.tap(find.text('Registrar cliente'));
      await tester.pumpAndSettle();
      await fillForm(tester);
      await tester.tap(find.text('Registrar cliente').last);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(requests, 1);
      expect(payload!['nombre'], 'Marco Antonio');
      expect(payload!['correo'], 'marco@example.com');
      expect(payload!['fechaNacimiento'], '1990-01-01');
      expect(payload!['ingresoMensual'], '15000.50');
      expect(payload!['segundoNombre'], isNull);
      expect(payload!['telefonoAlternativo'], isNull);
      expect(payload!['domicilio']['codigoPostal'], '01234');
      expect(payload!['domicilio']['numeroInterior'], isNull);
      expect(payload!.containsKey('rol'), isFalse);
      expect(payload!.containsKey('numeroCuenta'), isFalse);
      expect(payload!.containsKey('saldo'), isFalse);
      response.complete(
        http.Response(
          '{"codigo":1,"mensaje":"Cliente registrado correctamente","datos":{"cuentas":[{"numeroCuenta":"CTA-123"}]}}',
          201,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hola, Ejecutivo'), findsOneWidget);
      expect(find.text('Cliente registrado. Cuenta: CTA-123'), findsOneWidget);
    },
  );

  testWidgets(
    'conflicto conserva formulario y permite corregir sin duplicar peticiones',
    (tester) async {
      final client = MockClient(
        (_) async => http.Response(
          '{"code":"DUPLICATE_CURP","message":"La CURP ya esta registrada"}',
          409,
        ),
      );
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: RegisterPage(
            session: session(),
            authApi: AuthApiService(client),
          ),
        ),
      );
      await fillForm(tester);
      await tester.tap(find.text('Registrar cliente').last);
      await tester.pumpAndSettle();
      expect(find.text('La CURP ya esta registrada'), findsOneWidget);
      await tester.tap(find.text('Atrás'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('correo')))
            .enabled,
        isTrue,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );

  test('API traduce sesion invalida y fallos sin exponer detalles', () async {
    for (final status in [401, 403, 500]) {
      final client = MockClient(
        (_) async => http.Response(
          '{"code":"AUTH_INVALID_SESSION","message":"detalle interno"}',
          status,
        ),
      );
      final api = AuthApiService(client);
      await expectLater(
        api.registerClient(session: session(), payload: {}),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'status', status)
              .having(
                (e) => e.message,
                'mensaje seguro',
                isNot(contains('detalle interno')),
              ),
        ),
      );
      client.close();
    }
  });
}
