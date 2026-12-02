import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/repositories/preferences_repository.dart';
import 'package:novelty/sites/novel_site.dart';
import 'package:novelty/widgets/ranking_filter_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _genres = [
  GenreMaster(id: '101', name: 'ファンタジー〔異世界〕'),
  GenreMaster(id: '201', name: 'ローファンタジー〔恋愛〕'),
];

/// Pumps the sheet and returns a getter for the last submitted filter.
Future<
  ({
    bool showOnlyOngoing,
    String? selectedGenreId,
    List<String> includedTags,
    List<String> excludedTags,
  })?
  Function()
>
pumpSheet(
  WidgetTester tester,
  PreferencesRepository preferences,
) async {
  ({
    bool showOnlyOngoing,
    String? selectedGenreId,
    List<String> includedTags,
    List<String> excludedTags,
  })?
  applied;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RankingFilterSheet(
          key: UniqueKey(),
          genres: _genres,
          preferences: preferences,
          initialShowOnlyOngoing: false,
          initialSelectedGenreId: '101',
          showTagFilters: true,
          onApply:
              ({
                required showOnlyOngoing,
                required selectedGenreId,
                required includedTags,
                required excludedTags,
              }) {
                applied = (
                  showOnlyOngoing: showOnlyOngoing,
                  selectedGenreId: selectedGenreId,
                  includedTags: includedTags,
                  excludedTags: excludedTags,
                );
              },
        ),
      ),
    ),
  );
  return () => applied;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('ジャンルチップをタップすると選択状態が塗り替わる', (tester) async {
    await pumpSheet(tester, PreferencesRepository());

    FilterChip chipFor(String label) => tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, label),
    );

    expect(chipFor('ファンタジー〔異世界〕').selected, isTrue);

    final targetChip = find.widgetWithText(
      FilterChip,
      'ローファンタジー〔恋愛〕',
    );
    await tester.ensureVisible(targetChip);
    await tester.pump();
    await tester.tap(targetChip);
    await tester.pump();

    expect(chipFor('ローファンタジー〔恋愛〕').selected, isTrue);
    expect(chipFor('ファンタジー〔異世界〕').selected, isFalse);
  });

  testWidgets('タグを1つずつ追加して含める・除外指定できる', (tester) async {
    final applied = await pumpSheet(tester, PreferencesRepository());

    await tester.enterText(
      find.widgetWithText(TextField, '含めるタグ'),
      '異世界転生',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextField, '含めるタグ'),
      'チート',
    );
    await tester.tap(find.byTooltip('含めるタグを追加'));
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextField, '除外するタグ'),
      'グロ',
    );
    await tester.tap(find.byTooltip('除外するタグを追加'));
    await tester.pump();

    expect(find.widgetWithText(InputChip, '異世界転生'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'チート'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'グロ'), findsOneWidget);

    await tester.tap(find.text('適用'));
    await tester.pump();

    final result = applied()!;
    expect(result.includedTags, ['異世界転生', 'チート']);
    expect(result.excludedTags, ['グロ']);
  });

  testWidgets('追加済みのタグを個別に削除できる', (tester) async {
    final applied = await pumpSheet(tester, PreferencesRepository());

    await tester.enterText(
      find.widgetWithText(TextField, '含めるタグ'),
      '異世界転生',
    );
    await tester.tap(find.byTooltip('含めるタグを追加'));
    await tester.pump();
    tester
        .widget<InputChip>(find.widgetWithText(InputChip, '異世界転生'))
        .onDeleted!
        .call();
    await tester.pump();
    await tester.tap(find.text('適用'));
    await tester.pump();

    expect(applied()!.includedTags, isEmpty);
  });

  testWidgets('指定済みタグの履歴を保存し直近3件だけ再表示する', (tester) async {
    final preferences = PreferencesRepository();
    await pumpSheet(tester, preferences);

    for (final tag in ['古いタグ', 'タグ2', 'タグ3', '最新タグ']) {
      await tester.enterText(
        find.widgetWithText(TextField, '含めるタグ'),
        tag,
      );
      await tester.tap(find.byTooltip('含めるタグを追加'));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    await pumpSheet(tester, preferences);
    await tester.pumpAndSettle();

    expect(find.byType(InputChip), findsNothing);
    expect(find.widgetWithText(ActionChip, '最新タグ'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'タグ3'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'タグ2'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, '古いタグ'), findsNothing);
  });

  testWidgets('含める履歴と除外履歴を分けて表示して長押しで削除する', (tester) async {
    final preferences = PreferencesRepository();
    await preferences.setStringList(
      'explore_included_tag_history',
      ['includeOne', 'includeDelete'],
    );
    await preferences.setStringList(
      'explore_excluded_tag_history',
      ['excludeOne'],
    );
    await pumpSheet(tester, preferences);
    await tester.pumpAndSettle();

    final includedDelete = find.byKey(
      const ValueKey('included-tag-history:includeDelete'),
    );
    final excludedHistory = find.byKey(
      const ValueKey('excluded-tag-history:excludeOne'),
    );
    expect(includedDelete, findsOneWidget);
    expect(excludedHistory, findsOneWidget);

    await tester.longPress(includedDelete);
    await tester.pumpAndSettle();

    expect(includedDelete, findsNothing);
    expect(excludedHistory, findsOneWidget);
    expect(
      await preferences.getStringList('explore_included_tag_history'),
      ['includeOne'],
    );
    expect(
      await preferences.getStringList('explore_excluded_tag_history'),
      ['excludeOne'],
    );
  });

  testWidgets('旧形式のタグ履歴を含める・除外の履歴へ引き継ぐ', (tester) async {
    final preferences = PreferencesRepository();
    await preferences.setStringList('explore_tag_history', ['過去のタグ']);
    await pumpSheet(tester, preferences);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('included-tag-history:過去のタグ')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('excluded-tag-history:過去のタグ')),
      findsOneWidget,
    );
    expect(
      await preferences.getStringList('explore_included_tag_history'),
      ['過去のタグ'],
    );
    expect(
      await preferences.getStringList('explore_excluded_tag_history'),
      ['過去のタグ'],
    );
  });

  testWidgets('リセットするとチップの選択が外れる', (tester) async {
    await pumpSheet(tester, PreferencesRepository());

    await tester.tap(find.text('リセット'));
    await tester.pump();

    final chips = tester.widgetList<FilterChip>(find.byType(FilterChip));
    expect(chips.every((chip) => !chip.selected), isTrue);
  });

  testWidgets('リセット後の適用は空の条件を返す', (tester) async {
    final applied = await pumpSheet(tester, PreferencesRepository());

    await tester.tap(find.text('リセット'));
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextField, '含めるタグ'),
      '異世界転生',
    );
    await tester.tap(find.byTooltip('含めるタグを追加'));
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextField, '除外するタグ'),
      'R15',
    );
    await tester.tap(find.byTooltip('除外するタグを追加'));
    await tester.pump();
    await tester.tap(find.text('リセット'));
    await tester.pump();
    await tester.tap(find.text('適用'));
    await tester.pump();

    final result = applied()!;
    expect(result.showOnlyOngoing, isFalse);
    expect(result.selectedGenreId, isNull);
    expect(result.includedTags, isEmpty);
    expect(result.excludedTags, isEmpty);
  });
}
