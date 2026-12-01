import 'package:flutter/widgets.dart';

import '../services/postal_code_service.dart';

/// Al completar el código postal rellena municipio y estado y ofrece sus
/// colonias. Si no se encuentra o falla la red, la dirección se escribe a mano.
mixin PostalCodeLookup<T extends StatefulWidget> on State<T> {
  static const other = 'Otra (escribirla)';

  /// Null: la colonia se captura como texto.
  List<String>? neighborhoods;
  String? postalHint;

  TextEditingController addressController(String key);
  Future<PostalCode?> findPostal(String code);

  Future<void> onPostalCodeChanged(String code) async {
    final country = addressController('pais').text.trim();
    final search = code.length == 5 && (country.isEmpty || country == 'México');
    setState(() {
      neighborhoods = null;
      postalHint = search ? 'Buscando…' : null;
    });
    if (!search) return;
    PostalCode? found;
    String? hint;
    try {
      found = await findPostal(code);
      if (found == null) {
        hint = 'No encontramos este código postal. Revisa tu dirección.';
      }
    } on Object {
      hint = 'No se pudo consultar el código postal. Escribe tu dirección.';
    }
    // Si ya se escribió otro código, esta respuesta no le corresponde.
    if (!mounted || addressController('codigoPostal').text != code) return;
    setState(() {
      postalHint = hint;
      if (found == null) return;
      final options = found.neighborhoods;
      addressController('municipio').text = found.municipality;
      addressController('estado').text = found.state;
      addressController('colonia').text = options.length == 1
          ? options.single
          : '';
      if (options.isNotEmpty) neighborhoods = [...options, other];
    });
  }

  void chooseNeighborhood(String? value) {
    addressController('colonia').text = value == other ? '' : value ?? '';
    if (value == other) setState(() => neighborhoods = null);
  }
}
