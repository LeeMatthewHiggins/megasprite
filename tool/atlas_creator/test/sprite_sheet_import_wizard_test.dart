import 'dart:typed_data';

import 'package:atlas_creator/screens/atlas_creator_screen.dart';
import 'package:atlas_creator/widgets/sprite_sheet_import_wizard.dart';
import 'package:atlas_creator/widgets/sprite_sheet_prompt_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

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

Future<T? Function()> _showFromButton<T>(
  WidgetTester tester,
  Future<T?> Function(BuildContext context) show,
) async {
  T? result;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: () async => result = await show(context),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return () => result;
}

void main() {
  group('SpriteSheetImportWizard', () {
    testWidgets('guesses a square-cell grid and imports frames',
        (tester) async {
      final entry = SpriteEntry(
        identifier: 'enemies/slime_walk.png',
        bytes: _stripSheet(frames: 4, cellSize: 16),
      );

      SpriteSheetImportResult? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showDialog<SpriteSheetImportResult>(
                    context: context,
                    builder: (context) => SpriteSheetImportWizard(entry: entry),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Import Sprite Sheet'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'enemies/slime_walk'),
        findsOneWidget,
      );
      expect(find.text('Import 4 frames'), findsOneWidget);

      await tester.tap(find.text('Import 4 frames'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.animationName, 'slime_walk');
      expect(result!.createAnimation, isTrue);
      expect(
        result!.entries.map((e) => e.identifier),
        equals([
          'enemies/slime_walk/0_0',
          'enemies/slime_walk/0_1',
          'enemies/slime_walk/0_2',
          'enemies/slime_walk/0_3',
        ]),
      );
    });

    testWidgets(
        'reports createAnimation as false when the checkbox is unchecked',
        (tester) async {
      final entry = SpriteEntry(
        identifier: 'icons/batch.png',
        bytes: _stripSheet(frames: 4, cellSize: 16),
      );

      SpriteSheetImportResult? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showDialog<SpriteSheetImportResult>(
                    context: context,
                    builder: (context) => SpriteSheetImportWizard(entry: entry),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create animation from these frames'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Import 4 frames'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.createAnimation, isFalse);
      expect(result!.entries, hasLength(4));
    });

    testWidgets('updates frame count when the grid changes', (tester) async {
      final entry = SpriteEntry(
        identifier: 'sheet.png',
        bytes: _stripSheet(frames: 4, cellSize: 8),
      );

      await _showFromButton(
        tester,
        (context) => showDialog<SpriteSheetImportResult>(
          context: context,
          builder: (context) => SpriteSheetImportWizard(entry: entry),
        ),
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Columns').first,
        '2',
      );
      await tester.pumpAndSettle();

      expect(find.text('Import 2 frames'), findsOneWidget);
    });

    testWidgets('disables import while the grid is invalid', (tester) async {
      final entry = SpriteEntry(
        identifier: 'sheet.png',
        bytes: _stripSheet(frames: 2, cellSize: 8),
      );

      await _showFromButton(
        tester,
        (context) => showDialog<SpriteSheetImportResult>(
          context: context,
          builder: (context) => SpriteSheetImportWizard(entry: entry),
        ),
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Columns').first,
        '',
      );
      await tester.pumpAndSettle();

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Import'),
      );
      expect(button.onPressed, isNull);
    });
  });

  group('showSpriteSheetPrompt', () {
    testWidgets('returns true for sprite sheet and false otherwise',
        (tester) async {
      final saidYes = await _showFromButton<bool>(
        tester,
        (context) async => showSpriteSheetPrompt(context, 'walk.png'),
      );
      expect(find.text('Is "walk.png" a sprite sheet?'), findsOneWidget);
      await tester.tap(find.text('Yes, import as sprite sheet'));
      await tester.pumpAndSettle();
      expect(saidYes(), isTrue);

      final saidNo = await _showFromButton<bool>(
        tester,
        (context) async => showSpriteSheetPrompt(context, 'walk.png'),
      );
      await tester.tap(find.text('No, single sprite'));
      await tester.pumpAndSettle();
      expect(saidNo(), isFalse);
    });
  });
}
