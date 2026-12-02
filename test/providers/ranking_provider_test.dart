import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:novelty/domain/kakuyomu_novel_exclusion_settings.dart';
import 'package:novelty/domain/ranking_filter_state.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/models/novel_search_result.dart';
import 'package:novelty/models/ranking_page.dart';
import 'package:novelty/providers/ranking_provider.dart';
import 'package:novelty/repositories/preferences_repository.dart';
import 'package:novelty/services/api_service.dart';
import 'package:novelty/sites/novel_site.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/utils/value_wrapper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiny_state/tiny_state.dart';

import '../support/test_services.dart';
import 'novel_info_offline_test.mocks.dart';

/// 固定の [RankingPage] を返すだけの最小のサイト実装。
///
/// ランキング以外のメソッドは [NovelSite] のデフォルト実装
/// （[UnsupportedError]）を使用する。
class _StubRankingSite extends NovelSite {
  _StubRankingSite(this._pages);

  /// ページ番号（1始まり）に対応する [RankingPage] の一覧。
  final List<RankingPage> _pages;

  /// fetchRanking が呼ばれた回数。
  int callCount = 0;

  @override
  NovelSource get source => NovelSource.kakuyomu;

  @override
  List<GenreMaster> get genres => const <GenreMaster>[];

  @override
  List<RankingTypeMaster> get rankingTypes => const <RankingTypeMaster>[];

  @override
  String? metaText(NovelInfo info) => null;

  @override
  Future<RankingPage> fetchRanking(
    String rankingType, {
    int page = 1,
  }) async {
    callCount++;
    final index = (page - 1).clamp(0, _pages.length - 1);
    return _pages[index];
  }
}

RankingController buildRanking({
  required NovelSource source,
  required String rankingType,
  ApiService? api,
  Map<NovelSource, NovelSite>? sites,
  SettingsController? settings,
}) {
  final filter = RankingFilterController(source: source);
  addTearDown(filter.dispose);
  final settingsController =
      settings ??
      SettingsController(
        PreferencesRepository(),
        initialState: const AsyncData(testSettings),
      );
  addTearDown(settingsController.dispose);
  final controller = RankingController(
    source: source,
    rankingType: rankingType,
    filter: filter,
    api: api ?? ApiService(),
    settings: settingsController,
    sites: sites,
  );
  addTearDown(controller.dispose);
  controller.start();
  return controller;
}

