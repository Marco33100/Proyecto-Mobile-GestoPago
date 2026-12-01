import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestopago_app/models/login_session.dart';
import 'package:gestopago_app/screens/purchase_history_page.dart';
import 'package:gestopago_app/services/payment_api_service.dart';
import 'package:gestopago_app/utils/display_format.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _session = LoginSession(
  accessToken: 'token-cliente',
  tokenType: 'Bearer',
  expiresAt: DateTime.now().add(const Duration(hours: 1)),
  userId: 'cliente',
  email: 'ana@example.com',
  identifier: 'ana',
  fullName: 'Ana López',
);

Map<String, dynamic> _purchase(String id, String concept, String amount) => {
  'pagoId': id,
  'concepto': concept,
  'monto': amount,
  'fecha': '2026-11-15T16:32:00Z',
  'idTransaccion': 'TX-$id',
  'autorizacion': 'AUT-$id',
  'numeroCuenta': '00000000000000000001',
};

http.Response _page(List<Map<String, dynamic>> items, {required bool last}) =>
    http.Response(
      jsonEncode({
        'codigo': 1,
        'mensaje': 'Historial de compras',
        'datos': {
          'contenido': items,
          'pagina': 0,
          'tamanio': 20,
          'totalElementos': items.length,
          'totalPaginas': 1,
          'ultima': last,
        },
      }),
      200,
    );

