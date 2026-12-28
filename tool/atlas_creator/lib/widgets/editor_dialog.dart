import 'package:atlas_creator/widgets/editor_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class EditorDialog extends StatelessWidget {
  const EditorDialog({
    required this.title,
    required this.icon,
    required this.child,
    this.action,
    this.width = 468,
    super.key,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? action;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final size = MediaQuery.sizeOf(context);
    final height = size.height - MediaQuery.viewInsetsOf(context).bottom;
    final inset = size.width < 420 ? 16.0 : 22.0;
    void cancel() => Navigator.of(context).pop();
    return Padding(
      padding: const EdgeInsets.all(12),
      child: ShadDialog(
        constraints: BoxConstraints(maxWidth: width),
        removeBorderRadiusWhenTiny: false,
        padding: EdgeInsets.all(inset),
        closeIcon: EditorIconButton(
          tooltip: 'Close',
          icon: LucideIcons.x,
          onPressed: cancel,
        ),
        closeIconPosition: ShadPosition.directional(
          top: inset - 2,
          end: inset - 8,
          textDirection: Directionality.of(context),
        ),
        gap: 16,
        titlePinned: height >= 320,
        actionsPinned: height >= 220,
        title: Semantics(
          header: true,
          child: Row(
            spacing: 10,
            children: [
              Icon(icon, color: theme.colorScheme.primary, size: 19),
              Expanded(child: Text(title, textAlign: TextAlign.start)),
              const SizedBox(width: 22),
            ],
          ),
        ),
        expandActionsWhenTiny: false,
        actionsAxis: Axis.vertical,
        actions: [
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              ShadButton.outline(
                onPressed: cancel,
                child: const Text('Cancel'),
              ),
              if (action != null) action!,
            ],
          ),
        ],
        child: child,
      ),
    );
  }
}

class EditorField extends StatelessWidget {
  const EditorField({
    required this.label,
    required this.child,
    this.hint,
    this.error,
    super.key,
  });

  final String label;
  final Widget child;
  final String? hint;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = ShadTheme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        ExcludeSemantics(child: Text(label, style: text.labelLarge)),
        Semantics(label: label, child: child),
        if (error != null || hint != null)
          Semantics(
            liveRegion: error != null,
            child: Text(
              error ?? hint!,
              style: text.bodySmall?.copyWith(
                color: error != null
                    ? colors.destructive
                    : colors.mutedForeground,
              ),
            ),
          ),
      ],
    );
  }
}

class EditorSelect<T> extends StatelessWidget {
  const EditorSelect({
    required this.label,
    required this.value,
    required this.options,
    required this.display,
    required this.onChanged,
    this.hint,
    super.key,
  });

  final String label;
  final T value;
  final Iterable<T> options;
  final String Function(T) display;
  final ValueChanged<T> onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return EditorField(
      label: label,
      hint: hint,
      child: ShadSelect<T>(
        initialValue: value,
        minWidth: 0,
        selectedOptionBuilder: (context, option) => Text(display(option)),
        options: [
          for (final option in options)
            ShadOption<T>(value: option, child: Text(display(option))),
        ],
        onChanged: (option) {
          if (option != null) onChanged(option);
        },
      ),
    );
  }
}

class EditorNumber extends TextEditingController {
  EditorNumber(int initial, {required this.min, required this.max})
    : super(text: '$initial');

  final int min;
  final int max;

  int? get number {
    final parsed = int.tryParse(text);
    if (parsed == null || parsed < min || parsed > max) return null;
    return parsed;
  }
}

class EditorNumberField extends StatelessWidget {
  const EditorNumberField({
    required this.label,
    required this.controller,
    required this.onChanged,
    super.key,
  });

  final String label;
  final EditorNumber controller;
  final VoidCallback onChanged;

  void _setValue(int number) {
    controller.text = '$number';
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final value = controller.number;
    return EditorField(
      label: label,
      error: value == null
          ? 'Enter ${controller.min}–${controller.max}.'
          : null,
      child: ShadInput(
        controller: controller,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) => onChanged(),
        padding: const EdgeInsets.all(3),
        gap: 0,
        leading: EditorIconButton(
          tooltip: 'Decrease ${label.toLowerCase()}',
          icon: LucideIcons.minus,
          onPressed: value != null && value > controller.min
              ? () => _setValue(value - 1)
              : null,
        ),
        trailing: EditorIconButton(
          tooltip: 'Increase ${label.toLowerCase()}',
          icon: LucideIcons.plus,
          onPressed: value != null && value < controller.max
              ? () => _setValue(value + 1)
              : null,
        ),
      ),
    );
  }
}
