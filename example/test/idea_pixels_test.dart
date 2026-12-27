import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/renderer.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/textures.dart';

const _side = 160;
const _size = Size.square(160);

int _different(Uint8List a, Uint8List b) {
  var count = 0;
  for (var i = 0; i < a.length; i += 4) {
    if (a[i] != b[i] ||
        a[i + 1] != b[i + 1] ||
        a[i + 2] != b[i + 2] ||
        a[i + 3] != b[i + 3]) {
      count++;
    }
  }
  return count;
}

int _covered(Uint8List pixels) {
  var count = 0;
  for (var i = 3; i < pixels.length; i += 4) {
    if (pixels[i] > 0) count++;
  }
  return count;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The temple has its own renderer and separate shadow tests.
  final effects = Idea.values.where((idea) => idea.subject != Subject.temple);
  final renderers = <Subject, IdeaRenderer>{};
  setUpAll(() async {
    for (final subject in effects.map((idea) => idea.subject).toSet()) {
      renderers[subject] = await IdeaRenderer.load(subject);
    }
  });
  tearDownAll(() {
    for (final renderer in renderers.values) {
      renderer.dispose();
    }
  });

  // Draw just the stack. Background art and particles cannot make an
  // invisible shader or an unchanged material pass these assertions.
  Future<Uint8List> pixels(Scene scene, {double repair = 1}) async {
    final recorder = PictureRecorder();
    renderers[scene.idea.subject]!.draw(
      Canvas(recorder),
      scene,
      Projection(_size, scene),
      repair: repair,
    );
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(_side, _side);
      try {
        return Uint8List.sublistView((await image.toByteData())!);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  test('each preset produces a distinct visible model over transparency',
      () async {
    final rendered = <Idea, Uint8List>{};
    for (final idea in effects) {
      final frame = await pixels(Scene(idea));
      expect(
        _covered(frame),
        inInclusiveRange(500, _side * _side ~/ 2),
        reason: idea.title,
      );
      for (final other in rendered.entries) {
        expect(
          _different(other.value, frame),
          greaterThan(300),
          reason: '${other.key.title} and ${idea.title}',
        );
      }
      rendered[idea] = frame;
    }
  });

  test('the rotating beam and moving scan shade stationary models', () async {
    for (final idea in [Idea.watch, Idea.scan]) {
      final scene = Scene(idea);
      final initial = await pixels(scene);
      scene.time = 1.2;
      final later = await pixels(scene);
      expect(_different(initial, later), greaterThan(100), reason: idea.title);
    }
  });

  test('opening the shell and fading the ribs reveals the heart', () async {
    final scene = Scene(Idea.anatomy)
      ..yaw = 0
      ..pitch = 1
      ..a = 0
      ..b = 1;
    final closed = await pixels(scene);
    scene.a = 1;
    final skeleton = await pixels(scene);
    scene.b = 0;
    final organs = await pixels(scene);
    expect(_different(closed, skeleton), greaterThan(500));
    expect(_different(skeleton, organs), greaterThan(100));

    // Look down through the spine at the pink heart. Its blue channel
    // exceeds green, while shell plates and bone are warm gold and ivory.
    final point = Projection(_size, scene).project(43.5, 48.5, 14);
    final i = 4 * (point.dy.floor() * _side + point.dx.floor());
    expect(closed[i + 1], greaterThan(closed[i + 2]));
    expect(skeleton[i + 1], greaterThan(skeleton[i + 2]));
    expect(organs[i + 2], greaterThan(organs[i + 1]));
  });

  test('a picked cut changes the shell and full repair restores every pixel',
      () async {
    final scene = Scene(Idea.carve);
    final view = Projection(_size, scene);
    final tap = view.project(55.5, 48.5, 34);
    final original = await pixels(scene);
    final turtle = renderers[Subject.turtle]!.texture;
    expect(scene.carve(turtle, tap, view), isTrue);
    final cut = await pixels(scene);
    final i = 4 * (tap.dy.floor() * _side + tap.dx.floor());
    expect(
      cut.sublist(i, i + 4),
      isNot(orderedEquals(original.sublist(i, i + 4))),
    );
    expect(_different(original, cut), greaterThan(100));
    expect(_different(original, await pixels(scene, repair: 0)), 0);
  });

  test('scrubbing the printer builds a car and the ember front erases it',
      () async {
    final build = Scene(Idea.print)
      ..a = 0
      ..b = 0;
    expect(_covered(await pixels(build)), 0);
    build.a = 1;
    expect(_covered(await pixels(build)), greaterThan(1000));
    final burn = Scene(Idea.ember)..a = 0;
    expect(_covered(await pixels(burn)), greaterThan(1000));
    burn.a = 1;
    expect(_covered(await pixels(burn)), 0);
  });
}
