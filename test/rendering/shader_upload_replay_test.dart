import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';
import 'package:megasprite/src/texture_layout.dart';

const _red = Rect.fromLTWH(0, 0, 8, 8);
const _blue = Rect.fromLTWH(8, 0, 8, 8);
const _cell = 16;
const _width = 75;
const _height = 51;
const _size = Size(75, 51);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('changing the busiest cell preserves every pixel and draw snapshot',
      () async {
    final recorder = PictureRecorder();
    Canvas(recorder)
      ..drawRect(_red, Paint()..color = const Color(0xffff0000))
      ..drawRect(_blue, Paint()..color = const Color(0xff0000ff));
    final picture = recorder.endRecording();
    final atlas = SpriteAtlas(image: await picture.toImage(16, 8));
    picture.dispose();
    addTearDown(atlas.dispose);
    final program =
        await FragmentProgram.fromAsset(SpriteTextureLayout.shaderAsset);
    final shader = program.fragmentShader();
    addTearDown(shader.dispose);

    final sprites = <Sprite>[];
    final draws = <(int, SpriteMetrics)>[];
    var tick = 0;
    final painter = MegaSpriteShaderPainter(
      sprites: sprites,
      atlas: atlas,
      shader: shader,
      cellSize: _cell,
      frameId: () => tick,
      onFrameDrawn: (id, metrics) => draws.add((id, metrics)),
    );
    addTearDown(painter.dispose);

    Picture paint() {
      final draw = PictureRecorder();
      painter.paint(Canvas(draw), _size);
      return draw.endRecording();
    }

    // Each hot cell contains a shuffled set of disjoint one-pixel sprites.
    // Exercise growth, shrinkage, equal peaks in different rows, then a frame
    // with no visible sprites before repopulating to the exact capacity.
    final slots = List.generate(_cell * _cell, (i) => i)..shuffle(Random(42));
    const peaks = [4, 255, 8, 17, 1, 129, 129, 0, 255, 3];
    for (tick = 0; tick < peaks.length; tick++) {
      final peak = peaks[tick];
      final left = 32 + ((tick ~/ 3) % 2) * _cell;
      final top = (tick % 3) * _cell;
      sprites
        ..clear()
        ..add(const Sprite(rect: Rect.fromLTWH(-8, 0, 8, 8), sourceRect: _red));
      if (peak > 0) {
        sprites
          ..add(
            Sprite(
              rect: Rect.fromLTWH(10.0 + tick, 26.0 + tick, 6, 6),
              sourceRect: tick.isEven ? _red : _blue,
            ),
          )
          ..add(
            Sprite(
              rect: const Rect.fromLTWH(73, 48, 4, 4),
              sourceRect: tick.isEven ? _blue : _red,
            ),
          );
        for (final slot in slots.take(peak)) {
          sprites.add(
            Sprite(
              rect: Rect.fromLTWH(
                (left + slot % _cell).toDouble(),
                (top + slot ~/ _cell).toDouble(),
                1,
                1,
              ),
              sourceRect: (slot + tick).isEven ? _red : _blue,
            ),
          );
        }
      }

      paint().dispose();
      await painter.pendingUpload;
      draws.clear();
      final frame = paint();
      try {
        expect(draws.single.$1, tick);
        final metrics = draws.single.$2;
        expect(metrics.coverage!.peakRequestedPerCell, peak);
        expect(metrics.positionTextureWidth, 20);
        final height = 1 + (kIsWeb ? 4 : 3) * peak;
        expect(metrics.positionTextureHeight, height);
        expect(metrics.uploadBytes, 80 * height);
        await _verify(frame, sprites, metrics, tick);
      } finally {
        frame.dispose();
      }
    }
  });
}

// Derive distinct per-sprite cell references by visiting covered pixels.
// This avoids copying the renderer's coordinate rounding or row addressing.
Future<void> _verify(
  Picture frame,
  List<Sprite> sprites,
  SpriteMetrics metrics,
  int tick,
) async {
  final expected = Uint32List(_width * _height);
  final columns = (_width / _cell).ceil();
  final cells = List.filled(columns * (_height / _cell).ceil(), 0);
  for (final sprite in sprites) {
    final touched = <int>{};
    final rect = sprite.rect;
    for (var y = 0; y < _height; y++) {
      if (y < rect.top || y >= rect.bottom) continue;
      for (var x = 0; x < _width; x++) {
        if (x < rect.left || x >= rect.right) continue;
        expected[y * _width + x] =
            sprite.sourceRect == _red ? 0xff0000ff : 0x0000ffff;
        touched.add((y ~/ _cell) * columns + x ~/ _cell);
      }
    }
    for (final cell in touched) {
      cells[cell]++;
    }
  }
  expect(metrics.cellCounts, cells, reason: 'tick $tick');
  final coverage = metrics.coverage!;
  expect(coverage.submittedSprites, sprites.length);
  expect(coverage.offscreenSprites, 1);
  expect(coverage.completeSprites, sprites.length - 1);
  expect(coverage.requestedReferences, cells.reduce((a, b) => a + b));
  expect(coverage.droppedReferences, 0);
  expect(coverage.hasDrops, isFalse);

  final image = await frame.toImage(_width, _height);
  try {
    final rgba = (await image.toByteData())!;
    for (var i = 0; i < expected.length; i++) {
      final actual = rgba.getUint32(i * 4);
      if (actual != expected[i]) {
        fail(
          'Tick $tick at (${i % _width}, ${i ~/ _width}) '
          'expected RGBA ${expected[i].toRadixString(16)}, '
          'got ${actual.toRadixString(16)}',
        );
      }
    }
  } finally {
    image.dispose();
  }
}
