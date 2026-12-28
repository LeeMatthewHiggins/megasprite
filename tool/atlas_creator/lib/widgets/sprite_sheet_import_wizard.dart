import 'dart:math' as math;

import 'package:atlas_creator/models/sprite_entry.dart';
import 'package:atlas_creator/services/sprite_sheet_slicer.dart';
import 'package:atlas_creator/widgets/editor_controls.dart';
import 'package:atlas_creator/widgets/editor_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:shadcn_ui/shadcn_ui.dart';

class SpriteSheetImportResult {
  const SpriteSheetImportResult({
    required this.entries,
    required this.animationName,
    required this.createAnimation,
  });

  final List<SpriteEntry> entries;

  final String animationName;

  final bool createAnimation;
}

class SpriteSheetImportWizard extends StatefulWidget {
  const SpriteSheetImportWizard({required this.entry, super.key});

  final SpriteEntry entry;

  @override
  State<SpriteSheetImportWizard> createState() =>
      _SpriteSheetImportWizardState();
}

class _SpriteSheetImportWizardState extends State<SpriteSheetImportWizard> {
  static const int _maxGridDimension = 256;
  static const int _fallbackGridDimension = 4;

  late final EditorNumber _columns;
  late final EditorNumber _rows;
  late String _name;
  int? _imageWidth;
  int? _imageHeight;
  bool _skipEmpty = true;
  bool _createAnimation = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = _defaultName();
    _decodeImageSize();
    final (columns, rows) = _guessGrid();
    _columns = _dimension(columns, _imageWidth);
    _rows = _dimension(rows, _imageHeight);
  }

  EditorNumber _dimension(int guess, int? pixels) {
    final max = math.min(pixels ?? _maxGridDimension, _maxGridDimension);
    return EditorNumber(math.min(guess, max), min: 1, max: max);
  }

  @override
  void dispose() {
    _columns.dispose();
    _rows.dispose();
    super.dispose();
  }

  String _defaultName() {
    final identifier = widget.entry.identifier;
    final dotIndex = identifier.lastIndexOf('.');
    if (dotIndex <= identifier.lastIndexOf('/')) return identifier;
    return identifier.substring(0, dotIndex);
  }

  void _decodeImageSize() {
    img.Image? decoded;
    try {
      decoded = img.decodeImage(widget.entry.bytes);
    } on Object catch (_) {
      decoded = null;
    }
    _imageWidth = decoded?.width;
    _imageHeight = decoded?.height;
  }

  (int, int) _guessGrid() {
    final width = _imageWidth;
    final height = _imageHeight;
    if (width == null || height == null) {
      return (_fallbackGridDimension, _fallbackGridDimension);
    }

    final cellSize = math.min(width, height);
    final columns = width ~/ cellSize;
    final rows = height ~/ cellSize;
    if (columns == 1 && rows == 1) {
      return (_fallbackGridDimension, _fallbackGridDimension);
    }
    return (columns, rows);
  }

  bool get _canImport =>
      _imageWidth != null &&
      _columns.number != null &&
      _rows.number != null &&
      _name.isNotEmpty;

  void _changed() => setState(() => _error = null);

  void _import() {
    if (!_canImport) return;
    final SlicedSpriteSheet sliced;
    try {
      sliced = SpriteSheetSlicer.slice(
        bytes: widget.entry.bytes,
        baseIdentifier: _name,
        columns: _columns.number!,
        rows: _rows.number!,
        skipEmpty: _skipEmpty,
      );
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    }

    if (sliced.entries.isEmpty) {
      setState(
        () => _error =
            'All frames are transparent. Turn off “Skip empty frames” to keep them.',
      );
      return;
    }

    Navigator.of(context).pop(
      SpriteSheetImportResult(
        entries: sliced.entries,
        animationName: _name.split('/').last,
        createAnimation: _createAnimation,
      ),
    );
  }

  String get _importLabel {
    final columns = _columns.number;
    final rows = _rows.number;
    if (_imageWidth == null || columns == null || rows == null) {
      return 'Import';
    }
    final count = columns * rows;
    return count == 1 ? 'Import 1 frame' : 'Import $count frames';
  }

  @override
  Widget build(BuildContext context) {
    final width = _imageWidth;
    final height = _imageHeight;
    final colors = ShadTheme.of(context).colorScheme;
    return EditorDialog(
      title: 'Import sprite sheet',
      icon: LucideIcons.grid2x2,
      width: 512,
      action: ShadButton(
        enabled: _canImport,
        onPressed: _import,
        child: Text(_importLabel),
      ),
      child: width == null || height == null
          ? Text(
              'Could not decode this image.',
              style: TextStyle(color: colors.destructive),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                _SheetPreview(
                  bytes: widget.entry.bytes,
                  imageWidth: width,
                  imageHeight: height,
                  columns: _columns.number,
                  rows: _rows.number,
                ),
                EditorField(
                  label: 'Name',
                  error: _name.isEmpty ? 'Enter a name.' : null,
                  child: ShadInput(
                    initialValue: _defaultName(),
                    autocorrect: false,
                    onChanged: (value) {
                      _name = value.trim();
                      _changed();
                    },
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Expanded(
                      child: EditorNumberField(
                        controller: _columns,
                        label: 'Columns',
                        onChanged: _changed,
                      ),
                    ),
                    Expanded(
                      child: EditorNumberField(
                        controller: _rows,
                        label: 'Rows',
                        onChanged: _changed,
                      ),
                    ),
                  ],
                ),
                ShadCheckbox(
                  value: _skipEmpty,
                  label: const Text('Skip empty frames'),
                  onChanged: (value) {
                    _skipEmpty = value;
                    _changed();
                  },
                ),
                ShadCheckbox(
                  value: _createAnimation,
                  label: const Text('Create animation'),
                  onChanged: (value) =>
                      setState(() => _createAnimation = value),
                ),
                if (_error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(color: colors.destructive),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _SheetPreview extends StatelessWidget {
  const _SheetPreview({
    required this.bytes,
    required this.imageWidth,
    required this.imageHeight,
    required this.columns,
    required this.rows,
  });

  final Uint8List bytes;
  final int imageWidth;
  final int imageHeight;
  final int? columns;
  final int? rows;

  String get _summary {
    final cols = columns;
    final lines = rows;
    if (cols == null || lines == null) {
      return '$imageWidth × $imageHeight px';
    }
    final width = imageWidth ~/ cols;
    final height = imageHeight ~/ lines;
    final result =
        '$imageWidth × $imageHeight px  ·  $width × $height px per frame';
    if (imageWidth % cols != 0 || imageHeight % lines != 0) {
      return '$result\nRed edges will be discarded.';
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.card,
            border: Border.all(color: colors.border),
            borderRadius: theme.radius,
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 144),
                child: AspectRatio(
                  aspectRatio: imageWidth / imageHeight,
                  child: Checkerboard(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(
                          bytes,
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.none,
                        ),
                        if (columns != null && rows != null)
                          CustomPaint(
                            painter: _GridOverlayPainter(
                              columns: columns!,
                              rows: rows!,
                              imageWidth: imageWidth,
                              imageHeight: imageHeight,
                              lineColor: colors.primary,
                              remainderColor: colors.destructive.withValues(
                                alpha: .6,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Text(
          _summary,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: colors.mutedForeground),
        ),
      ],
    );
  }
}

class _GridOverlayPainter extends CustomPainter {
  const _GridOverlayPainter({
    required this.columns,
    required this.rows,
    required this.imageWidth,
    required this.imageHeight,
    required this.lineColor,
    required this.remainderColor,
  });

  final int columns;
  final int rows;
  final int imageWidth;
  final int imageHeight;
  final Color lineColor;
  final Color remainderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cellWidth = imageWidth ~/ columns;
    final cellHeight = imageHeight ~/ rows;
    if (cellWidth == 0 || cellHeight == 0) return;

    final scaleX = size.width / imageWidth;
    final scaleY = size.height / imageHeight;
    final usedWidth = cellWidth * columns * scaleX;
    final usedHeight = cellHeight * rows * scaleY;

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1;

    for (var column = 1; column < columns; column++) {
      final x = column * cellWidth * scaleX;
      canvas.drawLine(Offset(x, 0), Offset(x, usedHeight), linePaint);
    }
    for (var row = 1; row < rows; row++) {
      final y = row * cellHeight * scaleY;
      canvas.drawLine(Offset(0, y), Offset(usedWidth, y), linePaint);
    }

    final remainderPaint = Paint()..color = remainderColor;
    if (usedWidth < size.width) {
      canvas.drawRect(
        Rect.fromLTRB(usedWidth, 0, size.width, size.height),
        remainderPaint,
      );
    }
    if (usedHeight < size.height) {
      canvas.drawRect(
        Rect.fromLTRB(0, usedHeight, usedWidth, size.height),
        remainderPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_GridOverlayPainter oldDelegate) {
    return columns != oldDelegate.columns ||
        rows != oldDelegate.rows ||
        imageWidth != oldDelegate.imageWidth ||
        imageHeight != oldDelegate.imageHeight ||
        lineColor != oldDelegate.lineColor ||
        remainderColor != oldDelegate.remainderColor;
  }
}
