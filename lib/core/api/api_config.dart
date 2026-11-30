import 'package:flutter/foundation.dart';

class ApiConfig {
  ApiConfig._();

  static const _urlDefinida = String.fromEnvironment('API_URL');

  static String get baseUrl {
    if (_urlDefinida.isNotEmpty) return _urlDefinida;
    if (kIsWeb) return 'http://${Uri.base.host}:8080';
    return 'http://localhost:8080';
  }
}