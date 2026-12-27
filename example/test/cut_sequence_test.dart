import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/ideas/cut_sequence.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/scene.dart';

// Keep the lamps and camera still. Only a visible geometry or lighting
// change should count, independent of the moving benchmark trajectories.
Future<Uint32List> _render(List<Cut> cuts) async {
  final scene = Scene(Idea.shadows)..lampCount = 0;
  final volume = await LightVolume.load(cuts);
  try {
    final recorder = PictureRecorder();
    volume.draw(
      Canvas(recorder),
      scene,
      Projection(const Size.square(240), scene),
    );
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(240, 240);
      try {
        return Uint32List.sublistView((await image.toByteData())!);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  } finally {
    volume.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('each benchmark cycle makes four visible cuts and four exact undos',
      () async {
    expect(CutPattern.pillar.history(0), [pillarCut]);
    final intact = await _render([]);
    for (final pattern in CutPattern.values) {
      var previous = intact;
      for (var event = 0; event < 4; event++) {
        final edits = pattern.history(event);
        expect(edits, hasLength(event + 1));
        expect(edits.last.radius, pattern.radius);
        expect(pattern.history(7 - event), edits.take(event).toList());
        expect(pattern.history(event + 8), edits);
        final next = await _render(edits);
        var changed = 0;
        for (var i = 0; i < next.length; i++) {
          if (next[i] != previous[i]) changed++;
        }
        expect(changed, greaterThan(10), reason: '$pattern event $event');
        previous = next;
      }
    }
  });
}
