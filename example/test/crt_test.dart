import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/rendering.dart' show CustomPainter;
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/crt.dart';

// Deliberately different from the CRT's 320 × 200 virtual raster.
const _width = 192;
const _height = 144;
const _size = Size(192, 144);

class _Quadrants extends CustomPainter {
  bool swap = false;

  @override
  void paint(Canvas canvas, Size size) {
    const red = Color(0xffff0000);
    const green = Color(0xff00ff00);
    final colors = [
      if (swap) green else red,
      if (swap) red else green,
      const Color(0xff0000ff),
      const Color(0xffffffff),
    ];
    final w = size.width / 2;
    final h = size.height / 2;
    final paint = Paint();
    for (var i = 0; i < colors.length; i++) {
      canvas.drawRect(
        Rect.fromLTWH(i % 2 * w, i ~/ 2 * h, w, h),
        paint..color = colors[i],
      );
    }
  }

  @override
  bool shouldRepaint(_Quadrants oldDelegate) => true;
}

Future<Uint8List> _render(CustomPainter painter) async {
  final recorder = PictureRecorder();
  painter.paint(Canvas(recorder), _size);
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(_width, _height);
    try {
      return Uint8List.sublistView((await image.toByteData())!);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

// Average across the phosphor mask and scanlines rather than pinning
// expectations to a single subpixel or a particular renderer's rounding.
void _checkCorners(Uint8List pixels, {bool swapped = false}) {
  for (var i = 0; i < 4; i++) {
    final cx = (1 + 2 * (i % 2)) * _width ~/ 4;
    final cy = (1 + 2 * (i ~/ 2)) * _height ~/ 4;
    final rgb = [0, 0, 0];
    for (var y = cy - 6; y < cy + 6; y++) {
      for (var x = cx - 6; x < cx + 6; x++) {
        final p = (y * _width + x) * 4;
        for (var c = 0; c < 3; c++) {
          rgb[c] += pixels[p + c];
        }
      }
    }
    final primary = swapped && i < 2 ? 1 - i : i;
    for (var c = 0; c < 3; c++) {
      expect(
        rgb[c] / 144,
        c == primary || i == 3 ? greaterThan(90) : lessThan(60),
        reason: 'quadrant $i channel $c',
      );
    }
  }
}

int _changed(Uint8List a, Uint8List b) {
  var count = 0;
  for (var p = 0; p < a.length; p += 4) {
    if (a[p] != b[p] ||
        a[p + 1] != b[p + 1] ||
        a[p + 2] != b[p + 2] ||
        a[p + 3] != b[p + 3]) {
      count++;
    }
  }
  return count;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('disabling during shader loading keeps the original painter active',
      () async {
    final filter = CrtFilter();
    addTearDown(filter.dispose);
    final loading = filter.enable(CrtMode.full);
    filter.disable();
    await loading;
    expect(filter.enabled, isFalse);
  });

  test('CRT modes preserve orientation and disabling restores exact pixels',
      () async {
    final filter = CrtFilter();
    addTearDown(filter.dispose);
    final child = _Quadrants();
    final original = await _render(child);
    expect(filter.enabled, isFalse);
    expect(_changed(original, await _render(filter.wrap(child))), 0);

    final results = <Uint8List>[];
    for (final mode in CrtMode.values) {
      await filter.enable(mode);
      expect(filter.enabled, isTrue);
      final pixels = await _render(filter.wrap(child));
      _checkCorners(pixels);
      expect(_changed(original, pixels), greaterThan(1000));
      for (final other in results) {
        expect(_changed(other, pixels), greaterThan(100), reason: mode.name);
      }
      results.add(pixels);
    }

    filter.disable();
    expect(filter.enabled, isFalse);
    expect(_changed(original, await _render(filter.wrap(child))), 0);
  });

  test('a reused CRT painter samples the current frame', () async {
    final filter = CrtFilter();
    addTearDown(filter.dispose);
    await filter.enable(CrtMode.flat);
    final child = _Quadrants();
    final wrapped = filter.wrap(child);
    _checkCorners(await _render(wrapped));
    child.swap = true;
    _checkCorners(await _render(wrapped), swapped: true);
  });

  test('hit coordinates follow the curved raster only in curved modes',
      () async {
    final filter = CrtFilter();
    addTearDown(filter.dispose);
    const point = Offset(24, 36);
    final center = _size.center(Offset.zero);
    expect(filter.mapPoint(point, _size), point);
    for (final mode in CrtMode.values) {
      await filter.enable(mode);
      expect(filter.mapPoint(center, _size), center);
      final source = filter.mapPoint(point, _size);
      if (mode == CrtMode.flat) {
        expect(source, point);
      } else {
        // Shader coordinates (-.75, -.5), warp factors (1/32, 1/24).
        expect(source.dx, closeTo(23.4375, 1e-6));
        expect(source.dy, closeTo(35.15625, 1e-6));
      }
    }
    filter.disable();
    expect(filter.mapPoint(point, _size), point);
  });
}
