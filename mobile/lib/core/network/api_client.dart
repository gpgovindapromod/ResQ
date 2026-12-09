import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../config/app_config.dart';
import 'api_models.dart';

/// Contract for authentication credential storage and silent token refresh.
abstract interface class AuthTokenProvider {
  Future<String?> getAccessToken();
  Future<String?> refreshAccessToken();
  Future<void> clearTokens();
}

/// Default no-op credential provider used while running purely offline/unauthenticated.
class NoOpAuthTokenProvider implements AuthTokenProvider {
  const NoOpAuthTokenProvider();

  @override
  Future<String?> getAccessToken() async => null;

  @override
  Future<String?> refreshAccessToken() async => null;

  @override
  Future<void> clearTokens() async {}
}

/// Transport-agnostic client interface decoupling repositories from HTTP/GraphQL details.
abstract interface class ApiClient {
  Future<ApiResult<T>> get<T>(
    String path, {
    Map<String, String>? queryParameters,
    required T Function(dynamic json) parser,
  });

  Future<ApiResult<T>> post<T>(
    String path, {
    Object? body,
    Map<String, String>? queryParameters,
    required T Function(dynamic json) parser,
  });

  Future<ApiResult<T>> put<T>(
    String path, {
    Object? body,
    required T Function(dynamic json) parser,
  });

  Future<ApiResult<void>> delete(String path);

  /// GraphQL convenience transport hook using the configured GraphQL endpoint.
  Future<ApiResult<T>> graphQl<T>({
    required String document,
    Map<String, dynamic>? variables,
    required T Function(Map<String, dynamic> data) parser,
  });
}

/// Pure `dart:io` REST/GraphQL client with bearer auth, 401 refresh retry, and
/// centralized error mapping — zero external HTTP package dependencies.
class RestApiClient implements ApiClient {
  final AppConfig config;
  final AuthTokenProvider tokenProvider;
  final HttpClient _httpClient;

  RestApiClient({
    AppConfig? config,
    this.tokenProvider = const NoOpAuthTokenProvider(),
    HttpClient? httpClient,
  })  : config = config ?? AppConfig.current,
        _httpClient = httpClient ?? HttpClient();

  @override
  Future<ApiResult<T>> get<T>(
    String path, {
    Map<String, String>? queryParameters,
    required T Function(dynamic json) parser,
  }) {
    return _send('GET', path, queryParameters: queryParameters, parser: parser);
  }

  @override
  Future<ApiResult<T>> post<T>(
    String path, {
    Object? body,
    Map<String, String>? queryParameters,
    required T Function(dynamic json) parser,
  }) {
    return _send('POST', path, body: body, queryParameters: queryParameters, parser: parser);
  }

  @override
  Future<ApiResult<T>> put<T>(
    String path, {
    Object? body,
    required T Function(dynamic json) parser,
  }) {
    return _send('PUT', path, body: body, parser: parser);
  }

  @override
  Future<ApiResult<void>> delete(String path) {
    return _send('DELETE', path, parser: (_) {});
  }

  @override
  Future<ApiResult<T>> graphQl<T>({
    required String document,
    Map<String, dynamic>? variables,
    required T Function(Map<String, dynamic> data) parser,
  }) {
    final endpoint = config.graphQlEndpoint.isEmpty ? '/graphql' : config.graphQlEndpoint;
    return post<T>(
      endpoint,
      body: <String, dynamic>{'query': document, 'variables': ?variables},
      parser: (json) {
        if (json is Map<String, dynamic>) {
          final errors = json['errors'];
          if (errors is List && errors.isNotEmpty) {
            throw NetworkException(
              message: errors.first.toString(),
              type: NetworkErrorType.server,
            );
          }
          final data = json['data'];
          if (data is Map<String, dynamic>) {
            return parser(data);
          }
        }
        throw const NetworkException(
          message: 'Malformed GraphQL payload',
          type: NetworkErrorType.server,
        );
      },
    );
  }

  Future<ApiResult<T>> _send<T>(
    String method,
    String path, {
    Object? body,
    Map<String, String>? queryParameters,
    required T Function(dynamic json) parser,
    bool allowTokenRetry = true,
  }) async {
    if (!config.hasConfiguredBackend) {
      return const ApiFailure(
        NetworkException(
          message: 'Backend base URL not configured; operating in offline mode.',
          type: NetworkErrorType.offline,
        ),
      );
    }

    try {
      final base = Uri.parse(config.apiBaseUrl);
      final normalizedPath = path.startsWith('/') ? path : '/$path';
      final uri = base.replace(
        path: '${base.path == '/' ? '' : base.path}$normalizedPath',
        queryParameters: queryParameters?.isNotEmpty == true ? queryParameters : null,
      );

      _httpClient.connectionTimeout = config.networkTimeout;
      final req = await _httpClient.openUrl(method, uri).timeout(config.networkTimeout);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');

      final token = await tokenProvider.getAccessToken();
      if (token != null && token.isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }

      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }

      final resp = await req.close().timeout(config.networkTimeout);
      final raw = await utf8.decodeStream(resp).timeout(config.networkTimeout);

      if (resp.statusCode == HttpStatus.unauthorized && allowTokenRetry) {
        final refreshed = await tokenProvider.refreshAccessToken();
        if (refreshed != null && refreshed.isNotEmpty) {
          return await _send(
            method,
            path,
            body: body,
            queryParameters: queryParameters,
            parser: parser,
            allowTokenRetry: false,
          );
        }
        await tokenProvider.clearTokens();
      }

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final decoded = raw.trim().isEmpty ? null : jsonDecode(raw);
        return ApiSuccess<T>(parser(decoded));
      }

      return ApiFailure<T>(_mapHttpFailure(resp.statusCode, raw));
    } on NetworkException catch (e) {
      return ApiFailure<T>(e);
    } on TimeoutException {
      return const ApiFailure(
        NetworkException(
          message: 'Request timed out',
          type: NetworkErrorType.timeout,
        ),
      );
    } on SocketException catch (e) {
      return ApiFailure<T>(
        NetworkException(
          message: 'Network unreachable',
          type: NetworkErrorType.offline,
          details: e.message,
        ),
      );
    } catch (e) {
      return ApiFailure<T>(
        NetworkException(
          message: 'Unexpected transport failure',
          type: NetworkErrorType.unknown,
          details: e.toString(),
        ),
      );
    }
  }

  NetworkException _mapHttpFailure(int statusCode, String rawBody) {
    final type = switch (statusCode) {
      400 || 422 => NetworkErrorType.validation,
      401 => NetworkErrorType.unauthorized,
      403 => NetworkErrorType.forbidden,
      404 => NetworkErrorType.notFound,
      >= 500 => NetworkErrorType.server,
      _ => NetworkErrorType.unknown,
    };
    return NetworkException(
      message: 'HTTP $statusCode',
      type: type,
      statusCode: statusCode,
      details: rawBody.isEmpty ? null : rawBody,
    );
  }
}
