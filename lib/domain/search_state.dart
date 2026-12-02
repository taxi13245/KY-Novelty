import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/models/novel_info_extension.dart';
import 'package:novelty/models/novel_search_query.dart';
import 'package:novelty/models/novel_search_result.dart';
import 'package:novelty/services/api_service.dart';
import 'package:novelty/sites/novel_site.dart';
import 'package:novelty/sites/novel_site_registry.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/utils/value_wrapper.dart';

/// 検索状態を表すクラス。
@immutable
class SearchState {
  /// [SearchState]のコンストラクタ
  const SearchState({
    this.query = const NovelSearchQuery(),
    this.results = const [],
    this.allCount = 0,
    this.nextStart = 1,
    this.hasMore = false,
    this.isLoading = false,
    this.isSearching = false,
    this.error,
  });

  /// 現在の検索クエリ
  final NovelSearchQuery query;

  /// 検索結果の小説リスト
  final List<NovelInfo> results;

  /// サーバーの検索条件に一致する全件数（ブロック除外前）。
  final int allCount;

  /// 次に取得するサーバー側の開始位置。
  final int nextStart;

  /// さらにサーバー側の結果を取得できるかどうか。
  final bool hasMore;

  /// ローディング中かどうか
  final bool isLoading;

  /// 検索中かどうか（検索結果を表示中）
  final bool isSearching;

  /// エラー（ある場合）
  final Object? error;

