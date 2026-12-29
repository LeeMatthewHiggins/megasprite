import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

const _white = Color(0xffffffff);
const _red = Color(0xffff0000);
const _green = Color(0xff00ff00);
const _blue = Color(0xff0000ff);
const _tile = Rect.fromLTWH(0, 0, 8, 8);

Future<int Function(int x, int y)> _pixels(PictureRecorder recorder) async {
  final picture = recorder.endRecording();
  addTearDown(picture.dispose);
  final image = await picture.toImage(64, 32);
  addTearDown(image.dispose);
  final data = (await image.toByteData())!;
  return (int x, int y) => data.getUint32((y * image.width + x) * 4);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ordinary images can use a cached filter for each of the five normals',
      () async {
    final lights = [
      SpriteLight(azimuth: 0, elevation: 0, color: _red),
      SpriteLight(azimuth: math.pi / 2, elevation: 0, color: _green),
      SpriteLight(azimuth: math.pi, elevation: 0, color: _blue),
      SpriteLight(
        azimuth: -math.pi / 2,
        elevation: 0,
        color: const Color(0xffffff00),
      ),
      SpriteLight(
        azimuth: 0,
        elevation: math.pi / 2,
        color: const Color(0xffff00ff),
      ),
    ];
    final lighting = SpriteLighting(ambient: 0, lights: lights);
    lights.clear();
    final atlas = await SpriteAtlas.fromSlices(
      tileSize: 8,
      layers: 1,
      draw: (c, _) => c.drawColor(_white, BlendMode.srcOver),
    );
    addTearDown(atlas.dispose);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    for (final (i, face) in SpriteFace.values.indexed) {
      final filter = lighting.filter(face);
      expect(lighting.filter(face), same(filter));
      canvas.drawImage(
        atlas.image,
        Offset(i * 8, 0),
        Paint()..colorFilter = filter,
      );
    }

    final pixel = await _pixels(recorder);
    int colour(SpriteFace face) => pixel(4 + face.index * 8, 4);
    expect(colour(SpriteFace.right), 0xff0000ff);
    expect(colour(SpriteFace.front), 0x00ff00ff);
    expect(colour(SpriteFace.left), 0x0000ffff);
    expect(colour(SpriteFace.back), 0xffff00ff);
    expect(colour(SpriteFace.top), 0xff00ffff);
  });

  test('ambient and overlapping coloured lights preserve translucent alpha',
      () async {
    final lighting = SpriteLighting(
      ambient: .25,
      lights: [
        SpriteLight(
          azimuth: 0,
          elevation: math.pi / 6,
          color: _red,
          intensity: 1.5,
        ),
        SpriteLight(
          azimuth: 0,
          elevation: math.pi / 2,
          color: const Color(0x8000ff00),
        ),
        SpriteLight(azimuth: 0, elevation: -math.pi / 2, color: _blue),
      ],
    );
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    void tile(Canvas c) =>
        c.drawRect(_tile, Paint()..color = const Color(0x80ffffff));
    tile(canvas);
    canvas.translate(8, 0);
    lighting.paint(canvas, tile, bounds: _tile);
    canvas.translate(8, 0);
    lighting.paint(canvas, tile, face: SpriteFace.left);
    final pixel = await _pixels(recorder);
    // Raw RGBA readback is premultiplied by the 128/255 source opacity.
    expect(pixel(4, 4), 0x80808080);
    expect(pixel(12, 4), 0x80602080);
    expect(pixel(20, 4), 0x20202080);
    expect(pixel(28, 4), 0);
  });

  test('the original stack, omitted lighting and neutral lighting agree',
      () async {
    final atlas = await SpriteAtlas.fromSlices(
      tileSize: 8,
      layers: 1,
      draw: (c, _) => c.drawColor(const Color(0xffaa5533), BlendMode.srcOver),
    );
    addTearDown(atlas.dispose);
    final stack = SpriteStackPainter(atlas: atlas, tileSize: 8);
    addTearDown(stack.dispose);
    final view = SpriteProjection(pitch: 1);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..translate(4, 4);
    stack.paint(canvas, layers: 1, yaw: 0, pitch: 1, lift: 0);
    canvas.translate(8, 0);
    view.paintStack(canvas, stack, layers: 1);
    canvas.translate(8, 0);
    view.paintStack(canvas, stack, layers: 1, lighting: SpriteLighting());
    canvas.translate(8, 0);
    view.paintStack(
      canvas,
      stack,
      layers: 1,
      lighting: SpriteLighting(
        ambient: 0,
        lights: [SpriteLight(azimuth: 0, elevation: math.pi / 2, color: _red)],
      ),
    );

    final pixel = await _pixels(recorder);
    for (final x in [4, 12, 20]) {
      expect(pixel(x, 4), 0xaa5533ff);
    }
    expect(pixel(28, 4), 0xaa0000ff);
  });

  test('box lighting follows model normals through a half turn', () async {
    final lighting = SpriteLighting(
      ambient: 0,
      lights: [
        SpriteLight(azimuth: math.pi / 2, elevation: 0, color: _green),
        SpriteLight(azimuth: 0, elevation: math.pi / 2, color: _blue),
      ],
    );
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..translate(8, 16);
    for (final yaw in [0.0, math.pi]) {
      SpriteProjection(pitch: .5, lift: 1, yaw: yaw).paintBox(
        canvas,
        footprint: const Size.square(12),
        height: 8,
        lighting: lighting,
        draw: (c, _, size) =>
            c.drawRect(Offset.zero & size, Paint()..color = _white),
      );
      canvas.translate(16, 0);
    }
    final pixel = await _pixels(recorder);
    expect(pixel(8, 8), 0x0000ffff);
    expect(pixel(24, 8), 0x0000ffff);
    expect(pixel(8, 15), 0x00ff00ff);
    expect(pixel(24, 15), 0x000000ff);
  });

  test('failed drawing restores canvas state and closes the light layer', () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final before = canvas.getTransform();
    final saves = canvas.getSaveCount();
    expect(
      () => SpriteLighting().paint(canvas, (c) {
        c.translate(100, 100);
        throw StateError('failed');
      }),
      throwsStateError,
    );
    expect(canvas.getTransform(), orderedEquals(before));
    expect(canvas.getSaveCount(), saves);
    recorder.endRecording().dispose();
  });

  test('angles must be finite and light strengths finite and nonnegative', () {
    for (final bad in [double.nan, double.infinity, double.negativeInfinity]) {
      expect(
        () => SpriteLight(azimuth: bad, elevation: 0),
        throwsArgumentError,
      );
      expect(
        () => SpriteLight(azimuth: 0, elevation: bad),
        throwsArgumentError,
      );
    }
    for (final bad in [-1.0, double.nan, double.infinity]) {
      expect(() => SpriteLighting(ambient: bad), throwsArgumentError);
      expect(
        () => SpriteLight(azimuth: 0, elevation: 0, intensity: bad),
        throwsArgumentError,
      );
    }
  });
}
