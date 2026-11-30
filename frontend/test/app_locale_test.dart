import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestopago_app/main.dart';

void main() {
  testWidgets('la app usa los textos de Flutter en español', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(const GestopagoApp());
    await tester.pump();
    final texts = MaterialLocalizations.of(
      tester.element(find.byType(SessionGate)),
    );
    expect(texts.cancelButtonLabel, 'Cancelar');
    expect(texts.formatMonthYear(DateTime(2008, 11)), 'noviembre de 2008');
  });
}
