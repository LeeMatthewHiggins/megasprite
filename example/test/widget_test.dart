import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/atlas_round_trip.dart';
import 'package:megasprite_example/idea_gallery.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/main.dart';
import 'package:megasprite_example/shadow_grid.dart';
import 'package:megasprite_example/signal_isle.dart';
import 'package:megasprite_example/surface_lab.dart';

void main() {
  test('web experiment links select the documented presets', () {
    IdeaGallery gallery(String name) => ideaPage(name)! as IdeaGallery;
    expect(ideaPage(null), isNull);
    expect(ideaPage('unknown'), isNull);
    expect(ideaPage('signal'), isA<SignalIsle>());
    expect(demoPage('surface-lab'), isA<SurfaceLabPage>());
    expect(gallery('jelly').initialIdea, Idea.jelly);
    expect(gallery('lights').showAllLights, isTrue);
    expect(gallery('tiled').showTiledLights, isTrue);
    expect(gallery('cuts').showCutDemo, isTrue);
    expect(gallery('pbr').showMaterials, isTrue);
    expect(gallery('reflections').showReflections, isTrue);
    expect((ideaPage('pan')! as ShadowGridPage).autoPan, isTrue);
    expect((ideaPage('grid')! as ShadowGridPage).autoPan, isFalse);
  });

  testWidgets('Gallery links to every demo', (tester) async {
    await tester.pumpWidget(const MegaSpriteExampleApp());
    for (final name in [
      'MegaSprite',
      'Signal Isle',
      'Pocket Rally',
      'Ring Miner',
      'Idea gallery',
      'Shadow grid',
      'Orbit',
      'Stack lab',
      'Surface lab',
      'Pack and reload',
      'Drop a file',
    ]) {
      await tester.scrollUntilVisible(find.text(name), 180);
      expect(find.text(name), findsOneWidget);
    }
    await tester.tap(find.text('Drop a file'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Drop an image'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('MegaSprite'), -180);
    expect(find.text('MegaSprite'), findsOneWidget);
  });

  test('Three generated coin images survive a ZIP round trip', () async {
    final loaded = await packCoins();
    addTearDown(loaded.dispose);
    expect(loaded.spriteLocations, hasLength(3));
    expect(
      loaded.descriptor.sprites.keys,
      unorderedEquals(['coin-0', 'coin-1', 'coin-2']),
    );
    for (final icon in loaded.spriteLocations) {
      expect(icon.originalWidth, 40);
      expect(icon.trimOffsetX, 4);
    }
  });
}
