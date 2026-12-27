import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/crt.dart';
import 'package:megasprite_example/idea_gallery.dart';
import 'package:megasprite_example/ideas/light_controls.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/material_controls.dart';
import 'package:megasprite_example/ideas/materials.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/stats.dart';

// Wait only for actual shader, isolate and image work. The gallery ticker
// intentionally continues to produce frames after a scene has loaded.
Future<void> _ready(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 250; i++) {
    expect(find.textContaining('Reload '), findsNothing);
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
        find.byType(LinearProgressIndicator).evaluate().isEmpty) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
  fail('The gallery did not finish preparing the active scene.');
}

void main() {
  testWidgets('PBR palette edits survive a cut and reset independently',
      (tester) async {
    tester.view
      ..devicePixelRatio = .4
      ..physicalSize = const Size(150, 325);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      const MaterialApp(home: IdeaGallery(showMaterials: true)),
    );
    await _ready(tester);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    Scene scene() =>
        tester.widget<MaterialControls>(find.byType(MaterialControls)).scene;
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await _ready(tester);
    }

    expect(scene().pbr, isTrue);
    expect(scene().lampCount, 2);
    expect(scene().traceReflections, isFalse);
    await tap(find.byTooltip('Gold'));
    expect(scene().selectedMaterial, TempleMaterial.gold);
    final roughness = find.byType(Slider).first;
    await tap(roughness);
    expect(scene().materials[TempleMaterial.gold]!.roughness, closeTo(.5, .02));
    await tap(find.text('Apply Gold to layers'));
    expect(scene().materialBand, (first: 10, last: 13));
    await tap(find.text('PBR'));
    expect(scene().pbr, isFalse);
    expect(tester.widget<Slider>(roughness).onChanged, isNull);
    await tap(find.text('PBR'));
    await tap(find.text('Cut'));
    await tap(find.text('Try a cut'));
    await tap(find.text('Material'));
    expect(scene().cuts, hasLength(1));
    expect(scene().materialBand, (first: 10, last: 13));
    expect(scene().materials[TempleMaterial.gold]!.roughness, closeTo(.5, .02));
    await tap(find.text('Reset finish'));
    expect(
      scene().materials[TempleMaterial.gold],
      templeFinishes[TempleMaterial.gold],
    );
    expect(scene().cuts, hasLength(1));
    await tap(find.byTooltip('Reset view'));
    expect(scene().cuts, isEmpty);
    expect(scene().materialBand, isNull);
    expect(scene().pbr, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('reflection comparison keeps the view across cuts and undo',
      (tester) async {
    tester.view
      ..devicePixelRatio = .4
      ..physicalSize = const Size(140, 320);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      const MaterialApp(home: IdeaGallery(showReflections: true)),
    );
    await _ready(tester);
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await _ready(tester);
    }

    await tap(find.byTooltip('Pause'));
    Scene current() =>
        tester.widget<MaterialControls>(find.byType(MaterialControls)).scene;
    final scene = current();
    final camera = (scene.pitch, scene.yaw, scene.time);
    expect(scene.pbr, isTrue);
    expect(scene.traceReflections, isTrue);
    expect(scene.selectedMaterial, TempleMaterial.gold);
    expect(scene.materialBand, isNull);
    final gold = scene.materials[TempleMaterial.gold]!;
    expect(gold.metallic, 1);
    expect(gold.roughness, .14);
    expect(scene.materials[TempleMaterial.sandstone]!.metallic, 0);
    await tap(find.text('Trace reflections'));
    expect(scene.traceReflections, isFalse);
    await tap(find.text('Cut'));
    expect(find.text('Cycle cuts'), findsNothing);
    await tap(find.text('Try a cut'));
    expect(scene.cuts, [pillarCut]);
    await tap(find.text('Trace reflections'));
    expect(scene.traceReflections, isTrue);
    expect(scene.cuts, [pillarCut]);
    await tap(find.text('Undo'));
    expect(scene.cuts, isEmpty);
    expect((scene.pitch, scene.yaw, scene.time), camera);
    await tap(find.text('Material'));
    await tap(find.byTooltip('Sandstone'));
    expect(scene.selectedMaterial, TempleMaterial.sandstone);
    expect(scene.materialBand, isNull);
    expect(scene.materials[TempleMaterial.gold], same(gold));
    await tap(find.text('Apply Sandstone to layers'));
    expect(scene.materialBand, isNotNull);
    scene.materials[TempleMaterial.gold] =
        gold.copyWith(roughness: .7, metallic: .4, emission: .2);
    await tap(find.text('Polish gold'));
    expect(scene.selectedMaterial, TempleMaterial.gold);
    final polished = scene.materials[TempleMaterial.gold]!;
    expect(polished.roughness, .14);
    expect(polished.metallic, .4);
    expect(polished.emission, .2);
    expect(scene.materialBand, isNull);
    expect((scene.pitch, scene.yaw, scene.time), camera);
    await tap(find.text('Trace reflections'));
    await tap(find.byTooltip('Reset view'));
    expect(current().traceReflections, isTrue);
    expect(current().materialBand, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('moving shadow comparisons keep their settings across a cut',
      (tester) async {
    // Keep an 800x600 logical layout without rasterizing a Retina-sized
    // ray march in software on every control interaction.
    tester.view
      ..devicePixelRatio = .3
      ..physicalSize = const Size(240, 180);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      const MaterialApp(home: IdeaGallery(showTiledLights: true)),
    );
    await _ready(tester);
    StageStats stats() => tester.widget<StageStats>(find.byType(StageStats));
    LightVolume volume() => stats().volume!;
    expect(stats().scene.lampCount, 0);
    expect(volume().moving, 1024);
    expect(volume().stress, isTrue);
    expect(volume().mode, LightMode.tiled);
    for (var i = 0; i < 40 && volume().movingTick == 0; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    expect(volume().movingTick, greaterThan(0));
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    Future<void> choose(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await _ready(tester);
    }

    await choose('384');
    await choose('Sources');
    expect(stats().scene.showSources, isTrue);
    await choose('Staggered');
    await choose('Trace');
    expect(volume().mode, LightMode.uncached);
    final same = volume();
    expect(same.spatial, isTrue);
    final before = volume().movingTick;
    await choose('Try a cut');
    expect(identical(volume(), same), isTrue);
    expect(volume().lastEdit!.traced, inExclusiveRange(0, 384));
    expect(stats().scene.cuts, hasLength(1));
    await choose('Undo');
    expect(identical(volume(), same), isTrue);
    expect(stats().scene.cuts, isEmpty);
    expect(volume().movingTick, before);
    expect(volume().moving, 384);
    expect(volume().stress, isFalse);
    expect(volume().mode, LightMode.uncached);
    await choose('Cycle cuts');
    await tester.tap(find.byTooltip('Play'));
    for (var i = 0; i < 40 && stats().scene.cuts.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    expect(stats().scene.cuts.single.radius, 4);
    expect(volume().movingTick, greaterThan(before));
    expect(identical(volume(), same), isTrue);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    await choose('Light');
    await choose('Full');
    expect(volume().mode, LightMode.full);
    await tester.tap(find.byTooltip('Reset view'));
    await _ready(tester);
    expect(volume().moving, 0);
    expect(stats().scene.lampCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('four live lamps and the baked map survive a cut and undo',
      (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      const MaterialApp(home: IdeaGallery(showAllLights: true)),
    );
    await _ready(tester);
    StageStats stats() => tester.widget<StageStats>(find.byType(StageStats));
    expect(stats().lanterns, 1024);
    expect(stats().scene.lampCount, 4);
    await tester.tap(find.byTooltip('Select light 3'));
    await tester.pump();
    await tester.tap(find.text('Colour'));
    await tester.pump();
    await tester.tap(find.text('Mint'));
    await tester.pump();
    expect(stats().scene.lamps[2].colour, const Color(0xff50ff9c));
    await tester.ensureVisible(find.text('Try a cut'));
    await tester.tap(find.text('Try a cut'));
    await _ready(tester);
    expect(stats().scene.cuts, hasLength(1));
    expect(stats().lanterns, 1024);
    await tester.tap(find.text('Undo'));
    await _ready(tester);
    expect(stats().scene.cuts, isEmpty);
    expect(stats().lanterns, 1024);
    await tester.tap(find.text('Light'));
    await tester.pump();
    await tester.tap(find.text('16'));
    await _ready(tester);
    expect(stats().lanterns, 16);
    await tester.tap(find.byTooltip('Reset view'));
    await _ready(tester);
    final controls = tester.widget<LightControls>(find.byType(LightControls));
    expect(controls.lanterns, 0);
    expect(controls.scene.lampCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('Jelly bends on drag and springs back on release',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: IdeaGallery(initialIdea: Idea.jelly)),
    );
    await _ready(tester);
    await tester.tap(find.byTooltip('Show performance'));
    await tester.pump();
    final scene = tester.widget<StageStats>(find.byType(StageStats)).scene;
    final drag = await tester.startGesture(const Offset(190, 230));
    await drag.moveBy(const Offset(40, 0));
    await drag.moveBy(const Offset(70, 0));
    await tester.pump();
    expect(scene.bend, greaterThan(5));
    await drag.up();
    expect(scene.pulling, isFalse);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(scene.bend.abs(), lessThan(.1));
    await tester.tap(find.text('Ripple'));
    await tester.pump();
    expect(scene.kick, lessThan(.1));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('CRT presets work while paused and survive scene changes',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: IdeaGallery()));
    await _ready(tester);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    final filter = tester.widget<CrtControls>(find.byType(CrtControls)).filter;
    expect(filter.enabled, isFalse);
    await tester.tap(find.text('CRT'));
    for (var i = 0; i < 100 && !filter.enabled; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(filter.enabled, isTrue);
    expect(filter.mode, CrtMode.full);
    for (final mode in [CrtMode.glass, CrtMode.flat, CrtMode.full]) {
      await tester.tap(find.byTooltip('CRT mode'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(mode.label));
      await tester.pumpAndSettle();
      expect(filter.mode, mode);
      expect(filter.enabled, isTrue);
      expect(find.byTooltip('Play'), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Next idea'));
    await _ready(tester);
    expect(find.text('48 layers'), findsOneWidget);
    expect(find.byIcon(Icons.tv), findsOneWidget);
    await tester.tap(find.text('CRT'));
    await tester.pump();
    expect(find.byIcon(Icons.tv_off), findsOneWidget);
    expect(filter.enabled, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('Shadow play survives resize, navigation and undo',
      (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const MaterialApp(home: IdeaGallery()));
    await _ready(tester);

    const ao = 'Ambient occlusion';
    const shadows = 'Shadows';
    final undo = find.widgetWithText(TextButton, 'Undo');
    bool canUndo() => tester.widget<TextButton>(undo).enabled;
    bool checked(String label) {
      final checkbox = find.descendant(
        of: find.widgetWithText(InkWell, label),
        matching: find.byType(Checkbox),
      );
      return tester.widget<Checkbox>(checkbox).value!;
    }

    expect(find.text('Drag to move the light'), findsOneWidget);
    expect(canUndo(), isFalse);
    for (final label in [ao, shadows]) {
      expect(checked(label), isTrue);
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pump();
      expect(checked(label), isFalse);
    }

    await tester.ensureVisible(find.text('Try a cut'));
    await tester.tap(find.text('Try a cut'));
    await _ready(tester);
    expect(canUndo(), isTrue);
    // The reproducible demo re-enables direct shadows and pauses the lamp.
    expect(checked(shadows), isTrue);
    expect(find.byTooltip('Play'), findsOneWidget);
    expect(find.text('Tap to cut · Drag to rotate'), findsOneWidget);

    tester.view.physicalSize = const Size(1200, 760);
    await tester.pump();
    expect(canUndo(), isTrue);
    expect(tester.getCenter(undo).dx, greaterThan(600));
    await tester.tap(find.byTooltip('Next idea'));
    await _ready(tester);
    expect(find.text('48 layers'), findsOneWidget);
    expect(find.text('Beam width'), findsOneWidget);
    expect(undo, findsNothing);

    await tester.tap(find.text('Shadow play'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(canUndo(), isTrue);
    expect(checked(ao), isFalse);
    await tester.tap(undo);
    await _ready(tester);
    expect(canUndo(), isFalse);

    // Landscape phone layout hides the thumbnail strip, keeping the arrows.
    tester.view.physicalSize = const Size(812, 375);
    await tester.pump();
    expect(find.text('Night watch'), findsNothing);
    expect(find.byTooltip('Next idea'), findsOneWidget);
    await tester.tap(find.byTooltip('Full screen'));
    await tester.pump();
    expect(find.byTooltip('Exit full screen'), findsOneWidget);
    expect(undo, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
