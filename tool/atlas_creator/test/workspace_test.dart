import 'package:atlas_creator/main.dart';
import 'package:atlas_creator/models/sprite_entry.dart';
import 'package:atlas_creator/widgets/animation_timeline_panel.dart';
import 'package:atlas_creator/widgets/atlas_preview_panel.dart';
import 'package:atlas_creator/widgets/sprite_drop_zone.dart';
import 'package:atlas_creator/widgets/sprite_file_tree.dart';
import 'package:atlas_creator/widgets/sprite_info_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:megasprite/megasprite.dart';

import 'dialog_tester.dart';
import 'workspace_assets.dart'
    if (dart.library.js_interop) 'workspace_assets_web.dart';

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 80 && tester.binding.hasScheduledFrame; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 6)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(tester.binding.hasScheduledFrame, isFalse);
}

Future<void> _start(WidgetTester tester, Size size) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const AtlasCreatorApp());
  await _settle(tester);
}

Future<void> _sample(WidgetTester tester) async {
  await tester.tap(find.text('Try sample'));
  await _waitForAtlas(tester);
  final result = tester
      .widget<AtlasPreviewPanel>(find.byType(AtlasPreviewPanel))
      .result;
  expect(result?.totalSpriteCount, 9);
  expect(result?.pages.single.width, 512);
}

