import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revisit/data/bookmark_store.dart';
import 'package:revisit/data/reminder_store.dart';
import 'package:revisit/domain/reminders.dart';
import 'package:revisit/ui/reminder_controls.dart';

import '../reminders_test.dart' as fixture;

void main() {
  late DateTime now;
  late BookmarkStore db;

  setUp(() async {
    now = fixture.epoch;
    db = BookmarkStore(NativeDatabase.memory());
    await db.createBookmark(fixture.sample());
  });
  tearDown(() => db.close());

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReminderControls(store: db, clock: () => now),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.byTooltip('Change reminders'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<ReminderReason> arrive(int n) async =>
      (await db.reserveReminder(fixture.event(now, n: n), now)).decision.reason;

  for (final (label, duration) in [
    ('Pause for 1 hour', const Duration(hours: 1)),
    ('Pause for 24 hours', const Duration(hours: 24)),
  ]) {
    testWidgets('$label suppresses arrivals until it expires', (tester) async {
      await mount(tester);
      expect(find.text('Reminders are on.'), findsOneWidget);
      await choose(tester, label);
      expect(find.textContaining('Reminders are paused until'), findsOneWidget);
      expect((await db.readReminderState()).pausedUntil, now.add(duration));
      expect(await arrive(1), ReminderReason.paused);

      now = now.add(duration);
      await tester.pump(duration);
      expect(find.text('Reminders are on.'), findsOneWidget);
      expect(await arrive(2), ReminderReason.eligible);
    });
  }

  testWidgets('a pause can be ended early', (tester) async {
    await mount(tester);
    await choose(tester, 'Pause for 24 hours');
    await choose(tester, 'Resume reminders');
    expect(find.text('Reminders are on.'), findsOneWidget);
    expect((await db.readReminderState()).pausedUntil, isNull);
    expect(await arrive(1), ReminderReason.eligible);
  });

  testWidgets('turning reminders off persists until they are turned on', (
    tester,
  ) async {
    await mount(tester);
    await choose(tester, 'Turn off reminders');
    await tester.pumpWidget(const SizedBox());
    await mount(tester);
    expect(find.textContaining('Reminders are off'), findsOneWidget);
    expect(await arrive(1), ReminderReason.disabled);
    await tester.tap(find.byTooltip('Change reminders'));
    await tester.pumpAndSettle();
    expect(find.text('Pause for 1 hour'), findsNothing);
    await tester.tap(find.text('Turn on reminders'));
    await tester.pumpAndSettle();
    expect(find.text('Reminders are on.'), findsOneWidget);
    expect(await arrive(2), ReminderReason.eligible);
  });

  testWidgets('a failed change keeps the saved state and can be retried', (
    tester,
  ) async {
    await mount(tester);
    await db.customStatement('PRAGMA query_only=ON');
    await choose(tester, 'Turn off reminders');
    expect(find.text('Could not change reminders. Try again.'), findsOneWidget);
    expect(find.text('Reminders are on.'), findsOneWidget);
    await db.customStatement('PRAGMA query_only=OFF');
    expect((await db.readReminderState()).enabled, isTrue);
    await choose(tester, 'Turn off reminders');
    expect(find.textContaining('Reminders are off'), findsOneWidget);
  });

  testWidgets('unreadable settings are not shown as on and can be retried', (
    tester,
  ) async {
    await db.customStatement(
      'ALTER TABLE reminder_control RENAME TO hidden_control',
    );
    await mount(tester);
    expect(find.text('Reminder settings could not be loaded.'), findsOneWidget);
    expect(find.text('Reminders are on.'), findsNothing);
    await db.customStatement(
      'ALTER TABLE hidden_control RENAME TO reminder_control',
    );
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Reminders are on.'), findsOneWidget);
  });

  testWidgets('controls fit a narrow window with large text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(tester);
    await choose(tester, 'Pause for 24 hours');
    expect(tester.takeException(), isNull);
    expect(
      tester
          .getSize(find.byWidgetPredicate((w) => w is PopupMenuButton))
          .height,
      greaterThanOrEqualTo(48),
    );
  });
}
