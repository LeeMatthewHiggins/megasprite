import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/atlas_round_trip.dart';
import 'package:megasprite_example/main.dart';

void main() {
  testWidgets('Gallery links to all seven demos', (tester) async {
    await tester.pumpWidget(const MegaSpriteExampleApp());
    for (final name in [
      'MegaSprite',
      'Ring Miner',
      'Idea gallery',
      'Shadow grid',
      'Orbit',
      'Stack lab',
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
