import 'package:atlas_creator/widgets/editor_dialog.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:megasprite/megasprite.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AtlasSettingsDialog extends StatefulWidget {
  const AtlasSettingsDialog({
    required this.sizePreset,
    required this.padding,
    required this.allowRotation,
    required this.trimTolerance,
    required this.packingAlgorithm,
    required this.scalePercent,
    super.key,
  });

  final AtlasSizePreset sizePreset;
  final int padding;
  final bool allowRotation;
  final int trimTolerance;
  final PackingAlgorithm packingAlgorithm;
  final double scalePercent;

  @override
  State<AtlasSettingsDialog> createState() => _AtlasSettingsDialogState();
}

class _AtlasSettingsDialogState extends State<AtlasSettingsDialog> {
  static const _scaleOptions = [5.0, 12.5, 25.0, 50.0, 75.0, 100.0];
  static const _webSupportedPresets = [
    AtlasSizePreset.size512,
    AtlasSizePreset.size1k,
    AtlasSizePreset.size2k,
    AtlasSizePreset.size4k,
  ];

  late AtlasSizePreset _sizePreset = widget.sizePreset;
  late bool _allowRotation = widget.allowRotation;
  late PackingAlgorithm _packingAlgorithm = widget.packingAlgorithm;
  late double _scalePercent = widget.scalePercent;
  late final _padding = EditorNumber(
    widget.padding,
    min: AtlasBuilderConfig.minPadding,
    max: AtlasBuilderConfig.maxPadding,
  );
  late final _trim = EditorNumber(
    widget.trimTolerance,
    min: AtlasBuilderConfig.minTrimTolerance,
    max: AtlasBuilderConfig.maxTrimTolerance,
  );

  @override
  void dispose() {
    _padding.dispose();
    _trim.dispose();
    super.dispose();
  }

  static String _formatPercent(double value) {
    return value == value.truncateToDouble() ? '${value.toInt()}%' : '$value%';
  }

  void _apply() {
    Navigator.of(context).pop(
      AtlasSettings(
        sizePreset: _sizePreset,
        padding: _padding.number!,
        allowRotation: _allowRotation,
        trimTolerance: _trim.number!,
        packingAlgorithm: _packingAlgorithm,
        scalePercent: _scalePercent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const availablePresets = kIsWeb
        ? _webSupportedPresets
        : AtlasSizePreset.values;
    return EditorDialog(
      title: 'Atlas settings',
      icon: LucideIcons.slidersHorizontal,
      action: ShadButton(
        enabled: _padding.number != null && _trim.number != null,
        onPressed: _apply,
        child: const Text('Apply'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(
                flex: 3,
                child: EditorSelect<AtlasSizePreset>(
                  label: 'Page size',
                  value: _sizePreset,
                  options: availablePresets,
                  display: (preset) =>
                      '${preset.dimension} × ${preset.dimension}',
                  onChanged: (value) => setState(() => _sizePreset = value),
                ),
              ),
              Expanded(
                flex: 2,
                child: EditorSelect<double>(
                  label: 'Scale',
                  value: _scalePercent,
                  options: _scaleOptions,
                  display: _formatPercent,
                  onChanged: (value) => setState(() => _scalePercent = value),
                ),
              ),
            ],
          ),
          EditorSelect<PackingAlgorithm>(
            label: 'Packing algorithm',
            value: _packingAlgorithm,
            options: PackingAlgorithm.values,
            display: (algorithm) => algorithm.label,
            onChanged: (value) => setState(() => _packingAlgorithm = value),
          ),
          const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(
                child: EditorNumberField(
                  label: 'Padding (px)',
                  controller: _padding,
                  onChanged: () => setState(() {}),
                ),
              ),
              Expanded(
                child: EditorNumberField(
                  label: 'Trim tolerance',
                  controller: _trim,
                  onChanged: () => setState(() {}),
                ),
              ),
            ],
          ),
          Text(
            _trim.number == 0
                ? 'Only fully transparent edges are trimmed.'
                : 'A higher tolerance trims more of the translucent edges.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: ShadTheme.of(context).colorScheme.mutedForeground,
            ),
          ),
          ShadSwitch(
            value: _allowRotation,
            onChanged: (value) => setState(() => _allowRotation = value),
            label: const Text('Allow rotation'),
            sublabel: const Text('Turn sprites by 90° to save space.'),
          ),
        ],
      ),
    );
  }
}

class AtlasSettings {
  const AtlasSettings({
    required this.sizePreset,
    required this.padding,
    required this.allowRotation,
    required this.trimTolerance,
    required this.packingAlgorithm,
    required this.scalePercent,
  });

  final AtlasSizePreset sizePreset;
  final int padding;
  final bool allowRotation;
  final int trimTolerance;
  final PackingAlgorithm packingAlgorithm;
  final double scalePercent;
}
