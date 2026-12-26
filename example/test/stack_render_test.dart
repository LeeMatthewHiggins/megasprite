import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/stacks/renderer.dart';
import 'package:megasprite_example/stacks/sheets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final model in StackModel.values) {
    test('${model.label} preserves atlas pixels and shades the final stack',
        () async {
      final sheets = await StackSheets.bake(model);
      addTearDown(sheets.dispose);
      final program = await StackRenderer.loadProgram();
      final renderer = StackRenderer(sheets, program);
      addTearDown(renderer.dispose);

      Future<Uint8List> pixels(
        StackStyle style, {
        bool crt = false,
        bool solo = false,
        int? count,
      }) async {
        final recorder = PictureRecorder();
        // Keep projected texel centres off exact nearest-neighbour ties.
        final canvas = Canvas(recorder)..translate(64, solo ? 64 : 93.125);
        renderer.draw(
          canvas,
          StackView(
            layers: count ?? model.layers,
            style: style,
            pitch: .5,
            spacing: 1 / (model.step * .8660254037844386),
            solo: solo,
            crt: crt,
          ),
          0,
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(128, 128);
        picture.dispose();
        final data = await image.toByteData();
        image.dispose();
        return data!.buffer.asUint8List();
      }

      final atlas = await pixels(StackStyle.atlas);
      final raw = await pixels(StackStyle.plain);
      expect(atlas.where((v) => v != 0).length, greaterThan(1000));
      expect(raw, orderedEquals(atlas));
      final lit = await pixels(StackStyle.bevel);
      final crt = await pixels(StackStyle.bevel, crt: true);
      final contour = await pixels(StackStyle.contour);
      final field = await pixels(StackStyle.field, solo: true, count: 9);
      expect(lit, isNot(orderedEquals(raw)));
      expect(crt, isNot(orderedEquals(lit)));
      var transparentEdges = 0;
      var fieldOutside = 0;
      var fieldInside = 0;
      for (var i = 0; i < raw.length; i += 4) {
        if (lit[i + 3] != raw[i + 3] || crt[i + 3] != lit[i + 3]) {
          fail('Bevel or CRT changed coverage at pixel ${i ~/ 4}');
        }
        if (contour[i + 3] > 0 && contour[i + 3] < 255) transparentEdges++;
        if (field[i] > field[i + 2]) fieldInside++;
        if (field[i + 2] > field[i]) fieldOutside++;
      }
      expect(transparentEdges, greaterThan(100));
      expect(fieldInside, greaterThan(10));
      expect(fieldOutside, greaterThan(10));
    });
  }

  const preview = String.fromEnvironment('STACK_PREVIEW');
  if (preview.isNotEmpty) {
    test('render the README preview from the live shader', () async {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      final program = await StackRenderer.loadProgram();
      const w = 1200;
      const h = 412;
      canvas.drawColor(const Color(0xff0b1220), BlendMode.src);
      for (var i = 0; i < 3; i++) {
        final model = i == 1 ? StackModel.roadster : StackModel.beacon;
        final sheets = await StackSheets.bake(model);
        addTearDown(sheets.dispose);
        final renderer = StackRenderer(sheets, program);
        addTearDown(renderer.dispose);
        final view = StackView(
          layers: model.layers,
          pitch: i == 1 ? .48 : .55,
          style: i == 2 ? StackStyle.contour : StackStyle.bevel,
          spacing: i == 2 ? 1.4 : 1,
        );
        canvas
          ..save()
          ..translate(200 + 400.0 * i, 206)
          ..scale(i == 1 ? 4.1 : (i == 0 ? 3.85 : 3.28))
          ..translate(0, view.lift(model) * (model.layers - 1) / 2);
        final radius = i == 1 ? 47.0 : 48.0;
        canvas
          ..save()
          ..scale(1, view.pitch)
          ..drawCircle(
            Offset.zero,
            radius,
            Paint()..color = const Color(0xff142936),
          )
          ..drawCircle(
            Offset.zero,
            radius,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = .3
              ..color = const Color(0xff347274),
          )
          ..restore();
        renderer.draw(canvas, view, i == 1 ? .58 : -.45);
        canvas.restore();
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage(w, h);
      final data = await image.toByteData(format: ImageByteFormat.png);
      await File(preview).writeAsBytes(data!.buffer.asUint8List());
      image.dispose();
      picture.dispose();
    });
  }
}
