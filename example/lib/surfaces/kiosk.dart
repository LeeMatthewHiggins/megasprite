import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite/megasprite.dart';

part 'panels.dart';

const _footprint = Size(124, 78);
const _height = 88.0;
const _layers = 17;
const _tile = 132;

/// A reusable slice atlas with optional, independently cached surface art.
class Kiosk {
  Kiosk._(this._atlas)
      : _body = SpriteStackPainter(
          atlas: _atlas,
          tileSize: _tile,
          filterQuality: FilterQuality.low,
        );

  final SpriteAtlas _atlas;
  final SpriteStackPainter _body;
  final _panels = {
    for (final face in SpriteFace.values) face: SpriteSurfaceCache(),
  };

  /// Draw the horizontal sections once, centred in each atlas tile.
  static Future<Kiosk> load() async => Kiosk._(
        await SpriteAtlas.fromSlices(
          tileSize: _tile,
          layers: _layers,
          draw: (c, layer) {
            final trim = layer == 0 || layer == _layers - 1;
            final shape = Rect.fromCenter(
              center: Offset.zero,
              width: _footprint.width,
              height: _footprint.height,
            );
            final color = switch (layer) {
              0 => _ink,
              16 => _coral,
              1 || 15 => _lemon,
              2 || 3 || 4 => _coral,
              _ => _teal,
            };
            final bounds = trim ? shape.inflate(1) : shape;
            c
              ..drawRect(bounds, Paint()..color = color)
              ..drawRect(
                bounds,
                Paint()
                  ..color = _ink
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1,
              );
          },
        ),
      );

  /// Paint around the current origin. One full turn advances [phase] by 2π.
  void paint(
    Canvas canvas, {
    required double yaw,
    required double pitch,
    double phase = 0,
    bool surfaces = true,
    bool sign = true,
    bool lit = true,
  }) {
    final view = SpriteProjection(yaw: yaw, pitch: pitch);
    final lighting = lit
        ? SpriteLighting(
            ambient: .57,
            lights: [
              SpriteLight(
                azimuth: 1.65 + 1.6 * math.sin(phase * 3),
                elevation: .72,
                color: const Color(0xffffefc9),
                intensity: .83,
              ),
            ],
          )
        : null;

    canvas
      ..save()
      ..translate(0, 42 * view.lift);
    _plinth(canvas, view);
    view.paintStack(
      canvas,
      _body,
      layers: _layers,
      spacing: _height / (_layers - 1),
      lighting: lighting,
    );
    if (surfaces) {
      view.paintBox(
        canvas,
        footprint: _footprint,
        height: _height,
        lighting: lighting,
        draw: (c, face, size) {
          _panels[face]!.paint(c, size, (c, size) => _panel(c, face, size));
        },
      );
    }
    if (sign) {
      final anchor = view.project(-18, 5, _height);
      final top = view.project(-18, 5, _height + 30);
      _sign(canvas, anchor, top, phase);
    }
    canvas.restore();
  }

  /// Release the picture caches, painter and atlas after the last draw.
  void dispose() {
    for (final panel in _panels.values) {
      panel.dispose();
    }
    _body.dispose();
    _atlas.dispose();
  }
}

void _plinth(Canvas c, SpriteProjection view) {
  final tick = Paint();
  c
    ..save()
    ..scale(1, view.pitch)
    ..drawCircle(Offset.zero, 96, Paint()..color = const Color(0xff183043))
    ..drawCircle(
      Offset.zero,
      96,
      Paint()
        ..color = const Color(0xff468689)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .65,
    )
    ..rotate(view.yaw);
  for (var i = 0; i < 48; i++) {
    c
      ..drawLine(
        Offset(0, i % 4 == 0 ? 87 : 90),
        const Offset(0, 93),
        tick..color = i % 4 == 0 ? _mint : const Color(0xff38627a),
      )
      ..rotate(math.pi / 24);
  }
  c.restore();
}

void _sign(Canvas c, Offset anchor, Offset top, double phase) {
  c
    ..drawLine(
      anchor,
      top,
      Paint()
        ..color = _ink
        ..strokeWidth = 6,
    )
    ..drawLine(
      anchor,
      top,
      Paint()
        ..color = _lemon
        ..strokeWidth = 2,
    )
    ..save()
    ..translate(top.dx, top.dy);
  final ray = Paint()
    ..color = _lemon
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.4;
  for (var i = 0; i < 12; i++) {
    c
      ..rotate(math.pi / 6)
      ..drawLine(
        const Offset(0, 18),
        Offset(0, 20 + 2 * math.sin(phase * 28 + i * math.pi)),
        ray,
      );
  }
  c.rotate(phase * 4);
  _citrus(c);
  c.restore();
}
