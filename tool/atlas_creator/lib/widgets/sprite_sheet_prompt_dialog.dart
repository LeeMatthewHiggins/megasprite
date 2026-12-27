import 'package:flutter/material.dart';

/// Asks whether a dropped image should be imported as a sprite sheet.
///
/// Resolves to true for a sprite sheet, false (or dismissal) for a normal
/// single sprite.
Future<bool> showSpriteSheetPrompt(
  BuildContext context,
  String fileName,
) async {
  final isSpriteSheet = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Import Image'),
      content: Text('Is "$fileName" a sprite sheet?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('No, single sprite'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Yes, import as sprite sheet'),
        ),
      ],
    ),
  );
  return isSpriteSheet ?? false;
}
