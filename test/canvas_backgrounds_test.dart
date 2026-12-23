import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/components/canvas/_canvas_background_painter.dart';
import 'package:sbn/canvas_background_pattern.dart';

void main() {
  test('paper is reused until a visual property changes', () {
    CanvasBackgroundPainter paper(int thickness, {bool preview = false}) =>
        CanvasBackgroundPainter(
          invert: false,
          backgroundColor: Colors.white,
          lineHeight: 20,
          lineThickness: thickness,
          preview: preview,
        );
    expect(paper(1).shouldRepaint(paper(1)), isFalse);
    expect(paper(2).shouldRepaint(paper(1)), isTrue);
    expect(paper(1, preview: true).shouldRepaint(paper(1)), isTrue);
  });
  group('Test canvas background patterns:', () {
    for (final pattern in CanvasBackgroundPattern.values) {
      if (pattern.template) {
        _testTemplate(pattern, 10);
        _testTemplate(pattern, 40);
        _testTemplate(pattern, 50);
        continue;
      }
      _testPatternWithLineHeight(pattern, 10);
      _testPatternWithLineHeight(pattern, 50);

      _testRtlPattern(pattern);
    }
  });
}

void _testPatternWithLineHeight(
  CanvasBackgroundPattern pattern,
  int lineHeight,
) {
  test("'$pattern' with line height $lineHeight", () {
    const size = Size(1000, 1000);

    final elements = CanvasBackgroundPainter.getPatternElements(
      pattern: pattern,
      size: size,
      lineHeight: lineHeight,
    ).toList();

    if (pattern == .none) {
      expect(
        elements,
        isEmpty,
        reason: 'No elements should be returned for the none pattern',
      );
      return;
    } else {
      expect(
        elements,
        isNotEmpty,
        reason: 'Elements should be returned for patterns other than the none pattern',
      );
    }

    // Check that the elements are within the bounds of the canvas
    for (final element in elements) {
      expect(
        element.start.dx,
        inInclusiveRange(0, size.width),
        reason: 'element.start not within canvas bounds',
      );
      expect(
        element.start.dy,
        inInclusiveRange(0, size.height),
        reason: 'element.start not within canvas bounds',
      );
      expect(
        element.end.dx,
        inInclusiveRange(0, size.width),
        reason: 'element.end not within canvas bounds',
      );
      expect(
        element.end.dy,
        inInclusiveRange(0, size.height),
        reason: 'element.end not within canvas bounds',
      );
    }

    // Check we have 2 lineHeights of space at the top
    for (final element in elements) {
      if (element.secondaryColor) return; // ignore secondary elements
      expect(
        element.start.dy,
        greaterThanOrEqualTo(lineHeight * 2),
        reason:
            'Elements should leave 2 lineHeights of space at the top, but element.start.dy was ${element.start.dy}',
      );
      expect(
        element.end.dy,
        greaterThanOrEqualTo(lineHeight * 2),
        reason:
            'Elements should leave 2 lineHeights of space at the top, but element.end.dy was ${element.end.dy}',
      );
    }

    // Check all elements are lines or all elements are dots
    final allLines = elements.every((element) => element.isLine);
    final allDots = elements.every((element) => !element.isLine);
    expect(
      allLines || allDots,
      true,
      reason: 'All elements should be lines or all elements should be dots',
    );

    if (allLines) {
      // Check spacing
      double lastPosition = -1;
      bool? lastWasHorizontal;
      for (final element in elements) {
        final isHorizontal = element.start.dy == element.end.dy;
        final isVertical = element.start.dx == element.end.dx;
        expect(
          isHorizontal || isVertical,
          true,
          reason: 'Lines should be horizontal or vertical',
        );

        final position = isHorizontal ? element.start.dy : element.start.dx;

        // ignore spacing between a horizontal and a vertical line
        if (lastWasHorizontal != isHorizontal) {
          lastPosition = position;
          lastWasHorizontal = isHorizontal;
          continue;
        }

        if (pattern != .cornell) {
          // Cornell has two lines on the same row, so they shouldn't be spaced apart

          expect(
            position != lastPosition,
            true,
            reason: 'Lines should be spaced apart',
          );
        }

        final spacing = (position - lastPosition).abs();
        double diffFromALine = spacing % lineHeight;
        if (diffFromALine > lineHeight / 2) {
          diffFromALine = lineHeight - diffFromALine;
        }
        printOnFailure(
          'spacing: $spacing, lineHeight: $lineHeight, diffFromALine: $diffFromALine',
        );
        expect(
          diffFromALine,
          lessThan(lineHeight / 1000),
          reason: 'Lines should be spaced in intervals of lineHeight',
        );

        lastPosition = position;
      }
    }
  });
}

void _testRtlPattern(CanvasBackgroundPattern pattern) {
  test("'$pattern'", () {
    const size = Size(1000, 1000);

    final List<PatternElement> elements =
        CanvasBackgroundPainter.getPatternElements(
          pattern: pattern,
          size: size,
          lineHeight: 10,
        ).toList();

    var linesOnLeft = 0;
    var linesOnRight = 0;
    for (final element in elements) {
      if (!element.isLine) continue;

      // ignore horizontal lines
      if (element.start.dy == element.end.dy) continue;

      if (element.start.dx < size.width / 2) {
        linesOnLeft++;
      } else if (element.start.dx > size.width / 2) {
        linesOnRight++;
      }
    }

    final rtl = pattern.name.contains('rtl');
    final isCorrectlyRtl = rtl
        ? linesOnRight >= linesOnLeft * 0.9
        : linesOnLeft >= linesOnRight * 0.9;
    printOnFailure('linesOnLeft: $linesOnLeft, linesOnRight: $linesOnRight');
    expect(
      isCorrectlyRtl,
      true,
      reason: 'Lines should be on the left in ltr and on the right in rtl',
    );
  });
}

/// Templates are free-form (labels, boxes, diagonals of dots), so they only
/// have to stay on the page, leave room at the top and draw something.
void _testTemplate(CanvasBackgroundPattern pattern, int lineHeight) {
  test("template '$pattern' with line height $lineHeight", () {
    const size = Size(1000, 1400);
    final elements = CanvasBackgroundPainter.getPatternElements(
      pattern: pattern,
      size: size,
      lineHeight: lineHeight,
    ).toList();
    expect(elements, isNotEmpty);
    for (final element in elements) {
      for (final point in [element.start, element.end]) {
        expect(point.dx, inInclusiveRange(0, size.width), reason: '$element');
        expect(point.dy, inInclusiveRange(0, size.height), reason: '$element');
      }
      if (element.label != null) {
        expect(element.label, isNotEmpty);
      }
    }
  });
}
