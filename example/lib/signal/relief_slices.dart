part of 'terrain.dart';

// Every cut runs from the west to the east shore. Transparent padding above
// and below centres each one in a square tile for SpriteStackPainter.
const _side = IslandRelief.width;
const _top = (_side - IslandRelief.height) ~/ 2;
const _columns = 4;
const _sheetWidth = _columns * _side;

extension _Headlands on _IslandArt {
  // Where these headlands meet the sea, the sand narrows to a wet ledge.
  // The rest of the coast stays accessible from a gently stepped beach.
  double _cape(int x, int y) {
    final u = (x - _rim) * _pixel;
    final v = (y - _rim) * _pixel;
    var nearest = 110.0 * 110;
    for (final p in island.capes) {
      final dx = p.dx - u;
      final dy = p.dy - v;
      nearest = math.min(nearest, dx * dx + dy * dy);
    }
    return ((110 - math.sqrt(nearest)) / 70).clamp(0, 1);
  }

  (Uint8List, IslandRelief) _cutLayers() {
    // The fixed sun casts towards the south-east. A ray back to the sun
    // only reads earlier rows or columns to the left, so we can shade each
    // column as soon as we know its height. Untouched water stays at zero.
    assert(
      IslandSun.direction.dx >= 0 && IslandSun.direction.dy >= 0,
      'Terrain traversal must follow the shadow direction',
    );
    final heights = Uint8List(_side * IslandRelief.height);
    final sheet = Uint8List(_sheetWidth * _sheetWidth * 4);
    final offsets = List.generate(
      IslandRelief.layers,
      (z) => (z ~/ _columns * _sheetWidth + z % _columns) * _side,
    );
    for (var y = 0; y < IslandRelief.height; y++) {
      for (var x = 0; x < _side; x++) {
        final i = (y + _rim) * _width + x + _rim;
        if (_shore[i] < -20) continue;
        final index = y * _side + x;
        final height = _columnHeight(i, x, y);
        heights[index] = height;
        final shaded = _inShadow(heights, index, i);
        if (shaded) _shade(_rgba, i);
        if (_shore[i] < -2) continue;
        final first = (y + _top) * _sheetWidth + x;
        final face = (_noise(x, y, 4, 8) * 5).round();
        final top = _surface(i);
        for (var z = 0; z < height; z++) {
          final colour = _stratum(i, height, z, face, top);
          final pixel = first + offsets[z];
          _write(sheet, pixel, colour);
          if (shaded) _shade(sheet, pixel);
        }
        _write(sheet, first + offsets[height], top);
        // Only water remains in the backing image, even under the beach.
        _dot(i, 0x209e9f);
      }
    }
    return (sheet, IslandRelief(heights));
  }

  int _columnHeight(int i, int x, int y) {
    if (_shore[i] <= 0) return 0;
    final dx = x * _pixel - island.landing.dx;
    final dy = y * _pixel - island.landing.dy;
    final ramp = (math.sqrt(dx * dx + dy * dy) - 72) / 9;
    final surface =
        _grass[i] <= 0 ? 1 + math.min(2, _shore[i] / 7) : _cliffHeight(i, x, y);
    return math.min(surface, ramp).round().clamp(0, IslandRelief.layers - 1);
  }

  double _cliffHeight(int i, int x, int y) {
    final cape = _cape(x + _rim, y + _rim);
    final bank = 7 + 8 * cape + 6 * _noise(x, y, 54, 36);
    return math.min(13 + cape * 2, bank + _grass[i] / 2);
  }

  // March towards the sun in map space once at bake time. A cliff can cast
  // its shadow across the beach and into the shallows when it meets the sea.
  bool _inShadow(Uint8List heights, int index, int i) {
    if (_grass[i] > 0) return false;
    final base = heights[index];
    for (var step = 1; step < IslandRelief.layers; step++) {
      final dx = (step * IslandSun.direction.dx).round();
      final dy = (step * IslandSun.direction.dy).round();
      if (index < dy * _side || index % _side < dx) break;
      if (heights[index - dy * _side - dx] > base + step) return true;
    }
    return false;
  }

  void _shade(Uint8List pixels, int i) {
    final k = i * 4;
    pixels[k] = pixels[k] * 7 ~/ 10;
    pixels[k + 1] = pixels[k + 1] * 3 ~/ 4;
    pixels[k + 2] = pixels[k + 2] * 9 ~/ 10;
  }

  int _surface(int i) {
    final k = i * 4;
    return (_rgba[k] << 16) | (_rgba[k + 1] << 8) | _rgba[k + 2];
  }

  int _stratum(int i, int height, int z, int face, int top) {
    if (_grass[i] <= 0) {
      if (z == 0) return 0xbc8143;
      return _shore[i] < 8 ? 0xdca95d : 0xedbf71;
    }
    if (z == height - 1) return _grass[i] > 5 ? top : 0x527c36;
    if (z == height - 2) return 0x694536;
    if (z < 2) return _shore[i] < 6 ? 0x395858 : 0x764636;
    return _sandstone(height - z, face);
  }

  int _sandstone(int depth, int face) {
    const stone = [0x724134, 0x8c4c39, 0xab6040, 0xc67b4a, 0xdb9352, 0xf1b66d];
    final band = (depth + face.abs()) % 7;
    final light = band == 0
        ? -1
        : band == 1
            ? 1
            : 0;
    return stone[(3 + face + light - depth ~/ 10).clamp(0, stone.length - 1)];
  }
}
