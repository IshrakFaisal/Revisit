import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revisit/data/bookmark_store.dart';
import 'package:revisit/domain/bookmark.dart';
import 'package:revisit/ui/revisit_app.dart';

// Render production widgets with a disposable SQLite fixture, never user data.
// Optional PNGs provide repeatable visual QA: --dart-define=REVISIT_DESIGN_CAPTURE=true.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final view in [
    ('desktop', const Size(1280, 800), 1.0, Brightness.light),
    ('mobile', const Size(360, 800), 1.0, Brightness.light),
    ('large-text', const Size(640, 480), 2.0, Brightness.light),
    ('dark', const Size(1280, 800), 1.0, Brightness.dark),
  ]) {
    testWidgets('styled library remains usable at ${view.$1}', (tester) async {
      tester.view.physicalSize = view.$2;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = view.$3;
      tester.platformDispatcher.platformBrightnessTestValue = view.$4;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final font = FontLoader('Manrope')
        ..addFont(rootBundle.load('assets/fonts/Manrope.ttf'));
      await font.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
      final store = BookmarkStore(NativeDatabase.memory());
      const titles = [
        'Designing a calmer digital life',
        'A better way to build authentication',
        'Small ideas, meaningful progress',
      ];
      for (var i = 0; i < titles.length; i++) {
        await store.createBookmark(
          Bookmark(
            url: 'https://example.org/reading/$i',
            canonicalUrl: 'https://example.org/reading/$i',
            title: titles[i],
            intention: Intention(
              [
                'Read before planning my next project.',
                'Keep this for the next development session.',
                'A reminder to make room for curiosity.',
              ][i],
            ),
            source: SourceContext.x,
            trigger: [
              TriggerContext.x,
              TriggerContext.github,
              TriggerContext.facebook,
            ][i],
            priority: [Priority.high, Priority.medium, Priority.low][i],
            createdAt: DateTime.utc(2026, 11, 7).subtract(Duration(minutes: i)),
            updatedAt: DateTime.utc(2026, 11, 7),
          ),
        );
      }
      final boundary = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: RevisitApp(
            openStore: () => store,
            openLink: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Your library'), findsOneWidget);
      expect(find.text('3 saved bookmarks'), findsOneWidget);
      if (const bool.fromEnvironment('REVISIT_DESIGN_CAPTURE')) {
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory('build/design').create(recursive: true);
          await File('build/design/${view.$1}.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.ensureVisible(find.text('New bookmark'));
      await tester.pumpAndSettle();
      expect(find.text('New bookmark').hitTestable(), findsOneWidget);
      await tester.tap(find.text('New bookmark'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, 'URL'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
