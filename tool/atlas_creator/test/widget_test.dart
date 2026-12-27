import 'package:atlas_creator/main.dart';
import 'package:atlas_creator/screens/atlas_creator_screen.dart';
import 'package:atlas_creator/widgets/atlas_preview_panel.dart';
import 'package:atlas_creator/widgets/sprite_file_tree.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AtlasCreatorApp builds', (WidgetTester tester) async {
    await tester.pumpWidget(const AtlasCreatorApp());

    expect(find.byType(AtlasCreatorScreen), findsOneWidget);
    expect(find.byType(SpriteFileTree), findsOneWidget);
    expect(find.byType(AtlasPreviewPanel), findsOneWidget);
  });
}