  /// フィールドを変更した新しいインスタンスを作成する
  SearchState copyWith({
    NovelSearchQuery? query,
    List<NovelInfo>? results,
    int? allCount,
    int? nextStart,
    bool? hasMore,
    bool? isLoading,
    bool? isSearching,
    Value<Object?>? error,
  }) {
    return SearchState(
      query: query ?? this.query,
      results: results ?? this.results,
      allCount: allCount ?? this.allCount,
      nextStart: nextStart ?? this.nextStart,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
      isSearching: isSearching ?? this.isSearching,
      error: error != null ? error.value : this.error,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SearchState &&
          runtimeType == other.runtimeType &&
          query == other.query &&
          sameWorks(results, other.results) &&
          allCount == other.allCount &&
          nextStart == other.nextStart &&
          hasMore == other.hasMore &&
          isLoading == other.isLoading &&
          isSearching == other.isSearching &&
          error == other.error;

  @override
  int get hashCode => Object.hash(
    query,
    Object.hashAll(results.map((e) => e.resolvedWorkId)),
    allCount,
    nextStart,
    hasMore,
    isLoading,
    isSearching,
    error,
  );

  @override
  String toString() =>
      'SearchState(query: $query, results: ${results.length} items, '
      'allCount: $allCount, nextStart: $nextStart, hasMore: $hasMore, '
      'isLoading: $isLoading, '
      'isSearching: $isSearching, error: $error)';
}

/// Holds the search state and notifies listeners on change.
///
/// One per screen, owned by the screen. Running the search and paging through
/// results live here too.
class NovelSearchController extends ChangeNotifier {
  /// Creates the controller.
  NovelSearchController({
    required ApiService api,
    required SettingsController settings,
    Map<NovelSource, NovelSite>? sites,
  }) : _api = api,
       _settings = settings,
       _sites = sites ?? defaultNovelSiteRegistry {
    _lastBlockedUserIds = Set<int>.of(_settings.blockedUserIds);
    _lastBlockedWriterNames = Set<String>.of(_settings.blockedWriterNames);
    _settings.addListener(_onSettingsChanged);
  }

  final ApiService _api;
  final SettingsController _settings;
  final Map<NovelSource, NovelSite> _sites;
  bool _disposed = false;
  int _generation = 0;
  late Set<int> _lastBlockedUserIds;
  late Set<String> _lastBlockedWriterNames;

  SearchState _state = const SearchState();

  /// The current search state.
  SearchState get state => _state;

  void _setState(SearchState next) {
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _settings.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _onSettingsChanged() {
    final blockedUserIds = _settings.blockedUserIds;
    final blockedWriterNames = _settings.blockedWriterNames;
    final userIdsChanged =
        blockedUserIds.length != _lastBlockedUserIds.length ||
        !blockedUserIds.containsAll(_lastBlockedUserIds);
    final writerNamesChanged =
        blockedWriterNames.length != _lastBlockedWriterNames.length ||
        !blockedWriterNames.containsAll(_lastBlockedWriterNames);
    if (!userIdsChanged && !writerNamesChanged) {
      return;
    }
    _lastBlockedUserIds = Set<int>.of(blockedUserIds);
    _lastBlockedWriterNames = Set<String>.of(blockedWriterNames);
    if (_state.isSearching) {
      unawaited(search(_state.query));
    }
  }

  /// 検索を実行する。
  ///
  /// 新しい検索条件で検索を開始し、結果をリセットする。
  Future<void> search(NovelSearchQuery query) async {
    final generation = ++_generation;
    _setState(SearchState(query: query, isLoading: true, isSearching: true));

    if (_settings.isOfflineMode) {
      _setState(
        _state.copyWith(
          isLoading: false,
          error: const Value<Object?>(OfflineException()),
        ),
      );
      return;
    }

    try {
      final result = await _searchBySource(query);

      // 画面離脱等でプロバイダが破棄された場合は状態を更新しない
      if (_disposed || generation != _generation) {
        debugPrint(
          '[Novelty][Search] search: コントローラ破棄のため中断 '
          '(source=${query.source})',
        );
        return;
      }
      final nextStart = query.st + result.novels.length;
      final novels = _excludeBlockedUsers(result.novels);
      _setState(
        _state.copyWith(
          results: novels,
          allCount: result.allCount,
          nextStart: nextStart,
          hasMore: result.novels.isNotEmpty && nextStart <= result.allCount,
          isLoading: false,
          error: const Value<Object?>(null),
        ),
      );
    } on Object catch (e, stackTrace) {
      debugPrint(
        '[Novelty][Search] search: ERROR source=${query.source} '
        'active=${!_disposed} error=$e\n$stackTrace',
      );
      if (_disposed || generation != _generation) {
        return;
      }
      _setState(
        _state.copyWith(isLoading: false, error: Value<Object?>(e)),
      );
    }
  }

  /// 追加データを読み込む。
  ///
  /// 現在の検索条件で次のページを取得し、結果に追加する。
  Future<void> loadMore() async {
    if (_state.isLoading || !_state.hasMore) return;
    final generation = _generation;

    if (_settings.isOfflineMode) {
      _setState(
        _state.copyWith(
          isLoading: false,
          error: const Value<Object?>(OfflineException()),
        ),
      );
      return;
    }

    _setState(
      _state.copyWith(isLoading: true, error: const Value<Object?>(null)),
    );

    try {
      final nextQuery = _state.query.copyWith(
        st: _state.nextStart,
      );

      final result = await _searchBySource(nextQuery);

      // 画面離脱等でプロバイダが破棄された場合は状態を更新しない
      if (_disposed || generation != _generation) {
        debugPrint(
          '[Novelty][Search] loadMore: コントローラ破棄のため中断',
        );
        return;
      }
      final nextStart = nextQuery.st + result.novels.length;
      final novels = _excludeBlockedUsers(result.novels);
      final newResults = [..._state.results, ...novels];

      _setState(
        _state.copyWith(
          results: newResults,
          allCount: result.allCount,
          nextStart: nextStart,
          hasMore: result.novels.isNotEmpty && nextStart <= result.allCount,
          isLoading: false,
          error: const Value<Object?>(null),
        ),
      );
    } on Object catch (e, stackTrace) {
      debugPrint(
        '[Novelty][Search] loadMore: ERROR active=${!_disposed} '
        'error=$e\n$stackTrace',
      );
      if (_disposed || generation != _generation) {
        return;
      }
      _setState(
        _state.copyWith(isLoading: false, error: Value<Object?>(e)),
      );
    }
  }

  /// 検索状態をリセットする。
  void reset() {
    _generation++;
    _setState(const SearchState());
  }

  List<NovelInfo> _excludeBlockedUsers(List<NovelInfo> novels) {
    final blockedUserIds = _settings.blockedUserIds;
    final blockedWriterNames = _settings.blockedWriterNames;
    return novels.where(
      (novel) {
        if (novel.source == NovelSource.narou &&
            blockedUserIds.contains(novel.userId)) {
          return false;
        }
        final writer = novel.writer;
        if (novel.source == NovelSource.kakuyomu &&
            writer != null &&
            blockedWriterNames.contains(normalizeAuthorName(writer))) {
          return false;
        }
        return true;
      },
    ).toList();
  }

  /// sourceに応じて検索を実行する。
  ///
  /// なろうは [ApiService]、カクヨムはサイト実装へ振り分ける。
  Future<NovelSearchResult> _searchBySource(NovelSearchQuery query) async {
    if (query.source == NovelSource.narou) {
      final apiService = _api;
      return apiService.searchNovels(query);
    }
    return _sites[query.source]!.searchNovels(query);
  }
}
