import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// A fixed camera over the strait. [night] blends dusk (0) into midnight (1).
/// [winter] cools the sky and brings snow and sea ice to the distant shore.
/// The moon and cliffs stay on the horizon as the player orbits the island.
void paintCoast(
  Canvas canvas,
  Size size,
  Offset origin,
  double scale,
  double time,
  double night, {
  double winter = 0,
}) {
  if (size.isEmpty) return;
  final pixel = math.max(
    .5,
    math.min(size.shortestSide / 144, scale * .65).roundToDouble(),
  );
  final w = size.width / pixel;
  final h = size.height / pixel;
  final horizon = (.42 * h).roundToDouble();
  final water = h - horizon;
  final moon = Offset((w * .78).roundToDouble(), (h * .205).roundToDouble());
  final paint = Paint()..isAntiAlias = false;
  final t = night.clamp(0.0, 1.0);
  final frost = winter.clamp(0.0, 1.0);
  Color mix(int dusk, int dark, [int? frozen]) {
    final base = Color.lerp(Color(dusk), Color(dark), t)!;
    if (frost == 0 || frozen == null) return base;
    return Color.lerp(base, Color(frozen), frost)!;
  }

  canvas
    ..save()
    ..clipRect(Offset.zero & size)
    ..scale(pixel);
  void band(double y, double bottom, List<Color> colors, List<double> stops) {
    final gradient =
        Gradient.linear(Offset(0, y), Offset(0, bottom), colors, stops);
    paint.shader = gradient;
    canvas.drawRect(Rect.fromLTRB(0, y, w, bottom), paint);
    paint.shader = null;
    gradient.dispose();
  }

  void block(num x, num y, num width, num height, Color color) {
    canvas.drawRect(
      Rect.fromLTWH(
        x.roundToDouble(),
        y.roundToDouble(),
        width.roundToDouble(),
        height.roundToDouble(),
      ),
      paint..color = color,
    );
  }

  band(
    0,
    horizon,
    [
      mix(0xff202351, 0xff080e25, 0xff060d29),
      mix(0xff504580, 0xff121e48, 0xff1c3263),
      mix(0xffb4708e, 0xff164372, 0xff535c99),
      mix(0xffffbd8c, 0xff3288a5, 0xffb397c9),
    ],
    const [
      0,
      .48,
      .83,
      1,
    ],
  );
  band(
    horizon,
    h,
    [
      mix(0xffa67491, 0xff166384, 0xff676da5),
      mix(0xff42467a, 0xff0e405f, 0xff33487c),
      mix(0xff1d345f, 0xff0a2240, 0xff122958),
      mix(0xff101a38, 0xff060e20, 0xff070e27),
    ],
    const [
      0,
      .07,
      .45,
      1,
    ],
  );

  if (frost > 0) _aurora(canvas, w, horizon, time, frost);

  // A repeatable sky with twinkling stars.
  for (var i = 1; i <= 52; i++) {
    final x = (i * .618034 % 1) * w;
    final y = (.03 + (i * i * .1777 % 1) * .77) * horizon;
    if ((Offset(x, y) - moon).distanceSquared < 150) continue;
    final a = 92 + (60 * math.sin(time * 1.9 + i * 4.3)).round();
    final color = Color.fromARGB(a, 180, 228, 255);
    if (i % 15 == 4) {
      block(x - 1, y, 3, 1, color);
      block(x, y - 1, 1, 3, color);
      block(x, y, 1, 1, const Color(0xffdbfcff));
    } else {
      block(x, y, 1, 1, color);
    }
  }

  final halo = Gradient.radial(
    moon,
    33,
    const [Color(0x805bcaff), Color(0x235ccafa), Color(0x005ccafa)],
    const [0, .36, 1],
  );
  canvas.drawCircle(moon, 33, paint..shader = halo);
  paint.shader = null;
  halo.dispose();

  // Pixel crescent, with a cool rim along the dark limb.
  const crescent = [
    (0, -7, 3),
    (-2, -6, 4),
    (-4, -5, 5),
    (-5, -4, 5),
    (-5, -3, 5),
    (-6, -2, 6),
    (-6, -1, 6),
    (-6, 0, 7),
    (-6, 1, 8),
    (-5, 2, 9),
    (-5, 3, 11),
    (-4, 4, 10),
    (-3, 5, 8),
    (-1, 6, 4),
  ];
  for (final (x, y, n) in crescent) {
    block(moon.dx + x, moon.dy + y, n, 1, const Color(0xff96d9f5));
    block(moon.dx + x, moon.dy + y, n - 1, 1, const Color(0xfffff3cf));
  }

  // Stagger the scudding clouds a pixel at a time.
  void cloud(double x, double y, double k) {
    final body = mix(0x60604577, 0x7021335d, 0x30293967);
    final edge = mix(0x9bffba9e, 0x503977a5, 0x337c87cd);
    block(x, y, 42 * k, 2, body);
    block(x + 8 * k, y - 2, 24 * k, 2, body);
    block(x + 15 * k, y - 3, 11 * k, 1, body);
    block(x + 15 * k, y + 2, 29 * k, 1, edge);
    block(x - 6 * k, y + 1, 9 * k, 1, edge);
    block(x + 25 * k, y + 5, 16 * k, 1, edge);
  }

  final drift = 5 * math.sin(time * .13);
  cloud(w * .065 + drift, horizon * .53, 1);
  cloud(w * .22 + drift, horizon * .75, .65);
  cloud(w * .76 + drift, horizon * .69, 1.3);

  // Coastlines are step profiles, read from the edge towards open water.
  final snow = Color.fromARGB((218 * frost).round(), 182, 214, 246);
  void cliff(
    List<int> heights,
    double width,
    Color color, {
    bool right = false,
  }) {
    final step = width / heights.length;
    for (var i = 0; i < heights.length; i++) {
      final a = (i * step).round();
      final b = ((i + 1) * step).round();
      final x = right ? w.ceil() - b : a;
      final rise = heights[i];
      block(x, horizon - rise, b - a, rise + 1, color);
      if (frost > 0) block(x, horizon - rise, b - a, 1, snow);
      block(
        x,
        horizon + 1,
        b - a,
        rise * (.42 + (i % 3) * .09),
        color.withAlpha(96),
      );
    }
  }

  final far = mix(0xff775b85, 0xff235075, 0xff3d4c7a);
  final near = mix(0xff3f385e, 0xff102643, 0xff172346);
  cliff(const [9, 8, 7, 6, 8, 8, 9, 8, 6, 5, 5, 3, 2, 1], w * .34, far);
  cliff(
    const [5, 6, 6, 8, 7, 4, 4, 3, 4, 5, 3, 3, 1],
    w * .29,
    far,
    right: true,
  );
  cliff(const [15, 14, 11, 12, 10, 9, 6, 6, 5, 3, 2, 2], w * .19, near);
  cliff(
    const [13, 11, 11, 8, 7, 5, 6, 3, 1],
    w * .14,
    near,
    right: true,
  );
  for (final (x, y, n) in const [
    (.012, 15, 7),
    (.028, 14, 4),
    (.071, 10, 4),
    (.11, 6, 6),
    (.12, 6, 3),
    (.91, 5, 4),
    (.925, 7, 5),
    (.978, 11, 6),
    (.99, 13, 4),
  ]) {
    final top = horizon - y - n;
    block(w * x, top, 1, n + 1, near);
    block(w * x - 1, top + 2, 3, n - 1, near);
    if (n >= 6) block(w * x - 2, top + 4, 5, 2, near);
    if (frost > 0) {
      block(w * x, top, 1, 2, snow);
      block(w * x - 1, top + 2, 3, 1, snow);
      if (n >= 6) block(w * x - 2, top + 4, 4, 1, snow);
    }
  }
  for (final (x, y) in const [(.05, 11), (.095, 7), (.95, 8)]) {
    final roof = horizon - y - 3;
    block(w * x - 2, roof, 5, 4, near);
    block(w * x - 1, roof - 1, 3, 1, near);
    block(w * x, roof - 2, 1, 1, near);
    if (frost > 0) {
      block(w * x - 2, roof - 1, 5, 1, snow);
      block(w * x, roof - 2, 1, 1, snow);
    }
    block(w * x - 1, roof + 1, 1, 1, const Color(0xfff3bf76));
    block(w * x + 1, roof + 1, 1, 1, const Color(0xffffa257));
    block(w * x, horizon + y * .7, 1, 2, const Color(0x59ffc180));
  }

  // Reflection breaks into longer streaks as the waves approach the viewer.
  final tint = mix(0xffffdcaa, 0xff8cdeff);
  for (var i = 1; i < 29; i++) {
    final depth = i * i / 841;
    final wobble = math.sin(i * 17.3 + time * 1.35);
    final x = moon.dx + wobble * (3 + 13 * depth);
    final length = 4 + i % 5 + depth * 11;
    final alpha = (92 * (1 - depth) * (1 - .5 * wobble)).round();
    block(
      x - length / 2,
      horizon + water * depth,
      length,
      1,
      tint.withAlpha(alpha),
    );
  }
  for (var i = 1; i < 97; i++) {
    final depth = (i * .65559) % 1;
    final phase = math.sin(i * 4.23 + time * 1.48);
    final x = (i * i * .11697 % 1) * w + 3 * phase;
    final y = horizon + water * depth * depth;
    final len = 2 + (i % 11) * (1 + depth);
    final alpha = (28 + 15 * phase - 10 * depth).round();
    final wave = i.isEven ? const Color(0xff5aceea) : const Color(0xff01102b);
    block(x, y, len, 1, wave.withAlpha(alpha));
    if (i % 5 == 0 && depth > .38) {
      final foam = tint.withAlpha(alpha * 3);
      block(x + 3, y - 1, 4 + phase * 2, 1, foam);
      block(x + 9, y, 2, 1, foam);
    }
  }

  if (frost > 0) {
    final ice = Color.fromARGB((184 * frost).round(), 116, 177, 227);
    for (final (u, depth, length) in const [
      (.17, .13, 9),
      (.86, .17, 6),
      (.04, .29, 14),
      (.12, .34, 5),
      (.91, .42, 18),
    ]) {
      final x = w * u + 3 * math.sin(time * .23 + u * 17);
      final y = horizon + water * depth;
      block(x + 1, y + 1, length - 2, 1, ice);
      block(x, y, length, 1, snow);
      if (length > 8) block(x + 2, y - 1, length * .55, 1, snow);
    }
  }

  final shade = Gradient.radial(
    Offset(origin.dx, size.height * .50),
    size.longestSide * .77,
    const [Color(0x00000000), Color(0x09010618), Color(0xa0040a1e)],
    const [0, .46, 1],
  );
  canvas
    ..restore()
    ..drawRect(Offset.zero & size, paint..shader = shade);
  shade.dispose();
}

