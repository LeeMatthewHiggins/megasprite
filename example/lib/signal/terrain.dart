import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/widgets.dart' show Matrix4;
import 'package:megasprite/megasprite.dart';
import 'package:megasprite_example/signal/island.dart';
import 'package:megasprite_example/signal/models.dart';
import 'package:megasprite_example/signal/relief.dart';
import 'package:megasprite_example/signal/sun.dart';
import 'package:megasprite_example/stacks/distance_field.dart';
import 'package:megasprite_example/stacks/sheets.dart' show uploadStackSheet;

part 'relief_slices.dart';
part 'terrain_shadows.dart';

const _pixel = IslandRelief.step;
// The extra strip keeps the distance field running past the playable map.
// Even the cape nearest a map edge has room to fade into open water.
const _rim = 56;
const _inset = Offset(_rim * 1.0, _rim * 1.0);
const _width = Island.width ~/ _pixel + 2 * _rim;
const _height = Island.height ~/ _pixel + 2 * _rim;
const _tile = 384;
const _area = _width * _height;

typedef _Bake = ({
  Uint8List rgba,
  Uint8List ocean,
  List<Float32List> ripples,
  Uint8List strata,
  IslandRelief relief,
  List<Prop> details,
});

/// Ground and shallow reefs, shared across all camera views of the island.
final class Terrain {
  Terrain._(
    this.island,
    this._ground,
    this._water,
    this._land,
    this.fixtures,
    _Bake map,
  )   : _ripples = map.ripples,
        relief = map.relief,
        details = map.details {
    _ocean.shader = ImageShader(
      _water,
      TileMode.repeated,
      TileMode.repeated,
      Matrix4.identity().storage,
      filterQuality: FilterQuality.none,
    );
  }

  final Image _ground;
  final Image _water;
  final SpriteStackPainter _land;

  /// The map used to place both terrain and stationary models.
  final Island island;

  /// Physical surface of the same slices that the camera draws.
  final IslandRelief relief;

  /// Decorative stacks with no collision footprint.
  final List<Prop> details;

  /// All stationary casters, in the order used by the scenery sheet.
  final List<Prop> fixtures;
  final _ocean = Paint();
  final List<Float32List> _ripples;
  final _ink = Paint()
    ..isAntiAlias = false
    ..strokeWidth = 1;

  /// Bake the map at two world units per pixel. Only the surf moves after load.
  static Future<Terrain> load(FieldModels models, Island island) async {
    final map = await compute(_bake, island);
    final fixtures = [
      ...island.props,
      ...map.details,
      for (final dx in [-51, 51])
        for (final dy in [-42, 42])
          Prop(Model.beacon, island.landing.dx + dx, island.landing.dy + dy),
    ];
    await _bakeShadows(map, models, fixtures);
    final ground = await uploadStackSheet(map.rgba, width: _width);
    Image? water;
    SpriteAtlas? atlas;
    SpriteStackPainter? land;
    try {
      water = await uploadStackSheet(map.ocean, width: _tile);
      atlas = SpriteAtlas(
        image: await uploadStackSheet(map.strata, width: _sheetWidth),
      );
      land = SpriteStackPainter(atlas: atlas, tileSize: IslandRelief.width);
      return Terrain._(island, ground, water, land, fixtures, map);
    } on Object {
      land?.dispose();
      atlas?.dispose();
      ground.dispose();
      water?.dispose();
      rethrow;
    }
  }

