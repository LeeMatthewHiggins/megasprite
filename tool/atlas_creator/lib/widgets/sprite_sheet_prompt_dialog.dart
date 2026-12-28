import 'package:atlas_creator/widgets/editor_dialog.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Returns true for a sheet, false for one sprite, or null on cancellation.
Future<bool?> chooseSpriteSheetImport(BuildContext context, String fileName) {
  return showDialog<bool>(
    context: context,
    builder: (context) => EditorDialog(
      title: 'Import image',
      icon: LucideIcons.image,
      width: 380,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(fileName, maxLines: 3, overflow: TextOverflow.ellipsis),
          ShadButton.outline(
            leading: const Icon(LucideIcons.image, size: 16),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Single sprite'),
          ),
          ShadButton(
            leading: const Icon(LucideIcons.grid2x2, size: 16),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sprite sheet'),
          ),
        ],
      ),
    ),
  );
}
