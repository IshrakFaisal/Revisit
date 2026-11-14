import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revisit/application/windows_session.dart';
import 'package:revisit/data/bookmark_store.dart';
import 'package:revisit/domain/bookmark.dart';
import 'package:revisit/platform/windows_reminders.dart';
import 'package:revisit/ui/library_design.dart';
import 'package:revisit/ui/revisit_app.dart';
import 'package:revisit/ui/revisit_theme.dart';
import 'package:revisit/ui/windows_integration_status.dart';

final _capture = GlobalKey();
final _epoch = DateTime.utc(2026, 11, 14);
final _longTitle = List.filled(200, 'W').join();
final _longUrl = 'https://example.org/${List.filled(280, 'a').join()}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final width in [360.0, 768.0, 1280.0]) {
    _test('long title and URL stay within ${width.toInt()}px', (tester) async {
      await _size(tester, width);
      final store = BookmarkStore(NativeDatabase.memory());
      await store.createBookmark(_record(_longTitle, url: _longUrl));
      await _mount(tester, store);
      expect(_longTitle.length, 200);
      expect(_longUrl.length, 300);
      final title = find.text(_longTitle);
      await tester.ensureVisible(title);
      await tester.pumpAndSettle();
      expect(title.hitTestable(), findsOneWidget);
      final titleWidget = tester.widget<Text>(title);
      expect(titleWidget.maxLines, 2);
      expect(titleWidget.overflow, TextOverflow.ellipsis);
      final urlWidget = tester.widget<Text>(find.text(_longUrl));
      expect(urlWidget.maxLines, 1);
      expect(urlWidget.overflow, TextOverflow.ellipsis);
      for (final label in [
        title,
        find.text(_longUrl),
        find.text('example.org'),
      ]) {
        final rect = tester.getRect(label);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(width));
      }
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Scrollable &&
              (w.axisDirection == AxisDirection.left ||
                  w.axisDirection == AxisDirection.right),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await _snapshot(tester, 'long-${width.toInt()}');
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(find.text('Saved intention'), findsOneWidget);
      // The existing detail screen still contains the complete original URL.
      expect(find.widgetWithText(SelectableText, _longUrl), findsOneWidget);
    });

    _test(
      'Tab reaches each library control with a ring at ${width.toInt()}px',
      (tester) async {
        await _size(tester, width);
        final store = BookmarkStore(NativeDatabase.memory());
        await store.createBookmark(_record('Keyboard bookmark'));
        await _mount(tester, store);
        final visited = <Element>{};
        final frames = find.byType(LibraryControlFrame);
        expect(frames, findsNWidgets(4)); // New, filter, sort, bookmark.
        for (var i = 0; i < 4; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          final frame = _focusedFrame();
          expect(frame, isNotNull);
          expect(visited.add(frame!), isTrue, reason: 'No duplicate Tab stop');
          _expectRing(
            tester,
            find.byElementPredicate((e) => identical(e, frame)),
          );
        }
        expect(visited, hasLength(4));
        // Reading order differs in the two-pane desktop layout. Keep using
        // Tab until the card itself is focused, then verify native activation.
        for (
          var i = 0;
          i < 4 && !(_focusedFrame()!.widget as LibraryControlFrame).card;
          i++
        ) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
        }
        expect((_focusedFrame()!.widget as LibraryControlFrame).card, isTrue);
        _expectRing(
          tester,
          find.byWidgetPredicate((w) => w is LibraryControlFrame && w.card),
        );
        await _snapshot(tester, 'focus-${width.toInt()}');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text('Saved intention'), findsOneWidget);
      },
    );
  }

  _test('empty and filtered no-results states have working actions', (
    tester,
  ) async {
    await _size(tester, 360);
    final store = BookmarkStore(NativeDatabase.memory());
    await _mount(tester, store);
    expect(find.text('No bookmarks saved'), findsOneWidget);
    expect(find.text('New bookmark'), findsOneWidget);
    await _snapshot(tester, 'empty-360');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    _expectRing(tester, find.byType(LibraryControlFrame));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'URL'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await store.createBookmark(
      _record('Only high priority', priority: Priority.high),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('All priorities'));
    await _tap(tester, find.text('Low').last);
    expect(find.text('No bookmarks match this priority'), findsOneWidget);
    await tester.ensureVisible(find.text('Clear filter'));
    await tester.pumpAndSettle();
    await _snapshot(tester, 'no-results-360');
    // Walk the actual Tab order until the clear-filter action receives focus.
    var reached = false;
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final focused = _focusedFrame();
      if (focused != null &&
          find
              .descendant(
                of: find.byElementPredicate((e) => identical(e, focused)),
                matching: find.text('Clear filter'),
              )
              .evaluate()
              .isNotEmpty) {
        _expectRing(
          tester,
          find.byElementPredicate((e) => identical(e, focused)),
        );
        reached = true;
        break;
      }
    }
    expect(reached, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('No bookmarks match this priority'), findsNothing);
    expect(find.text('Only high priority'), findsOneWidget);
    expect(await store.countBookmarks(), 1);
  });

  _test('card hover, press and selection are distinct without layout shifts', (
    tester,
  ) async {
    await _size(tester, 1280);
    final store = BookmarkStore(NativeDatabase.memory());
    await store.createBookmark(_record('Pointer bookmark'));
    await _mount(tester, store);
    final card = find.byWidgetPredicate(
      (w) => w is LibraryControlFrame && w.card,
    );
    final before = tester.getRect(card);
    final design = LibraryDesign.of(tester.element(card));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(card));
    await tester.pumpAndSettle();
    expect(_decoration(tester, card).color, design.hover);
    await mouse.down(tester.getCenter(card));
    await tester.pumpAndSettle();
    expect(_decoration(tester, card).color, design.pressed);
    expect(tester.getRect(card), before);
    await mouse.up();
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.widget<LibraryControlFrame>(card).selected, isTrue);
    expect(_decoration(tester, card).color, design.selected);
    await mouse.removePointer();
  });

  _test('connection details remains keyboard accessible', (tester) async {
    final store = BookmarkStore(NativeDatabase.memory());
    final session = WindowsSession(store, WindowsReminders(), () => _epoch);
    await tester.pumpWidget(
      MaterialApp(
        theme: RevisitStyle.theme(Brightness.light),
        home: Scaffold(body: WindowsIntegrationStatus(session: session)),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    _expectRing(tester, find.byType(LibraryControlFrame));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining(session.notification), findsOneWidget);
    await _tap(tester, find.text('Close'));
    expect(find.byType(AlertDialog), findsNothing);
    await session.close();
    await store.close();
  });

  _test('library text and focus colors meet contrast thresholds', (
    tester,
  ) async {
    late LibraryDesign d;
    await tester.pumpWidget(
      MaterialApp(
        theme: RevisitStyle.theme(Brightness.light),
        home: Builder(
          builder: (context) {
            d = LibraryDesign.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    final ratios = <String, double>{};
    for (final state in {
      'normal': d.surface,
      'hover': d.hover,
      'pressed': d.pressed,
      'selected': d.selected,
    }.entries) {
      ratios['body/${state.key}'] = _contrast(d.text, state.value);
      ratios['secondary/${state.key}'] = _contrast(d.muted, state.value);
    }
    for (final p in Priority.values) {
      ratios['priority/${p.name}'] = _contrast(
        d.priorityColor(p),
        d.priorityBackground(p),
      );
    }
    ratios['accent/header'] = _contrast(d.accent, d.accentBackground);
    ratios['button'] = _contrast(d.theme.colorScheme.onPrimary, d.primary);
    for (final entry in ratios.entries) {
      expect(entry.value, greaterThanOrEqualTo(4.5), reason: entry.key);
    }
    final ring = _contrast(d.primary, d.surface);
    expect(ring, greaterThanOrEqualTo(3));
    // The full-size large heading is also checked against the stricter body ratio.
    expect(_contrast(d.text, d.surface), greaterThanOrEqualTo(4.5));
    debugPrint(
      'Light library contrast: ${ratios.entries.map((e) => '${e.key}=${e.value.toStringAsFixed(2)}:1').join(', ')}; focus=${ring.toStringAsFixed(2)}:1',
    );
  });
}

void _test(String name, WidgetTesterCallback body) =>
    testWidgets(name, (tester) async {
      try {
        await body(tester);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    });
Future<void> _size(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  if (const bool.fromEnvironment('REVISIT_SLICE1_CAPTURE')) {
    await (FontLoader(
      'Manrope',
    )..addFont(rootBundle.load('assets/fonts/Manrope.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  }
}

Bookmark _record(
  String title, {
  String? url,
  Priority priority = Priority.medium,
}) => Bookmark(
  url: url ?? 'https://example.org/bookmark',
  canonicalUrl: url ?? 'https://example.org/bookmark',
  title: title,
  intention: Intention('Read before planning the next project.'),
  source: SourceContext.other,
  trigger: TriggerContext.github,
  priority: priority,
  createdAt: _epoch,
  updatedAt: _epoch,
);
Future<void> _mount(WidgetTester tester, BookmarkStore store) async {
  await tester.pumpWidget(
    RepaintBoundary(
      key: _capture,
      child: RevisitApp(openStore: () => store, openLink: (_) async => true),
    ),
  );
  await tester.pumpAndSettle();
}

Element? _focusedFrame() {
  Element? result;
  FocusManager.instance.primaryFocus?.context?.visitAncestorElements((e) {
    if (e.widget is LibraryControlFrame) {
      result = e;
      return false;
    }
    return true;
  });
  return result;
}

BoxDecoration _decoration(WidgetTester tester, Finder frame) =>
    tester
            .widget<AnimatedContainer>(
              find
                  .descendant(
                    of: frame,
                    matching: find.byType(AnimatedContainer),
                  )
                  .first,
            )
            .decoration!
        as BoxDecoration;
void _expectRing(WidgetTester tester, Finder frame) {
  final border = _decoration(tester, frame).border! as Border;
  expect(border.top.color, LibraryDesign.of(tester.element(frame)).primary);
  expect(border.top.width, 2);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

Future<void> _snapshot(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('REVISIT_SLICE1_CAPTURE')) return;
  await tester.runAsync(
    () async => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    final image =
        await (_capture.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory('build/slice1').create(recursive: true);
    await File('build/slice1/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}