  /// Fill the current clip, even when the camera looks beyond the world.
  /// [time] is the simulation clock in seconds.
  void paint(Canvas canvas, double time, double rotation) {
    canvas
      ..save()
      ..rotate(rotation)
      ..save()
      ..scale(_pixel)
      ..translate(-_inset.dx, -_inset.dy);
    final clip = canvas.getLocalClipBounds();
    if (clip.left < 0 ||
        clip.top < 0 ||
        clip.right > _width ||
        clip.bottom > _height) {
      canvas.drawPaint(_ocean);
    }
    canvas.drawImage(
      _ground,
      Offset.zero,
      _ink..color = const Color(0xffffffff),
    );
    for (final (i, points) in _ripples.indexed) {
      final phase = time * (1.6 + i % 3 * .25) + i * 2.4;
      final pulse = math.sin(phase);
      if (pulse <= 0) continue;
      _ink.color = Color.fromARGB((180 * pulse * pulse).round(), 214, 255, 243);
      canvas
        ..save()
        ..translate((math.cos(phase) * 2).roundToDouble(), 0)
        ..drawRawPoints(PointMode.lines, points, _ink)
        ..restore();
    }
    // Move to the centre of the terrain atlas. Let SpriteStackPainter
    // rotate its slices so their vertical separation remains screen-up.
    canvas
      ..restore()
      ..translate(Island.width / 2, Island.height / 2)
      ..rotate(-rotation)
      ..scale(_pixel);
    _land.paint(
      canvas,
      layers: IslandRelief.layers,
      yaw: rotation,
      pitch: 1,
      lift: 1,
    );
    canvas.restore();
  }

  /// Release the map and open water textures when leaving the island.
  void dispose() {
    _land.dispose();
    _land.atlas.dispose();
    _ocean.shader?.dispose();
    _water.dispose();
    _ground.dispose();
  }
}

_Bake _bake(Island island) => _IslandArt(island).draw();

// Fill each scanline between pairs of crossings. The same coastline drives
// movement and the signed field used to place beaches, reefs and breakers.
Uint8List _coastline(Island island) {
  final land = Uint8List(_area);
  final crossings = <int>[];
  for (var y = 0; y < _height; y++) {
    final row = (y - _rim + .5) * _pixel;
    crossings.clear();
    var a = island.coast.last;
    for (final b in island.coast) {
      if ((a.dy > row) != (b.dy > row)) {
        final x = a.dx + (row - a.dy) * (b.dx - a.dx) / (b.dy - a.dy);
        crossings.add(_rim + (x / _pixel).round());
      }
      a = b;
    }
    crossings.sort();
    for (var i = 0; i < crossings.length; i += 2) {
      final start = y * _width;
      land.fillRange(start + crossings[i], start + crossings[i + 1], 1);
    }
  }
  return signedDistanceField(land, _width, _height, spread: 112);
}

// Hermite tangents round the bends while keeping all junctions connected.
Iterable<Offset> _walk(List<Offset> points) sync* {
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1];
    final b = points[i];
    final u = (b - points[math.max(i - 2, 0)]) / 2;
    final v = (points[math.min(i + 1, points.length - 1)] - a) / 2;
    final steps = (b - a).distance.ceil();
    for (var j = 0; j < steps; j++) {
      final t = j / steps;
      final s = 1 - t;
      yield _inset +
          (a + (b - a) * (t * t * (1 + 2 * s)) + (u * s - v * t) * (t * s)) /
              _pixel;
    }
  }
}

Uint8List _trails(Island island) {
  final mask = Uint8List(_area);
  for (final trail in island.trails) {
    for (final p in _walk(trail)) {
      mask[p.dy.floor() * _width + p.dx.floor()] = 1;
    }
  }
  for (final site in [island.landing, ...island.relays]) {
    final p = _inset + site / _pixel;
    final r = site == island.landing ? 24 : 19;
    for (var y = -r; y <= r; y++) {
      final dx = math.sqrt(r * r - y * y).round();
      final i = (p.dy.floor() + y) * _width + p.dx.floor();
      mask.fillRange(i - dx, i + dx + 1, 1);
    }
  }
  return signedDistanceField(mask, _width, _height, spread: 28);
}

class _IslandArt {
  _IslandArt(this.island);

