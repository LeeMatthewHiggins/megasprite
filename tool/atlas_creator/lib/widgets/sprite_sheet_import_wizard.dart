import 'package:atlas_creator/screens/atlas_creator_screen.dart';
import 'package:atlas_creator/services/sprite_sheet_slicer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

/// The outcome of a completed sprite sheet import.
class SpriteSheetImportResult {
  const SpriteSheetImportResult({
    required this.entries,
    required this.animationName,
    required this.createAnimation,
  });

  /// Sliced cell sprites in row-major order.
  final List<SpriteEntry> entries;

  /// Suggested name for the animation built from the sheet.
  final String animationName;

  /// Whether the caller should build an animation from [entries].
  ///
  /// A sprite sheet isn't always a sequence of animation frames — it might
  /// just be a convenient way to import a batch of unrelated sprites — so
  /// this is left to the user to decide.
  final bool createAnimation;
}

/// Wizard dialog that slices a dropped sprite sheet into grid cells.
///
/// Pops with a [SpriteSheetImportResult] on import, or null on cancel.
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
  static const double _dialogWidth = 480;
  static const double _previewMaxHeight = 280;

  late final TextEditingController _nameController;
  late final TextEditingController _columnsController;
  late final TextEditingController _rowsController;

  int? _imageWidth;
  int? _imageHeight;
  bool _skipEmpty = true;
  bool _createAnimation = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: _defaultName());
    _decodeImageSize();

    final (columns, rows) = _guessGrid();
    _columnsController = TextEditingController(text: '$columns');
    _rowsController = TextEditingController(text: '$rows');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _columnsController.dispose();
    _rowsController.dispose();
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
    if (decoded == null) {
      _error = 'Could not decode this image.';
      return;
    }
    _imageWidth = decoded.width;
    _imageHeight = decoded.height;
  }

  (int, int) _guessGrid() {
    final width = _imageWidth;
    final height = _imageHeight;
    if (width == null || height == null) {
      return (_fallbackGridDimension, _fallbackGridDimension);
    }

    final cellSize = width < height ? width : height;
    final columns = width ~/ cellSize;
    final rows = height ~/ cellSize;
    if (columns == 1 && rows == 1) {
      return (_fallbackGridDimension, _fallbackGridDimension);
    }
    return (columns, rows);
  }

  int? get _columns => _parseGridValue(_columnsController.text, _imageWidth);

  int? get _rows => _parseGridValue(_rowsController.text, _imageHeight);

  int? _parseGridValue(String text, int? maxCells) {
    final value = int.tryParse(text);
    if (value == null || value < 1 || value > _maxGridDimension) return null;
    if (maxCells != null && value > maxCells) return null;
    return value;
  }

  String get _sheetName => _nameController.text.trim();

  bool get _canImport =>
      _error == null &&
      _columns != null &&
      _rows != null &&
      _sheetName.isNotEmpty;

  void _import() {
    final columns = _columns!;
    final rows = _rows!;

    final SlicedSpriteSheet sliced;
    try {
      sliced = SpriteSheetSlicer.slice(
        bytes: widget.entry.bytes,
        baseIdentifier: _sheetName,
        columns: columns,
        rows: rows,
        skipEmpty: _skipEmpty,
      );
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    }

    if (sliced.entries.isEmpty) {
      setState(() => _error = 'All cells are empty; nothing to import.');
      return;
    }

    Navigator.of(context).pop(
      SpriteSheetImportResult(
        entries: sliced.entries,
        animationName: _sheetName.split('/').last,
        createAnimation: _createAnimation,
      ),
    );
  }

  String? get _cellInfo {
    final width = _imageWidth;
    final height = _imageHeight;
    final columns = _columns;
    final rows = _rows;
    if (width == null || height == null || columns == null || rows == null) {
      return null;
    }

    final cellWidth = width ~/ columns;
    final cellHeight = height ~/ rows;
    final buffer = StringBuffer(
      '$columns x $rows cells of $cellWidth x $cellHeight px',
    );
    if (cellWidth * columns != width || cellHeight * rows != height) {
      buffer.write(' (right/bottom remainder discarded)');
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final columns = _columns;
    final rows = _rows;
    final frameCount = columns != null && rows != null ? columns * rows : null;

    return AlertDialog(
      title: const Text('Import Sprite Sheet'),
      content: SizedBox(
        width: _dialogWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  helperText: 'Sprites are named <name>/<row>_<column>',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _GridDimensionField(
                      controller: _columnsController,
                      label: 'Columns',
                      onChanged: () => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _GridDimensionField(
                      controller: _rowsController,
                      label: 'Rows',
                      onChanged: () => setState(() {}),
                    ),
                  ),
                ],
              ),
              CheckboxListTile(
                value: _skipEmpty,
                onChanged: (value) =>
                    setState(() => _skipEmpty = value ?? true),
                title: const Text('Skip empty frames'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
              ),
              CheckboxListTile(
                value: _createAnimation,
                onChanged: (value) =>
                    setState(() => _createAnimation = value ?? true),
                title: const Text('Create animation from these frames'),
                subtitle: const Text(
                  'Off if this sheet is just a batch of unrelated sprites',
                ),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
              ),
              if (_cellInfo != null)
                Text(
                  _cellInfo!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    style: TextStyle(color: colorScheme.error),
                  ),
                ),
              if (_imageWidth != null && _imageHeight != null) ...[
                const SizedBox(height: 16),
                _SheetPreview(
                  bytes: widget.entry.bytes,
                  imageWidth: _imageWidth!,
                  imageHeight: _imageHeight!,
                  columns: columns,
                  rows: rows,
                  maxHeight: _previewMaxHeight,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _canImport ? _import : null,
          child: Text(
            frameCount == null ? 'Import' : 'Import $frameCount frames',
          ),
        ),
      ],
    );
  }
}

class _GridDimensionField extends StatelessWidget {
  const _GridDimensionField({
    required this.controller,
    required this.label,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (_) => onChanged(),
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
    required this.maxHeight,
  });

  final Uint8List bytes;
  final int imageWidth;
  final int imageHeight;
  final int? columns;
  final int? rows;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: AspectRatio(
          aspectRatio: imageWidth / imageHeight,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: colorScheme.outlineVariant),
            ),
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
                      lineColor: colorScheme.primary,
                      remainderColor: colorScheme.error.withValues(alpha: 0.3),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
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
        imageHeight != oldDelegate.imageHeight;
  }
}
