import 'dart:math' as math;

import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/data/tools/stylus_profile.dart';
import 'package:saber/data/tools/pressure_curve.dart';

/// The writing pens whose line follows the settings of the pen panel.
enum PenKind { fountain, ballpoint, brush, calligraphy, creative }

/// How the pen panel's settings (pressure sensitivity, tip sharpness, the
/// pressure curve) and the stylus' pressure become the shape of a line.
abstract class PenFeel {
  /// The pressure curve in use. Set from the settings when a line is begun
  /// and by the pen panel while it is being edited.
  static PressureCurve curve = PressureCurve.standard;

  /// Spreads a raw stylus pressure (0..1) over the whole width range.
  static double pressure(double raw) => curve.map(raw);

  /// Removes the tiny pressure jumps produced by some EMR pens without
  /// making a deliberate pressure change feel delayed. Notewise's ink
  /// resources use a similarly quiet pressure-to-width transition: the
  /// stroke should widen continuously, not in visible steps.
  static double smoothPressure(
    double current,
    double? previous, {
    bool creative = false,
    bool natural = false,
  }) {
    if (previous == null) return current.clamp(0.0, 1.0);
    // Filter pressure noise, but don't carry the previous line width through
    // a deliberate change. Keep the creative brush's softer response.
    final delta = current - previous;
    final weight = ((delta.abs() - 0.04) / 0.21).clamp(0.0, 1.0);
    final base = StylusProfile.pressureResponse;
    final response = creative ? 0.58 : base + (1 - base) * weight;
    final quiet = natural
        ? 0.45 + 0.55 * math.min(1.0, delta.abs() / 0.02)
        : 1.0;
    return (previous + delta * response * quiet).clamp(0.0, 1.0);
  }

  /// Stabilise small movements in screen space without buffering the next
  /// sample. Keep this in sync with Android NaturalInk.response.
  static double steadyResponse(double step) {
    if (!step.isFinite || step < 0.32) return 0;
    if (step >= 2.4) return 1;
    return 0.30 + 0.70 * (step - 0.32) / 2.08;
  }

  /// Release forward drag on confirmed motion. The projected gain cannot
  /// go beyond the measured point. Matches Android NaturalInk.glide.
  static double glide(
    double x,
    double y,
    double dx,
    double dy,
    double response,
  ) {
    if (response <= 0 || response >= 1) return 0;
    final norm2 = x * x + y * y;
    final dot = x * dx + y * dy;
    if (norm2 < 0.16 || dot <= 0) return 0;
    final cross = (x * dy - y * dx).abs();
    final aligned = (1 - cross / (0.35 * dot)).clamp(0.0, 1.0);
    final moving = ((math.min(norm2, dx * dx + dy * dy) - 0.16) / 0.84).clamp(
      0.0,
      1.0,
    );
    return (1 - response) * aligned * moving * dot / norm2;
  }

  /// Remove only small sideways motion on nearly straight stretches. Inputs
  /// are in physical pixels. Do not delay forward motion or round a corner.
  static double lateralCorrection(double x, double y, double dx, double dy) {
    final norm2 = x * x + y * y;
    final dot = x * dx + y * dy;
    if (norm2 < 1 || dot <= 0 || dx * dx + dy * dy < 1) return 0;
    final cross = x * dy - y * dx;
    if (cross.abs() > 0.35 * dot) return 0;
    final fade = (1 - cross * cross / (0.36 * norm2)).clamp(0.0, 1.0);
    return 0.55 * fade * cross / norm2;
  }

  /// The angle the calligraphy pen's flat nib is held at: 45 degrees, so
  /// lines going up to the right are thin and those going down to the
  /// right are thick.
  static const nibAngle = -math.pi / 4;

  /// How thick (0..1) the calligraphy pen draws when moving in
  /// [direction] (radians, as [Offset.direction] gives it).
  static double nibPressure(double direction) =>
      math.sin(direction - nibAngle).abs();

  /// How strongly the width follows pressure, for a [sensitivity] of 0..1
  /// as set in the pen panel. 0 always gives a line of even width.
  static double thinning(PenKind kind, double sensitivity) {
    final s = sensitivity.clamp(0.0, 1.0);
    return switch (kind) {
      // Half way already gives a lively line; the end of the scale goes
      // from a hairline to the full width.
      PenKind.fountain => 1 - (1 - s) * (1 - s),
      // A ballpoint only swells a little.
      PenKind.ballpoint => 0.45 * s,
      // A brush is never even, unless turned off.
      PenKind.brush => s == 0 ? 0 : 0.6 + 0.4 * s,
      // Here it is the contrast between thin and thick strokes.
      PenKind.calligraphy => s == 0 ? 0 : 0.5 + 0.5 * s,
      PenKind.creative => s == 0 ? 0 : 0.72 + 0.28 * s,
    };
  }

  /// The lengths of the pointed start and end of a line, for a tip
  /// [sharpness] of 0..1. Zero means a blunt end.
  static (double start, double end) tapers(
    PenKind kind,
    double sharpness,
    double size,
  ) {
    final s = sharpness.clamp(0.0, 1.0);
    return switch (kind) {
      PenKind.fountain => (size * 3 * s, size * 7 * s),
      PenKind.ballpoint => (0, 0),
      PenKind.brush => (size * 3 * s, size * 6 * s),
      PenKind.calligraphy => (0, 0),
      PenKind.creative => (size * 2 * s, size * 5 * s),
    };
  }

  /// Whether the pen panel offers tip sharpness for [kind].
  static bool hasSharpness(PenKind kind) =>
      kind == PenKind.fountain || kind == PenKind.brush;

  /// The longest a taper may be on a finished line of [length], so that
  /// short lines (dots, small letters) do not turn into hairlines.
  static double maxTaper(double length) => length * 0.3;

  /// The options a line is really drawn with: [options] as edited in the
  /// pen panel, where thinning holds the pressure sensitivity.
  static StrokeOptions apply(
    PenKind kind,
    StrokeOptions options, {
    required double sharpness,
  }) {
    final (start, end) = tapers(kind, sharpness, options.size);
    return options.copyWith(
      thinning: thinning(kind, options.thinning),
      start: StrokeEndOptions.start(
        taperEnabled: start > 0,
        customTaper: start > 0 ? start : null,
      ),
      end: StrokeEndOptions.end(
        taperEnabled: end > 0,
        customTaper: end > 0 ? end : null,
      ),
    );
  }
}
