import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revisit/application/windows_session.dart';
import 'package:revisit/data/bookmark_store.dart';
import 'package:revisit/data/reminder_store.dart';
import 'package:revisit/domain/bookmark.dart';
import 'package:revisit/domain/reminders.dart';
import 'package:revisit/platform/windows_reminders.dart';
import 'package:revisit/ui/windows_integration_status.dart';

import 'reminders_test.dart' as fixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('revisit/windows');
  const codec = StandardMethodCodec();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final start = fixture.epoch;
  final bookmark = fixture.sample(trigger: TriggerContext.x);
  const noReminder = {'status': 'no_reminder'};
  final offer = {'status': 'reminder', 'url': bookmark.url};
  late DateTime now;
  late Directory directory;
  late BookmarkStore db;
  late WindowsSession session;
  late int id;

  Future<Object?> inbound(String method, Map<String, Object> fields) async {
    final envelope = await messenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(MethodCall(method, fields)),
      null,
    );
    return codec.decodeEnvelope(envelope!);
  }

  Future<void> open() async {
    db = BookmarkStore(NativeDatabase(File('${directory.path}/test.sqlite')));
    session = WindowsSession(db, WindowsReminders(clock: () => now), () => now);
    await session.start();
  }

  Future<void> close() async {
    await session.close();
    await db.close();
  }

  setUp(() async {
    now = start;
    directory = await Directory.systemTemp.createTemp(
      'revisit_browser_receipt_',
    );
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'stopReceiver') {
        await inbound('receiverStatus', {'status': 'stopped'});
      }
      return true;
    });
    await open();
    id = await db.createBookmark(bookmark);
  });
  tearDown(() async {
    await close();
    messenger.setMockMethodCallHandler(channel, null);
    await directory.delete(recursive: true);
  });

  Future<Object?> arrive(
    int n, {
    int? visit,
    int? protocol = 1,
    DateTime? occurredAt,
  }) async {
    final event = fixture.event(occurredAt ?? now, n: n, target: 'x');
    final reply = await inbound('browserArrival', {
      'version': 2,
      'target': 'x',
      'eventId': event.eventId,
      'visitId': fixture.event(now, n: visit ?? n).visitId,
      'occurredAt': event.occurredAt.millisecondsSinceEpoch,
      'receiptProtocol': ?protocol,
    });
    return reply == null ? null : jsonDecode(reply as String);
  }

  Future<void> receipt(int n, String outcome, {int? visit}) async {
    await inbound('displayReceipt', {
      'version': 1,
      'eventId': fixture.event(now, n: n).eventId,
      'visitId': fixture.event(now, n: visit ?? n).visitId,
      'outcome': outcome,
    });
  }

  Future<String?> outcome(int n) =>
      db.reminderOutcome(fixture.event(now, n: n).eventId);
  Future<(DateTime?, DateTime?)> cooldowns() async => (
    (await db.readReminderState()).lastAttemptAt,
    (await db.readBookmark(id))!.lastReminderSubmittedAt,
  );

  test(
    'displayed commits the global reservation time and the confirmed item time',
    () async {
      expect(await arrive(1), offer);
      expect(await outcome(1), 'reserved');
      expect(await cooldowns(), (null, null));
      expect((await db.readReminderState()).pending, isTrue);
      now = start.add(const Duration(minutes: 2));
      final confirmedAt = now;
      await receipt(1, 'displayed');
      expect(await outcome(1), 'submitted');
      expect(await cooldowns(), (start, confirmedAt));
      expect((await db.readReminderState()).pending, isFalse);

      now = start
          .add(const Duration(minutes: 15))
          .subtract(const Duration(milliseconds: 1));
      expect(await arrive(2), noReminder);
      expect(session.lastBrowserReason, ReminderReason.globalCooldown);
      now = start.add(const Duration(minutes: 15));
      final decision = evaluateReminder(
        await db.readBookmarks(),
        fixture.event(now, n: 3, target: 'x'),
        await db.readReminderState(),
        now,
      );
      expect(decision.reasons[id], ReminderReason.itemCooldown);
      now = confirmedAt
          .add(const Duration(hours: 1))
          .subtract(const Duration(milliseconds: 1));
      expect(await arrive(4), noReminder);
      now = confirmedAt.add(const Duration(hours: 1));
      expect(await arrive(5), offer);
    },
  );

  test('failed releases immediately and preserves earlier committed timestamps and replay IDs', () async {
    expect(await arrive(1), offer);
    now = start.add(const Duration(minutes: 1));
    await receipt(1, 'displayed');
    final previous = await cooldowns();
    now = start.add(const Duration(hours: 2));
    expect(await arrive(2), offer);
    await receipt(2, 'failed');
    expect(await outcome(2), 'failed');
    expect(await cooldowns(), previous);
    expect((await db.readReminderState()).pending, isFalse);
    await receipt(2, 'displayed');
    expect(await cooldowns(), previous);
    expect(await arrive(3, visit: 2), noReminder);
    expect(session.lastBrowserReason, ReminderReason.duplicateEvent);
    expect(await arrive(2, visit: 4), noReminder);
    expect(await arrive(5), offer);
  });

  test('expiry releases at the lease boundary and an old receipt cannot settle the next offer', () async {
    expect(await arrive(1), offer);
    now = start.add(reservationLease).subtract(const Duration(milliseconds: 1));
    expect(await arrive(2), noReminder);
    expect(session.lastBrowserReason, ReminderReason.pendingDelivery);
    now = start.add(reservationLease);
    expect(await arrive(3, visit: 1), noReminder);
    expect(session.lastBrowserReason, ReminderReason.duplicateEvent);
    expect(await outcome(1), 'unknown');
    expect(await arrive(4), offer);
    await receipt(1, 'displayed');
    expect(await outcome(4), 'reserved');
    expect(await cooldowns(), (null, null));
  });

  test('late receipt at exact expiry cannot change either cooldown', () async {
    expect(await arrive(1), offer);
    now = start.add(reservationLease);
    await receipt(1, 'displayed');
    expect(await outcome(1), 'unknown');
    expect((await db.readReminderState()).pending, isFalse);
    expect(await cooldowns(), (null, null));
    expect(await arrive(2), offer);
  });

  test('both IDs must match and duplicate or conflicting receipts cannot change a commit', () async {
    expect(await arrive(1), offer);
    await receipt(2, 'displayed', visit: 1);
    await receipt(1, 'failed', visit: 2);
    expect(await outcome(1), 'reserved');
    expect(await cooldowns(), (null, null));
    now = start.add(const Duration(minutes: 1));
    await Future.wait([receipt(1, 'displayed'), receipt(1, 'displayed')]);
    final committed = (start, now);
    expect(await cooldowns(), committed);
    now = now.add(const Duration(minutes: 1));
    await receipt(1, 'displayed');
    await receipt(1, 'failed');
    expect(await outcome(1), 'submitted');
    expect(await cooldowns(), committed);
  });

  test(
    'a matching browser receipt cannot settle a native reservation',
    () async {
      final native = fixture.event(now, target: 'x');
      final reservation = await db.reserveReminder(native, now);
      expect(reservation.decision.bookmark?.id, id);
      await receipt(1, 'displayed');
      await receipt(1, 'failed');
      expect(await outcome(1), 'reserved');
      expect(await cooldowns(), (start, null));
    },
  );

  test('restart with a lost receipt preserves the visit and releases the hold for a fresh visit', () async {
    expect(await arrive(1), offer);
    await close();
    now = start.add(const Duration(minutes: 1));
    await open();
    expect(await arrive(2, visit: 1), noReminder);
    expect(session.lastBrowserReason, ReminderReason.duplicateEvent);
    expect(await arrive(3), noReminder);
    expect(session.lastBrowserReason, ReminderReason.pendingDelivery);
    now = start.add(reservationLease);
    expect(await arrive(4, visit: 1), noReminder);
    expect(await cooldowns(), (null, null));
    expect(await arrive(5), offer);
  });

  test('a timely receipt can finish after restart and the commit survives a second restart', () async {
    expect(await arrive(1), offer);
    await close();
    now = start.add(const Duration(seconds: 45));
    await open();
    await receipt(1, 'displayed');
    final committed = (start, now);
    await close();
    await open();
    now = now.add(const Duration(seconds: 15));
    await receipt(1, 'displayed');
    expect(await cooldowns(), committed);
    expect(await outcome(1), 'submitted');
  });

  test(
    'a failed item timestamp write rolls back the receipt and both cooldowns',
    () async {
      expect(await arrive(1), offer);
      await db.customStatement(
        "CREATE TRIGGER fail_receipt BEFORE UPDATE OF last_reminder_submitted_at ON bookmarks BEGIN SELECT RAISE(ABORT,'test failure'); END",
      );
      final event = fixture.event(now, target: 'x');
      await expectLater(
        db.finishBrowserReminder(
          event.eventId,
          event.visitId,
          DisplayReceiptOutcome.displayed,
          () => now,
        ),
        throwsA(isA<SqliteException>()),
      );
      expect(await cooldowns(), (null, null));
      expect(await outcome(1), 'reserved');
      await db.customStatement('DROP TRIGGER fail_receipt');
      await receipt(1, 'displayed');
      expect(await cooldowns(), (start, start));
    },
  );

  test(
    'the native finalizer cannot submit a provisional browser reservation',
    () async {
      final original = fixture.event(now, target: 'x');
      final event = ContextArrival.parse(
        {
          'version': 2,
          'target': 'x',
          'eventId': original.eventId,
          'visitId': original.visitId,
          'occurredAt': now.millisecondsSinceEpoch,
          'receiptProtocol': 1,
        },
        authorized: true,
        qualifyingArrival: true,
      )!;
      final reservation = await db.reserveBrowserReminder(
        event,
        () => now,
        (_) => jsonEncode(offer),
      );
      expect(reservation.browserOffer, jsonEncode(offer));
      expect(
        await db.authorizeReminder(
          reservation,
          event,
          () => now,
          (_, _) => fail('A browser offer reached native handoff'),
        ),
        isNull,
      );
      expect(
        await db.finishReminder(reservation, DeliveryOutcome.submitted, now),
        isFalse,
      );
      expect(await outcome(1), 'reserved');
      expect(await cooldowns(), (null, null));
      await receipt(1, 'displayed');
      expect(await cooldowns(), (start, start));
    },
  );

  test(
    'two database connections can commit a displayed receipt only once',
    () async {
      expect(await arrive(1), offer);
      final peer = BookmarkStore(
        NativeDatabase(File('${directory.path}/test.sqlite')),
      );
      addTearDown(peer.close);
      await peer.countBookmarks();
      final event = fixture.event(now, target: 'x');
      now = start.add(const Duration(seconds: 10));
      final results = await Future.wait([
        for (final connection in [db, peer])
          connection.finishBrowserReminder(
            event.eventId,
            event.visitId,
            DisplayReceiptOutcome.displayed,
            () => now,
          ),
      ]);
      expect(results, unorderedEquals([true, false]));
      expect(await cooldowns(), (start, now));
      expect(await outcome(1), 'submitted');
    },
  );

  test(
    'expiry preserves both timestamps from a previous confirmed reminder',
    () async {
      expect(await arrive(1), offer);
      now = start.add(const Duration(seconds: 10));
      await receipt(1, 'displayed');
      final previous = (start, now);
      now = start.add(const Duration(hours: 2));
      expect(await arrive(2), offer);
      now = now.add(reservationLease);
      await db.recoverReminders(now);
      expect(await outcome(2), 'unknown');
      expect(await cooldowns(), previous);
      expect(await arrive(3), offer);
    },
  );

  test('post-offer lifecycle changes persist even if the browser subsequently confirms display', () async {
    expect(await arrive(1), offer);
    await db.completeBookmark(id, now);
    await db.setReminderPreferences(enabled: false);
    now = now.add(const Duration(seconds: 10));
    await receipt(1, 'displayed');
    expect(await cooldowns(), (start, now));
    expect((await db.readBookmark(id))!.status, BookmarkStatus.completed);
    expect((await db.readReminderState()).enabled, isFalse);
  });

  test('replay is suppressed during retention and the original arrival is stale after cleanup', () async {
    expect(await arrive(1), offer);
    await receipt(1, 'failed');
    now = start.add(const Duration(hours: 24));
    expect(await arrive(2, visit: 1), noReminder);
    expect(session.lastBrowserReason, ReminderReason.duplicateEvent);
    now = now.add(const Duration(seconds: 1));
    await db.recoverReminders(now);
    expect(await outcome(1), isNull);
    expect(await arrive(1, occurredAt: start), isNull);
    expect((await db.readReminderState()).eventIds, isEmpty);
    expect(await arrive(3), offer);
  });

  test('missing or unsupported receipt versions return the Dart reason without reserving', () async {
    for (final protocol in [null, 0, -1]) {
      expect(await arrive(1, protocol: protocol), noReminder);
      expect(session.lastBrowserReason?.code, 'extension_update_required');
      expect((await db.readReminderState()).eventIds, isEmpty);
      expect(await cooldowns(), (null, null));
    }
    expect(await arrive(1, protocol: 7), offer);
    expect(session.lastBrowserReason, ReminderReason.eligible);
  });

  test('the version gate still returns the reload reason when all work slots are busy', () async {
    final locked = Completer<void>();
    final release = Completer<void>();
    final held = db.transaction(() async {
      await db.customSelect('SELECT 1').getSingle();
      locked.complete();
      await release.future;
    });
    await locked.future;
    final pending = [for (var n = 1; n <= 32; n++) arrive(n)];
    try {
      expect(await arrive(40), {'status': 'busy'});
      expect(await arrive(41, protocol: null), noReminder);
      expect(session.lastBrowserReason?.code, 'extension_update_required');
    } finally {
      release.complete();
      await held;
      await Future.wait(pending);
    }
    expect(await outcome(41), isNull);
  });

  test(
    'a storage failure replaces the previous browser visit status',
    () async {
      await arrive(1, protocol: null);
      expect(session.processing, WindowsSession.reloadGuidance);
      await db.customStatement('PRAGMA query_only=ON');
      try {
        expect(await arrive(2), {'status': 'busy'});
      } finally {
        await db.customStatement('PRAGMA query_only=OFF');
      }
      expect(session.processing, contains('processing failed'));
      expect(session.lastBrowserReason, isNull);
    },
  );

  test(
    'an offer ready after the deadline replaces the previous visit status',
    () async {
      await close();
      db = _SlowStore(
        NativeDatabase(File('${directory.path}/test.sqlite')),
        () => now = now.add(const Duration(seconds: 3)),
      );
      session = WindowsSession(
        db,
        WindowsReminders(clock: () => now),
        () => now,
      );
      await session.start();
      await arrive(1, protocol: null);
      expect(session.processing, WindowsSession.reloadGuidance);
      expect(await arrive(2), noReminder);
      expect(await outcome(2), 'failed');
      expect(session.processing, contains('not ready in time'));
      expect(session.lastBrowserReason, ReminderReason.eligible);
    },
  );

  testWidgets(
    'a rejected visit replaces the idle library status until the extension recovers',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WindowsIntegrationStatus(session: session)),
        ),
      );
      final idle = session.processing;
      expect(find.textContaining(idle), findsOneWidget);
      expect(
        await tester.runAsync(() => arrive(1, protocol: null)),
        noReminder,
      );
      await tester.pump();
      expect(find.textContaining(idle), findsNothing);
      expect(
        find.textContaining('Reload the Revisit extension'),
        findsOneWidget,
      );
      expect(find.textContaining('leave the site and return'), findsOneWidget);
      expect(await tester.runAsync(() => arrive(2)), offer);
      await tester.pump();
      expect(find.textContaining('Reload the Revisit extension'), findsNothing);
      expect(find.textContaining('Saved item offered'), findsOneWidget);
    },
  );

  testWidgets(
    'open Connection details shows the reload line when a legacy arrival is received',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WindowsIntegrationStatus(session: session)),
        ),
      );
      await tester.tap(find.byTooltip('Connection details'));
      await tester.pumpAndSettle();
      const instruction = 'Reload the Revisit extension in brave://extensions';
      expect(find.textContaining(instruction), findsNothing);
      await tester.runAsync(() => arrive(1, protocol: null));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining(instruction),
        ),
        findsOneWidget,
      );
      await tester.runAsync(() => arrive(1));
      await tester.pump();
      expect(find.textContaining(instruction), findsNothing);
    },
  );
}

/// Advances the clock after each committed write to model slow storage.
class _SlowStore extends BookmarkStore {
  _SlowStore(super.executor, this.afterWrite);
  final void Function() afterWrite;

  @override
  Future<T> writeTransaction<T>(
    Future<T> Function() action, {
    bool Function()? mayRetry,
  }) async {
    final result = await super.writeTransaction(action, mayRetry: mayRetry);
    afterWrite();
    return result;
  }
}
