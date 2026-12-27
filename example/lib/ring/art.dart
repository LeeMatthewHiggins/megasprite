import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ring/rock.dart';
import 'package:megasprite_example/ring/ship.dart';
import 'package:megasprite_example/ring/simulation.dart';
import 'package:megasprite_example/stacks/renderer.dart';
import 'package:megasprite_example/stacks/sheets.dart';

part 'lighting.dart';

class _Miner implements StackSource {
  const _Miner();

  @override
  int get layers => minerLayers;
  @override
  double get step => 1;
  @override
  void Function(Canvas, int) get draw => drawMiner;
}

class _Chunk {
  _Chunk(this.colour, this.surface, this.side, this.pivot);

  static const _columns = 6;
  static const _layers = 18;
  static const _lift = .54;
  final Image colour;
  final Image surface;
  final int side;
  final Offset pivot;

  // Crop fragments around their surviving columns. Physics stays in the
  // untrimmed parent grid so repeated cuts never change the sampling frame.
  static Future<_Chunk> load(Rock rock) async {
    var left = rock.side;
    var top = rock.side;
    var right = 0;
    var bottom = 0;
    for (var y = 0; y < rock.side; y++) {
      for (var x = 0; x < rock.side; x++) {
        if (rock.height(x, y) == 0) continue;
        left = math.min(left, x);
        right = math.max(right, x);
        top = math.min(top, y);
        bottom = math.max(bottom, y);
      }
    }
    final side = math.max(right - left, bottom - top) + 1;
    final width = side * _columns;
    final data = Uint8List(side * side * _layers * 4);
    for (var y = top; y <= bottom; y++) {
      for (var x = left; x <= right; x++) {
        final zMax = rock.height(x, y);
        for (var z = rock.bottom(x, y); z < zMax; z++) {
          final at = (((z ~/ _columns) * side + y - top) * width +
                  z % _columns * side +
                  x -
                  left) *
              4;
          final rgb = rock.color(x, y, z);
          data[at] = rgb >> 16;
          data[at + 1] = rgb >> 8;
          data[at + 2] = rgb;
          data[at + 3] = 255;
        }
      }
    }
    final normals = bakeStackSurface(
      data,
      side: side,
      layers: _layers,
      columns: _columns,
    );
    final pivot = Offset(left + side / 2, top + side / 2) - rock.center;
    final images = await Future.wait(
      [
        uploadStackSheet(data, width: width),
        uploadStackSheet(normals, width: width),
      ],
      cleanUp: (image) => image.dispose(),
    );
    return _Chunk(images[0], images[1], side, pivot);
  }

  Offset centre(Boulder body) =>
      body.position + rotate(pivot, body.angle) * cellSize;

  void draw(Canvas canvas, double angle, Paint paint) {
    final offset = rotate(pivot, angle);
    final radius = side * .5 * (math.cos(angle).abs() + math.sin(angle).abs());
    canvas
      ..save()
      ..scale(cellSize)
      ..translate(offset.dx, offset.dy * pitch + (_layers - 1) * _lift / 2)
      ..drawRect(
        Rect.fromLTRB(
          -radius,
          -radius * pitch - (_layers - 1) * _lift,
          radius,
          radius * pitch,
        ),
        paint,
      )
      ..restore();
  }

  void dispose() {
    colour.dispose();
    surface.dispose();
  }
}

/// Owns the background program, one reusable ship and the live rock atlases.
class RingArt {
  RingArt._(this._sky, this._miner, this._lighting) {
    _backdrop.shader = _sky;
  }

  /// Create all initial stacks before the first playable frame.
  static Future<RingArt> load(RingFlight flight) async {
    final sky = await FragmentProgram.fromAsset('shaders/ring_sky.frag');
    final lights = await FragmentProgram.fromAsset('shaders/ring_light.frag');
    final program = await StackRenderer.loadProgram();
    final sheets = await StackSheets.bake(const _Miner());
    final art = RingArt._(
      sky.fragmentShader(),
      StackRenderer(sheets, program),
      _Lighting(lights),
    );
    try {
      await art.refresh(flight);
      return art;
    } on Object {
      art.dispose();
      rethrow;
    }
  }

  final _Lighting _lighting;
  final FragmentShader _sky;
  final _backdrop = Paint();
  final StackRenderer _miner;
  final _stacks = <Rock, _Chunk>{};
  var _visible = <Boulder>[];
  var _loading = false;
  var _again = false;
  var _disposed = false;

  /// Whether a newly cut model is still waiting for its textures.
  bool get pending => _loading;

  /// Upload only edited stacks. Keep the previous complete set drawable
  /// until every piece is ready, including if a second strike arrives.
  Future<void> refresh(RingFlight flight) async {
    if (_loading) {
      _again = true;
      return;
    }
    _loading = true;
    try {
      do {
        _again = false;
        final next = flight.rocks.toList();
        final models = next.map((b) => b.rock).toSet();
        await Future.wait([
          for (final rock in models)
            if (!_stacks.containsKey(rock))
              _Chunk.load(rock).then((chunk) {
                if (_disposed) {
                  chunk.dispose();
                } else {
                  _stacks[rock] = chunk;
                }
              }),
        ]);
        if (_disposed) return;
        _visible = next;
        _stacks.removeWhere((key, value) {
          if (models.contains(key)) return false;
          value.dispose();
          return true;
        });
      } while (_again);
    } finally {
      _loading = false;
    }
  }

  /// Draw a parallax backdrop at the current view coordinates.
  void sky(Canvas canvas, Size size, RingFlight flight) {
    final drift = (flight.position - dock) * .04;
    _sky
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, drift.dx)
      ..setFloat(3, drift.dy)
      ..setFloat(4, flight.time);
    canvas.drawRect(Offset.zero & size, _backdrop);
  }

  /// Draw the closest occupied layer at each pixel. Offscreen rocks can
  /// still block light. Disable [shadows] to compare direct illumination.
  ({int drawn, int lit, int centres}) debris(
    Canvas canvas,
    RingFlight flight,
    Rect view, {
    bool dynamicLights = true,
    bool shadows = true,
  }) {
    _lighting.update(
      flight,
      _visible,
      enabled: dynamicLights,
      shadows: shadows,
    );
    var drawn = 0;
    var lit = 0;
    var centres = 0;
    for (final b in _visible) {
      final p = b.position - flight.position;
      final at = Offset(p.dx, p.dy * pitch);
      if (!view.inflate(b.radius + 16).contains(at)) continue;
      drawn++;
      if (view.contains(at)) centres++;
      if (_lighting._lit.containsKey(b)) lit++;
      canvas
        ..save()
        ..translate(at.dx, at.dy);
      _stacks[b.rock]!.draw(canvas, b.angle, _lighting.bind(b, _stacks));
      canvas.restore();
    }
    _lighting.finishFrame();
    return (drawn: drawn, lit: lit, centres: centres);
  }

  /// The nozzle and emitter plane is the ship's vertical origin.
  void ship(Canvas canvas, double angle) {
    const view =
        StackView(layers: minerLayers, pitch: pitch, style: StackStyle.plain);
    canvas
      ..save()
      ..scale(hullScale)
      ..translate(0, 7 * view.lift(_miner.sheets.model));
    _miner.draw(canvas, view, angle);
    canvas.restore();
  }

  /// Release cloned handles, textures and shader instances.
  void dispose() {
    _disposed = true;
    _backdrop.shader = null;
    _sky.dispose();
    _lighting.dispose();
    _miner.dispose();
    _miner.sheets.dispose();
    for (final model in _stacks.values) {
      model.dispose();
    }
    _stacks.clear();
  }
}
