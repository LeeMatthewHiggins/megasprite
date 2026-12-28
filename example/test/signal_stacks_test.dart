import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/signal/island.dart';
import 'package:megasprite_example/signal/models.dart';
import 'package:megasprite_example/signal/terrain.dart';

Future<Uint8List> _render(int side, void Function(Canvas) paint) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)
    ..clipRect(Rect.fromLTWH(0, 0, side * 1.0, side * 1.0));
  paint(canvas);
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(side, side);
    try {
      return (await image.toByteData())!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

Future<Set<int>> _grass(Terrain terrain, double angle) async {
  // Frame a 2,400-unit square around the map, including open sea on all sides.
  final pixels = await _render(480, (c) {
    c
      ..translate(240, 240)
      ..scale(.2)
      ..rotate(angle)
      ..translate(-Island.width / 2, -Island.height / 2)
      ..rotate(-angle);
    terrain.paint(c, 1, angle);
  });
  final grass = <int>{};
  for (var i = 0; i < pixels.length; i += 4) {
    if (pixels[i + 3] != 255) fail('Unfilled ocean at pixel ${i ~/ 4}');
    // Yellow-green foliage, excluding both blue-green surf and sandy paths.
    if (pixels[i + 1] > pixels[i] && pixels[i] > pixels[i + 2]) {
      grass.add(i ~/ 4);
    }
  }
  return grass;
}

const _tile = 160;
const _anchor = Offset(80, 88);

// Look at the same southern headland from land and from the sea. Turning
// the camera over the plateau should hide the exposed sandstone face.
Future<int> _sandstonePixels(Terrain terrain, double angle) async {
  final pixels = await _render(96, (c) {
    c
      ..translate(48, 48)
      ..rotate(angle)
      ..translate(-409, -735)
      ..rotate(-angle);
    terrain.paint(c, 0, angle);
  });
  var count = 0;
  for (var k = 0; k < pixels.length; k += 4) {
    final red = pixels[k];
    final green = pixels[k + 1];
    if (red > green * 1.45 && red > 100 && green < 160) count++;
  }
  return count;
}

Future<Set<int>> _silhouette(
  FieldModels models,
  Model kind,
  double angle, {
  double elevation = 0,
}) async {
  final pixels = await _render(_tile, (c) {
    models.prop(
      c,
      kind,
      _anchor,
      rotation: angle,
      elevation: elevation,
    );
  });
  // Ignore the translucent shadow so rotating it alone cannot pass the test.
  return {
    for (var i = 0; i < pixels.length; i += 4)
      if (pixels[i + 3] > 200) i ~/ 4,
  };
}

// Record all four shadows in one readback. Undo just the camera rotation on
// the canvas so every mask is measured in the same island coordinates.
Future<List<Set<int>>> _shadowMasks(FieldModels models, double angle) async {
  const cell = 288;
  const side = 2 * cell;
  final pixels = await _render(side, (c) {
    const props = [Model.palm, Model.relay, Model.grenade];
    for (var i = 0; i < 4; i++) {
      c
        ..save()
        ..translate((i % 2 + .5) * cell, (i ~/ 2 + .5) * cell)
        ..rotate(-angle);
      if (i < props.length) {
        models.prop(
          c,
          props[i],
          Offset.zero,
          yaw: .42,
          rotation: angle,
          elevation: props[i] == Model.grenade ? 36 : 0,
          pass: StackPass.shadow,
        );
      } else {
        models.soldier(
          c,
          Offset.zero,
          heading: -.72,
          enemy: false,
          stride: .8,
          muzzle: 0,
          flash: 0,
          rotation: angle,
          pass: StackPass.shadow,
        );
      }
      c.restore();
    }
  });
  final masks = List.generate(4, (_) => <int>{});
  for (var i = 0; i < side * side; i++) {
    if (pixels[4 * i + 3] < 128) continue;
    final index = 2 * (i ~/ side ~/ cell) + i % side ~/ cell;
    masks[index].add(i);
  }
  return masks;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const timeout = Timeout(Duration(seconds: 45));

  test(
    'the beach climbs inland and the rotating island fills the sea',
    () async {
      final models = await FieldModels.load();
      addTearDown(models.dispose);
      final island = await Island.load();
      final terrain = await Terrain.load(models, island);
      addTearDown(terrain.dispose);
      final elevation = terrain.relief.elevation;
      final inland = elevation(island.relays.first);
      expect(inland, isPositive);
      expect(elevation(island.landing), 0);
      expect(
        elevation(island.landing.translate(114, 0)),
        inExclusiveRange(0, inland),
      );
      expect(
        terrain.details.map((p) => p.kind),
        containsAll([Model.fern, Model.flowers, Model.shingle, Model.reef]),
      );
      for (final detail in terrain.details) {
        expect(
          island.inside(detail.pos),
          detail.kind != Model.reef,
          reason: '${detail.kind.name} at ${detail.pos}',
        );
      }

      final north = await _grass(terrain, 0);
      final turned = await _grass(terrain, .81);
      expect(north.length, greaterThan(1000));
      expect(turned.length, greaterThan(1000));
      expect(turned.difference(north).length, greaterThan(turned.length ~/ 5));

      final exposed = await _sandstonePixels(terrain, 0);
      final hidden = await _sandstonePixels(terrain, math.pi);
      expect(exposed, greaterThan(500));
      expect(hidden, lessThan(exposed ~/ 3));
    },
    timeout: timeout,
  );

  test(
    'shadows stay fixed on the island throughout a full camera turn',
    () async {
      final models = await FieldModels.load();
      addTearDown(models.dispose);
      const names = ['palm', 'relay', 'airborne grenade', 'scout'];
      final north = await _shadowMasks(models, 0);
      for (final (i, mask) in north.indexed) {
        expect(mask.length, greaterThan(100), reason: names[i]);
      }
      for (var turn = 1; turn <= 16; turn++) {
        final rotated = await _shadowMasks(models, turn * math.pi / 8);
        for (final (i, mask) in rotated.indexed) {
          final shared = north[i].intersection(mask).length;
          final union = north[i].length + mask.length - shared;
          // Tolerate a few edge pixels of rasterization drift.
          expect(
            shared / union,
            greaterThan(.98),
            reason: '${names[i]} at ${turn * 22.5}°',
          );
        }
      }
    },
    timeout: timeout,
  );

  test(
    'each detail changes profile and a thrown grenade clears the ground',
    () async {
      final models = await FieldModels.load();
      addTearDown(models.dispose);
      for (final kind in Model.values.where((m) => m.radius == 0)) {
        final front = await _silhouette(models, kind, 0);
        final turned = await _silhouette(models, kind, .91);
        expect(front.length, greaterThan(25), reason: kind.name);
        expect(turned.length, greaterThan(25), reason: kind.name);
        expect(
          turned.difference(front).length,
          greaterThan(3),
          reason: kind.name,
        );
      }
      final flying = await _silhouette(models, Model.grenade, 0, elevation: 36);
      expect(flying, isNotEmpty);
      expect(flying.every((i) => i ~/ _tile < _anchor.dy - 20), isTrue);
    },
    timeout: timeout,
  );
}
