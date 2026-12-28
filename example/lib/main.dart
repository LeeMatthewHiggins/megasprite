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

void main() => runApp(
      MegaSpriteExampleApp(initialIdea: Uri.base.queryParameters['idea']),
    );

/// The example gallery. The demos also have standalone entry points.
class MegaSpriteExampleApp extends StatelessWidget {
  /// Runs offline using generated art or local files.
  const MegaSpriteExampleApp({this.initialIdea, super.key});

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
        home: ideaPage(initialIdea) ?? const _Gallery(),
      );
}

class _Gallery extends StatelessWidget {
  const _Gallery();

  @override
  Widget build(BuildContext context) {
    Widget demo(IconData icon, String title, String body, Widget page) =>
        ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          leading: Icon(icon, color: const Color(0xff65ebce)),
          title: Text(title),
          subtitle: Text(body),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => page),
          ),
        );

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
                demo(
                  Icons.cell_tower_rounded,
                  'Signal Isle',
                  'Lead four scouts through the palms and disable two relays.',
                  const SignalIsle(),
                ),
                demo(
                  Icons.sports_motorsports_rounded,
                  'Pocket Rally',
                  'Race four miniature cars across breakfast and art supplies.',
                  const PocketRally(),
                ),
                demo(
                  Icons.rocket_launch_rounded,
                  'Ring Miner',
                  'Fly a mining ship, cut asteroids and collect buried ore.',
                  const RingMiner(),
                ),
                demo(
                  Icons.view_in_ar_rounded,
                  'Idea gallery',
                  'Mix lights, bend a lighthouse and explore a turtle.',
                  const IdeaGallery(),
                ),
                demo(
                  Icons.grid_view_rounded,
                  'Shadow grid',
                  'Stream lit islands as you pan, zoom and cut the stone.',
                  const ShadowGridPage(),
                ),
                demo(
                  Icons.auto_awesome,
                  'Orbit',
                  'Compare Atlas and Shader with 2,048 moving stars.',
                  const QuickStartPage(),
                ),
                demo(
                  Icons.layers_outlined,
                  'Stack lab',
                  'Rotate two models and inspect per-slice distance fields.',
                  const StackLabPage(),
                ),
                demo(
                  Icons.grid_view,
                  'Pack and reload',
                  'Build an atlas, export a ZIP and draw the reloaded sprites.',
                  const AtlasRoundTripPage(),
                ),
                demo(
                  Icons.file_open_outlined,
                  'Drop a file',
                  'Animate a local image or single-page atlas ZIP.',
                  const DropDemo(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
