part of 'sprite_projection.dart';

/// A coloured directional light in the model's coordinate system.
///
/// Angles in radians point from the model towards the light. `azimuth` turns
/// from +X towards +Y and `elevation` rises from the XY plane towards +Z.
final class SpriteLight {
  /// [intensity] scales all three channels. Alpha scales the strength.
  SpriteLight({
    required double azimuth,
    required double elevation,
    Color color = const Color(0xffffffff),
    double intensity = 1,
  })  : _x = math.cos(azimuth) * math.cos(elevation),
        _y = math.sin(azimuth) * math.cos(elevation),
        _z = math.sin(elevation) {
    if (!azimuth.isFinite) throw ArgumentError.value(azimuth, 'azimuth');
    if (!elevation.isFinite) throw ArgumentError.value(elevation, 'elevation');
    if (!intensity.isFinite || intensity < 0) {
      throw ArgumentError.value(intensity, 'intensity');
    }
    // Flutter 3.24 predates Color.toARGB32().
    // ignore: deprecated_member_use
    final argb = color.value;
    final power = intensity * (((argb >> 24) & 255) / 255);
    _red = power * (((argb >> 16) & 255) / 255);
    _green = power * (((argb >> 8) & 255) / 255);
    _blue = power * ((argb & 255) / 255);
  }

  final double _x;
  final double _y;
  final double _z;
  late final double _red;
  late final double _green;
  late final double _blue;

  double _diffuse(SpriteFace face) => math.max(
        0,
        switch (face) {
          SpriteFace.front => _y,
          SpriteFace.right => _x,
          SpriteFace.back => -_y,
          SpriteFace.left => -_x,
          SpriteFace.top => _z,
        },
      );
}

/// Ambient plus directional diffuse lighting for ordinary sprites and panels.
///
/// Reuse a lighting setup until the lights or model orientation change. The
/// five possible face filters are computed lazily. Changing only camera yaw
/// keeps the light fixed relative to the model. There is no shadow pass.
final class SpriteLighting {
  /// A neutral [ambient] of 1 preserves unlit colours. Lower it for contrast.
  SpriteLighting({this.ambient = 1, List<SpriteLight> lights = const []})
      : _lights = List.unmodifiable(lights) {
    if (!ambient.isFinite || ambient < 0) {
      throw ArgumentError.value(ambient, 'ambient');
    }
  }

  /// Amount of white light reaching every surface.
  final double ambient;
  final List<SpriteLight> _lights;
  final _filters = <SpriteFace, ColorFilter>{};

  /// RGB multiplier for a normal, suitable for a sprite's own [Paint].
  ///
  /// The filter leaves alpha untouched. Use it directly to avoid a saveLayer
  /// when an individual draw supports a colour filter.
  ColorFilter filter(SpriteFace face) => _filters.putIfAbsent(face, () {
        var r = ambient;
        var g = ambient;
        var b = ambient;
        for (final light in _lights) {
          final factor = light._diffuse(face);
          r += factor * light._red;
          g += factor * light._green;
          b += factor * light._blue;
        }
        return ColorFilter.matrix(<double>[
          r,
          0,
          0,
          0,
          0,
          0,
          g,
          0,
          0,
          0,
          0,
          0,
          b,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]);
      });

  /// Shades a group of draws as one image. [bounds] is a local layer hint.
  ///
  /// For example, wrap an ordinary atlas painter in this call or supply a
  /// custom body renderer. Balance any extra saves made inside [draw].
  void paint(
    Canvas canvas,
    void Function(Canvas) draw, {
    SpriteFace face = SpriteFace.top,
    Rect? bounds,
  }) {
    canvas.saveLayer(bounds, Paint()..colorFilter = filter(face));
    try {
      draw(canvas);
    } finally {
      canvas.restore();
    }
  }
}
