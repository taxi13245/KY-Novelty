import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:novelty/domain/kakuyomu_novel_exclusion_settings.dart';
import 'package:novelty/domain/search_state.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/models/novel_search_query.dart';
import 'package:novelty/models/novel_search_result.dart';
import 'package:novelty/repositories/preferences_repository.dart';
import 'package:novelty/sites/novel_site.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiny_state/tiny_state.dart';

import '../providers/novel_info_offline_test.mocks.dart';

class _KakuyomuSearchSite extends NovelSite {
  const _KakuyomuSearchSite(this.result);

  final NovelSearchResult result;

  @override
  NovelSource get source => NovelSource.kakuyomu;

  @override
  List<GenreMaster> get genres => const [];

  @override
  List<RankingTypeMaster> get rankingTypes => const [];

  @override
  String? metaText(NovelInfo info) => null;

  @override
  Future<NovelSearchResult> searchNovels(NovelSearchQuery query) async =>
      result;
}

void main() {
  group('SearchState', () {
    test('デフォルト値が正しく設定される', () {
      const state = SearchState();

      expect(state.query, equals(const NovelSearchQuery()));
      expect(state.results, isEmpty);
      expect(state.allCount, equals(0));
      expect(state.isLoading, isFalse);
      expect(state.isSearching, isFalse);
    });

    test('コンストラクタでフィールドを設定できる', () {
      const state = SearchState(
        query: NovelSearchQuery(word: 'test'),
        results: [
          NovelInfo(title: 'Test', ncode: 'n1234'),
        ],
        allCount: 100,
        isLoading: true,
        isSearching: true,
      );

      expect(state.query.word, equals('test'));
      expect(state.results.length, equals(1));
      expect(state.allCount, equals(100));
      expect(state.isLoading, isTrue);
      expect(state.isSearching, isTrue);
    });

    test('copyWithでフィールドを変更できる', () {
      const state = SearchState();

      final updated = state.copyWith(
        allCount: 50,
        isLoading: true,
      );

      expect(updated.allCount, equals(50));
      expect(updated.isLoading, isTrue);
      expect(updated.isSearching, isFalse); // 変更されていない
    });

    test('copyWithでresultsを変更できる', () {
      const state = SearchState();

      final newResults = [
        const NovelInfo(title: 'Test', ncode: 'n1234'),
      ];
      final updated = state.copyWith(results: newResults);

      expect(updated.results, equals(newResults));
    });

    test('同じ値を持つインスタンスは等価', () {
      const state1 = SearchState(
        query: NovelSearchQuery(word: 'test'),
        allCount: 100,
        isLoading: true,
      );
      const state2 = SearchState(
        query: NovelSearchQuery(word: 'test'),
        allCount: 100,
        isLoading: true,
      );

      expect(state1, equals(state2));
      expect(state1.hashCode, equals(state2.hashCode));
    });

    test('異なる値を持つインスタンスは非等価', () {
      const state1 = SearchState(allCount: 100);
      const state2 = SearchState(allCount: 200);

      expect(state1, isNot(equals(state2)));
    });

    test('hasMoreが正しく計算される', () {
      // results.length < allCount の場合
      const state1 = SearchState(
        results: [NovelInfo(title: 'Test', ncode: 'n1')],
        allCount: 10,
        nextStart: 2,
        hasMore: true,
      );
      expect(state1.hasMore, isTrue);

      // results.length >= allCount の場合
      const state2 = SearchState(
        results: [NovelInfo(title: 'Test', ncode: 'n1')],
        allCount: 1,
        nextStart: 2,
      );
      expect(state2.hasMore, isFalse);
    });

    test('toStringが正しい形式を返す', () {
      const state = SearchState(
        allCount: 100,
        isLoading: true,
      );

      expect(
        state.toString(),
        contains('SearchState'),
      );
    });
  });

  group('NovelSearchController（ブロックユーザー除外）', () {
    test('カクヨム検索からブロックした作者名の作品を除外する', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController(
        PreferencesRepository(),
        initialState: const AsyncData(
          AppSettings(
            fontSize: 16,
            isVertical: false,
            themeMode: ThemeMode.system,
            lineHeight: 1.5,
            isIncognito: false,
            isPageFlip: false,
            isRubyEnabled: true,
          ),
        ),
      );
      await settings.setWriterBlocked(writer: 'sty', isBlocked: true);
      const site = _KakuyomuSearchSite(
        NovelSearchResult(
          novels: [
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'blocked-work',
              writer: ' Sty ',
            ),
            NovelInfo(
              source: NovelSource.kakuyomu,
              workId: 'visible-work',
              writer: 'Other',
            ),
          ],
          allCount: 2,
        ),
      );
      final controller = NovelSearchController(
        api: MockApiService(),
        settings: settings,
        sites: {NovelSource.kakuyomu: site},
      );
      addTearDown(controller.dispose);
      addTearDown(settings.dispose);

      await controller.search(
        const NovelSearchQuery(source: NovelSource.kakuyomu, word: 'test'),
      );

      expect(controller.state.results, hasLength(1));
      expect(controller.state.results.single.workId, 'visible-work');
    });

    test('作品除外設定はカクヨム検索結果に適用しない', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController(
        PreferencesRepository(),
        initialState: const AsyncData(
          AppSettings(
            fontSize: 16,
            isVertical: false,
            themeMode: ThemeMode.system,
            lineHeight: 1.5,
            isIncognito: false,
            isPageFlip: false,
            isRubyEnabled: true,
          ),
        ),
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
      const site = _KakuyomuSearchSite(
        NovelSearchResult(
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
              workId: 'tag-and-episode',
              story: 'safe',
              keyword: 'dark fantasy',
              generalAllNo: 2,
            ),
          ],
          allCount: 2,
        ),
      );
      final controller = NovelSearchController(
        api: MockApiService(),
        settings: settings,
        sites: {NovelSource.kakuyomu: site},
      );
      addTearDown(controller.dispose);
      addTearDown(settings.dispose);

      await controller.search(
        const NovelSearchQuery(source: NovelSource.kakuyomu, word: 'test'),
      );

      expect(controller.state.results, hasLength(2));
    });

    test('ブロック状態の変更時に現在の検索を更新する', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController(
        PreferencesRepository(),
        initialState: const AsyncData(
          AppSettings(
            fontSize: 16,
            isVertical: false,
            themeMode: ThemeMode.system,
            lineHeight: 1.5,
            isIncognito: false,
            isPageFlip: false,
            isRubyEnabled: true,
          ),
        ),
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
      final controller = NovelSearchController(api: api, settings: settings);
      addTearDown(controller.dispose);
      addTearDown(settings.dispose);

      await controller.search(const NovelSearchQuery(word: 'test'));
      expect(controller.state.results, hasLength(2));

      await settings.setUserBlocked(userId: 99, isBlocked: true);
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.results, hasLength(1));
      expect(controller.state.results.single.userId, 100);
    });

    test('検索結果を除外してもサーバー側の開始位置を保って次ページを取得する', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController(
        PreferencesRepository(),
        initialState: const AsyncData(
          AppSettings(
            fontSize: 16,
            isVertical: false,
            themeMode: ThemeMode.system,
            lineHeight: 1.5,
            isIncognito: false,
            isPageFlip: false,
            isRubyEnabled: true,
          ),
        ),
      );
      await settings.setUserBlocked(userId: 99, isBlocked: true);

      final api = MockApiService();
      final requestedStarts = <int>[];
      when(api.searchNovels(any)).thenAnswer((invocation) {
        final query = invocation.positionalArguments.first as NovelSearchQuery;
        requestedStarts.add(query.st);
        return Future.value(
          query.st == 1
              ? const NovelSearchResult(
                  novels: [
                    NovelInfo(title: 'ブロック対象', ncode: 'n1', userId: 99),
                    NovelInfo(title: '表示対象', ncode: 'n2', userId: 100),
                  ],
                  allCount: 10,
                )
              : const NovelSearchResult(
                  novels: [
                    NovelInfo(title: '次ページ', ncode: 'n3', userId: 100),
                  ],
                  allCount: 10,
                ),
        );
      });

      final controller = NovelSearchController(api: api, settings: settings);
      addTearDown(controller.dispose);
      addTearDown(settings.dispose);

      await controller.search(const NovelSearchQuery(word: 'test'));
      expect(
        controller.state.results.map((novel) => novel.workId ?? novel.ncode),
        ['n2'],
      );
      expect(controller.state.hasMore, isTrue);

      await controller.loadMore();
      expect(requestedStarts, [1, 3]);
      expect(
        controller.state.results.map((novel) => novel.workId ?? novel.ncode),
        ['n2', 'n3'],
      );
    });
  });

  group('NovelSearchController（破棄時の安全性）', () {
    test('破棄後にsearchが完了しても例外を投げない', () async {
      final mockApiService = MockApiService();
      final completer = Completer<NovelSearchResult>();
      when(
        mockApiService.searchNovels(any),
      ).thenAnswer((_) => completer.future);

      final controller = NovelSearchController(
        api: mockApiService,
        settings: SettingsController(
          PreferencesRepository(),
          initialState: const AsyncData(
            AppSettings(
              fontSize: 16,
              isVertical: false,
              themeMode: ThemeMode.system,
              lineHeight: 1.5,
              isIncognito: false,
              isPageFlip: false,
              isRubyEnabled: true,
            ),
          ),
        ),
      );

      final searchFuture = controller.search(
        const NovelSearchQuery(word: 'test'),
      );
      await Future<void>.delayed(Duration.zero);

      // The controller is disposed, as when the screen goes away.
      controller.dispose();

      // 検索が遅れて完了する（破棄後の完了）
      completer.complete(
        const NovelSearchResult(novels: [], allCount: 0),
      );
      await searchFuture;

      // 例外が投げられていなければ成功
      verify(mockApiService.searchNovels(any)).called(1);
    });
  });
}
