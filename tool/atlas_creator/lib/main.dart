import 'package:atlas_creator/screens/atlas_creator_screen.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() => runApp(const AtlasCreatorApp());

class AtlasCreatorApp extends StatelessWidget {
  const AtlasCreatorApp({super.key});

  static const _colors = ShadZincColorScheme.dark(
    background: Color(0xff141519),
    foreground: Color(0xfff3f4f7),
    primary: Color(0xff71eac9),
    primaryForeground: Color(0xff082821),
    mutedForeground: Color(0xffa5a9b4),
    muted: Color(0xff23252c),
    accent: Color(0xff292c34),
    card: Color(0xff191b20),
    popover: Color(0xff1b1d23),
    border: Color(0xff2c2f37),
    input: Color(0xff383c46),
    ring: Color(0xff59cbae),
    selection: Color(0x665cd1b6),
  );

  @override
  Widget build(BuildContext context) {
    return ShadApp(
      title: 'MegaSprite Atlas Creator',
      theme: ShadThemeData(
        brightness: Brightness.dark,
        colorScheme: _colors,
        radius: BorderRadius.circular(7),
        ghostButtonTheme: ShadButtonTheme(foregroundColor: _colors.foreground),
        outlineButtonTheme: ShadButtonTheme(
          foregroundColor: _colors.foreground,
        ),
      ),
      materialThemeBuilder: (context, theme) => theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          surfaceContainerLowest: const Color(0xff0e0f13),
          surfaceContainerLow: const Color(0xff181a20),
          surfaceContainer: _colors.card,
          surfaceContainerHigh: _colors.muted,
          surfaceContainerHighest: _colors.accent,
          onSurfaceVariant: _colors.mutedForeground,
          outlineVariant: _colors.border,
          outline: _colors.input,
          primaryContainer: const Color(0xff173c35),
          onPrimaryContainer: _colors.primary,
        ),
        dividerColor: _colors.border,
        tooltipTheme: const TooltipThemeData(
          waitDuration: Duration(milliseconds: 340),
        ),
      ),
      home: const AtlasCreatorScreen(),
    );
  }
}
