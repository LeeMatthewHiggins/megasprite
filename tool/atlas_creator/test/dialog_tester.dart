import 'package:atlas_creator/widgets/editor_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class DialogResult<T> {
  const DialogResult(this.value);
  final Future<T?> value;
}

Future<DialogResult<T>> openDialog<T>(
  WidgetTester tester,
  Future<T?> Function(BuildContext context) show,
) async {
  const key = ValueKey('home');
  await tester.pumpWidget(
    ShadApp(
      theme: ShadThemeData(
        brightness: Brightness.dark,
        colorScheme: const ShadZincColorScheme.dark(),
      ),
      home: const SizedBox.shrink(key: key),
    ),
  );
  final result = show(tester.element(find.byKey(key)));
  await tester.pumpAndSettle();
  return DialogResult(result);
}

Future<DialogResult<T>> showEditorDialog<T>(
  WidgetTester tester,
  Widget dialog,
) => openDialog<T>(
  tester,
  (context) => showDialog<T>(context: context, builder: (_) => dialog),
);

void phoneSize(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(320, 480)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Finder inputFor(String label) => find.descendant(
  of: find.widgetWithText(EditorField, label),
  matching: find.byType(ShadInput),
);

bool buttonEnabled(WidgetTester tester, String label) =>
    tester.widget<ShadButton>(find.widgetWithText(ShadButton, label)).enabled;
