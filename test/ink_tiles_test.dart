import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/components/canvas/ink_tiles.dart';
import 'package:saber/data/benchmark/synthetic_notes.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/tools/stroke_properties.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlavorConfig.setup();
  StrokeOptionsExtension.setDefaults();
  late InkTiles tiles;
  late EditorPage page;
  late List<Stroke> strokes;
  const size = Size(1024, 1024);

  setUp(() {
    tiles = InkTiles();
    page = EditorPage();
    strokes = [];
  });
  tearDown(() {
    tiles.clear();
    page.dispose();
  });

  Stroke line(double x, double y, {double length = 12}) {
    final s = SyntheticNotes.emptyStroke(page: page)..naturalInk = true;
    s.options.simulatePressure = false;
    s.addPoint(Offset(x, y), 0.5);
    s.addPoint(Offset(x + length, y), 0.5);
    s.options.isComplete = true;
    return s;
  }

  bool render({double scale = 1, Canvas? to}) {
    final rec = ui.PictureRecorder();
    final c = to ?? Canvas(rec);
    final ok = tiles.draw(
      c,
      size,
      scale,
      strokes,
      0,
      strokes.length,
      (s) => s.highQualityPath,
      (c) => c,
    );
    if (to == null) rec.endRecording().dispose();
    return ok;
  }

  test(
    '2000 strokes: append updates one quadrant, no changes reuse all four',
    () {
      for (var i = 0; i < 2000; i++) {
        strokes.add(
          line(
            20.0 + (i % 2) * 512 + i % 400,
            20.0 + (i ~/ 2 % 2) * 512 + i % 450,
          ),
        );
      }
      expect(render(), isTrue);
      expect(tiles.rebuilt, 4);
      expect(tiles.pathsDrawn, 2000);
      strokes.add(line(100, 120));
      expect(render(), isTrue);
      expect(tiles.rebuilt, 1);
      expect(tiles.reused, 3);
      expect(tiles.pathsDrawn, 501);
      expect(render(), isTrue);
      expect(tiles.pathsDrawn, 0);
      expect(tiles.reused, 4);
    },
  );

  test(
    'move, undo, recolour and seam-crossing strokes invalidate both sides',
    () {
      strokes.addAll([
        for (var i = 0; i < 100; i++) line(i.isEven ? 5 : 600, 10.0 + i),
      ]);
      render();
      final s = line(500, 200, length: 40);
      strokes.add(s);
      render();
      expect(tiles.rebuilt, 2);
      s.color = Colors.red;
      render();
      expect(tiles.rebuilt, 2);
      s.shift(const Offset(0, 512));
      render();
      expect(tiles.rebuilt, 4);
      strokes.removeLast();
      render();
      expect(tiles.reused, 2);
      expect(tiles.rebuilt, 0);
      expect(render(scale: 1.5), isTrue);
      expect(tiles.rebuilt, greaterThan(0));
      expect(render(scale: 5), isFalse);
      expect(tiles.allocatedPixels, 0);
    },
  );

  test(
    'rasterized ink crosses a tile boundary without holes, and undo clears it',
    () async {
      strokes.addAll([for (var i = 0; i < 96; i++) line(100, 10.0 + i)]);
      strokes.add(line(496, 180, length: 32));
      Future<int> alpha(int x) async {
        final rec = ui.PictureRecorder();
        expect(render(to: Canvas(rec)), isTrue);
        final pic = rec.endRecording();
        final image = await pic.toImage(550, 190);
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        final result = bytes!.getUint8((180 * 550 + x) * 4 + 3);
        image.dispose();
        pic.dispose();
        return result;
      }

      expect(await alpha(511), 255);
      expect(await alpha(512), 255);
      strokes.removeLast();
      expect(await alpha(511), 0);
      expect(await alpha(512), 0);
    },
  );

  test('ordered insertion preserves identical pen order', () {
    final a = line(1, 1), b = line(2, 2);
    page.insertStroke(a);
    page.insertStroke(b);
    expect(page.strokes, [a, b]);
    Stroke highlight(int color) => Stroke.fromJson(
      a.toJson()
        ..['ty'] = 'Highlighter'
        ..['c'] = color,
      fileVersion: 19,
      pageIndex: 0,
      page: page,
    );
    final blue = highlight(0xff0000ff),
        red = highlight(0xffff0000),
        duplicate = highlight(0xff0000ff);
    page.insertStroke(red);
    page.insertStroke(blue);
    page.insertStroke(duplicate);
    expect(page.strokes, [blue, duplicate, red, a, b]);
  });
}
