import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:megasprite/megasprite.dart';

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

  late AtlasSizePreset _sizePreset;
  late int _padding;
  late bool _allowRotation;
  late int _trimTolerance;
  late PackingAlgorithm _packingAlgorithm;
  late double _scalePercent;

  @override
  void initState() {
    super.initState();
    _sizePreset = widget.sizePreset;
    _padding = widget.padding;
    _allowRotation = widget.allowRotation;
    _trimTolerance = widget.trimTolerance;
    _packingAlgorithm = widget.packingAlgorithm;
    _scalePercent = widget.scalePercent;
  }

  static String _formatPercent(double value) {
    return value == value.truncateToDouble() ? '${value.toInt()}%' : '$value%';
  }

  @override
  Widget build(BuildContext context) {
    const availablePresets =
        kIsWeb ? _webSupportedPresets : AtlasSizePreset.values;

    return AlertDialog(
      title: const Text('Atlas Settings'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDropdownRow(
              label: 'Size',
              child: DropdownButton<AtlasSizePreset>(
                value: _sizePreset,
                isExpanded: true,
                underline: const SizedBox.shrink(),
                items: availablePresets.map((preset) {
                  return DropdownMenuItem(
                    value: preset,
                    child: Text(preset.label),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _sizePreset = value);
                },
              ),
            ),
            const SizedBox(height: 16),
            _buildStepperRow(
              label: 'Padding',
              value: _padding,
              suffix: 'px',
              min: 0,
              max: 16,
              onChanged: (value) => setState(() => _padding = value),
            ),
            const SizedBox(height: 16),
            _buildSwitchRow(
              label: 'Allow Rotation',
              value: _allowRotation,
              onChanged: (value) => setState(() => _allowRotation = value),
            ),
            const SizedBox(height: 16),
            _buildStepperRow(
              label: 'Trim Tolerance',
              value: _trimTolerance,
              min: AtlasBuilderConfig.minTrimTolerance,
              max: AtlasBuilderConfig.maxTrimTolerance,
              onChanged: (value) => setState(() => _trimTolerance = value),
            ),
            const SizedBox(height: 16),
            _buildDropdownRow(
              label: 'Packing Algorithm',
              child: DropdownButton<PackingAlgorithm>(
                value: _packingAlgorithm,
                isExpanded: true,
                underline: const SizedBox.shrink(),
                items: PackingAlgorithm.values.map((alg) {
                  return DropdownMenuItem(
                    value: alg,
                    child: Text(alg.label),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _packingAlgorithm = value);
                },
              ),
            ),
            const SizedBox(height: 16),
            _buildDropdownRow(
              label: 'Scale',
              child: DropdownButton<double>(
                value: _scalePercent,
                isExpanded: true,
                underline: const SizedBox.shrink(),
                items: _scaleOptions.map((scale) {
                  return DropdownMenuItem(
                    value: scale,
                    child: Text(_formatPercent(scale)),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _scalePercent = value);
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            AtlasSettings(
              sizePreset: _sizePreset,
              padding: _padding,
              allowRotation: _allowRotation,
              trimTolerance: _trimTolerance,
              packingAlgorithm: _packingAlgorithm,
              scalePercent: _scalePercent,
            ),
          ),
          child: const Text('Apply'),
        ),
      ],
    );
  }

  Widget _buildDropdownRow({
    required String label,
    required Widget child,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 140,
          child: Text(label),
        ),
        Expanded(child: child),
      ],
    );
  }

  Widget _buildStepperRow({
    required String label,
    required int value,
    required int min,
    required int max,
    required ValueChanged<int> onChanged,
    String? suffix,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 140,
          child: Text(label),
        ),
        Expanded(
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.remove, size: 18),
                onPressed: value > min ? () => onChanged(value - 1) : null,
              ),
              Expanded(
                child: Text(
                  suffix != null ? '$value $suffix' : '$value',
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add, size: 18),
                onPressed: value < max ? () => onChanged(value + 1) : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSwitchRow({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 140,
          child: Text(label),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
        ),
      ],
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
