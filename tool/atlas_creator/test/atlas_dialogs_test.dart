import 'package:atlas_creator/widgets/atlas_settings_dialog.dart';
import 'package:atlas_creator/widgets/export_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

import 'dialog_tester.dart';

const _settings = AtlasSettingsDialog(
  sizePreset: AtlasSizePreset.size2k,
  padding: 2,
  allowRotation: true,
  trimTolerance: 4,
  packingAlgorithm: PackingAlgorithm.maxRectsBssf,
  scalePercent: 75,
);

Future<void> _select(WidgetTester tester, String current, String next) async {
  await tester.tap(find.text(current));
  await tester.pumpAndSettle();
  await tester.tap(find.text(next));
  await tester.pumpAndSettle();
}

void main() {
  group('Atlas settings', () {
    testWidgets('returns selected packing and sprite settings', (tester) async {
      final result = await showEditorDialog<AtlasSettings>(tester, _settings);
      await _select(tester, '2048 × 2048', '1024 × 1024');
      await _select(tester, '75%', '50%');
      await _select(tester, 'MaxRects BSSF', 'Shelf');
      await tester.tap(find.byTooltip('Increase padding (px)'));
      await tester.enterText(inputFor('Trim tolerance'), '32');
      await tester.tap(find.text('Allow rotation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      final settings = (await result.value)!;
      expect(settings.sizePreset, AtlasSizePreset.size1k);
      expect(settings.scalePercent, 50);
      expect(settings.packingAlgorithm, PackingAlgorithm.shelf);
      expect(settings.padding, 3);
      expect(settings.trimTolerance, 32);
      expect(settings.allowRotation, isFalse);
    });

    testWidgets('prevents out-of-range values and can cancel on a phone', (
      tester,
    ) async {
      phoneSize(tester);
      final result = await showEditorDialog<AtlasSettings>(tester, _settings);
      await tester.ensureVisible(inputFor('Trim tolerance'));
      await tester.enterText(inputFor('Trim tolerance'), '129');
      await tester.pumpAndSettle();
      expect(buttonEnabled(tester, 'Apply'), isFalse);
      await tester.enterText(inputFor('Trim tolerance'), '128');
      await tester.enterText(inputFor('Padding (px)'), '17');
      await tester.pumpAndSettle();
      expect(buttonEnabled(tester, 'Apply'), isFalse);
      await tester.enterText(inputFor('Padding (px)'), '16');
      await tester.pumpAndSettle();
      expect(buttonEnabled(tester, 'Apply'), isTrue);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await result.value, isNull);
    });
  });

  group('Export atlas', () {
    testWidgets('defaults to a loadable ZIP and checks the base name', (
      tester,
    ) async {
      final result = await showEditorDialog<ExportSettings>(
        tester,
        const ExportDialog(),
      );
      for (final value in ['  ', '../other', r'folder\file']) {
        await tester.enterText(inputFor('Base name'), value);
        await tester.pumpAndSettle();
        expect(buttonEnabled(tester, 'Export'), isFalse);
      }
      await tester.enterText(inputFor('Base name'), '  city  ');
      await tester.pumpAndSettle();
      expect(
        find.text('city.zip includes atlas.json and city_0.png.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();

      final settings = (await result.value)!;
      expect(settings.baseName, 'city');
      expect(settings.metadataFormat, SerializerFormat.texturePackerJson);
      expect(settings.exportAsZip, isTrue);
    });

    testWidgets('closing while the keyboard is open does not export', (
      tester,
    ) async {
      phoneSize(tester);
      final result = await showEditorDialog<ExportSettings>(
        tester,
        const ExportDialog(),
      );
      await tester.enterText(inputFor('Base name'), 'characters');
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(await result.value, isNull);
    });

    testWidgets('supports separate YAML output on a phone', (tester) async {
      phoneSize(tester);
      final result = await showEditorDialog<ExportSettings>(
        tester,
        const ExportDialog(initialMetadataFormat: SerializerFormat.minimalJson),
      );
      await _select(tester, 'Minimal JSON', 'YAML');
      await tester.enterText(inputFor('Base name'), 'menu');
      await tester.pumpAndSettle();
      expect(find.textContaining('only load JSON'), findsOneWidget);
      final toggle = find.text('Export as ZIP');
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('menu.yaml and menu_0.png'), findsOneWidget);
      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();

      final settings = (await result.value)!;
      expect(settings.metadataFormat, SerializerFormat.yaml);
      expect(settings.exportAsZip, isFalse);
    });
  });
}
