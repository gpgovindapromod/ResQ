import 'package:flutter/foundation.dart';
import '../network/api_models.dart';

/// Uniform immutable async snapshot state for all feature controllers and screens.
@immutable
sealed class AsyncValue<T> {
  const AsyncValue();

  bool get isLoading => this is AsyncLoading<T>;
  bool get hasData => this is AsyncData<T>;
  bool get isEmpty => this is AsyncEmpty<T>;
  bool get hasError => this is AsyncError<T>;

  T? get valueOrNull => switch (this) {
        AsyncData<T>(:final value) => value,
        _ => null,
      };
}

final class AsyncInitial<T> extends AsyncValue<T> {
  const AsyncInitial();
}

final class AsyncLoading<T> extends AsyncValue<T> {
  final T? previousValue;
  const AsyncLoading({this.previousValue});
}

final class AsyncData<T> extends AsyncValue<T> {
  final T value;
  const AsyncData(this.value);
}

final class AsyncEmpty<T> extends AsyncValue<T> {
  final String? message;
  const AsyncEmpty({this.message});
}

final class AsyncError<T> extends AsyncValue<T> {
  final NetworkException error;
  final T? previousValue;
  const AsyncError(this.error, {this.previousValue});
}

/// Reusable page-by-page feature controller supporting initial load, filtering,
/// pull-to-refresh, and infinite-scroll `loadMore()` without tight UI coupling.
class PaginatedListController<T> extends ChangeNotifier {
  final Future<ApiResult<PagedResult<T>>> Function(PageRequest request) fetcher;
  final int pageSize;

  PaginatedListController({
    required this.fetcher,
    this.pageSize = 20,
  });

  AsyncValue<List<T>> _state = AsyncInitial<List<T>>();
  PageRequest _lastRequest = const PageRequest();
  bool _hasMore = false;
  bool _isLoadingMore = false;
  int _totalCount = 0;

  AsyncValue<List<T>> get state => _state;
  bool get hasMore => _hasMore;
  bool get isLoadingMore => _isLoadingMore;
  int get totalCount => _totalCount;
  List<T> get items => _state.valueOrNull ?? const [];

  Future<void> loadInitial({String? query, Map<String, String> filters = const {}}) async {
    _lastRequest = PageRequest(
      page: 1,
      pageSize: pageSize,
      query: query,
      filters: filters,
    );
    _state = AsyncLoading<List<T>>(previousValue: _state.valueOrNull);
    notifyListeners();

    final result = await fetcher(_lastRequest);
    result.when(
      success: (paged) {
        _totalCount = paged.totalCount;
        _hasMore = paged.hasMore;
        _state = paged.items.isEmpty
            ? AsyncEmpty<List<T>>()
            : AsyncData<List<T>>(paged.items);
      },
      failure: (err) {
        _state = AsyncError<List<T>>(err, previousValue: _state.valueOrNull);
      },
    );
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (!_hasMore || _isLoadingMore) return;
    _isLoadingMore = true;
    notifyListeners();

    final nextReq = _lastRequest.nextPage();
    final result = await fetcher(nextReq);
    result.when(
      success: (paged) {
        _lastRequest = nextReq;
        _totalCount = paged.totalCount;
        _hasMore = paged.hasMore;
        final merged = List<T>.unmodifiable(<T>[...items, ...paged.items]);
        _state = AsyncData<List<T>>(merged);
      },
      failure: (_) {
        // Preserve already loaded pages on loadMore failure.
      },
    );
    _isLoadingMore = false;
    notifyListeners();
  }

  Future<void> refresh() => loadInitial(
        query: _lastRequest.query,
        filters: _lastRequest.filters,
      );
}