  final Island island;
  final _rng = math.Random(1967);
  final _offshore = math.Random(1970);
  final _scatterRng = math.Random(1975);
  final _details = <Prop>[];
  final _rgba = Uint8List(_area * 4);
  final _shore = Float32List(_area);
  final _grass = Float32List(_area);
  final _road = Float32List(_area);
  final _glints = List.generate(12, (_) => <double>[]);
  late final _grain = List.generate(256 * 256, (_) => _rng.nextDouble() - .5);

  // Reuse one noise tile at several different scales. Low frequencies shape
  // reefs and meadows. The finest grain breaks up the edges of colour bands.
  double _noise(int col, int row, int w, int h, {bool tile = false}) {
    final x = tile ? col : col - _rim;
    final y = tile ? row : row - _rim;
    // Wrap the last cell in each row and column of the open sea back to
    // its first sample, so the tile repeats without mirrored wave patterns.
    final right = tile && x >= _tile - w ? 1 - _tile ~/ w : 1;
    final down = tile && y >= _tile - h ? 1 - _tile ~/ h : 1;
    final a = ((x / w).floor() + (y / h).floor() * 256) & 0xffff;
    final u = (x % w) / w;
    final v = (y % h) / h;
    final b = (a + down * 256) & 0xffff;
    return (_grain[a] * (1 - u) + _grain[(a + right) & 0xffff] * u) * (1 - v) +
        (_grain[b] * (1 - u) + _grain[(b + right) & 0xffff] * u) * v;
  }

  void _dot(int i, int rgb) => _write(_rgba, i, rgb);

  void _write(Uint8List bytes, int i, int rgb) {
    final k = i * 4;
    bytes[k] = rgb >> 16;
    bytes[k + 1] = (rgb >> 8) & 255;
    bytes[k + 2] = rgb & 255;
    bytes[k + 3] = 255;
  }

  Uint8List _oceanTile() {
    final tile = Uint8List(_tile * _tile * 4);
    for (var y = 0; y < _tile; y++) {
      for (var x = 0; x < _tile; x++) {
        final depth = 112 +
            31 * _noise(x, y, 48, 32, tile: true) +
            22 * _noise(x, y, 16, 12, tile: true) +
            10 * _noise(x, y, 8, 2, tile: true) +
            3 * _offshore.nextDouble();
        _write(tile, y * _tile + x, _waterColour(depth));
      }
    }
    return tile;
  }

  bool _outside(int x, int y) =>
      x < _rim || y < _rim || x >= _width - _rim || y >= _height - _rim;

  // Blend at the same phase as the repeating ocean shader. Uploading opaque
  // pixels avoids a dark fringe on web when the island texture is decoded.
  void _blendOcean(Uint8List ocean, int x, int y, double distance) {
    final weight = ((distance - 54) / 28).clamp(0.0, 1.0);
    final src = (y % _tile * _tile + x % _tile) * 4;
    final dst = (y * _width + x) * 4;
    for (var c = 0; c < 3; c++) {
      final coast = _rgba[dst + c];
      _rgba[dst + c] = (coast + (ocean[src + c] - coast) * weight).round();
    }
  }

  _Bake draw() {
    final coast = _coastline(island);
    final paths = _trails(island);
    final ocean = _oceanTile();
    for (var y = 0; y < _height; y++) {
      for (var x = 0; x < _width; x++) {
        final i = y * _width + x;
        final d = (127.5 - coast[i]) * (224 / 255);
        final patch = _noise(x, y, 18, 13);
        final detail = _noise(x, y, 5, 4);
        final grain = (_outside(x, y) ? _offshore : _rng).nextDouble() - .5;
        final shore = d + patch * 5 + detail * 2.5 + grain * .8;
        _shore[i] = shore;
        if (shore < 0) {
          _dot(i, _sea(x, y, -shore, patch, detail, grain));
          if (d < -54) _blendOcean(ocean, x, y, -d);
        } else {
          final lawn = d -
              19 +
              14 * _noise(x, y, 52, 35) +
              11 * patch +
              6 * detail +
              2 * grain;
          _grass[i] = math.min(shore - 1, lawn + 25 * _cape(x, y));
          _road[i] = (paths[i] - 127.5) * (56 / 255) -
              8 -
              6 * patch -
              4 * detail -
              2 * grain;
          _dot(i, _land(i, x, y, patch, detail, grain));
        }
      }
    }
    _offshoreGlints();
    _scatter();
    _footprints();
    final (strata, relief) = _cutLayers();
    return (
      rgba: _rgba,
      ocean: ocean,
      ripples: _glints.map(Float32List.fromList).toList(),
      strata: strata,
      relief: relief,
      details: _details,
    );
  }