Future<void> _waitForAtlas(WidgetTester tester) async {
  for (var i = 0; i < 120; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    final preview = find.byType(AtlasPreviewPanel);
    if (preview.evaluate().isNotEmpty &&
        tester.widget<AtlasPreviewPanel>(preview).result != null) {
      break;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 16)),
    );
  }
  await _settle(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpWorkspaceAssets();

  testWidgets('sample ZIP reloads with all sprites and idle frames', (
    tester,
  ) async {
    await _start(tester, const Size(1280, 800));
    await _sample(tester);
    await _tap(tester, find.text('Animations'));
    final timeline = tester.widget<AnimationTimelinePanel>(
      find.byType(AnimationTimelinePanel),
    );
    final atlas = timeline.result!.copyWith(
      animations: timeline.animations
          .map((item) => item.toDescriptor())
          .toList(),
    );
    Future<ZipAtlasPages> roundTrip() async {
      final bytes = await ZipAtlasExporter(
        format: SerializerFormat.texturePackerJson,
        imageBaseName: 'atlas_',
      ).export(atlas);
      return ZipAtlasLoader().loadPages(bytes);
    }

    ZipAtlasPages? loaded;
    final operation = roundTrip().then((value) => loaded = value);
    for (var i = 0; i < 120 && loaded == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 16)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(loaded, isNotNull, reason: 'Timed out decoding the exported atlas');
    final pages = await operation;
    addTearDown(pages.dispose);
    expect(pages.sprites, hasLength(9));
    final idle = pages.descriptor.animations['Idle']!;
    expect(idle.loopMode, LoopMode.pingPong);
    expect(idle.frames.map((f) => f.spriteIdentifier), [
      'slime_1.png',
      'slime_2.png',
      'slime_3.png',
    ]);
  });

  testWidgets('sample, selection, zoom, invalidation and clearing', (
    tester,
  ) async {
    await _start(tester, const Size(1280, 800));
    expect(buttonEnabled(tester, 'Export'), isFalse);
    await _sample(tester);
    expect(buttonEnabled(tester, 'Export'), isTrue);
    await _tap(tester, find.text('slime_1.png'));
    expect(find.byType(SpriteInfoPanel), findsOneWidget);
    await _tap(tester, find.byTooltip('Zoom in'));
    expect(find.text('125%'), findsOneWidget);
    await _tap(tester, find.byTooltip('Fit page'));
    expect(find.text('100%'), findsOneWidget);
    final tree = tester.widget<SpriteFileTree>(find.byType(SpriteFileTree));
    tree.onSpriteRemoved(
      tree.sprites.firstWhere((s) => s.identifier == 'slime_1.png'),
    );
    await _settle(tester);
    expect(find.byType(SpriteInfoPanel), findsNothing);
    expect(find.byType(SourceGallery), findsOneWidget);
    expect(buttonEnabled(tester, 'Export'), isFalse);
    await _tap(tester, find.text('Clear all'));
    await _tap(tester, find.text('Cancel'));
    expect(find.byType(SourceGallery), findsOneWidget);
    await _tap(tester, find.text('Clear all'));
    await _tap(tester, find.text('Clear workspace'));
    expect(find.text('Try sample'), findsOneWidget);
    expect(find.textContaining('4096 × 4096'), findsOneWidget);
  });

  testWidgets('animation and sprite selection work from a phone', (
    tester,
  ) async {
    await _start(tester, const Size(360, 740));
    await _sample(tester);
    await _tap(tester, find.byTooltip('Sprites'));
    await _tap(tester, find.text('crystal.png'));
    await _tap(tester, find.byTooltip('Sprite details'));
    expect(find.byType(SpriteInfoPanel), findsOneWidget);
    tester.state<ScaffoldState>(find.byType(Scaffold).first).closeEndDrawer();
    await _settle(tester);
    await _tap(tester, find.text('Animations'));
    final timeline = tester.widget<AnimationTimelinePanel>(
      find.byType(AnimationTimelinePanel),
    );
    expect(timeline.animations.single.frames, hasLength(3));
    for (final size in [
      const Size(320, 480),
      const Size(680, 560),
      const Size(760, 400),
      const Size(880, 560),
      const Size(1024, 640),
      const Size(1200, 800),
    ]) {
      tester.view.physicalSize = size;
      await _settle(tester);
      expect(tester.takeException(), isNull);
    }
    await _tap(tester, find.text('Atlas'));
    expect(find.byType(AnimationTimelinePanel), findsNothing);
  });

  testWidgets('settings invalidate the export only after a change', (
    tester,
  ) async {
    await _start(tester, const Size(1280, 800));
    await _sample(tester);
    await _tap(tester, find.text('Settings'));
    await _tap(tester, find.text('Apply'));
    expect(buttonEnabled(tester, 'Export'), isTrue);
    await _tap(tester, find.text('Settings'));
    await _tap(tester, find.text('Allow rotation'));
    await _tap(tester, find.text('Apply'));
    expect(buttonEnabled(tester, 'Export'), isFalse);
  });

  testWidgets(
    'multiple pages follow selection and clear it on manual navigation',
    (tester) async {
      await _start(tester, const Size(1280, 800));
      await _sample(tester);
      final tree = tester.widget<SpriteFileTree>(find.byType(SpriteFileTree));
      tree.onSpritesAdded([
        for (final value in [40, 160])
          SpriteEntry(
            identifier: 'tile$value.png',
            bytes: img.encodePng(
              img.fill(
                img.Image(width: 450, height: 450),
                color: img.ColorRgb8(60, value, 180),
              ),
            ),
          ),
      ]);
      await _settle(tester);
      expect(buttonEnabled(tester, 'Export'), isFalse);
      await tester.tap(find.text('Build atlas'));
      await _waitForAtlas(tester);
      final atlas = tester
          .widget<AtlasPreviewPanel>(find.byType(AtlasPreviewPanel))
          .result!;
      expect(atlas.pageCount, greaterThan(1));
      final target = atlas.pages.last.packedSprites.first.identifier;
      tree.selectionController.select(target);
      await _settle(tester);
      expect(
        find.text('Page ${atlas.pageCount} / ${atlas.pageCount}'),
        findsOneWidget,
      );
      tester.view.physicalSize = const Size(320, 480);
      await _settle(tester);
      await _tap(tester, find.byTooltip('Previous page'));
      expect(tree.selectionController.selectedSpriteId, isNull);
      expect(
        find.text('${atlas.pageCount - 1} / ${atlas.pageCount}'),
        findsOneWidget,
      );
    },
  );
}
