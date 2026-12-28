import 'dart:typed_data';

import 'package:atlas_creator/models/sprite_entry.dart';
import 'package:atlas_creator/widgets/sprite_sheet_import_wizard.dart';
import 'package:atlas_creator/widgets/sprite_sheet_prompt_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'dialog_tester.dart';

Uint8List _stripSheet({required int frames, required int cellSize}) {
  final image = img.Image(
    width: frames * cellSize,
    height: cellSize,
    numChannels: 4,
  );
  for (var frame = 0; frame < frames; frame++) {
    img.fillRect(
      image,
      x1: frame * cellSize,
      y1: 0,
      x2: (frame + 1) * cellSize - 1,
      y2: cellSize - 1,
      color: img.ColorRgba8(50 * frame + 50, 0, 0, 255),
    );
  }
  return img.encodePng(image);
}

Future<DialogResult<SpriteSheetImportResult>> _openSheet(
  WidgetTester tester, {
  String identifier = 'sheet.png',
  Uint8List? bytes,
}) => showEditorDialog<SpriteSheetImportResult>(
  tester,
  SpriteSheetImportWizard(
    entry: SpriteEntry(
      identifier: identifier,
      bytes: bytes ?? _stripSheet(frames: 4, cellSize: 16),
    ),
  ),
);

void main() {
  group('SpriteSheetImportWizard', () {
    testWidgets('guesses square cells and imports in row order', (
      tester,
    ) async {
      final result = await _openSheet(
        tester,
        identifier: 'enemies/slime_walk.png',
      );
      expect(find.text('Import sprite sheet'), findsOneWidget);
      expect(find.text('enemies/slime_walk'), findsOneWidget);
      expect(find.textContaining('16 × 16 px per frame'), findsOneWidget);

      await tester.tap(find.text('Import 4 frames'));
      await tester.pumpAndSettle();

      final sheet = (await result.value)!;
      expect(sheet.animationName, 'slime_walk');
      expect(sheet.createAnimation, isTrue);
      expect(
        sheet.entries.map((entry) => entry.identifier),
        equals([
          'enemies/slime_walk/0_0',
          'enemies/slime_walk/0_1',
          'enemies/slime_walk/0_2',
          'enemies/slime_walk/0_3',
        ]),
      );
    });

    testWidgets('imports unrelated sprites on a short phone', (tester) async {
      phoneSize(tester);
      final result = await _openSheet(tester);
      final option = find.text('Create animation');
      await tester.ensureVisible(option);
      await tester.tap(option);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import 4 frames'));
      await tester.pumpAndSettle();

      final sheet = (await result.value)!;
      expect(sheet.createAnimation, isFalse);
      expect(sheet.entries, hasLength(4));
    });

    testWidgets('keeps names and updates preview when the grid changes', (
      tester,
    ) async {
      final result = await _openSheet(tester);
      await tester.enterText(inputFor('Name'), '  player/hit  ');
      await tester.enterText(inputFor('Columns'), '3');
      await tester.pumpAndSettle();
      expect(find.text('Import 3 frames'), findsOneWidget);
      expect(find.textContaining('Red edges'), findsOneWidget);
      await tester.tap(find.byTooltip('Decrease columns'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Red edges'), findsNothing);
      await tester.tap(find.text('Import 2 frames'));
      await tester.pumpAndSettle();
      final sheet = (await result.value)!;
      expect(sheet.animationName, 'hit');
      expect(sheet.entries.last.identifier, 'player/hit/0_1');
    });

    testWidgets('disables import for invalid names and grids', (tester) async {
      await _openSheet(tester);
      await tester.enterText(inputFor('Name'), '   ');
      await tester.pumpAndSettle();
      expect(buttonEnabled(tester, 'Import 4 frames'), isFalse);
      await tester.enterText(inputFor('Name'), 'walk');
      for (final value in ['', '0', '65', '257']) {
        await tester.enterText(inputFor('Columns'), value);
        await tester.pumpAndSettle();
        expect(buttonEnabled(tester, 'Import'), isFalse);
      }
      await tester.enterText(inputFor('Columns'), '1');
      await tester.pumpAndSettle();
      expect(buttonEnabled(tester, 'Import 1 frame'), isTrue);
    });

    testWidgets('can keep transparent frames after an empty import', (
      tester,
    ) async {
      final bytes = img.encodePng(
        img.Image(width: 16, height: 8, numChannels: 4),
      );
      final result = await _openSheet(tester, bytes: bytes);
      await tester.tap(find.text('Import 2 frames'));
      await tester.pumpAndSettle();
      expect(find.textContaining('All frames are transparent'), findsOneWidget);
      await tester.tap(find.text('Skip empty frames'));
      await tester.pumpAndSettle();
      expect(find.textContaining('All frames are transparent'), findsNothing);
      await tester.tap(find.text('Import 2 frames'));
      await tester.pumpAndSettle();
      expect((await result.value)!.entries, hasLength(2));
    });

    testWidgets('invalid images cannot be imported', (tester) async {
      final result = await _openSheet(tester, bytes: Uint8List(3));
      expect(find.text('Could not decode this image.'), findsOneWidget);
      expect(buttonEnabled(tester, 'Import'), isFalse);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await result.value, isNull);
    });
  });

  group('chooseSpriteSheetImport', () {
    for (final choice in {
      'Sprite sheet': true,
      'Single sprite': false,
      'Cancel': null,
    }.entries) {
      testWidgets('returns ${choice.value} for ${choice.key}', (tester) async {
        phoneSize(tester);
        final result = await openDialog<bool>(
          tester,
          (context) => chooseSpriteSheetImport(context, 'walk.png'),
        );
        expect(find.text('walk.png'), findsOneWidget);
        await tester.tap(find.text(choice.key));
        await tester.pumpAndSettle();
        expect(await result.value, choice.value);
      });
    }

    testWidgets('dismissal never imports an image', (tester) async {
      final result = await openDialog<bool>(
        tester,
        (context) => chooseSpriteSheetImport(context, 'walk.png'),
      );
      await tester.tapAt(const Offset(1, 1));
      await tester.pumpAndSettle();
      expect(await result.value, isNull);
    });
  });
}
