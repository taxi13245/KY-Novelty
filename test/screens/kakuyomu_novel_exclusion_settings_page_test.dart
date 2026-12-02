import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/database/database.dart';
import 'package:novelty/domain/kakuyomu_novel_exclusion_settings.dart';
import 'package:novelty/screens/settings/kakuyomu_novel_exclusion_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('3条件を編集して保存できる', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final services = buildTestServices(db: db);
    addTearDown(services.settings.dispose);
    await tester.pumpWidget(
      withServices(
        services,
        const MaterialApp(home: KakuyomuNovelExclusionSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.ancestor(
        of: find.text('指定文字列の回数で除外'),
        matching: find.byType(SwitchListTile),
      ),
    );
    await tester.pump();
    expect(
      tester
          .widget<SwitchListTile>(
            find.ancestor(
              of: find.text('指定文字列の回数で除外'),
              matching: find.byType(SwitchListTile),
            ),
          )
          .value,
      isTrue,
    );
    await tester.ensureVisible(
      find.byKey(const Key('kakuyomu_exclusion_new_synopsis_string')),
    );
    await tester.enterText(
      find.byKey(const Key('kakuyomu_exclusion_new_synopsis_string')),
      'aa',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const Key('kakuyomu_exclusion_new_synopsis_string')),
    );
    await tester.enterText(
      find.byKey(const Key('kakuyomu_exclusion_new_synopsis_string')),
      'bb',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(
        const Key('kakuyomu_exclusion_synopsis_rule_count_aa'),
      ),
    );
    await tester.enterText(
      find.byKey(
        const Key('kakuyomu_exclusion_synopsis_rule_count_aa'),
      ),
      '2',
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(
        const Key('kakuyomu_exclusion_synopsis_rule_count_bb'),
      ),
    );
    await tester.enterText(
      find.byKey(
        const Key('kakuyomu_exclusion_synopsis_rule_count_bb'),
      ),
      '3',
    );
    await tester.pump();

    await tester.ensureVisible(find.text('指定タグを含む作品を除外'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('指定タグを含む作品を除外'));
    await tester.ensureVisible(
      find.byKey(const Key('kakuyomu_exclusion_new_tag')),
    );
    await tester.enterText(
      find.byKey(const Key('kakuyomu_exclusion_new_tag')),
      'dark',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('タグを追加'));
    tester.binding.focusManager.primaryFocus?.unfocus();
    await tester.pump();

    await tester.ensureVisible(find.text('話数が指定数以下の作品を除外'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('話数が指定数以下の作品を除外'));
    await tester.ensureVisible(
      find.byKey(const Key('kakuyomu_exclusion_episode_count')),
    );
    await tester.enterText(
      find.byKey(const Key('kakuyomu_exclusion_episode_count')),
      '5',
    );
    await tester.pump();
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const Key('kakuyomu_exclusion_episode_count')),
          )
          .controller!
          .text,
      '5',
    );
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(
              const Key('kakuyomu_exclusion_synopsis_rule_count_aa'),
            ),
          )
          .controller!
          .text,
      '2',
    );
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(
              const Key('kakuyomu_exclusion_synopsis_rule_count_bb'),
            ),
          )
          .controller!
          .text,
      '3',
    );
    tester.binding.focusManager.primaryFocus?.unfocus();
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      services.settings.kakuyomuNovelExclusionSettings.toJson(),
      KakuyomuNovelExclusionSettings(
        isSynopsisCharacterEnabled: true,
        synopsisRules: const [
          SynopsisStringExclusionRule(text: 'aa', minimumCount: 2),
          SynopsisStringExclusionRule(text: 'bb', minimumCount: 3),
        ],
        areTagsEnabled: true,
        excludedTags: const ['dark'],
        isMaximumEpisodeCountEnabled: true,
        maximumEpisodeCount: 5,
      ).toJson(),
    );
  });
}
