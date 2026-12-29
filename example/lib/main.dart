import 'package:flutter/material.dart';
import 'package:megasprite_example/atlas_round_trip.dart';
import 'package:megasprite_example/drop_demo.dart';
import 'package:megasprite_example/idea_gallery.dart';
import 'package:megasprite_example/pocket_rally.dart';
import 'package:megasprite_example/quick_start.dart';
import 'package:megasprite_example/ring_miner.dart';
import 'package:megasprite_example/shadow_grid.dart';
import 'package:megasprite_example/signal_isle.dart';
import 'package:megasprite_example/stack_lab.dart';
import 'package:megasprite_example/surface_lab.dart';

void main() {
  final query = Uri.base.queryParameters;
  runApp(
    MegaSpriteExampleApp(
      initialDemo: query['demo'],
      initialIdea: query['idea'],
    ),
  );
}

enum _Demo {
  signalIsle(
    'signal-isle',
    Icons.cell_tower_rounded,
    'Signal Isle',
    'Lead four scouts through the palms and disable two relays.',
    SignalIsle(),
  ),
  pocketRally(
    'pocket-rally',
    Icons.sports_motorsports_rounded,
    'Pocket Rally',
    'Race four miniature cars across breakfast and art supplies.',
    PocketRally(),
  ),
  ringMiner(
    'ring-miner',
    Icons.rocket_launch_rounded,
    'Ring Miner',
    'Fly a mining ship, cut asteroids and collect buried ore.',
    RingMiner(),
  ),
  ideaGallery(
    'idea-gallery',
    Icons.view_in_ar_rounded,
    'Idea gallery',
    'Mix lights, bend a lighthouse and explore a turtle.',
    IdeaGallery(),
  ),
  shadowGrid(
    'shadow-grid',
    Icons.grid_view_rounded,
    'Shadow grid',
    'Stream lit islands as you pan, zoom and cut the stone.',
    ShadowGridPage(),
  ),
  orbit(
    'orbit',
    Icons.auto_awesome,
    'Orbit',
    'Compare Atlas and Shader with 2,048 moving stars.',
    QuickStartPage(),
  ),
  stackLab(
    'stack-lab',
    Icons.layers_outlined,
    'Stack lab',
    'Rotate two models and inspect per-slice distance fields.',
    StackLabPage(),
  ),
  surfaceLab(
    'surface-lab',
    Icons.storefront_outlined,
    'Surface lab',
    'Turn a kiosk and switch the panels, rooftop sign and light on and off.',
    SurfaceLabPage(),
  ),
  packAndReload(
    'pack-and-reload',
    Icons.grid_view,
    'Pack and reload',
    'Build an atlas, export a ZIP and draw the reloaded sprites.',
    AtlasRoundTripPage(),
  ),
  dropAFile(
    'drop-a-file',
    Icons.file_open_outlined,
    'Drop a file',
    'Animate a local image or single-page atlas ZIP.',
    DropDemo(),
  );

  const _Demo(this.slug, this.icon, this.title, this.description, this.page);

  final String slug;
  final IconData icon;
  final String title;
  final String description;
  final Widget page;
}

/// Resolve a direct example link. Existing experiment links take precedence.
Widget? demoPage(String? demo, {String? idea}) =>
    ideaPage(idea) ??
    _Demo.values.where((entry) => entry.slug == demo).firstOrNull?.page;

/// The example gallery. The demos also have standalone entry points.
class MegaSpriteExampleApp extends StatelessWidget {
  /// Runs offline using generated art or local files.
  const MegaSpriteExampleApp({this.initialDemo, this.initialIdea, super.key});

  /// Optional example selected by the web gallery's `?demo=` parameter.
  final String? initialDemo;

  /// Optional experiment selected by the web gallery's `?idea=` parameter.
  final String? initialIdea;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'MegaSprite',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xff0b1220),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xff65ebce),
            brightness: Brightness.dark,
          ),
        ),
        home: demoPage(initialDemo, idea: initialIdea) ?? const _Gallery(),
      );
}

class _Gallery extends StatelessWidget {
  const _Gallery();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                const Text(
                  'MegaSprite',
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
                ),
                Image.asset(
                  'assets/stacks.png',
                  semanticLabel:
                      'Stacked lighthouse, roadster and contour view',
                ),
                for (final demo in _Demo.values)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    leading: Icon(demo.icon, color: const Color(0xff65ebce)),
                    title: Text(demo.title),
                    subtitle: Text(demo.description),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(builder: (_) => demo.page),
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
