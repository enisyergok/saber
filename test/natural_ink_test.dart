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
