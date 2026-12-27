import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite_example/ideas/coast.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/renderer.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/textures.dart';

/// Gallery order is independent of the shader's mode numbers.
const galleryOrder = [
  Idea.shadows,
  Idea.watch,
  Idea.jelly,
  Idea.frost,
  Idea.blueprint,
  Idea.scatter,
  Idea.hologram,
  Idea.anatomy,
  Idea.carve,
  Idea.scan,
  Idea.print,
  Idea.ember,
];

/// The same painting path produces live scenes and the thumbnail sheet.
void paintStage(
  Canvas canvas,
  Size size,
  Scene scene, {
  IdeaRenderer? renderer,
  LightVolume? volume,
  double repair = 1,
  bool thumbnail = false,
}) {
  if (size.isEmpty) return;
  final view = Projection(size, scene, thumbnail: thumbnail);
  final scale = view.scale;
  final origin = view.origin;
  final idea = scene.idea;
  canvas
    ..save()
    ..clipRect(Offset.zero & size);
  if (idea == Idea.watch ||
      idea == Idea.jelly ||
      idea == Idea.frost ||
      idea == Idea.scatter) {
    final night = switch (idea) {
      Idea.watch => scene.b,
      Idea.jelly => .07,
      Idea.frost => .78,
      _ => .38,
    };
    paintCoast(
      canvas,
      size,
      origin,
      scale,
      scene.time,
      night,
      winter: idea == Idea.frost ? scene.a : 0,
    );
    _waves(canvas, view, scene.time);
    if (idea == Idea.frost) {
      _snow(canvas, size, view, scene, near: false);
      _chimney(canvas, view, scene.time);
    }
    if (idea == Idea.watch || idea == Idea.frost) {
      _lampBeam(canvas, view, scene, false);
    }
  } else {
    _backdrop(canvas, size, scene, view);
    if (idea == Idea.blueprint) _buildPlane(canvas, view, scene);
    if (idea == Idea.hologram) _projector(canvas, view, scene);
  }
  if (idea == Idea.shadows) {
    volume?.draw(canvas, scene, view);
    for (var i = 0; i < scene.lampCount && !scene.inspectingMaterial; i++) {
      final light = scene.lamps[i];
      final p = scene.lampPosition(i);
      final lamp = view.project(p.dx, p.dy, light.z - .5);
      _glow(canvas, lamp, scale * 15, light.colour.withAlpha(155));
      _star(canvas, lamp, scale, light.colour);
      if (scene.lampCount > 1 && i == scene.activeLamp) {
        canvas.drawCircle(
          lamp,
          scale * 4.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = light.colour,
        );
      }
    }
  } else {
    renderer?.draw(canvas, scene, view, repair: repair);
    if (idea == Idea.watch || idea == Idea.frost) {
      _lampBeam(canvas, view, scene, true);
    }
    if (idea == Idea.frost) _snow(canvas, size, view, scene, near: true);
    if (idea == Idea.scatter) _fragments(canvas, view, scene);
  }
  canvas.restore();
}

// Align the drafting grid with the seam in blueprint() in ideas.frag.
void _buildPlane(Canvas canvas, Projection view, Scene scene) {
  final z = scene.a * 51 - 2;
  if (z < 0 || z > 47) return;
  final pen = Paint()..strokeWidth = view.scale * .15;
  for (var i = 8.0; i <= 88; i += 8) {
    pen.color =
        i == 8 || i == 88 ? const Color(0x9687faff) : const Color(0x3357efff);
    canvas
      ..drawLine(view.project(i, 8, z), view.project(i, 88, z), pen)
      ..drawLine(view.project(8, i, z), view.project(88, i, z), pen);
  }
  for (final x in [8.0, 88.0]) {
    for (final y in [8.0, 88.0]) {
      canvas.drawCircle(
        view.project(x, y, z),
        view.scale * .7,
        pen..color = const Color(0xffb6ffff),
      );
    }
  }
}