// A soft band along the bottom and long streaks fading up into the sky.
void _aurora(Canvas canvas, double w, double h, double time, double frost) {
  const steps = 108;
  final points = Float32List((steps + 1) * 4);
  final colors = Int32List((steps + 1) * 2);
  final pen = Paint();
  void drawStrip() {
    final strip =
        Vertices.raw(VertexMode.triangleStrip, points, colors: colors);
    canvas.drawVertices(strip, BlendMode.dst, pen);
    strip.dispose();
  }

  for (final (phase, rgb, strength) in const [
    (1.2, 0x729fff, 68),
    (0.0, 0x65f7de, 152),
  ]) {
    for (var i = 0; i <= steps; i++) {
      final u = i / steps;
      final fold = math.sin(8 * u + phase - time * .12);
      final ripple = math.sin(21 * u + phase + time * .21);
      final x = w * u * .72;
      final y = h * (.33 + .12 * fold + .035 * ripple - .18 * u - .09 * phase);
      final light = 1 - (u - .3).abs() / .7;
      final ray = math.sin(i * 2.1 + time * .47);
      final alpha = strength * frost * light * (.8 + .12 * ripple + .08 * ray);
      points[4 * i] = x - 2;
      points[4 * i + 1] = y - h * (.33 + .09 * fold + .05 * ray);
      points[4 * i + 2] = x;
      points[4 * i + 3] = y;
      colors[2 * i + 1] = (alpha.round() << 24) | rgb;
    }
    drawStrip();
    // Keep the same coloured edge and taper to transparent just below it.
    for (var i = 0; i <= steps; i++) {
      points[4 * i] = points[4 * i + 2];
      points[4 * i + 1] = points[4 * i + 3] + h * .08;
    }
    drawStrip();
  }
}
