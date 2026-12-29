import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

const _footprint = Size(16, 8);

void _near(Offset point, Offset expected) {
  expect((point - expected).distance, lessThan(1e-8));
}

Future<int Function(int, int)> _pixels(PictureRecorder recorder) async {
  final picture = recorder.endRecording();
  addTearDown(picture.dispose);
  final image = await picture.toImage(64, 64);
  addTearDown(image.dispose);
  final bytes = (await image.toByteData())!;
  return (int x, int y) => bytes.getUint32(4 * (y * 64 + x));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ground and elevated attachment positions round trip at every angle',
      () {
    for (final pitch in [.02, .38, 1.0]) {
      for (var i = -16; i <= 16; i++) {
        final view = SpriteProjection(yaw: i * math.pi / 8, pitch: pitch);
        final projected = view.project(-3, 5, 12);
        _near(view.unproject(projected, z: 12), const Offset(-3, 5));
        _near(view.project(-3, 5) - projected, Offset(0, 12 * view.lift));
        expect(view.lift, closeTo(math.sqrt(1 - pitch * pitch), 1e-10));
      }
    }
  });

  test('each upright wall meets the correct roof edge without reflection', () {
    for (final (face, yaw, start, end) in [
      (SpriteFace.front, 0.0, const Offset(-8, 4), const Offset(8, 4)),
      (SpriteFace.right, math.pi / 2, const Offset(8, 4), const Offset(8, -4)),
      (SpriteFace.back, -math.pi, const Offset(8, -4), const Offset(-8, -4)),
      (
        SpriteFace.left,
        -math.pi / 2,
        const Offset(-8, -4),
        const Offset(-8, 4)
      ),
    ]) {
      final view = SpriteProjection(yaw: yaw, pitch: .6, lift: 1.4);
      final panel = view.face(face, footprint: _footprint, height: 7, base: 2);
      final size = face.size(_footprint, 7);
      expect(panel.visible, isTrue);
      _near(panel.origin, view.project(start.dx, start.dy, 9));
      _near(
        panel.project(size.topRight(Offset.zero)),
        view.project(end.dx, end.dy, 9),
      );
      _near(
        panel.project(size.bottomLeft(Offset.zero)),
        view.project(start.dx, start.dy, 2),
      );
      expect(panel.across.dx, closeTo(1, 1e-8));
      final roof =
          view.face(SpriteFace.top, footprint: _footprint, height: 7, base: 2);
      _near(roof.project(start + _footprint.center(Offset.zero)), panel.origin);
    }
  });

  test('only visible faces draw and the roof draws last even without an atlas',
      () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    for (final (yaw, pitch, expected) in [
      (0.0, .5, [SpriteFace.front, SpriteFace.top]),
      (.7, .5, [SpriteFace.front, SpriteFace.right, SpriteFace.top]),
      (-.7, .4, [SpriteFace.front, SpriteFace.left, SpriteFace.top]),
      (2.4, .4, [SpriteFace.right, SpriteFace.back, SpriteFace.top]),
      (1.7, 1.0, [SpriteFace.top]),
      (math.pi, .8, [SpriteFace.back, SpriteFace.top]),
    ]) {
      final faces = <SpriteFace>[];
      SpriteProjection(yaw: yaw, pitch: pitch).paintBox(
        canvas,
        footprint: _footprint,
        height: 10,
        draw: (c, side, size) {
          faces.add(side);
          expect(size, side.size(_footprint, 10));
        },
      );
      expect(faces, expected);
    }
    recorder.endRecording().dispose();
  });

  test('an ordinary atlas painter can supply a clipped face on a plain box',
      () async {
    final atlas = await SpriteAtlas.fromSlices(
      tileSize: 4,
      layers: 1,
      draw: (c, _) => c.drawColor(const Color(0xff00ff00), BlendMode.src),
    );
    addTearDown(atlas.dispose);
    final painter = MegaSpriteAtlasPainter(
      atlas: atlas,
      sprites: const [
        Sprite(
          sourceRect: Rect.fromLTWH(0, 0, 4, 4),
          rect: Rect.fromLTWH(-6, -6, 32, 32),
        ),
      ],
    );
    addTearDown(painter.dispose);
    final view = SpriteProjection(pitch: .5, lift: 1);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..translate(24, 24);
    final before = canvas.getTransform();
    for (final clip in [true, false]) {
      view.paintBox(
        canvas,
        footprint: _footprint,
        height: 12,
        clip: clip,
        draw: (c, face, size) {
          if (face == SpriteFace.front) painter.paint(c, size);
        },
      );
      if (clip) expect(canvas.getTransform(), orderedEquals(before));
      canvas.translate(0, 24);
    }
    final pixel = await _pixels(recorder);
    expect(pixel(15, 20), 0);
    expect(pixel(16, 14), 0x00ff00ff);
    expect(pixel(31, 25), 0x00ff00ff);
    expect(pixel(32, 20), 0);
    expect(pixel(15, 44), 0x00ff00ff);
  });

  test('custom sloping panels project, pick and restore canvas on failure', () {
    final view = SpriteProjection(pitch: .7, yaw: .45);
    final panel = SpriteSurface(
      origin: view.project(3, 8, 6),
      across: view.project(1, 0),
      down: view.project(0, .5, -1),
    );
    const local = Offset(4, 2);
    _near(panel.project(local), view.project(7, 9, 4));
    _near(panel.unproject(panel.project(local))!, local);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..translate(12, 4);
    final before = canvas.getTransform();
    expect(
      () => panel.paint(canvas, (c) {
        c.translate(25, 30);
        throw StateError('failed artwork');
      }),
      throwsStateError,
    );
    expect(canvas.getTransform(), orderedEquals(before));
    panel.paint(canvas, (_) => fail('below threshold'), minArea: 10);
    final hidden = SpriteSurface(
      origin: panel.origin,
      across: panel.down,
      down: panel.across,
    );
    expect(hidden.unproject(Offset.zero), isNull);
    hidden.paint(canvas, (_) => fail('hidden callback'));
    recorder.endRecording().dispose();
  });

  test('projected stack agrees with a traditional painter at any selection',
      () async {
    final atlas = await SpriteAtlas.fromSlices(
      tileSize: 16,
      layers: 3,
      draw: (canvas, layer) {
        canvas.drawRect(
          const Rect.fromLTWH(-6, -6, 12, 12),
          Paint()
            ..color = const [
              Color(0xff0055ff),
              Color(0xff22ff11),
              Color(0xffff5544),
            ][layer],
        );
      },
    );
    addTearDown(atlas.dispose);
    final stack = SpriteStackPainter(atlas: atlas, tileSize: 16);
    addTearDown(stack.dispose);
    final view = SpriteProjection(yaw: .6, pitch: .4, lift: 1.5);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..translate(16, 24);
    view.paintStack(
      canvas,
      stack,
      layers: 2,
      firstLayer: 1,
      base: 4,
      spacing: 6,
    );
    canvas.translate(32, -6);
    stack.paint(canvas, layers: 2, firstLayer: 1, yaw: .6, pitch: .4, lift: 9);
    final pixel = await _pixels(recorder);
    expect(pixel(16, 9), 0xff5544ff);
    expect(pixel(16, 18), 0x22ff11ff);
    expect(pixel(16, 24), 0);
    for (var y = 0; y < 32; y++) {
      for (var x = 0; x < 32; x++) {
        expect(pixel(x, y), pixel(x + 32, y));
      }
    }
  });

  test('rejects invalid views, dimensions and surface vectors', () {
    for (final pitch in [0.0, -1.0, double.nan, 1.1]) {
      expect(() => SpriteProjection(pitch: pitch), throwsArgumentError);
    }
    expect(
      () => SpriteProjection(pitch: 1, yaw: double.infinity),
      throwsArgumentError,
    );
    expect(() => SpriteProjection(pitch: .5, lift: -1), throwsArgumentError);
    final view = SpriteProjection(pitch: 1);
    for (final (size, h, z) in [
      (Size.zero, 1.0, 0.0),
      (_footprint, double.nan, 0.0),
      (_footprint, 1.0, double.infinity),
    ]) {
      expect(
        () => view.face(SpriteFace.left, footprint: size, height: h, base: z),
        throwsArgumentError,
      );
    }
    expect(
      () => SpriteSurface(
        origin: Offset.infinite,
        across: Offset.zero,
        down: Offset.zero,
      ),
      throwsArgumentError,
    );
  });
}
