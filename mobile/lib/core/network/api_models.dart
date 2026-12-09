import 'package:flutter/foundation.dart';

/// Categorized transport & backend error types for uniform UI error handling.
enum NetworkErrorType {
  offline,
  timeout,
  unauthorized,
  forbidden,
  notFound,
  validation,
  server,
  unknown,
}

/// Typed exception produced by the network layer and repositories.
@immutable
class NetworkException implements Exception {
  final String message;
  final NetworkErrorType type;
  final int? statusCode;
  final String? details;

  const NetworkException({
    required this.message,
    required this.type,
    this.statusCode,
    this.details,
  });

  bool get isAuthFailure =>
      type == NetworkErrorType.unauthorized || type == NetworkErrorType.forbidden;

  bool get isRecoverableOffline =>
      type == NetworkErrorType.offline || type == NetworkErrorType.timeout;

  @override
  String toString() => 'NetworkException(${type.name}, status: $statusCode, message: $message)';
}

/// Predictable functional result type separating success data from typed errors.
sealed class ApiResult<T> {
  const ApiResult();

  R when<R>({
    required R Function(T data) success,
    required R Function(NetworkException error) failure,
  }) {
    return switch (this) {
      ApiSuccess<T>(:final data) => success(data),
      ApiFailure<T>(:final error) => failure(error),
    };
  }

  ApiResult<U> map<U>(U Function(T data) transform) {
    return switch (this) {
      ApiSuccess<T>(:final data) => ApiSuccess<U>(transform(data)),
      ApiFailure<T>(:final error) => ApiFailure<U>(error),
    };
  }
}

final class ApiSuccess<T> extends ApiResult<T> {
  final T data;
  const ApiSuccess(this.data);
}

final class ApiFailure<T> extends ApiResult<T> {
  final NetworkException error;
  const ApiFailure(this.error);
}

/// Standardized query/pagination contract ready for REST or GraphQL list endpoints.
@immutable
class PageRequest {
  final int page;
  final int pageSize;
  final String? cursor;
  final String? query;
  final Map<String, String> filters;

  const PageRequest({
    this.page = 1,
    this.pageSize = 20,
    this.cursor,
    this.query,
    this.filters = const {},
  });

  PageRequest nextPage({String? nextCursor}) => PageRequest(
        page: page + 1,
        pageSize: pageSize,
        cursor: nextCursor ?? cursor,
        query: query,
        filters: filters,
      );

  Map<String, String> toQueryParameters() => <String, String>{
        'page': '$page',
        'pageSize': '$pageSize',
        if (cursor != null && cursor!.isNotEmpty) 'cursor': cursor!,
        if (query != null && query!.trim().isNotEmpty) 'q': query!.trim(),
        ...filters,
      };
}

/// Paginated response envelope returned by repositories and API clients.
@immutable
class PagedResult<T> {
  final List<T> items;
  final int totalCount;
  final bool hasMore;
  final int currentPage;
  final String? nextCursor;

  const PagedResult({
    required this.items,
    required this.totalCount,
    required this.hasMore,
    this.currentPage = 1,
    this.nextCursor,
  });

  factory PagedResult.sliceLocal(List<T> allItems, PageRequest request) {
    if (allItems.isEmpty) {
      return PagedResult<T>(
        items: const [],
        totalCount: 0,
        hasMore: false,
        currentPage: request.page,
      );
    }
    final safePage = request.page < 1 ? 1 : request.page;
    final safeSize = request.pageSize < 1 ? 20 : request.pageSize;
    final start = ((safePage - 1) * safeSize).clamp(0, allItems.length);
    final end = (start + safeSize).clamp(0, allItems.length);
    return PagedResult<T>(
      items: List<T>.unmodifiable(allItems.sublist(start, end)),
      totalCount: allItems.length,
      hasMore: end < allItems.length,
      currentPage: safePage,
    );
  }
}