void _projector(Canvas canvas, Projection view, Scene scene) {
  canvas
    ..save()
    ..translate(view.origin.dx, view.origin.dy)
    ..scale(view.scale, view.scale * view.pitch);
  _glow(canvas, Offset.zero, 52, const Color(0x883d78ef));
  final pen = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .3
    ..color = const Color(0x9e5fbcff);
  canvas.drawCircle(Offset.zero, 42, pen);
  for (var i = 0; i < 12; i++) {
    final a = i * math.pi / 6 + scene.time * .23;
    pen.color = i.isEven ? const Color(0xf48cfbff) : const Color(0x95685ef8);
    canvas.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: 44),
      a,
      .36,
      false,
      pen,
    );
  }
  canvas.restore();
}

// Scrubbing determines both the advancing front and the ballistic debris.
// The two emitters follow the tower and the shorter, wider island base.
void _fragments(Canvas canvas, Projection view, Scene scene) {
  final pen = Paint()..isAntiAlias = false;
  for (var i = 1; i <= 360; i++) {
    final tower = i % 3 == 0;
    final angle = i * 2.4;
    final radius = (tower ? 7 : 35) * math.sqrt((i * .618) % 1);
    final x = (tower ? 54 : 48) + math.cos(angle) * radius;
    final y = (tower ? 39 : 48) + math.sin(angle) * radius * .8;
    final z = (tower ? 9 : 0) + (i * .7157 % 1) * (tower ? 38 : 11);
    final offset = (x - 48) * .58 - (y - 48) * .34 + z * .88;
    final t = (scene.a * 133 - 67 + offset) / 29;
    if (t <= 0 || t >= 1) continue;
    final drift = scene.b * t;
    final p = view.project(
      x + 43 * drift * math.sin(17 * angle),
      y + 31 * drift * math.cos(11 * angle),
      z + drift * (60 - 33 * t),
    );
    final w = (1.7 - t) * view.scale * (.4 + i % 5 * .17);
    pen.color = Color.lerp(
      const Color(0xfffff6a7),
      const Color(0x00ff3710),
      t,
    )!;
    canvas.drawRect(Rect.fromCenter(center: p, width: w, height: w), pen);
  }
}

void _glow(
  Canvas canvas,
  Offset p,
  double radius,
  Color color, {
  BlendMode blend = BlendMode.srcOver,
}) {
  final shader = Gradient.radial(p, radius, [color, color.withAlpha(0)]);
  canvas.drawCircle(
    p,
    radius,
    Paint()
      ..blendMode = blend
      ..shader = shader,
  );
  shader.dispose();
}

// Small flakes pass behind the island. Larger ones cross the foreground.
void _snow(
  Canvas canvas,
  Size size,
  Projection view,
  Scene scene, {
  required bool near,
}) {
  if (scene.a == 0) return;
  final time = scene.time;
  final paint = Paint()..isAntiAlias = false;
  final count = near ? 90 : 180;
  for (var i = 1; i <= count; i++) {
    final opacity = (scene.a * count - i + 1).clamp(0.0, 1.0);
    if (opacity == 0) break;
    final depth = (near ? .5 : 0) + (i * .821 % 1) * .5;
    final gust = math.sin(i + time * .94) + .6 * math.sin(time * 1.5);
    final x = (i * .761 + depth * (.043 * time + .025 * gust)) % 1;
    final y = (i * i * .4341 + time * (.043 + .14 * depth)) % 1;
    final r = math.max<double>(1, view.scale * (.18 + .52 * depth * depth));
    final center = Offset(x * size.width, y * size.height);
    final alpha = (opacity * (56 + 147 * depth)).round();
    paint.color = Color.fromARGB(alpha, 228, 243, 255);
    canvas.drawRect(
      Rect.fromCenter(center: center, width: r, height: r),
      paint,
    );
    if (near && i % 11 == 0) {
      paint.color = paint.color.withAlpha(alpha ~/ 2);
      canvas
        ..drawRect(
          Rect.fromCenter(center: center, width: 3 * r, height: r),
          paint,
        )
        ..drawRect(
          Rect.fromCenter(center: center, width: r, height: 3 * r),
          paint,
        );
    }
  }
}

