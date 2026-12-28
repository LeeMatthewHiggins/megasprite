import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';
import 'package:megasprite/src/texture_layout.dart';

// Quadrant colors in reading order. Both origin coordinates vary in the atlas.
const _rgb = {'R': 0xff0000, 'G': 0x00ff00, 'B': 0x0000ff, 'Y': 0xffff00};
const _a = (src: Rect.fromLTWH(1, 1, 4, 4), colors: 'RGBY');
const _b = (src: Rect.fromLTWH(7, 3, 4, 4), colors: 'BRYG');
const _wide = (src: Rect.fromLTWH(13, 2, 8, 6), colors: 'YBGR');
const _left = Rect.fromLTWH(1, 1, 4, 4);
const _right = Rect.fromLTWH(14, 8, 4, 4);
const _large = Rect.fromLTWH(14, 8, 8, 6);

// The second slot shares the first cell and also straddles the next one.
// Change destination size, source size and rotation independently.
const _frames = [
  (left: _a, right: _b, dst: _right, rotate: false),
  (left: _b, right: _a, dst: _large, rotate: false),
  (left: _b, right: _wide, dst: _large, rotate: false),
  (left: _b, right: _a, dst: _right, rotate: true),
  (left: _wide, right: _wide, dst: _right, rotate: false),
];

Future<SpriteAtlas> _atlas() async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  for (final tile in [_a, _b, _wide]) {
    final w = tile.src.width / 2;
    final h = tile.src.height / 2;
    for (var i = 0; i < 4; i++) {
      final x = tile.src.left + (i % 2) * w;
      final y = tile.src.top + (i ~/ 2) * h;
      canvas.drawRect(
        Rect.fromLTWH(x, y, w, h),
        Paint()..color = Color(0xff000000 | _rgb[tile.colors[i]]!),
      );
    }
  }
  final picture = recorder.endRecording();
  try {
    return SpriteAtlas(image: await picture.toImage(24, 10));
  } finally {
    picture.dispose();
  }
}

int _pixel(Rect rect, String colors, int x, int y) {
  final row = y < rect.center.dy ? 0 : 2;
  final column = x < rect.center.dx ? 0 : 1;
  return (_rgb[colors[row + column]]! << 8) | 0xff;
}

Future<void> _verify(Picture picture, int tick, {bool previous = false}) async {
  final frame = _frames[tick];
  // Undo the clockwise packing of tile A. Its logical rows are GY and RB.
  final rightColors = frame.rotate ? 'GYRB' : frame.right.colors;
  final image = await picture.toImage(24, 16);
  try {
    final rgba = (await image.toByteData())!;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final center = Offset(x + 0.5, y + 0.5);
        var expected = 0;
        if (_left.contains(center)) {
          expected = _pixel(_left, frame.left.colors, x, y);
        } else if (frame.dst.contains(center)) {
          expected = _pixel(frame.dst, rightColors, x, y);
        }
        final actual = rgba.getUint32(4 * (y * image.width + x));
        if (actual != expected) {
          fail(
            '${previous ? "Previous" : "Current"} frame $tick at ($x, $y) '
            'expected RGBA ${expected.toRadixString(16)}, '
            'got ${actual.toRadixString(16)}',
          );
        }
      }
    }
  } finally {
    image.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('batch draws retain the source layout of the uploaded frame', () async {
    final atlas = await _atlas();
    addTearDown(atlas.dispose);
    final program =
        await FragmentProgram.fromAsset(SpriteTextureLayout.shaderAsset);
    final shader = program.fragmentShader();
    addTearDown(shader.dispose);
    final batch = SpriteBatch(2);
    final draws = <int>[];
    var tick = 0;
    final painter = MegaSpriteShaderPainter.batch(
      batch: batch,
      atlas: atlas,
      shader: shader,
      cellSize: 16,
      frameId: () => tick,
      onFrameDrawn: (id, metrics) {
        draws.add(id);
        expect(metrics.cellCounts, [2, 1]);
        expect(metrics.coverage!.completeSprites, 2);
      },
    );
    addTearDown(painter.dispose);

    Picture record(int? expectedId) {
      draws.clear();
      final recorder = PictureRecorder();
      painter.paint(Canvas(recorder), const Size(24, 16));
      final picture = recorder.endRecording();
      addTearDown(picture.dispose);
      expect(draws, [if (expectedId != null) expectedId]);
      return picture;
    }

    for (tick = 0; tick < _frames.length; tick++) {
      final frame = _frames[tick];
      batch
        ..setSprite(
          0,
          x: _left.left,
          y: _left.top,
          width: _left.width,
          height: _left.height,
          sourceRect: frame.left.src,
        )
        ..setSprite(
          1,
          x: frame.dst.left,
          y: frame.dst.top,
          width: frame.dst.width,
          height: frame.dst.height,
          sourceRect: frame.right.src,
          rotated: frame.rotate,
        );

      // The new layout is already encoded, but this paint still uses the
      // previous texture. Skwasm recordings share mutable shader uniforms.
      final previous = record(tick == 0 ? null : tick - 1);
      await painter.pendingUpload;
      if (kIsWeb && tick > 0) {
        await _verify(previous, tick - 1, previous: true);
      }
      final current = record(tick);
      if (!kIsWeb && tick > 0) {
        await _verify(previous, tick - 1, previous: true);
      }
      await _verify(current, tick);
    }
  });
}