void main() {
  group('RankingState', () {
    test('デフォルト値が正しく設定される', () {
      const state = RankingState();

      expect(state.novels, isEmpty);
      expect(state.isLoading, isFalse);
      expect(state.isLoadingMore, isFalse);
      expect(state.hasMore, isTrue);
      expect(state.page, equals(1));
      expect(state.error, isNull);
    });

    test('コンストラクタでフィールドを設定できる', () {
      final state = RankingState(
        novels: const [NovelInfo(title: 'Test', ncode: 'n1234')],
        isLoading: true,
        isLoadingMore: true,
        hasMore: false,
        page: 2,
        error: Exception('error'),
      );

      expect(state.novels.length, equals(1));
      expect(state.isLoading, isTrue);
      expect(state.isLoadingMore, isTrue);
      expect(state.hasMore, isFalse);
      expect(state.page, equals(2));
      expect(state.error, isNotNull);
    });

    test('copyWithでフィールドを変更できる', () {
      const state = RankingState();

      final updated = state.copyWith(
        isLoading: true,
        page: 2,
      );

      expect(updated.isLoading, isTrue);
      expect(updated.page, equals(2));
      expect(updated.novels, isEmpty); // 変更されていない
    });

    test('copyWithでerrorを設定できる', () {
      const state = RankingState();

      final withError = state.copyWith(
        error: Value<Object?>(Exception('error')),
      );
      expect(withError.error, isNotNull);
    });

    test('copyWithでnovelsを変更できる', () {
      const state = RankingState();

      final newNovels = [
        const NovelInfo(title: 'Test', ncode: 'n1234'),
      ];
      final updated = state.copyWith(novels: newNovels);

      expect(updated.novels, equals(newNovels));
    });

    test('同じ値を持つインスタンスは等価', () {
      // The novels list is left out on purpose: NovelInfo compares by
      // identity, and sameWorks covers the list case.
      const state1 = RankingState(
        isLoading: true,
        page: 2,
      );
      const state2 = RankingState(
        isLoading: true,
        page: 2,
      );

      expect(state1, equals(state2));
      expect(state1.hashCode, equals(state2.hashCode));
    });

    test('異なる値を持つインスタンスは非等価', () {
      const state1 = RankingState();
      const state2 = RankingState(page: 2);

      expect(state1, isNot(equals(state2)));
    });

    test('toStringが正しい形式を返す', () {
      const state = RankingState(
        isLoading: true,
        page: 2,
      );

      expect(
        state.toString(),
        contains('RankingState'),
      );
    });
  });

  group('RankingNotifier（破棄時の安全性）', () {
    test('プロバイダ破棄後にfetchNextPageが完了しても例外を投げない', () async {
      final mockApiService = MockApiService();
      final completer = Completer<NovelSearchResult>();
      when(
        mockApiService.searchNovels(any),
      ).thenAnswer((_) => completer.future);

      final controller = buildRanking(
        source: NovelSource.narou,
        rankingType: 'm',
        api: mockApiService,
      );
      // fetchNextPage がAPI await中になるまで進める
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      // The controller is disposed, as it is on a tab switch.
      controller.dispose();

      // APIレスポンスが遅れて返る（破棄後の完了）
      completer.complete(
        const NovelSearchResult(novels: [], allCount: 0),
      );
      await Future<void>.delayed(Duration.zero);

      // 例外が投げられていなければ成功（破棄後のstate更新でエラーにならない）
      verify(mockApiService.searchNovels(any)).called(1);
    });
  });

  group('RankingNotifier（カクヨムのサイト実装経路）', () {
    test('hasNextPage=false ならhasMoreがfalseになりそれ以上取得しない', () async {
      final site = _StubRankingSite(<RankingPage>[
        const RankingPage(
          novels: <NovelInfo>[
            NovelInfo(title: '作品A', ncode: 'n1'),
          ],
          hasNextPage: false,
        ),
      ]);
      final controller = buildRanking(
        source: NovelSource.kakuyomu,
        rankingType: 'daily',
        sites: <NovelSource, NovelSite>{NovelSource.kakuyomu: site},
      );
      // fetchNextPage の完了を待つ
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      final state = controller.state;
      expect(state.novels, hasLength(1));
      expect(state.hasMore, isFalse);
      expect(site.callCount, 1);

      // hasMore=false なら追加の fetchNextPage はサイトを呼び出さない
      await controller.fetchNextPage();
      await Future<void>.delayed(Duration.zero);
      expect(site.callCount, 1);
    });

    test('hasNextPage=true ならhasMoreがtrueのまま次のページを取得する', () async {
      final site = _StubRankingSite(<RankingPage>[
        const RankingPage(
          novels: <NovelInfo>[
            NovelInfo(title: '作品A', ncode: 'n1'),
          ],
          hasNextPage: true,
        ),
        const RankingPage(
          novels: <NovelInfo>[
            NovelInfo(title: '作品B', ncode: 'n2'),
          ],
          hasNextPage: false,
        ),
      ]);
      final controller = buildRanking(
        source: NovelSource.kakuyomu,
        rankingType: 'daily',
        sites: <NovelSource, NovelSite>{NovelSource.kakuyomu: site},
      );
      // 1ページ目取得
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(site.callCount, 1);

      // 次のページを取得
      await controller.fetchNextPage();
      await Future<void>.delayed(Duration.zero);

      final state = controller.state;
      expect(state.novels, hasLength(2));
      expect(state.hasMore, isFalse);
      expect(site.callCount, 2);
    });
  });

  group('RankingNotifier（カクヨム作品除外設定）', () {
    test('3条件をランキングに適用し、判定情報がない作品は残す', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController(
        PreferencesRepository(),
        initialState: const AsyncData(testSettings),
      );
      await settings.setKakuyomuNovelExclusionSettings(
        KakuyomuNovelExclusionSettings(
          isSynopsisCharacterEnabled: true,
          synopsisRules: const [
            SynopsisStringExclusionRule(text: 'aa', minimumCount: 2),
            SynopsisStringExclusionRule(text: 'bb', minimumCount: 3),
          ],
          areTagsEnabled: true,
          excludedTags: const ['dark'],
          isMaximumEpisodeCountEnabled: true,
          maximumEpisodeCount: 3,
        ),
      );
      final site = _StubRankingSite([
        const RankingPage(
          novels: [
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'synopsis',
              story: 'aaaa',
              keyword: 'fantasy',
              generalAllNo: 10,
            ),
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'second-synopsis-string',
              story: 'bbbb',
              keyword: 'fantasy',
              generalAllNo: 10,
            ),
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'second-synopsis-string-excluded',
              story: 'bbbbbb',
              keyword: 'fantasy',
              generalAllNo: 10,
            ),
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'tag',
              story: 'safe',
              keyword: 'dark fantasy',
              generalAllNo: 10,
            ),
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'episodes',
              story: 'safe',
              keyword: 'fantasy',
              generalAllNo: 3,
            ),
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'overlapping-only',
              story: 'aaa',
              keyword: 'fantasy',
              generalAllNo: 4,
            ),
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'case-sensitive-tag',
              story: 'safe',
              keyword: 'Dark fantasy',
              generalAllNo: 4,
            ),
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'missing-data',
              keyword: 'fantasy',
            ),
          ],
          hasNextPage: false,
        ),
      ]);
      final controller = buildRanking(
        source: NovelSource.kakuyomu,
        rankingType: 'daily',
        sites: {NovelSource.kakuyomu: site},
        settings: settings,
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(
        controller.state.novels.map((novel) => novel.workId),
        containsAll(<String>[
          'second-synopsis-string',
          'overlapping-only',
          'case-sensitive-tag',
          'missing-data',
        ]),
      );
      expect(controller.state.novels, hasLength(4));
    });

    test('除外設定の変更後にランキングを再取得する', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController(
        PreferencesRepository(),
        initialState: const AsyncData(testSettings),
      );
      final site = _StubRankingSite([
        const RankingPage(
          novels: [
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'short',
              generalAllNo: 2,
            ),
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'long',
              generalAllNo: 8,
            ),
          ],
          hasNextPage: false,
        ),
      ]);
      final controller = buildRanking(
        source: NovelSource.kakuyomu,
        rankingType: 'daily',
        sites: {NovelSource.kakuyomu: site},
        settings: settings,
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.novels, hasLength(2));

      await settings.setKakuyomuNovelExclusionSettings(
        KakuyomuNovelExclusionSettings(
          isMaximumEpisodeCountEnabled: true,
          maximumEpisodeCount: 2,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.novels.map((novel) => novel.workId), ['long']);
      expect(site.callCount, 2);
    });

    test('作品除外設定はなろうランキングに適用しない', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController(
        PreferencesRepository(),
        initialState: const AsyncData(testSettings),
      );
      await settings.setKakuyomuNovelExclusionSettings(
        KakuyomuNovelExclusionSettings(
          isSynopsisCharacterEnabled: true,
          synopsisRules: const [
            SynopsisStringExclusionRule(text: 'aa', minimumCount: 2),
          ],
          areTagsEnabled: true,
          excludedTags: const ['dark'],
          isMaximumEpisodeCountEnabled: true,
          maximumEpisodeCount: 5,
        ),
      );
      final api = MockApiService();
      when(api.searchNovels(any)).thenAnswer(
        (_) async => const NovelSearchResult(
          novels: [
            NovelInfo(
              title: '設定の対象外',
              ncode: 'n1',
              story: 'aaaa',
              keyword: 'dark fantasy',
              generalAllNo: 2,
            ),
          ],
          allCount: 1,
        ),
      );

      final controller = buildRanking(
        source: NovelSource.narou,
        rankingType: 'm',
        api: api,
        settings: settings,
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.novels, hasLength(1));
      expect(controller.state.novels.single.title, '設定の対象外');
    });
  });

  group('RankingNotifier（ブロックユーザー除外）', () {
    test('ランキングからブロックした作者の作品を除外する', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController(
        PreferencesRepository(),
        initialState: const AsyncData(testSettings),
      );
      final api = MockApiService();
      when(api.searchNovels(any)).thenAnswer(
        (_) async => const NovelSearchResult(
          novels: [
            NovelInfo(title: 'ブロック対象', ncode: 'n1', userId: 99),
            NovelInfo(title: '表示対象', ncode: 'n2', userId: 100),
          ],
          allCount: 2,
        ),
      );

      final controller = buildRanking(
        source: NovelSource.narou,
        rankingType: 'm',
        api: api,
        settings: settings,
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.novels, hasLength(2));

      await settings.setUserBlocked(userId: 99, isBlocked: true);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.novels, hasLength(1));
      expect(controller.state.novels.single.userId, 100);
    });

    test('カクヨムランキングからブロックした作者名の作品を除外する', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController(
        PreferencesRepository(),
        initialState: const AsyncData(testSettings),
      );
      final site = _StubRankingSite([
        const RankingPage(
          novels: [
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'blocked-work',
              writer: '  Sty  ',
            ),
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'visible-work',
              writer: 'Other',
            ),
          ],
          hasNextPage: false,
        ),
      ]);
      final controller = buildRanking(
        source: NovelSource.kakuyomu,
        rankingType: 'daily',
        sites: {NovelSource.kakuyomu: site},
        settings: settings,
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.novels, hasLength(2));

      await settings.setWriterBlocked(writer: 'sty', isBlocked: true);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.novels, hasLength(1));
      expect(controller.state.novels.single.workId, 'visible-work');
    });
  });
}
