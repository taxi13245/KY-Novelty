import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/database/database.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/repositories/novel_repository.dart';
import 'package:novelty/repositories/preferences_repository.dart';
import 'package:novelty/router/app_router.dart';
import 'package:novelty/router/destinations.dart';
import 'package:novelty/screens/library_page.dart';
import 'package:novelty/services/api_service.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:tiny_state/tiny_state.dart';

import '../support/test_services.dart';

class _RecordingNovelRepository extends NovelRepository {
  _RecordingNovelRepository({
    required super.apiService,
    required super.settings,
    required super.db,
    this.onRefresh,
  });

  final refreshedWorkIds = <String>[];
  final Future<void> Function()? onRefresh;

  @override
  Future<void> refreshNovelInfo(NovelSource source, String workId) async {
    refreshedWorkIds.add(workId);
    await onRefresh?.call();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LibraryPage のライブラリ削除', () {
    late AppDatabase database;

    const workId = 'n1234ab';

    setUp(() async {
      appRouter.overlays.clear();
      database = AppDatabase.memory();
      await database.insertNovel(
        const NovelInfo(
          ncode: workId,
          title: 'テスト作品',
          generalAllNo: 30,
        ).toDbCompanion(),
      );
      await database.addToLibrary(NovelSource.narou, workId);
      await database.addToHistory(
        const ReadingHistoryCompanion(
          source: Value(NovelSource.narou),
          workId: Value(workId),
          lastEpisodeId: Value(28),
        ),
      );
      await database.updateEpisodeContent(
        source: NovelSource.narou,
        workId: workId,
        episodeId: 1,
        content: [const NovelContentElement.plainText('ダウンロード済みの本文')],
        fetchedAt: 1234567890,
        subtitle: '第1話',
      );
    });

    tearDown(() async {
      appRouter.overlays.clear();
      await database.close();
    });

    /// Unmounts the page so drift's watched stream is cancelled before the
    /// test ends; a live subscription leaves a pending timer behind.
    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> pumpLibraryPage(
      WidgetTester tester, {
      bool offline = false,
      NovelRepository? repository,
    }) async {
      await tester.pumpWidget(
        withServices(
          buildTestServices(
            db: database,
            settings: offline ? offlineTestSettings : testSettings,
            repository: repository,
          ),
          const MaterialApp(home: LibraryPage()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('長押しするとダウンロード済みの話を削除するか確認する', (tester) async {
      await pumpLibraryPage(tester);

      await tester.longPress(find.textContaining('テスト作品'));
      await tester.pumpAndSettle();

      expect(find.text('"テスト作品"をライブラリから削除しますか？'), findsOneWidget);
      expect(find.text('ダウンロード済みの話も削除しますか？'), findsOneWidget);

      await unmount(tester);
    });

    testWidgets('ダウンロード済みの話も削除してライブラリから外せる', (tester) async {
      await pumpLibraryPage(tester);

      await tester.longPress(find.textContaining('テスト作品'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('ダウンロードも削除'));
      await tester.pumpAndSettle();

      expect(await database.isInLibrary(NovelSource.narou, workId), isFalse);

      final episode = await database.getEpisodeData(
        NovelSource.narou,
        workId,
        1,
      );
      expect(episode!.content, isNull);

      await unmount(tester);
    });

    testWidgets('ダウンロード済みの話を残してライブラリから外せる', (tester) async {
      await pumpLibraryPage(tester);

      await tester.longPress(find.textContaining('テスト作品'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('ライブラリからのみ外す'));
      await tester.pumpAndSettle();

      expect(await database.isInLibrary(NovelSource.narou, workId), isFalse);

      final episode = await database.getEpisodeData(
        NovelSource.narou,
        workId,
        1,
      );
      expect(episode!.content, isNotNull);

      await unmount(tester);
    });

    testWidgets('キャンセルするとライブラリに残る', (tester) async {
      await pumpLibraryPage(tester);

      await tester.longPress(find.textContaining('テスト作品'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();

      expect(await database.isInLibrary(NovelSource.narou, workId), isTrue);

      final episode = await database.getEpisodeData(
        NovelSource.narou,
        workId,
        1,
      );
      expect(episode!.content, isNotNull);

      await unmount(tester);
    });

    testWidgets('作品名の前に未読話数のみを表示する', (tester) async {
      await pumpLibraryPage(tester);

      expect(find.text('【2】テスト作品'), findsOneWidget);

      await unmount(tester);
    });

    testWidgets('読むボタンから作品詳細を経由せず最終閲覧話を開く', (
      tester,
    ) async {
      await pumpLibraryPage(tester);

      await tester.tap(find.text('読む'));
      await tester.pump();

      expect(
        appRouter.overlays.top,
        const NovelEpisodeDest(
          source: NovelSource.narou,
          workId: workId,
          episode: 28,
        ),
      );

      await unmount(tester);
    });

    testWidgets('未読話がない場合は作品名の前に表示しない', (tester) async {
      await database.addToHistory(
        const ReadingHistoryCompanion(
          source: Value(NovelSource.narou),
          workId: Value(workId),
          lastEpisodeId: Value(30),
        ),
      );

      await pumpLibraryPage(tester);

      expect(find.text('テスト作品'), findsOneWidget);
      expect(find.text('【0】テスト作品'), findsNothing);

      await unmount(tester);
    });

    testWidgets('狭い画面でもオーバーフローしない', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await pumpLibraryPage(tester);

      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('オフライン時は更新確認できないことを通知する', (tester) async {
      await pumpLibraryPage(tester, offline: true);

      await tester.tap(find.byTooltip('更新を一括確認'));
      await tester.pumpAndSettle();

      expect(find.text('オフラインモードでは更新を確認できません'), findsOneWidget);

      await unmount(tester);
    });

    testWidgets('登録作品すべての更新情報を確認する', (tester) async {
      final settings = SettingsController(
        PreferencesRepository(),
        initialState: const AsyncData(testSettings),
      );
      final repository = _RecordingNovelRepository(
        apiService: ApiService(),
        settings: settings,
        db: database,
        onRefresh: () => database.insertNovel(
          const NovelInfo(
            ncode: workId,
            title: 'テスト作品',
            generalAllNo: 32,
          ).toDbCompanion(),
        ),
      );
      await pumpLibraryPage(tester, repository: repository);

      await tester.tap(find.byTooltip('更新を一括確認'));
      await tester.pumpAndSettle();

      expect(repository.refreshedWorkIds, [workId]);
      expect(
        find.text('更新を確認しました（1作品、うち最新2話）'),
        findsOneWidget,
      );

      await unmount(tester);
      repository.dispose();
      settings.dispose();
    });
  });
}
