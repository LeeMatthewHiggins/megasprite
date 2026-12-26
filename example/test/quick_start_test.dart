import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';
import 'package:megasprite_example/quick_start.dart';

void main() {
  testWidgets('Orbit animates and switches renderers', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: QuickStartPage()));
    final stars = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.size == const Size(512, 320),
    );
    CustomPainter? painter() => tester.widget<CustomPaint>(stars).painter;
    final atlas = painter()! as MegaSpriteAtlasPainter;
    expect(atlas.sprites, hasLength(2048));
    final image = atlas.atlas.image;
    final pixels = await tester.runAsync(image.toByteData);
    expect(pixels!.getUint32(0), 0); // Transparent corner.
    expect(pixels.getUint32(4 * (image.width * 2 + 2)), 0xffffffff);
    final first = atlas.sprites.first.rect;
    await tester.pump(const Duration(seconds: 1));
    expect(atlas.sprites.first.rect, isNot(first));
    await tester.tap(find.text('Shader'));
    await tester.pump();
    expect(painter(), isA<MegaSpriteShaderPainter>());
    await tester.tap(find.text('Atlas'));
    await tester.pump();
    expect(painter(), same(atlas));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