void main() {
  test('los valores fijos del servidor se leen como texto normal', () {
    expect(optionLabel('FEMENINO'), 'Femenino');
    expect(optionLabel('NO_BINARIO'), 'No binario');
    expect(optionLabel('UNION_LIBRE'), 'Unión libre');
    expect(optionLabel(''), '');
  });

  late List<Map<String, dynamic>> requests;
  var paid = 0;

  Future<void> pumpHistory(
    WidgetTester tester,
    Future<http.Response> Function(http.Request) handler,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = MockClient((request) {
      requests.add({'path': request.url.path, ...jsonDecode(request.body)});
      expect(request.headers['Authorization'], 'Bearer token-cliente');
      return handler(request);
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: PurchaseHistoryPage(
          api: PaymentApiService(client, _session, baseUrl: 'http://api'),
          onPay: () => paid++,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    requests = [];
    paid = 0;
  });

  testWidgets('muestra las compras con importe, fecha y referencia', (
    tester,
  ) async {
    await pumpHistory(
      tester,
      (_) async => _page([
        _purchase('b', 'Recarga Telcel', '100.00'),
        _purchase('a', 'Pago CFE', '350.5'),
      ], last: true),
    );

    expect(requests.single, {
      'path': '/api/pagos/historial',
      'pagina': 0,
      'tamanio': 20,
      'filtro': 'TODOS',
    });
    expect(find.text('Recarga Telcel'), findsOneWidget);
    expect(find.text('\$100.00 MXN'), findsOneWidget);
    expect(find.text('\$350.50 MXN'), findsOneWidget);
    expect(find.text('Ref. TX-b'), findsOneWidget);
    expect(find.text('Ver más movimientos'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin movimientos ofrece pagar un servicio', (tester) async {
    await pumpHistory(
      tester,
      (_) async => http.Response(
        jsonEncode({'codigo': 0, 'mensaje': 'No se encontraron datos'}),
        200,
      ),
    );
    expect(find.text('Aún no tienes movimientos'), findsOneWidget);
    await tester.tap(find.text('Pagar un servicio'));
    expect(paid, 1);
  });

  testWidgets('carga la siguiente pagina sin perder las anteriores', (
    tester,
  ) async {
    await pumpHistory(
      tester,
      (request) async => jsonDecode(request.body)['pagina'] == 0
          ? _page([_purchase('b', 'Recarga Telcel', '100')], last: false)
          : _page([_purchase('a', 'Pago CFE', '350')], last: true),
    );
    await tester.tap(find.text('Ver más movimientos'));
    await tester.pumpAndSettle();

    expect(requests.last['pagina'], 1);
    expect(find.text('Recarga Telcel'), findsOneWidget);
    expect(find.text('Pago CFE'), findsOneWidget);
    expect(find.text('Ver más movimientos'), findsNothing);
  });

  testWidgets('si entra una compra entre paginas no se repite la ultima', (
    tester,
  ) async {
    await pumpHistory(
      tester,
      // Página 1 se recorrió una posición: vuelve a traer la compra "b".
      (request) async => jsonDecode(request.body)['pagina'] == 0
          ? _page([_purchase('b', 'Recarga Telcel', '100')], last: false)
          : _page([
              _purchase('b', 'Recarga Telcel', '100'),
              _purchase('a', 'Pago CFE', '350'),
            ], last: true),
    );
    await tester.tap(find.text('Ver más movimientos'));
    await tester.pumpAndSettle();

    expect(find.text('Recarga Telcel'), findsOneWidget);
    expect(find.text('Pago CFE'), findsOneWidget);
  });

  testWidgets('el detalle se consulta al servidor y muestra el comprobante', (
    tester,
  ) async {
    await pumpHistory(tester, (request) async {
      if (request.url.path == '/api/pagos/historial') {
        return _page([_purchase('b', 'Tarjeta de regalo', '200')], last: true);
      }
      return http.Response(
        jsonEncode({
          'codigo': '01',
          'mensaje': 'Pago realizado correctamente',
          'datos': {
            ..._purchase('b', 'Tarjeta de regalo', '200'),
            'estado': 'APLICADO',
            'upc': 'ABC123XYZ0',
            'pin': '9876-5432',
          },
        }),
        200,
      );
    });
    await tester.tap(find.text('Tarjeta de regalo'));
    await tester.pumpAndSettle();

    expect(requests.last, {'path': '/api/pagos/consulta', 'pagoId': 'b'});
    expect(find.text('Detalle del movimiento'), findsWidgets);
    expect(find.text('Compra exitosa'), findsOneWidget);
    expect(find.text('AUT-b'), findsOneWidget);
    expect(find.text('ABC123XYZ0'), findsOneWidget);
    // El PIN es canjeable: oculto hasta que el cliente lo pide.
    expect(find.text('9876-5432'), findsNothing);
    expect(find.text('Oculto por seguridad'), findsOneWidget);
    await tester.tap(find.byTooltip('Mostrar PIN'));
    await tester.pump();
    expect(find.text('9876-5432'), findsOneWidget);
    await tester.tap(find.byTooltip('Ocultar PIN'));
    await tester.pump();
    expect(find.text('9876-5432'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un pendiente muestra todo el ticket y se puede consultar', (
    tester,
  ) async {
    var state = 'PENDIENTE';
    await pumpHistory(tester, (request) async {
      final purchase = {
        ..._purchase('p', 'Recibo de luz', '120'),
        'estado': state,
        'idTransaccion': null,
        'autorizacion': null,
      };
      if (request.url.path == '/api/pagos/historial') {
        return _page([purchase], last: true);
      }
      return http.Response(
        jsonEncode({
          'codigo': '02',
          'datos': {
            ...purchase,
            'comisionCliente': 0,
            'referencia': 'REF-1',
            'saldoReferencia': 120,
            'upc': 'ABC123XYZ0',
            'leyenda': 'Soporte 800 000 0000',
            'aviso': 'Aun no se confirma el resultado.',
          },
        }),
        200,
      );
    });
    await tester.tap(find.text('Recibo de luz'));
    await tester.pumpAndSettle();
    for (final text in [
      'Compra pendiente',
      'Aun no se confirma el resultado.',
      'Servicio',
      'Importe',
      'Comisión',
      'Total',
      'Referencia',
      'Saldo informado del servicio',
      'Fecha y hora',
      'Autorización',
      'Pendiente',
      'UPC',
      'ABC123XYZ0',
      'Leyenda',
      'Soporte 800 000 0000',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('No inicies otro pago'), findsOneWidget);

    state = 'RECHAZADO';
    await tester.ensureVisible(find.text('Consultar estado'));
    await tester.tap(find.text('Consultar estado'));
    await tester.pumpAndSettle();
    expect(find.text('Compra rechazada'), findsOneWidget);
    expect(find.text('Sin autorización'), findsOneWidget);
    expect(find.text('Consultar estado'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rechazados muestran su estado y su causa; el filtro se envia', (
    tester,
  ) async {
    await pumpHistory(tester, (request) async {
      if (request.url.path == '/api/pagos/historial') {
        return _page([
          {..._purchase('r', 'Recarga \$20', '20'), 'estado': 'RECHAZADO'},
        ], last: true);
      }
      return http.Response(
        jsonEncode({
          'codigo': '02',
          'mensaje': 'Pago rechazado',
          'datos': {
            ..._purchase('r', 'Recarga \$20', '20'),
            'estado': 'RECHAZADO',
            'aviso':
                'El sistema de cobros de Gesto Pago no aplico la operacion.',
          },
        }),
        200,
      );
    });
    expect(find.text('Rechazada'), findsOneWidget);
    await tester.tap(find.text('Rechazadas'));
    await tester.pumpAndSettle();
    expect(requests.last['filtro'], 'RECHAZADAS');

    await tester.tap(find.text('Recarga \$20'));
    await tester.pumpAndSettle();
    expect(find.text('Compra rechazada'), findsOneWidget);
    expect(find.textContaining('no aplico la operacion'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un error del servidor se muestra sin datos inventados', (
    tester,
  ) async {
    await pumpHistory(
      tester,
      (_) async => http.Response(
        jsonEncode({'codigo': 2, 'mensaje': 'Servicio no Disponible'}),
        503,
      ),
    );
    expect(find.textContaining('no está disponible'), findsOneWidget);
    expect(find.text('Aún no tienes movimientos'), findsNothing);
    // Ver el historial no es un pago: el error no habla de repetir pagos.
    expect(find.textContaining('repetir'), findsNothing);
  });

  testWidgets('sin red el historial no habla de repetir pagos', (tester) async {
    await pumpHistory(
      tester,
      (_) async => throw http.ClientException('sin red'),
    );
    expect(find.textContaining('Se perdió la conexión'), findsOneWidget);
    expect(find.textContaining('repetir el pago'), findsNothing);
  });

  test('formatea la fecha en hora local', () {
    final local = DateTime.utc(2026, 11, 15, 16, 32).toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    expect(
      formatDateTime('2026-11-15T16:32:00Z'),
      '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}',
    );
    expect(formatDateTime(null), isNull);
  });

  test('la cuenta se muestra enmascarada', () {
    expect(maskAccount('00000000000000000001'), '•••• 0001');
    expect(maskAccount(null), isNull);
  });
}
