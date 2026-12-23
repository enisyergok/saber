import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/tools/pressure_calibration.dart';

void main() {
  setUp(PressureCalibration.reset);

  void learn(double lo, double hi, {int strokes = 5}) {
    for (var i = 0; i < strokes; i++) {
      PressureCalibration.addStroke(lo, hi, 20);
    }
  }

  test('nothing changes before enough strokes were seen', () {
    learn(0.8, 1.0, strokes: 2);
    expect(PressureCalibration.map(0.8), 0.8);
    expect(PressureCalibration.isFlat, isFalse);
  });

  test('a narrow range is stretched over 0..1', () {
    learn(0.6, 0.9);
    expect(PressureCalibration.map(0.6), 0);
    expect(PressureCalibration.map(0.9), closeTo(1, 1e-9));
    expect(PressureCalibration.map(0.75), closeTo(0.5, 1e-9));
    expect(PressureCalibration.map(1.0), 1);
    expect(PressureCalibration.map(0.1), 0);
  });

  test('a full range pen is left alone', () {
    learn(0.0, 1.0);
    expect(PressureCalibration.map(0.3), 0.3);
    // The tablet this was tuned on: light strokes reach 0.45.
    PressureCalibration.reset();
    learn(0.02, 0.45);
    expect(PressureCalibration.map(0.3), 0.3);
    expect(PressureCalibration.isFlat, isFalse);
  });

  test('pressure that never changes is flat', () {
    learn(0.97, 1.0);
    expect(PressureCalibration.isFlat, isTrue);
    expect(PressureCalibration.map(0.98), 0.98);
  });

  test('cached bounds follow the history window and reset', () {
    learn(0.1, 0.4, strokes: PressureCalibration.historyLength);
    expect(PressureCalibration.stretches, isTrue);
    for (var i = 0; i < 1000; i++) {
      expect(PressureCalibration.map(0.25), closeTo(0.5, 1e-9));
    }
    learn(0.65, 0.85, strokes: PressureCalibration.historyLength);
    expect(PressureCalibration.map(0.75), closeTo(0.5, 1e-9));
    PressureCalibration.reset();
    expect(PressureCalibration.stretches, isFalse);
    expect(PressureCalibration.map(0.75), 0.75);
  });

  test('short strokes are ignored', () {
    for (var i = 0; i < 10; i++) {
      PressureCalibration.addStroke(0.9, 1.0, 3);
    }
    expect(PressureCalibration.isFlat, isFalse);
  });
}
