import 'package:atlas_creator/widgets/editor_dialog.dart';
import 'package:flutter/material.dart';
import 'package:megasprite/megasprite.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ExportSettings {
  const ExportSettings({
    required this.metadataFormat,
    required this.baseName,
    required this.exportAsZip,
  });

  final SerializerFormat metadataFormat;
  final String baseName;
  final bool exportAsZip;
}

class ExportDialog extends StatefulWidget {
  const ExportDialog({
    this.initialMetadataFormat = SerializerFormat.texturePackerJson,
    super.key,
  });

  final SerializerFormat initialMetadataFormat;

  @override
  State<ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<ExportDialog> {
  late SerializerFormat _metadataFormat = widget.initialMetadataFormat;
  static const _defaultName = 'atlas';
  String _baseName = _defaultName;
  bool _exportAsZip = true;

  String? get _nameError {
    if (_baseName.isEmpty) return 'Enter a base name.';
    if (_baseName.contains(RegExp(r'[/\\]'))) {
      return 'Use a name without a path.';
    }
    return null;
  }

  String get _files {
    final name = _exportAsZip ? AtlasArchive.descriptorBaseName : _baseName;
    final files =
        '$name.${_metadataFormat.fileExtension} and ${_baseName}_0.png';
    return _exportAsZip ? '$_baseName.zip includes $files.' : files;
  }

  void _export() {
    if (_nameError != null) return;
    Navigator.of(context).pop(
      ExportSettings(
        metadataFormat: _metadataFormat,
        baseName: _baseName,
        exportAsZip: _exportAsZip,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return EditorDialog(
      title: 'Export atlas',
      icon: LucideIcons.download,
      action: ShadButton(
        enabled: _nameError == null,
        onPressed: _export,
        child: const Text('Export'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          EditorField(
            label: 'Base name',
            error: _nameError,
            child: ShadInput(
              initialValue: _defaultName,
              autocorrect: false,
              onChanged: (name) => setState(() => _baseName = name.trim()),
              onSubmitted: (_) => _export(),
            ),
          ),
          EditorSelect<SerializerFormat>(
            label: 'Metadata format',
            value: _metadataFormat,
            options: SerializerFormat.values,
            display: (format) => switch (format) {
              SerializerFormat.texturePackerJson => 'TexturePacker JSON',
              SerializerFormat.minimalJson => 'Minimal JSON',
              SerializerFormat.yaml => 'YAML',
            },
            hint: _metadataFormat == SerializerFormat.yaml
                ? 'MegaSprite can only load JSON metadata.'
                : null,
            onChanged: (format) => setState(() => _metadataFormat = format),
          ),
          const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          ShadSwitch(
            value: _exportAsZip,
            onChanged: (value) => setState(() => _exportAsZip = value),
            label: const Text('Export as ZIP'),
            sublabel: _nameError == null ? Text(_files) : null,
          ),
        ],
      ),
    );
  }
}
