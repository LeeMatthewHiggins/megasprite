import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/pocket_rally/models.dart';
import 'package:megasprite_example/stacks/renderer.dart';
import 'package:megasprite_example/stacks/sheets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final model in ToyCar.values) {
    test('${model.title} fills 24 registered slices inside its footprint',
        () async {
      final sheets = await StackSheets.bake(model);
      addTearDown(sheets.dispose);
      final bytes =
          (await sheets.atlas.image.toByteData())!.buffer.asUint8List();
      final tread = <(bool, bool)>{};
      final solid = <int>{};
      const plane = tileSize * tileSize;
      var paint = 0;
      expect(model.layers, 24);
      expect(model.step, 1);
      for (var z = 0; z < model.layers; z++) {
        final tile = sourceTile(z);
        var count = 0;
        for (var y = 0; y < tileSize; y++) {
          for (var x = 0; x < tileSize; x++) {
            final i =
                ((tile.top.toInt() + y) * sheetWidth + tile.left.toInt() + x) *
                    4;
            if (bytes[i + 3] == 0) continue;
            if (bytes[i + 3] != 255 || x < 10 || x >= 86 || y < 26 || y >= 70) {
              fail('Invalid voxel at ($x, $y, $z)');
            }
            solid.add(z * plane + y * tileSize + x);
            if (z == 0) {
              if ((y - 48).abs() < 10) fail('Body touching the ground');
              tread.add((x < 48, y < 48));
            }
            final rgb = (bytes[i] << 16) | (bytes[i + 1] << 8) | bytes[i + 2];
            if (rgb == model.paintColor.toARGB32() & 0xffffff) paint++;
            count++;
          }
        }
        expect(count, isPositive, reason: 'Empty slice $z');
      }
      expect(tread, hasLength(4));
      expect(paint, greaterThan(200));
      // Flood through shared faces. Each wing, wheel, pipe and accessory
      // must connect to the chassis even when its base is hidden in plan.
      final stack = [solid.first];
      solid.remove(stack.single);
      while (stack.isNotEmpty) {
        final cell = stack.removeLast();
        for (final d in const [1, -1, tileSize, -tileSize, plane, -plane]) {
          if (solid.remove(cell + d)) stack.add(cell + d);
        }
      }
      if (solid.isNotEmpty) {
        final i = solid.first;
        fail('${solid.length} floating voxels starting at '
            '(${i % tileSize}, ${i ~/ tileSize % tileSize}, ${i ~/ plane})');
      }
    });
  }

  const preview = String.fromEnvironment('POCKET_MODELS_PREVIEW');
  if (preview.isNotEmpty) {
    test('inspect racer silhouettes at three projection angles', () async {
      final program = await StackRenderer.loadProgram();
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder)
        ..drawColor(const Color(0xffd4bd91), BlendMode.src);
      for (final model in ToyCar.values) {
        final sheets = await StackSheets.bake(model);
        addTearDown(sheets.dispose);
        final renderer = StackRenderer(sheets, program);
        addTearDown(renderer.dispose);
        for (final (i, pitch) in [1.0, .71, .38].indexed) {
          final view = StackView(
            layers: model.layers,
            pitch: pitch,
            style: StackStyle.plain,
          );
          canvas
            ..save()
            ..translate(180 + i * 360.0, 115 + model.index * 240.0)
            ..scale(4)
            ..translate(0, view.lift(model) * 11.5);
          renderer.draw(canvas, view, i == 0 ? 0 : .43);
          canvas.restore();
        }
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage(1080, 960);
      picture.dispose();
      final bytes = await image.toByteData(format: ImageByteFormat.png);
      image.dispose();
      await File(preview).writeAsBytes(bytes!.buffer.asUint8List());
    });
  }
}
