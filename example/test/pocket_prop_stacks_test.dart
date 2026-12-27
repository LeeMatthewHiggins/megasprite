import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/pocket_rally/course.dart';
import 'package:megasprite_example/pocket_rally/prop_stacks.dart';
import 'package:megasprite_example/pocket_rally/props.dart';
import 'package:megasprite_example/pocket_rally/race.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final kind in PropKind.values) {
    test('${kind.name} has occupied slices and a changing profile', () async {
      const tile = 224;
      const columns = 6;
      const width = tile * columns;
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      for (var i = 0; i < kind.layers; i++) {
        canvas
          ..save()
          ..translate(
            i % columns * tile + tile / 2,
            i ~/ columns * tile + tile / 2,
          );
        kind.paintSlice(canvas, i);
        canvas.restore();
      }
      final picture = recorder.endRecording();
      final image =
          await picture.toImage(width, (kind.layers / columns).ceil() * tile);
      picture.dispose();
      final rgba = (await image.toByteData())!.buffer.asUint8List();
      image.dispose();
      final profiles = <int>{};
      for (var z = 0; z < kind.layers; z++) {
        var count = 0;
        final base = z % columns * tile + z ~/ columns * tile * width;
        for (var y = 0; y < tile; y++) {
          for (var x = 0; x < tile; x++) {
            if (rgba[(base + y * width + x) * 4 + 3] > 127) {
              if (x <= 3 || y <= 3 || x >= 220 || y >= 220) {
                fail('Clipped artwork at ($x, $y, $z)');
              }
              count++;
            }
          }
        }
        expect(count, isPositive, reason: 'Empty slice $z');
        profiles.add(count);
      }
      expect(profiles.length, greaterThan(1));
    });
  }

  const file = String.fromEnvironment('PROP_PREVIEW');
  if (file.isNotEmpty) {
    test('inspect both sets of projected props', () async {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      const pitch = .61;
      for (final course in [Course.breakfast, Course.studio]) {
        final atlas = await PropStacks.load(course);
        addTearDown(atlas.dispose);
        final race = Race(course);
        final y = course.desk ? 548.0 : 0.0;
        canvas.drawRect(
          Rect.fromLTWH(0, y, 990, 548),
          Paint()..color = Color(course.desk ? 0xff296b66 : 0xffedc68e),
        );
        final seen = <PropKind>{};
        for (final prop in course.props) {
          if (!seen.add(prop.kind)) continue;
          final i = seen.length - 1;
          final scale = 116 / prop.radius;
          canvas
            ..save()
            ..translate(165 + 330.0 * (i % 3), y + 169 + 270 * (i ~/ 3))
            ..scale(scale)
            ..save()
            ..scale(1, pitch)
            ..translate(-prop.center.dx, -prop.center.dy);
          atlas.shadow(canvas, prop);
          canvas.restore();
          atlas.draw(canvas, prop, race, Offset.zero, 0, pitch, night: false);
          canvas.restore();
        }
        expect(seen, hasLength(6));
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage(990, 1096);
      picture.dispose();
      final bytes = await image.toByteData(format: ImageByteFormat.png);
      image.dispose();
      await File(file).writeAsBytes(bytes!.buffer.asUint8List());
    });
  }
}
