import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';

typedef PostalCode = ({
  String state,
  String municipality,
  List<String> neighborhoods,
});

/// Ruta pública. Null si el código no existe; lanza si no se pudo consultar.
Future<PostalCode?> findPostalCode(
  http.Client client,
  String code, {
  String? baseUrl,
}) async {
  final response = await client
      .get(
        Uri.parse(
          '${baseUrl ?? ApiConfig.baseUrl}/api/catalogos/codigo-postal/$code',
        ),
        headers: const {'Accept': 'application/json'},
      )
      .timeout(const Duration(seconds: 10));
  if (response.statusCode != 200) {
    throw http.ClientException('HTTP ${response.statusCode}');
  }
  final data = (jsonDecode(utf8.decode(response.bodyBytes)) as Map)['datos'];
  if (data == null) return null;
  return (
    state: data['estado'] as String,
    municipality: data['municipio'] as String,
    neighborhoods: (data['colonias'] as List).cast<String>(),
  );
}
