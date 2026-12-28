import 'package:atlas_creator/models/sprite_entry.dart';
import 'package:atlas_creator/services/sprite_drop_handler.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<List<SpriteEntry>?> pickSprites() async {
  final result = await FilePicker.platform.pickFiles(
    allowMultiple: true,
    type: FileType.custom,
    allowedExtensions: ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'zip'],
    withData: true,
  );
  if (result == null) return null;
  return SpriteDropHandler().processPickerFiles(result.files);
}

class SpriteDropZone extends StatefulWidget {
  const SpriteDropZone({required this.onDrop, required this.child, super.key});
  final ValueChanged<DropDoneDetails>? onDrop;
  final Widget child;

  @override
  State<SpriteDropZone> createState() => _SpriteDropZoneState();
}

class _SpriteDropZoneState extends State<SpriteDropZone> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return DropTarget(
      enable: widget.onDrop != null,
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (details) {
        setState(() => _dragging = false);
        widget.onDrop?.call(details);
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_dragging && widget.onDrop != null)
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(width: 2, color: colors.primary),
                  color: colors.background.withValues(alpha: .94),
                ),
                child: Center(
                  child: Text(
                    'Drop to import',
                    style: ShadTheme.of(context).textTheme.h3,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ImportArtwork extends StatelessWidget {
  const ImportArtwork({
    required this.onImport,
    required this.onSample,
    super.key,
  });
  final VoidCallback onImport;
  final VoidCallback onSample;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _SampleArt(),
            const SizedBox(height: 24),
            Text(
              'Create your atlas',
              style: theme.textTheme.h2.copyWith(
                fontSize: 28,
                letterSpacing: -.95,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Drop images, a folder or a ZIP file here.',
              style: theme.textTheme.muted.copyWith(
                fontSize: 15,
                color: theme.colorScheme.mutedForeground,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                ShadButton(
                  onPressed: onImport,
                  leading: const Icon(LucideIcons.folderOpen, size: 16),
                  child: const Text('Import sprites'),
                ),
                ShadButton.outline(
                  onPressed: onSample,
                  leading: const Icon(LucideIcons.play, size: 15),
                  child: const Text('Try sample'),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              'PNG, JPG, GIF, WebP and BMP',
              textAlign: TextAlign.center,
              style: theme.textTheme.muted.copyWith(
                fontSize: 12,
                color: theme.colorScheme.mutedForeground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SampleArt extends StatelessWidget {
  const _SampleArt();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 210,
      height: 108,
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (final (name, angle, x, dy) in [
            ('crystal', -.21, -62.0, 9.0),
            ('heart', .21, 62.0, 9.0),
            ('slime_1', 0.0, 0.0, -5.0),
          ])
            Transform.translate(
              offset: Offset(x, dy),
              child: Transform.rotate(
                angle: angle,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: angle == 0
                        ? const Color(0xff252a32)
                        : const Color(0xff1e2028),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: angle == 0
                          ? const Color(0xff535963)
                          : const Color(0xff383d49),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x65000000),
                        blurRadius: 15,
                        offset: Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Image.asset(
                      'assets/sample/$name.png',
                      filterQuality: FilterQuality.none,
                      excludeFromSemantics: true,
                      width: angle == 0 ? 59 : 49,
                      height: angle == 0 ? 59 : 49,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class SourceGallery extends StatelessWidget {
  const SourceGallery({
    required this.sprites,
    required this.selected,
    required this.onSelect,
    super.key,
  });
  final List<SpriteEntry> sprites;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return GridView.builder(
      padding: const EdgeInsets.all(20),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 148,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        mainAxisExtent: 142,
      ),
      itemCount: sprites.length,
      itemBuilder: (context, index) {
        final file = sprites[index];
        final active = selected == file.identifier;
        return Tooltip(
          message: file.identifier,
          child: Material(
            color: active ? colors.primary.withValues(alpha: .08) : colors.card,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(color: active ? colors.primary : colors.border),
            ),
            child: InkWell(
              onTap: () => onSelect(file.identifier),
              child: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Image.memory(
                        file.bytes,
                        cacheWidth: 192,
                        filterQuality: FilterQuality.none,
                        errorBuilder: (_, error, stack) =>
                            const Icon(LucideIcons.imageOff),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                    child: Text(
                      file.identifier.split('/').last,
                      style: ShadTheme.of(context).textTheme.small,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
