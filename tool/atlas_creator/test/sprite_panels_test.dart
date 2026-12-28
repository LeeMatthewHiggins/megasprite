import 'dart:async';
import 'dart:ui' as ui;

import 'package:atlas_creator/controllers/atlas_selection_controller.dart';
import 'package:atlas_creator/models/sprite_entry.dart';
import 'package:atlas_creator/widgets/sprite_file_tree.dart';
import 'package:atlas_creator/widgets/sprite_info_panel.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:megasprite/megasprite.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

SpriteEntry _sprite(String id) => SpriteEntry(
  identifier: id,
  bytes: img.encodePng(img.Image(width: 12, height: 12)),
);

Widget _panel(Widget child, {double height = 450}) => ShadApp(
  home: Scaffold(
    body: SizedBox(width: 220, height: height, child: child),
  ),
);

void main() {
  late AtlasSelectionController selection;

  setUp(() {
    selection = AtlasSelectionController();
    addTearDown(selection.dispose);
  });

  testWidgets('empty sidebar offers import and folder creation without clear', (
    tester,
  ) async {
    var imported = false;
    String? created;
    await tester.pumpWidget(
      _panel(
        SpriteFileTree(
          sprites: const [],
          selectionController: selection,
          emptyFolders: const {},
          onImport: () => imported = true,
          onClear: () => fail('Nothing to clear'),
          onSpriteRemoved: (_) {},
          onSpritesAdded: (_) {},
          onFolderCreated: (name) => created = name,
          onFolderDeleted: (_, _) {},
        ),
        height: 110,
      ),
    );
    expect(find.text('No sprites yet'), findsOneWidget);
    expect(find.text('Clear all'), findsNothing);
    await tester.tap(find.byTooltip('Import sprites'));
    expect(imported, isTrue);
    await tester.tap(find.byTooltip('New folder'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), '  Laser  ');
    await tester.pump();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(created, 'Laser');
  });

  testWidgets(
    'search, drag and selection preserve paths and folder deletion includes hidden sprites',
    (tester) async {
      final entries = [_sprite('Pilot/Run.png'), _sprite('Pilot/Idle.png')];
      List<SpriteEntry>? deleted;
      var cleared = false;
      await tester.pumpWidget(
        _panel(
          SpriteFileTree(
            sprites: entries,
            selectionController: selection,
            emptyFolders: const {},
            onImport: () {},
            onClear: () => cleared = true,
            onSpriteRemoved: (_) {},
            onSpritesAdded: (_) {},
            onFolderCreated: (_) {},
            onFolderDeleted: (_, sprites) => deleted = sprites,
          ),
        ),
      );
      expect(find.byType(DropTarget), findsOneWidget);
      await tester.tap(find.text('Pilot'));
      await tester.pump();
      expect(find.text('Run.png'), findsNothing);
      await tester.enterText(find.byType(EditableText), 'PILOT/ru');
      await tester.pump();
      expect(find.text('Idle.png'), findsNothing);
      expect(
        tester
            .widget<Draggable<String>>(
              find.byWidgetPredicate((widget) => widget is Draggable<String>),
            )
            .data,
        'Pilot/Run.png',
      );
      await tester.tap(find.text('Run.png'));
      await tester.pump();
      expect(selection.selectedSpriteId, 'Pilot/Run.png');
      await tester.tap(find.byTooltip('Delete folder'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 sprites'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(deleted, entries);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump();
      expect(find.text('Idle.png'), findsOneWidget);
      await tester.tap(find.text('Clear all'));
      expect(cleared, isTrue);
    },
  );

  testWidgets(
    'a desktop drop over a scrolled row imports into that folder once',
    (tester) async {
      late Completer<List<SpriteEntry>> imported;
      await tester.pumpWidget(
        _panel(
          SpriteFileTree(
            sprites: [
              for (var i = 0; i < 15; i++) _sprite('First/$i.png'),
              _sprite('Second/gold.png'),
            ],
            selectionController: selection,
            emptyFolders: const {},
            onImport: () {},
            onClear: () {},
            onSpriteRemoved: (_) {},
            onSpritesAdded: (sprites) => imported.complete(sprites),
            onFolderCreated: (_) {},
            onFolderDeleted: (_, _) {},
          ),
        ),
      );
      final target = find.byType(DropTarget);
      await tester.drag(find.byType(ListView), const Offset(0, -440));
      await tester.pumpAndSettle();
      final offset = tester.getCenter(find.text('gold.png'));
      final details = DropDoneDetails(
        files: [
          DropItemFile.fromData(
            _sprite('coin.png').bytes,
            name: 'coin.png',
            path: Uri(path: 'assets/sample/coin.png').toFilePath(),
          ),
        ],
        globalPosition: offset,
        localPosition: offset - tester.getTopLeft(target),
      );
      final drop = tester.widget<DropTarget>(target).onDragDone!;
      final result = await tester.runAsync(() {
        imported = Completer<List<SpriteEntry>>();
        drop(details);
        return imported.future.timeout(const Duration(seconds: 3));
      });
      await tester.pumpAndSettle();
      expect(result?.single.identifier, 'Second/coin.png');
    },
  );

  testWidgets(
    'inspector finds aliases and uses the packed footprint on short screens',
    (tester) async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder);
      final picture = recorder.endRecording();
      final image = picture.toImageSync(16, 16);
      picture.dispose();
      final packed = PackedSprite(
        frame: SpriteFrame(
          identifier: 'original.png',
          trimmedImage: image,
          trimRect: const TrimRect(
            originalWidth: 12,
            originalHeight: 12,
            x: 2,
            y: 3,
            width: 8,
            height: 4,
          ),
          pixelHash: 0,
        ),
        x: 1,
        y: 2,
        rotated: true,
        pageIndex: 0,
      );
      const alias = 'sprites/duplicate.png';
      final result = AtlasResult(
        pages: [
          AtlasPage(
            image: image,
            packedSprites: [packed],
            aliases: [SpriteAlias(identifier: alias, packedSprite: packed)],
            pageIndex: 0,
            width: 16,
            height: 16,
          ),
        ],
        totalSpriteCount: 2,
        uniqueSpriteCount: 1,
        duplicateCount: 1,
      );
      addTearDown(result.dispose);
      selection.select(alias);
      await tester.pumpWidget(
        _panel(
          SpriteInfoPanel(
            sprites: [_sprite(alias)],
            selectionController: selection,
            result: result,
            atlasSizePreset: AtlasSizePreset.size4k,
            onClose: selection.clear,
          ),
          height: 150,
        ),
      );
      expect(find.text('Sprite details'), findsOneWidget);
      expect(find.byTooltip('Copy identifier'), findsOneWidget);
      expect(find.byTooltip('Copy packed rectangle'), findsOneWidget);
      expect(find.text('4 × 8'), findsOneWidget);
      expect(find.text('12.50%'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      expect(find.text('Sprite details'), findsNothing);
    },
  );
}
