import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';

Future<List<({String name, String path, Uint8List bytes})>> readDroppedFiles(
  DropDoneDetails details,
) async {
  final bytesFutures = _filesIn(details.files).map((entry) async {
    final (file, path) = entry;
    try {
      return (name: file.name, path: path, bytes: await file.readAsBytes());
    } on Exception catch (e) {
      debugPrint('Failed to read ${file.name}: $e');
      return null;
    }
  }).toList();

  final results = await Future.wait(bytesFutures);
  return results
      .whereType<({String name, String path, Uint8List bytes})>()
      .toList();
}

// Browser directories contain child entries. Their blob URL has no file data.
Iterable<(DropItem, String)> _filesIn(
  List<DropItem> items, [
  String prefix = '',
]) sync* {
  for (final item in items) {
    final path = '$prefix${item.name}';
    if (item is DropItemDirectory) {
      yield* _filesIn(item.children, '$path/');
    } else {
      yield (item, path);
    }
  }
}
