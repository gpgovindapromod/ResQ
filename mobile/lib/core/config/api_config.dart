import 'dart:convert';
import 'dart:io';

import '../services/supabase_auth_service.dart';

/// Optional FastAPI backend base URL injected via `--dart-define=API_BASE_URL=...`
/// or `--dart-define-from-file=.env`. Empty string keeps direct Supabase mode
/// so existing offline/unit tests remain unaffected until cutover is enabled.
class ApiConfig {
  ApiConfig._();

  static const String _rawBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: '');

  static String get baseUrl =>
      _rawBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  static bool get isFastApiConfigured => baseUrl.isNotEmpty;

  /// Shared authenticated HTTP helper for FastAPI endpoints.
  /// Preserves caller JWT forwarding, timeouts, and error bodies.
  static Future<SupabaseHttpResponse> request(
    String method,
    String path, {
    String? token,
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final httpClient = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = method == 'POST'
          ? await httpClient.postUrl(uri)
          : await httpClient.getUrl(uri);
      req.headers.set('Content-Type', 'application/json');
      if (token != null && token.isNotEmpty) {
        req.headers.set('Authorization', 'Bearer $token');
      }
      if (body != null) {
        req.write(jsonEncode(body));
      }
      final res = await req.close().timeout(const Duration(seconds: 20));
      final text = await res.transform(utf8.decoder).join();
      return SupabaseHttpResponse(statusCode: res.statusCode, body: text);
    } finally {
      httpClient.close(force: true);
    }
  }
}
