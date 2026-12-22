import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:saber/components/home/library_trash.dart';
import 'package:saber/components/home/noteva_library.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/pages/home/dashboard.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlavorConfig.setup();
  setupMockPathProvider();
  setUpAll(() async {
    await FileManager.init(shouldWatchRootDirectory: false);
  });
  const docs = [
    LibraryDocument(
      id: '/one',
      title: 'Günlük',
      subtitle: '18 Aralık',
      favorite: true,
    ),
    LibraryDocument(id: '/two', title: 'Toplantılar', subtitle: '17 Aralık'),
    LibraryDocument(
      id: '/folder',
      title: 'Projeler',
      subtitle: '4 öğe',
      folder: true,
    ),
    LibraryDocument(id: '/four', title: 'Fikirler', subtitle: '14 Aralık'),
    LibraryDocument(id: '/five', title: 'Eskizler', subtitle: '12 Aralık'),
  ];
  testWidgets(
    'Notebook menu confirms deletion and supports cancellation in both views',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const capture = bool.fromEnvironment('NOTEVAPREVIEW');
      if (capture) {
        await tester.runAsync(() async {
          final icons = FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
          await icons.load();
          for (final family in ['Roboto', 'Ahem']) {
            final loader = FontLoader(family);
            for (final name in ['segoeui', 'segoeuib']) {
              loader.addFont(
                File('C:/Windows/Fonts/$name.ttf')
                    .readAsBytes()
                    .then((bytes) => ByteData.sublistView(bytes)),
              );
            }
            await loader.load();
          }
        });
      }
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: capture ? 'Roboto' : null),
            home: Scaffold(
              body: DashboardPage(
                load: () async => const DashboardData(documents: docs),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (capture) {
        await tester.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 1.5);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('build/noteva-library.png')
              .writeAsBytesSync(data!.buffer.asUint8List());
          image.dispose();
        });
      }
      expect(find.byTooltip('Çöp kutusu'), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byTooltip('Belge işlemleri').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Defteri sil'));
        await tester.pumpAndSettle();
        expect(find.text('Çöp kutusuna taşı'), findsOneWidget);
        await tester.tap(find.text('Vazgeç'));
        await tester.pumpAndSettle();
        expect(find.text('Günlük'), findsOneWidget);
        await tester.tap(find.byTooltip('Görünümü değiştir'));
        await tester.pumpAndSettle();
      }
      await tester.longPress(find.text('Günlük'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Toplantılar'));
      await tester.pumpAndSettle();
      expect(find.text('2 seçildi'), findsOneWidget);
      await tester.tap(find.text('Sil'));
      await tester.pumpAndSettle();
      expect(find.text('2 defter silinsin mi?'), findsOneWidget);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(find.text('2 seçildi'), findsOneWidget);
    },
  );

  testWidgets('Move a nested notebook to trash and undo using the snackbar', (
    tester,
  ) async {
    const id = '/noteva-test/plan.v2';
    const path = '$id.sbn2';
    await tester.runAsync(() async {
      await FileManager.writeFile(path, utf8.encode('notes'), awaitWrite: true);
    });
    var count = 0;
    Future<void> reload() async {
      count++;
    }

    // Disk I/O runs in real time while Flutter schedules UI updates on its test clock.
    Future<void> waitForReload(int expected) async {
      for (var i = 0; i < 100 && count < expected; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(count, expected);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => trashNotebooks(context, const [
                LibraryDocument(id: id, title: 'plan.v2'),
              ], reload),
              child: const Text('Sil'),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Sil'));
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Çöp kutusuna taşı'));
    await tester.pumpAndSettle();
    await waitForReload(1);
    expect(FileManager.doesFileExist(path), isFalse);
    expect(FileManager.doesFileExist('/.Trash$path'), isTrue);
    await tester.tap(find.text('Geri al'));
    await waitForReload(2);
    expect(FileManager.doesFileExist(path), isTrue);
    expect(FileManager.doesFileExist('/.Trash$path'), isFalse);
  });
}