  int _sea(int x, int y, double d, double patch, double detail, double grain) {
    final ripple = _noise(x, y, 9, 2);
    final wash = d + 1.8 * ripple;
    if (wash < 1.1 || wash < 3 && grain + detail > .32) return 0xe2fff0;
    if (wash < 3.6) return 0x96eed7;
    final crest = wash + 4 * patch + 2 * detail;
    if ((crest - 9).abs() < .8 && ripple + grain > -.03) return 0xb4f6df;
    final shelf = _noise(x, y, 47, 30);
    final depth = d +
        (shelf * 68 + patch * 35 + detail * 12) * math.min(1, d / 55) +
        ripple * 9 +
        grain * 2;
    return _waterColour(depth);
  }

  int _waterColour(double depth) {
    const sea = [
      0x68dfc8,
      0x47d3c1,
      0x30c5ba,
      0x21b8b3,
      0x18a9aa,
      0x1098a2,
      0x0c8b99,
      0x0b7f91,
      0x0b7388,
      0x106881,
      0x105e79,
      0x105670,
      0x114f69,
      0x134963,
    ];
    final k = (math.sqrt(math.max(0, depth)) * 1.37 - 3).round();
    return sea[k.clamp(0, sea.length - 1)];
  }

  int _beach(double beach, double lawn, double speck, double detail) {
    if (beach < 1.6) return 0xc99f69;
    if (beach < 4) return 0xe7bc77;
    if (lawn >= -1) return 0xad9b48;
    if (lawn > -3.2) return 0xe5c06d;
    if (beach < 6 + detail * 2) return 0xf5d48c;
    if (speck < -.4) return 0xffedaf;
    return speck > .27 ? 0xf8d989 : 0xfce39a;
  }

  int _land(int i, int x, int y, double patch, double detail, double grain) {
    final beach = _shore[i];
    final lawn = _grass[i];
    final path = _road[i];
    final speck = patch + .65 * detail + .48 * grain;
    if (lawn < 0) return _beach(beach, lawn, speck, detail);
    if (path < 0) {
      if (path > -1.5) return 0xc6a353;
      if (speck > .38) return 0xd8ad60;
      return speck < -.2 ? 0xf3d78a : 0xeac575;
    }
    if (path < 1.2) return 0x9fa544;
    const leaves = [
      0x397447,
      0x478343,
      0x548e40,
      0x619942,
      0x6fa442,
      0x7daf43,
      0x8bb947,
      0x9ac34a,
      0xa7cb52,
      0xb6d55b,
    ];
    final sun = _noise(x, y, 74, 52) +
        .65 * _noise(x + 51, y, 32, 22) +
        .46 * patch +
        .24 * detail;
    final tone = (4.9 + sun * 5.7 + grain * .66).round();
    final edge = lawn < 2 ? 2 : 0;
    return leaves[(tone + edge).clamp(0, leaves.length - 1)];
  }

