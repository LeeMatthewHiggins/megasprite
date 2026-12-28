part of 'terrain.dart';

// Cast all stationary models onto one plane at sea level. For a point at
// height h, the corresponding sample on that plane is p + h * direction.
// Both caster and receiver use this transform, including across cliff edges.
Future<void> _bakeShadows(
  _Bake map,
  FieldModels models,
  List<Prop> fixtures,
) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)..scale(1 / _pixel);
  for (final prop in fixtures) {
    final altitude = map.relief.elevation(prop.pos);
    models.prop(
      canvas,
      prop.kind,
      prop.pos + IslandSun.direction * altitude,
      yaw: prop.yaw,
      scale: prop.scale,
      pass: StackPass.shadow,
    );
  }
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(_side, IslandRelief.height);
    try {
      final data = await image.toByteData();
      if (data == null) throw StateError('Could not read the island shadows');
      _receiveShadows(map, data.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

void _receiveShadows(_Bake map, Uint8List mask) {
  final sun = IslandSun.direction;
  // Shade the risers as well as the tops. A different face of a step
  // becomes visible as the island turns.
  for (var z = 0; z < IslandRelief.layers; z++) {
    final dx = (z * sun.dx).round();
    final dy = (z * sun.dy).round();
    final col = z % _columns * _side;
    final row = z ~/ _columns * _side + _top;
    for (var y = 0; y < IslandRelief.height - dy; y++) {
      final source = (y + dy) * _side + dx;
      final dest = (row + y) * _sheetWidth + col;
      for (var x = 0; x < _side - dx; x++) {
        final alpha = mask[4 * (source + x) + 3];
        if (alpha == 0) continue;
        final pixel = 4 * (dest + x);
        final weight = alpha * 105 ~/ 255;
        if (map.strata[pixel + 3] > 0) {
          _darken(map.strata, pixel, weight);
        } else if (z == 0) {
          _darken(map.rgba, 4 * ((y + _rim) * _width + x + _rim), weight);
        }
      }
    }
  }
}

void _darken(Uint8List pixels, int offset, int weight) {
  const tint = [0x23, 0x25, 0x3b];
  for (var c = 0; c < 3; c++) {
    final value = pixels[offset + c];
    pixels[offset + c] = value + (tint[c] - value) * weight ~/ 255;
  }
}