void _chimney(Canvas canvas, Projection view, double time) {
  final paint = Paint()..isAntiAlias = false;
  final chimney = view.project(29.5, 46.5, 21);
  for (var i = 0; i < 10; i++) {
    final t = (i / 10 + time * .23) % 1;
    final rise = Offset(8 * t * t + t * math.sin(time * 2 - t * 8), -13 * t);
    final r = view.scale * (1.4 + 2.3 * t);
    paint.color = Color.fromARGB((102 * (1 - t)).round(), 190, 204, 233);
    canvas.drawRect(
      Rect.fromCenter(
        center: chimney + rise * view.scale,
        width: r,
        height: r,
      ),
      paint,
    );
  }
}

void _star(
  Canvas canvas,
  Offset p,
  double s, [
  Color tint = const Color(0xffffe591),
]) {
  final paint = Paint()..color = tint;
  canvas
    ..drawCircle(p, 1.7 * s, paint)
    ..drawRect(Rect.fromCenter(center: p, width: s * .6, height: s * 7), paint)
    ..drawRect(Rect.fromCenter(center: p, width: s * 7, height: s * .6), paint)
    ..drawCircle(p, s * 1.25, paint..color = const Color(0xffffffe4));
}

// Atmospheric scattering is drawn on the far or near side of the tower.
// In Night watch the same direction also lights the model.
void _lampBeam(Canvas canvas, Projection view, Scene scene, bool front) {
  final winter = scene.idea == Idea.frost;
  final angle = (winter ? .5 * scene.lamp : scene.lamp) + view.yaw;
  final forward = math.sin(angle);
  final source = view.project(54, 39, 38);
  final scale = view.scale;
  final tint = winter ? const Color(0xffffbf69) : scene.lamps.first.colour;
  if (front == (forward > 0)) {
    final vector =
        Offset(math.cos(angle), forward * view.pitch + (winter ? .08 : .15));
    final direction = vector.direction;
    final radius = scale * 118 * vector.distance.clamp(.56, 1.0);
    final aperture = (winter ? .115 : .08 + scene.spread * .4) /
        vector.distance.clamp(.52, 1.0);
    final center = Offset.fromDirection(direction, radius);
    canvas
      ..save()
      ..translate(source.dx, source.dy);
    for (final (width, opacity) in [(1.0, 0x51), (.66, 0x31), (.29, 0x24)]) {
      final ray = Gradient.linear(Offset.zero, center, [
        tint.withAlpha(winter ? opacity ~/ 2 : opacity),
        tint.withAlpha(0),
      ]);
      final path = Path()
        ..lineTo(
          Offset.fromDirection(direction - aperture * width, radius).dx,
          Offset.fromDirection(direction - aperture * width, radius).dy,
        )
        ..lineTo(
          Offset.fromDirection(direction + aperture * width, radius).dx,
          Offset.fromDirection(direction + aperture * width, radius).dy,
        )
        ..close();
      canvas.drawPath(path, Paint()..shader = ray);
      ray.dispose();
    }
    canvas.restore();
  }
  if (front) {
    if (winter) {
      _glow(
        canvas,
        source,
        scale * 15,
        const Color(0x65ff9d42),
        blend: BlendMode.screen,
      );
      _glow(
        canvas,
        source,
        scale * 5.5,
        const Color(0x94ffaf42),
        blend: BlendMode.screen,
      );
    } else {
      _glow(canvas, source, scale * 13, tint.withAlpha(145));
      _star(canvas, source, scale * .83, tint);
    }
  }
}

void _waves(Canvas canvas, Projection view, double t) {
  final pen = Paint()..style = PaintingStyle.stroke;
  canvas
    ..save()
    ..translate(view.origin.dx, view.origin.dy)
    ..scale(view.scale, view.scale * view.pitch)
    ..rotate(view.yaw);
  for (var i = 0; i < 3; i++) {
    final k = (i / 3 + t * .15) % 1;
    final ring = Rect.fromCenter(
      center: Offset.zero,
      width: 78 + 24 * k,
      height: 64 + 24 * k,
    );
    pen
      ..color = Color.fromARGB((90 * (1 - k)).round(), 105, 221, 252)
      ..strokeWidth = 1 - k * .5;
    for (var j = 0; j < 9; j++) {
      canvas.drawArc(
        ring,
        j * .7 + i * .2,
        .13 + .12 * math.sin(i + j * 2),
        false,
        pen,
      );
    }
  }
  canvas.restore();
}

