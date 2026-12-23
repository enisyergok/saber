import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:saber/data/tools/pen_feel.dart';
import 'package:saber/data/tools/pressure_calibration.dart';
import 'package:saber/data/tools/shape_snap.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlavorConfig.setup();
  final page = EditorPage();
  setUp(() {
    PressureCalibration.reset();
    stows.naturalInk.value = true;
    stows.shapeHoldToSnap.value = false;
    stows.rulerMode.value = false;
    stows.angleGuide.value = false;
    stows.measureMode.value = false;
    stows.dimensionMode.value = false;
  });
  tearDown(() {
    Pen.currentStroke = null;
    ShapeSnap.reset();
  });

  Pen start({double scale = 1, bool ball = false}) {
    final pen = ball ? Pen.ballpointPen() : Pen.fountainPen();
    pen.onDragStart(
      const Offset(10, 10),
      page,
      0,
      0.4,
      stylusPixelsPerUnit: scale,
    );
    return pen;
  }

  test('motion thresholds match Android in physical screen pixels', () {
    expect(PenFeel.steadyResponse(0.31), 0);
    expect(PenFeel.steadyResponse(1.36), closeTo(0.65, 0.0001));
    expect(PenFeel.steadyResponse(2.4), 1);
    for (final scale in [0.5, 1.0, 3.0]) {
      final pen = start(scale: scale);
      pen.onDragUpdate(Offset(10 + 0.3 / scale, 10), 0.4);
      expect(Pen.currentStroke!.length, 1);
      pen.onDragUpdate(Offset(10 + 1.36 / scale, 10), 0.4);
      expect(
        Pen.currentStroke!.pointOffsets.last.dx,
        closeTo(10 + 0.884 / scale, 0.0001),
      );
      pen.onDragUpdate(const Offset(20, 10), 0.5);
      pen.onDragUpdate(const Offset(20, 20), 0.6);
      expect(pen.onDragEnd()!.pointOffsets.last, const Offset(20, 20));
    }
  });

  test('lateral noise is reduced without leading a straight line or softening a turn', () {
    for (final scale in [0.5, 1.0, 3.0]) {
      final pen = start(scale: scale);
      pen.onDragUpdate(Offset(10 + 4 / scale, 10), 0.4);
      pen.onDragUpdate(Offset(10 + 8 / scale, 10 + 0.2 / scale), 0.4);
      final p = Pen.currentStroke!.pointOffsets.last;
      expect((p.dx - 10) * scale, closeTo(8, 0.00001));
      expect((p.dy - 10) * scale, closeTo(0.10222, 0.0001));
      final turn = p + Offset(0, 5 / scale);
      pen.onDragUpdate(turn, 0.4);
      expect(pen.onDragEnd()!.pointOffsets.last, turn);
    }
  });

  test(
    'small pressure changes settle gently but larger changes are immediate',
    () {
      stows.huaweiPenMode.value = true;
      try {
        expect(
          PenFeel.smoothPressure(0.41, 0.4, natural: true),
          closeTo(0.404495, 0.00001),
        );
        expect(
          PenFeel.smoothPressure(0.9, 0.4, natural: true),
          closeTo(0.9, 0.00001),
        );
      } finally {
        stows.huaweiPenMode.value = false;
      }
    },
  );

  for (final ball in [false, true]) {
    test('same live, lifted and reopened curve for ballpoint=$ball', () {
      final pen = start(ball: ball);
      final stroke = Pen.currentStroke!;
      final live = stroke.highQualityPath;
      final initial = live.getBounds();
      for (final point in const [
        Offset(20, 10),
        Offset(20, 20),
        Offset(10, 20),
        Offset(8, 12),
      ]) {
        pen.onDragUpdate(point, 0.55);
      }
      expect(stroke.highQualityPath, same(live));
      expect(live.getBounds(), isNot(initial));
      expect(live.contains(const Offset(15, 10)), isTrue);
      expect(live.contains(const Offset(20, 15)), isTrue);
      final before = stroke.inkLine();
      final done = pen.onDragEnd()!;
      expect(done.naturalInk, isTrue);
      expect(done.highQualityPath, same(live));
      expect(done.lowQualityPath, same(live));
      expect(done.inkLine(), before);
      expect(done.copy().inkLine(), before);
      expect(done.toSvgPath(), startsWith('M'));
      final saved = Stroke.fromJson(
        done.toJson(),
        fileVersion: 19,
        pageIndex: 0,
        page: page,
      );
      expect(saved.naturalInk, isTrue);
      expect(saved.length, before.length);
      final line = saved.inkLine();
      for (var i = 0; i < line.length; i++) {
        expect(line[i].at, before[i].at);
        expect(line[i].radius, closeTo(before[i].radius, 0.001));
      }
      expect(saved.highQualityPath.contains(const Offset(15, 10)), isTrue);
    });
  }

  test('steady short steps catch up without leading or changing on lift', () {
    for (final scale in [0.5, 1.0, 3.0]) {
      final pen = start(scale: scale);
      for (var i = 1; i <= 50; i++) {
        final target = i * 1.36;
        pen.onDragUpdate(Offset(10 + target / scale, 10), 0.4);
        final at = (Pen.currentStroke!.pointOffsets.last.dx - 10) * scale;
        expect(at, lessThanOrEqualTo(target + 0.00001));
        if (i > 2) expect(at, closeTo(target, 0.00001));
      }
      final last = Pen.currentStroke!.pointOffsets.last;
      pen.onDragUpdate(last + Offset(0, 1.36 / scale), 0.4);
      final turn = Pen.currentStroke!.pointOffsets.last;
      expect(turn.dx, closeTo(last.dx, 0.00001));
      expect((turn.dy - last.dy) * scale, closeTo(0.884, 0.00001));
      expect(pen.onDragEnd()!.pointOffsets.last, turn);
    }
  });

  test('no extra advance at rest, in reverse or through corners', () {
    expect(PenFeel.glide(0.1, 0, 1, 0, 0.65), 0);
    expect(PenFeel.glide(1, 0, -1, 0, 0.65), 0);
    expect(PenFeel.glide(1, 0, 0, 1, 0.65), 0);
    expect(PenFeel.glide(1.36, 0, 1.36, 0, 0.65), closeTo(0.35, 0.00001));
  });

  test('dots and short accents survive without moving on lift', () {
    final pen = start();
    expect(
      pen.onDragEnd()!.highQualityPath.contains(const Offset(10, 10)),
      isTrue,
    );
    final accent = start();
    accent.onDragUpdate(const Offset(12, 11), 0.6);
    final before = Pen.currentStroke!.pointOffsets;
    expect(accent.onDragEnd()!.pointOffsets, before);
    expect(before, hasLength(2));
  });

  test('no conflicting shape treatment for normal writing', () {
    final pen = start();
    pen.onDragUpdate(const Offset(200, 12), 0.7);
    final stroke = pen.onDragEnd()!;
    expect(stroke.vertexHandles, isNull);
    stroke.convertToLine();
    expect(stroke.naturalInk, isFalse);
    expect(stroke.vertexHandles, isNotNull);
  });

  test(
    'legacy notes, fingers, brushes and technical drawing keep their mode',
    () {
      final pen = Pen.fountainPen();
      pen.onDragStart(Offset.zero, page, 0, null);
      final previous = pen.onDragEnd()!;
      expect(previous.toJson().containsKey('ni'), isFalse);
      expect(
        Stroke.fromJson(
          previous.toJson(),
          fileVersion: 19,
          pageIndex: 0,
          page: page,
        ).naturalInk,
        isFalse,
      );
      expect(Pen.brushPen().naturalWriting, isFalse);
      stows.angleGuide.value = true;
      expect(pen.naturalWriting, isFalse);
      stows.angleGuide.value = false;
      stows.naturalInk.value = false;
      expect(start().onDragEnd()!.naturalInk, isFalse);
    },
  );
}
