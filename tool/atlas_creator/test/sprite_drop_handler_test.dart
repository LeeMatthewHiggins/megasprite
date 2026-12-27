import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:atlas_creator/services/sprite_drop_handler.dart';
import 'package:atlas_creator/services/sprite_drop_handler_web.dart' as web;
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('web drops preserve nested folders, file order and bytes', () async {
    DropItemFile file(String name, int value) => DropItemFile.fromData(
          Uint8List.fromList([value]),
          path: name,
          name: name,
        );

    final files = await web.readDroppedFiles(
      DropDoneDetails(
        localPosition: Offset.zero,
        globalPosition: Offset.zero,
        files: [
          DropItemDirectory(
            'cars',
            [
              DropItemDirectory(
                'red',
                [file('hood.png', 1)],
                name: 'red',
              ),
              file('hood.png', 2),
            ],
            name: 'cars',
          ),
          file('hood.png', 3),
        ],
      ),
    );

    expect(
      files.map((file) => file.path),
      ['cars/red/hood.png', 'cars/hood.png', 'hood.png'],
    );
    expect(files.map((file) => file.bytes.single), [1, 2, 3]);
  });

  test('ZIP import keeps image bytes and nested paths under a prefix',
      () async {
    final bytes = Uint8List.fromList([0, 1, 127, 128, 255]);
    final archive = Archive()
      ..addFile(ArchiveFile.bytes('cars/hood.PNG', bytes))
      ..addFile(ArchiveFile.string('cars/.hidden.png', 'hidden'))
      ..addFile(ArchiveFile.string('notes.txt', 'ignored'));
    final entries = await SpriteDropHandler().extractZip(
      ZipEncoder().encodeBytes(archive),
      folderPrefix: 'rally',
    );

    expect(entries.single.identifier, 'rally/cars/hood.PNG');
    expect(entries.single.bytes, bytes);
  });
}
