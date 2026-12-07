import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/reader_harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'long press followed by Navigator.pop stops selection polling',
    (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      final controller = EpubController();
      var loaded = false;
      var selected = false;
      var relocations = 0;
      EpubLoadException? loadError;

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: Center(child: Text('Home'))),
        ),
      );
      await tester.pump();

      unawaited(
        navigatorKey.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Reader')),
              body: EpubViewer(
                epubSource: EpubSource.fromAsset('assets/sample.epub'),
                epubController: controller,
                displaySettings: EpubDisplaySettings(
                  allowScriptedContent: true,
                ),
                onEpubLoaded: () => loaded = true,
                onRelocated: (_) => relocations++,
                onTextSelected: (_) => selected = true,
                onLoadError: (error) => loadError = error,
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
      }

      await waitUntil(
        tester,
        () {
          if (loadError != null) {
            throw StateError('EPUB load error: $loadError');
          }
          return loaded;
        },
        what: 'epub loaded',
        timeout: const Duration(seconds: 45),
      );

      // Navigate to a text-heavy chapter before long-pressing.
      final beforeReloc = relocations;
      controller.display(cfi: 'epubcfi(/6/20!/4/2[introduction]/2[c1_h]/1:0)');
      await waitUntil(
        tester,
        () => relocations > beforeReloc,
        what: 'chapter relocation',
        timeout: const Duration(seconds: 20),
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await tester.pump();

      // Long-press in the middle of the viewer to trigger onLongPressHitTestResult.
      final center = tester.getCenter(find.byType(EpubViewer));
      final gesture = await tester.startGesture(center);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      // Allow the 300ms initial delay and first 150ms polling ticks to start.
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await tester.pump();
      expect(selected, isTrue, reason: 'long press should trigger selection');

      // Pop the reader route within the 10-second polling window.
      navigatorKey.currentState!.pop();
      for (var i = 0; i < 6; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
      }

      // Wait long enough for several 150ms polling ticks to fire if timers
      // were not cancelled on dispose.
      await Future<void>.delayed(const Duration(seconds: 2));
      await tester.pump();

      await closeReader(tester);
    },
  );
}