void _backdrop(Canvas canvas, Size size, Scene scene, Projection view) {
  final subject = scene.idea.subject;
  final sea = subject == Subject.turtle || subject == Subject.temple;
  final t = scene.time;
  final scan = scene.idea == Idea.scan;
  final hot = scene.idea == Idea.ember;
  final w = size.width;
  final h = size.height;
  final center = Offset(.5 * w, .42 * h);
  final colors = switch (scene.idea) {
    Idea.shadows => [const Color(0xff135057), const Color(0xff08162a)],
    Idea.scan => [const Color(0xff143456), const Color(0xff050f22)],
    Idea.ember => [const Color(0xff572332), const Color(0xff150f20)],
    Idea.print => [const Color(0xff193e70), const Color(0xff07142d)],
    Idea.blueprint => [const Color(0xff174488), const Color(0xff050f30)],
    Idea.hologram => [const Color(0xff30195a), const Color(0xff070923)],
    _ => [const Color(0xff116271), const Color(0xff04172e)],
  };
  final sky = Gradient.radial(center, math.max(w * .62, h * .71), colors);
  final pen = Paint()..shader = sky;
  canvas.drawRect(Offset.zero & size, pen);
  pen.shader = null;
  sky.dispose();
  if (sea && !scan) {
    // Broken caustic rays and suspended particles in the water.
    for (var i = 0; i < 9; i++) {
      final x = ((i * .382 + .08) % 1 + math.sin(t * .27 + i) * .03) * w;
      final length = (.35 + i % 3 * .16) * h;
      final delta = (.22 + i % 4 * .03) * length;
      final path = Path()
        ..moveTo(x, 0)
        ..relativeLineTo(w * (.017 + i % 3 * .011), 0)
        ..lineTo(x - delta + length * .12, length)
        ..lineTo(x - delta, length)
        ..close();
      final light = Gradient.linear(Offset(x, 0), Offset(x, length), const [
        Color(0x1458dfde),
        Color(0x0058dfde),
      ]);
      canvas.drawPath(path, pen..shader = light);
      pen.shader = null;
      light.dispose();
    }
  } else {
    canvas
      ..save()
      ..translate(view.origin.dx, view.origin.dy)
      ..scale(view.scale, view.scale * view.pitch)
      ..rotate(view.yaw);
    pen
      ..color = hot ? const Color(0x20ff7052) : const Color(0x2635b2ff)
      ..strokeWidth = .16;
    for (var i = -25; i <= 25; i++) {
      final v = i * 10.0;
      canvas
        ..drawLine(Offset(-260, v), Offset(260, v), pen)
        ..drawLine(Offset(v, -260), Offset(v, 260), pen);
    }
    canvas.restore();
  }
  for (var i = 1; i < 68; i++) {
    final x = ((i * .7347 + .009 * math.sin(i * 1.3 + t)) % 1) * w;
    final y = (i * .4685 - t * (hot ? .093 : .013) * (1 + i % 4 * .28)) % 1 * h;
    final a =
        (24 + (hot ? 130 : 65) * (.5 + .5 * math.sin(i * 7 + t * 1.8))).round();
    final r = (.24 + i % 3 * .16) * view.scale;
    pen.color = hot
        ? Color.fromARGB(a, 255, 155, 72)
        : Color.fromARGB(a, 139, 232, 251);
    if (subject != Subject.roadster || hot) {
      canvas.drawRect(Rect.fromLTWH(x, y, r, hot ? r * 1.9 : r), pen);
    }
  }
  final ground = view.origin;
  final shadow = Gradient.radial(
    Offset.zero,
    50,
    const [Color(0xce041024), Color(0x00041024)],
  );
  canvas
    ..save()
    ..translate(ground.dx, ground.dy)
    ..scale(view.scale, view.scale * view.pitch)
    ..rotate(view.yaw)
    ..scale(1, subject == Subject.roadster ? .55 : .85)
    ..drawCircle(Offset.zero, 50, pen..shader = shadow)
    ..restore();
  shadow.dispose();
}
