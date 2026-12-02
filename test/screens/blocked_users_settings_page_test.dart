import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/database/database.dart';
import 'package:novelty/screens/settings/blocked_users_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('なろうIDとカクヨム作者名を追加できる', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final services = buildTestServices(db: db);
    addTearDown(services.settings.dispose);
    await tester.pumpWidget(
      withServices(
        services,
        const MaterialApp(home: BlockedUsersSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('ユーザーを追加').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('blocked_user_source')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('カクヨム').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('blocked_user_value')),
      '  Writer Name  ',
    );
    await tester.tap(find.text('追加'));
    await tester.pumpAndSettle();
    expect(services.settings.blockedWriterNames, {'Writer Name'});
    expect(find.text('Writer Name'), findsOneWidget);

    await tester.tap(find.byTooltip('ユーザーを追加').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('blocked_user_value')),
      '12345',
    );
    await tester.tap(find.text('追加'));
    await tester.pumpAndSettle();
    expect(services.settings.blockedUserIds, {12345});
    expect(find.text('12345'), findsOneWidget);
  });

  testWidgets('一覧からブロックを解除できる', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final services = buildTestServices(db: db);
    addTearDown(services.settings.dispose);
    await services.settings.setUserBlocked(userId: 123, isBlocked: true);
    await services.settings.setWriterBlocked(
      writer: 'Writer Name',
      isBlocked: true,
    );

    await tester.pumpWidget(
      withServices(
        services,
        const MaterialApp(home: BlockedUsersSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    final writerTile = find.ancestor(
      of: find.text('Writer Name'),
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(
        of: writerTile,
        matching: find.byIcon(Icons.remove_circle_outline),
      ),
    );
    await tester.pumpAndSettle();

    expect(services.settings.blockedWriterNames, isEmpty);
    expect(services.settings.blockedUserIds, {123});
  });
}
