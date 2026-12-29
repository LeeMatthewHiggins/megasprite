import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

enum _Joint { wrist, tool }

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('directions wrap clockwise from +X and break ties clockwise', () {
    final look = SpriteDirections.single(['E', 'S', 'W', 'N']);
    expect(look.sample(0), 'E');
    expect(look.sample(math.pi / 4 - 1e-8), 'E');
    expect(look.sample(math.pi / 4), 'S');
    expect(look.sample(math.pi), 'W');
    expect(look.sample(-math.pi / 2), 'N');
    expect(look.sample(-math.pi / 4), 'E');
    expect(look.sample(9 * math.pi / 2), 'S');
    expect(look.sample(-8 * math.pi), 'E');
  });

  test('eight-way boundaries choose the next pose on either side of zero', () {
    final look = SpriteDirections.single(List.generate(8, (i) => i));
    for (var i = -8; i < 8; i++) {
      final boundary = (2 * i + 1) * math.pi / 8;
      expect(look.sample(boundary - 1e-8), i % 8);
      expect(look.sample(boundary), (i + 1) % 8);
    }
  });

  test('one phase can drive different frame counts and independent actors', () {
    final rows = [
      ['near', 'far'],
      ['a', 'b', 'c', 'd'],
    ];
    final steps = SpriteDirections(rows);
    rows.first.clear();
    rows.clear();
    expect(steps.sample(0, phase: .75), 'far');
    expect(steps.sample(math.pi, phase: .75), 'd');
    expect(steps.sample(math.pi, phase: -.25), 'd');
    expect(steps.sample(math.pi, phase: -double.minPositive), 'd');
    expect(steps.sample(math.pi, phase: 1.25), 'b');
    expect(steps.sample(0, phase: 1.25), 'near');
    expect(steps.sample(0, phase: 1), 'near');
    expect(steps.sample(math.pi, phase: double.maxFinite), 'a');
  });

  test('plain 2D clips keep timing, page and sprite trim metadata', () {
    const frame = AnimatedSpriteFrame(
      pageIndex: 2,
      durationMs: 200,
      sprite: Sprite(
        rect: Rect.fromLTWH(0, 0, 5, 3),
        sourceRect: Rect.fromLTWH(6, 9, 3, 5),
        trimOffsetY: 3,
        rotated: true,
      ),
    );
    final walk = SpriteDirections([
      [frame],
    ]);
    expect(walk.sample(-40, phase: .5), same(frame));
  });

  test('empty rows and non-finite angles and phases fail early', () {
    expect(() => SpriteDirections<int>([]), throwsArgumentError);
    expect(
      () => SpriteDirections<int>([
        [1],
        [],
      ]),
      throwsArgumentError,
    );
    expect(() => SpriteDirections<int>.single([]), throwsArgumentError);
    final poses = SpriteDirections.single([1]);
    for (final value in [
      double.nan,
      double.infinity,
      double.negativeInfinity,
    ]) {
      expect(() => poses.sample(value), throwsArgumentError);
      expect(() => poses.sample(0, phase: value), throwsArgumentError);
    }
  });

  test('a shared anchor set is stable under uniform or reflected scaling', () {
    final points = {_Joint.wrist: const Offset(8, 24)};
    final anchors = SpriteAnchors(pivot: const Offset(4, 20), points: points);
    points.clear();
    expect(anchors.points.clear, throwsUnsupportedError);
    final pose = anchors.place(scale: 2, position: const Offset(9, 8));
    expect(pose.anchor(_Joint.wrist), const Offset(17, 16));
    final reflected = anchors.place(scale: -1, scaleY: 1);
    expect(reflected.anchor(_Joint.wrist), const Offset(-4, 4));
    expect(() => pose.anchor(_Joint.tool), throwsArgumentError);
  });

  test('attachments line up with transformed pixels on a translated canvas',
      () async {
    const boots = Offset(42, 84);
    const hand = Offset(45, 80);
    final anchors = SpriteAnchors(
      pivot: boots,
      points: {'hand': hand, 'boots': boots},
    );
    final pose = anchors.place(
      position: const Offset(8, 4),
      rotation: math.pi / 2,
      scale: 2,
      scaleY: 3,
    );
    final recorder = PictureRecorder();
    const origin = Offset(4, 8);
    final canvas = Canvas(recorder)..translate(origin.dx, origin.dy);
    final before = canvas.getTransform();
    pose.paint(canvas, (c) {
      c.drawCircle(hand, 1, Paint()..color = const Color(0xff00ff00));
    });
    expect(canvas.getTransform(), orderedEquals(before));
    expect(pose.anchor('boots'), pose.position);
    final tip = pose.anchor('hand');
    expect(tip.dx, closeTo(20, 1e-6));
    expect(tip.dy, closeTo(10, 1e-6));
    final picture = recorder.endRecording();
    addTearDown(picture.dispose);
    final image = await picture.toImage(32, 32);
    addTearDown(image.dispose);
    final data = (await image.toByteData())!;
    int pixel(Offset p) =>
        data.getUint32(4 * (p.dy.round() * image.width + p.dx.round()));
    expect(pixel(origin + tip), 0x00ff00ff);
    expect(pixel(tip), 0);
  });

  test('rejects invalid anchors and transforms and restores after errors', () {
    const bad = Offset(double.infinity, double.nan);
    expect(() => SpriteAnchors(points: {'tip': bad}), throwsArgumentError);
    expect(
      () => SpriteAnchors<String>(pivot: bad, points: {}),
      throwsArgumentError,
    );
    final anchors = SpriteAnchors(points: {'tip': Offset.zero});
    expect(() => anchors.place(position: bad), throwsArgumentError);
    expect(() => anchors.place(scale: double.nan), throwsArgumentError);
    expect(() => anchors.place(scaleY: double.infinity), throwsArgumentError);
    expect(() => anchors.place(rotation: double.nan), throwsArgumentError);
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final before = canvas.getTransform();
    final pose = anchors.place(scale: 4, rotation: .5);
    expect(
      () => pose.paint(canvas, (_) => throw StateError('failed')),
      throwsStateError,
    );
    expect(canvas.getTransform(), orderedEquals(before));
    recorder.endRecording().dispose();
  });
}
