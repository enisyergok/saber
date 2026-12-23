import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:saber/components/canvas/_stroke.dart';

typedef _Mark = ({ui.Path path, ui.Color color, int length});

class _Tile {
  _Tile(this.rect);
  final ui.Rect rect;
  final marks = <_Mark>[];
  int cursor = 0;
  bool changed = false;
  ui.Image? image;

  void add(_Mark mark) {
    if (cursor == marks.length) {
      marks.add(mark);
      changed = true;
    } else if (marks[cursor] != mark) {
      marks[cursor] = mark;
      changed = true;
    }
    cursor++;
  }

  void finish() {
    if (cursor < marks.length) {
      marks.length = cursor;
      changed = true;
    }
    cursor = 0;
  }

  void release() {
    image?.dispose();
    image = null;
  }
}

/// A transparent layer of finished pen marks. Page data always stays vector.
/// Each tile keeps ordered path identities, so edits, undo and colour changes
/// rebuild only the tiles whose contents differ. No readback from the GPU.
class InkTiles {
  static const side = 512;
  static const _padding = 2;
  static const minimum = 96;
  static const _maxPixels = 6 * 1024 * 1024;
  static const _globalPixels = 12 * 1024 * 1024;
  static int _reserved = 0;
  int _pixels = 0;
  double _scale = 0;
  ui.Size _size = ui.Size.zero;
  final _tiles = <int, _Tile>{};
  final _ordered = <_Mark>[];

  static void Function(int rebuilt, int reused)? onPaint;
  final _blit = ui.Paint()
    ..isAntiAlias = false
    ..filterQuality = ui.FilterQuality.low;

  int rebuilt = 0;
  int reused = 0;
  int pathsDrawn = 0;

  @visibleForTesting
  int get allocatedPixels => _pixels;

  void clear() {
    for (final tile in _tiles.values) {
      tile.release();
    }
    _tiles.clear();
    _ordered.clear();
    _reserved -= _pixels;
    _pixels = 0;
    _scale = 0;
  }

  /// Returns false before painting if the requested resolution exceeds the
  /// memory budget. The caller then draws the original paths at full detail.
  bool draw(
    ui.Canvas canvas,
    ui.Size size,
    double pixelsPerUnit,
    List<Stroke> strokes,
    int start,
    int end,
    ui.Path Function(Stroke) pathFor,
    ui.Color Function(ui.Color) colorFor,
  ) {
    rebuilt = reused = pathsDrawn = 0;
    if (!pixelsPerUnit.isFinite ||
        pixelsPerUnit <= 0 ||
        !size.isFinite ||
        size.isEmpty ||
        end - start < minimum) {
      clear();
      return false;
    }
    final scale = (pixelsPerUnit * 4).ceil() / 4;
    final width = (size.width * scale).ceil();
    final height = (size.height * scale).ceil();
    final cols = (width + side - 1) ~/ side;
    final rows = (height + side - 1) ~/ side;
    final pixels =
        (width + 2 * _padding * cols) * (height + 2 * _padding * rows);
    if (_scale != scale || _size != size) {
      clear();
      if (pixels > _maxPixels || pixels + _reserved > _globalPixels)
        return false;
      _pixels = pixels;
      _reserved += pixels;
      _scale = scale;
      _size = size;
    }
    final page = ui.Offset.zero & size;
    // Check identities without crossing the native Path.getBounds boundary
    // for existing marks on each new letter. Re-bin on edits, not appends.
    var append = _ordered.length <= end - start;
    for (var i = 0; append && i < _ordered.length; i++) {
      final stroke = strokes[start + i];
      final old = _ordered[i];
      append =
          old.length == stroke.length &&
          identical(old.path, pathFor(stroke)) &&
          old.color == colorFor(stroke.color);
    }
    if (append) {
      for (final tile in _tiles.values) {
        tile.cursor = tile.marks.length;
      }
    } else {
      _ordered.clear();
    }
    for (var i = start + _ordered.length; i < end; i++) {
      final stroke = strokes[i];
      final path = pathFor(stroke);
      final mark = (
        path: path,
        color: colorFor(stroke.color),
        length: stroke.length,
      );
      _ordered.add(mark);
      final bounds = path.getBounds().inflate(_padding / scale).intersect(page);
      if (bounds.isEmpty || !bounds.isFinite) continue;
      final left = (bounds.left * scale / side).floor();
      final top = (bounds.top * scale / side).floor();
      final right = math.min(cols, (bounds.right * scale / side).ceil());
      final bottom = math.min(rows, (bounds.bottom * scale / side).ceil());
      for (var y = top; y < bottom; y++) {
        for (var x = left; x < right; x++) {
          final index = y * cols + x;
          final tile = _tiles[index] ??= _Tile(
            ui.Rect.fromLTRB(
              (x * side).toDouble(),
              (y * side).toDouble(),
              math.min(width, (x + 1) * side).toDouble(),
              math.min(height, (y + 1) * side).toDouble(),
            ),
          );
          tile.add(mark);
        }
      }
    }

    // Resolve the entire layer before compositing it. A failed allocation
    // must not leave semi-transparent ink drawn twice on the fallback path.
    try {
      for (final tile in _tiles.values) {
        tile.finish();
        if (tile.marks.isEmpty) {
          tile.release();
          continue;
        }
        if (!tile.changed && tile.image != null) {
          reused++;
          continue;
        }
        final recorder = ui.PictureRecorder();
        final target = ui.Canvas(recorder)
          ..translate(_padding - tile.rect.left, _padding - tile.rect.top)
          ..scale(scale);
        final paint = ui.Paint();
        for (final mark in tile.marks) {
          target.drawPath(mark.path, paint..color = mark.color);
        }
        final picture = recorder.endRecording();
        try {
          tile.release();
          tile.image = picture.toImageSync(
            tile.rect.width.toInt() + 2 * _padding,
            tile.rect.height.toInt() + 2 * _padding,
          );
        } finally {
          picture.dispose();
        }
        tile.changed = false;
        pathsDrawn += tile.marks.length;
        rebuilt++;
      }
    } on Exception {
      clear();
      return false;
    }
    canvas.save();
    canvas.clipRect(page, doAntiAlias: false);
    canvas.scale(1 / scale);
    for (final tile in _tiles.values) {
      final image = tile.image;
      if (image == null) continue;
      final source = ui.Rect.fromLTWH(
        _padding.toDouble(),
        _padding.toDouble(),
        tile.rect.width,
        tile.rect.height,
      );
      canvas.drawImageRect(image, source, tile.rect, _blit);
    }
    canvas.restore();
    onPaint?.call(rebuilt, reused);
    return true;
  }
}