  void _offshoreGlints() {
    // A second ring of glints extends beyond the image for rotated cameras.
    for (var n = 0; n < 2600; n++) {
      final x = _offshore.nextInt(_width + 760) - 380;
      final y = _offshore.nextInt(_height + 760) - 380;
      if (!_outside(x, y)) continue;
      final dx = x - _width / 2;
      final dy = y - _height / 2;
      final chance = (820 - math.sqrt(dx * dx + dy * dy)) / 440;
      if (_offshore.nextDouble() < chance) _glint(x, y, _offshore);
    }
  }

  void _scatter() {
    for (var n = 0; n < 9100; n++) {
      final x = _rim + 9 + _rng.nextInt(_width - 2 * _rim - 18);
      final y = _rim + 7 + _rng.nextInt(_height - 2 * _rim - 14);
      final i = y * _width + x;
      if (_shore[i] < -6) {
        _reef(i, x, y);
      } else if (_grass[i] > 1 && _road[i] > 1) {
        _meadow(i);
      } else if (_shore[i] > 6 && _grass[i] < -4) {
        _sand(i);
      } else if (_road[i] < -2) {
        _dot(i, _rng.nextBool() ? 0xcf9e58 : 0xf9dd91);
      }
    }
  }

  void _glint(int x, int y, math.Random rng) {
    _glints[rng.nextInt(_glints.length)]
        .addAll([x.toDouble(), y + .5, x + 1.0 + rng.nextInt(5), y + .5]);
  }

  void _reef(int i, int x, int y) {
    final kind = _rng.nextInt(12);
    if (kind == 0) {
      _glint(x, y, _rng);
    } else if (kind == 1 && _shore[i] < -15 && _shore[i] > -39) {
      _detail(i, Model.reef);
    }
  }

  bool _occupied(Offset p) {
    if ((p - island.landing).distanceSquared < 80 * 80) return true;
    for (final prop in island.props) {
      final distance = prop.radius + 12;
      if ((p - prop.pos).distanceSquared < distance * distance) return true;
    }
    for (final group in [
      island.barrels,
      island.medkits,
      island.relays,
      island.patrols,
    ]) {
      if (group.any((q) => (p - q).distanceSquared < 34 * 34)) return true;
    }
    return _details.any((q) => (p - q.pos).distanceSquared < 22 * 22);
  }

  void _detail(int i, Model model) {
    final x = (i % _width - _rim) * _pixel;
    final y = (i ~/ _width - _rim) * _pixel;
    if (_occupied(Offset(x, y))) return;
    final angle = _scatterRng.nextDouble() * math.pi * 2;
    final scale = .55 + _scatterRng.nextDouble() * .47;
    _details.add(Prop(model, x, y, angle, scale));
  }

  void _meadow(int i) {
    final kind = _rng.nextInt(100);
    if (kind < 3) {
      _detail(i, Model.fern);
    } else if (kind < 5) {
      _detail(i, Model.flowers);
    } else {
      final ink = kind.isEven ? 0x9bc34d : 0x63943a;
      _dot(i, ink);
      if (kind < 65) _dot(i + 1, ink);
    }
  }

  void _sand(int i) {
    if (_rng.nextInt(12) == 0) {
      _detail(i, Model.shingle);
    } else {
      _dot(i, _rng.nextBool() ? 0xe8bc66 : 0xfff3bf);
    }
  }

  void _footprints() {
    for (final trail in island.trails) {
      var last = _inset + trail.first / _pixel;
      var step = 0;
      for (final p in _walk(trail)) {
        final delta = p - last;
        if (delta.distanceSquared < 13) continue;
        last = p;
        final sign = step.isEven ? 1 : -1;
        step++;
        if (step % 27 < 14 || _rng.nextInt(4) == 0) continue;
        final q = p + Offset(delta.dy, -delta.dx) * (.6 + sign * .33);
        final i = q.dy.floor() * _width + q.dx.floor();
        if (_road[i] > -2) continue;
        _dot(i, 0xb8894f);
        _dot(i + (delta.dx.abs() > delta.dy.abs() ? 1 : _width), 0xc69b58);
      }
    }
  }
}
