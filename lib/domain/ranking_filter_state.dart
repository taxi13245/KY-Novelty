import 'package:flutter/foundation.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/value_wrapper.dart';

/// ランキングのフィルタ状態を表すモデル。
@immutable
class RankingFilterState {
  /// Creates the controller.
  const RankingFilterState({
    this.source = NovelSource.narou,
    this.showOnlyOngoing = false,
    this.selectedGenreId,
    this.includedTags = const [],
    this.excludedTags = const [],
  });

  /// 提供サイト（プロバイダ）。
  final NovelSource source;

  /// 連載中の作品のみを表示するかどうか。
  final bool showOnlyOngoing;

  /// 選択されたジャンルID（サイト共通の文字列ID）。
  final String? selectedGenreId;

  /// すべて含める作品タグ。
  final List<String> includedTags;

  /// 除外する作品タグ。
  final List<String> excludedTags;

  /// フィールドを変更した新しいインスタンスを作成する
  RankingFilterState copyWith({
    NovelSource? source,
    bool? showOnlyOngoing,
    Value<String?>? selectedGenreId,
    Value<List<String>>? includedTags,
    Value<List<String>>? excludedTags,
  }) {
    return RankingFilterState(
      source: source ?? this.source,
      showOnlyOngoing: showOnlyOngoing ?? this.showOnlyOngoing,
      selectedGenreId: selectedGenreId != null
          ? selectedGenreId.value
          : this.selectedGenreId,
      includedTags: includedTags?.value ?? this.includedTags,
      excludedTags: excludedTags?.value ?? this.excludedTags,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RankingFilterState &&
          runtimeType == other.runtimeType &&
          source == other.source &&
          showOnlyOngoing == other.showOnlyOngoing &&
          selectedGenreId == other.selectedGenreId &&
          listEquals(includedTags, other.includedTags) &&
          listEquals(excludedTags, other.excludedTags);

  @override
  int get hashCode => Object.hash(
    source,
    showOnlyOngoing,
    selectedGenreId,
    Object.hashAll(includedTags),
    Object.hashAll(excludedTags),
  );

  @override
  String toString() =>
      'RankingFilterState(source: $source, showOnlyOngoing: '
      '$showOnlyOngoing, selectedGenreId: $selectedGenreId, '
      'includedTags: $includedTags, excludedTags: $excludedTags)';
}

/// Holds a filter and notifies listeners on change.
///
/// The ranking screen creates one per `(source, rankingType)` and keeps it.
class RankingFilterController extends ChangeNotifier {
  /// Creates the controller.
  RankingFilterController({required NovelSource source})
    : _state = RankingFilterState(source: source);

  RankingFilterState _state;

  /// The current filter.
  RankingFilterState get state => _state;

  void _setState(RankingFilterState next) {
    if (next == _state) return;
    _state = next;
    notifyListeners();
  }

  /// 連載中のみ表示フィルタを設定する。
  void setShowOnlyOngoing({required bool value}) {
    _setState(_state.copyWith(showOnlyOngoing: value));
  }

  /// ジャンルフィルタを設定する。
  void setSelectedGenreId(String? genreId) {
    _setState(
      _state.copyWith(
        selectedGenreId: genreId != null ? Value(genreId) : const Value(null),
      ),
    );
  }

  /// 含める作品タグを設定する。
  void setIncludedTags(List<String> tags) {
    _setState(_state.copyWith(includedTags: Value(tags)));
  }

  /// 除外する作品タグを設定する。
  void setExcludedTags(List<String> tags) {
    _setState(_state.copyWith(excludedTags: Value(tags)));
  }

  /// フィルタ状態をリセットする。
  void reset() {
    _setState(RankingFilterState(source: _state.source));
  }
}
