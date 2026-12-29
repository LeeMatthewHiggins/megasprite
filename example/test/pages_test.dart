import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/atlas_round_trip.dart';
import 'package:megasprite_example/drop_demo.dart';
import 'package:megasprite_example/idea_gallery.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/stage.dart';
import 'package:megasprite_example/main.dart';
import 'package:megasprite_example/pocket_rally.dart';
import 'package:megasprite_example/quick_start.dart';
import 'package:megasprite_example/ring_miner.dart';
import 'package:megasprite_example/shadow_grid.dart';
import 'package:megasprite_example/signal_isle.dart';
import 'package:megasprite_example/stack_lab.dart';
import 'package:megasprite_example/surface_lab.dart';

import '../../tool/pages/gallery.dart';

void main() {
  final html = galleryHtml();
  final links = RegExp('href="(examples/[^"]*)"')
      .allMatches(html)
      .map((match) => Uri.parse(match[1]!).queryParameters);

  test('every gallery link opens the corresponding Flutter example', () {
    final pages = {
      for (final slug in links.map((link) => link['demo']).whereType<String>())
        slug: demoPage(slug).runtimeType,
    };
    expect(pages, {
      'signal-isle': SignalIsle,
      'pocket-rally': PocketRally,
      'ring-miner': RingMiner,
      'idea-gallery': IdeaGallery,
      'shadow-grid': ShadowGridPage,
      'orbit': QuickStartPage,
      'stack-lab': StackLabPage,
      'surface-lab': SurfaceLabPage,
      'pack-and-reload': AtlasRoundTripPage,
      'drop-a-file': DropDemo,
    });
    expect(html, contains('href="atlas-creator/"'));
  });

  test('effect links follow the sprite sheet and open the intended idea', () {
    final names = links.map((link) => link['idea']).whereType<String>();
    expect(names.take(galleryOrder.length), galleryOrder.map((i) => i.name));
    for (final name in names) {
      final page = demoPage(null, idea: name);
      expect(page, isNotNull, reason: name);
      final idea = Idea.values.asNameMap()[name];
      if (idea != null) {
        expect((page! as IdeaGallery).initialIdea, idea);
      }
    }
  });

  test('valid experiment links take priority and broken links fall back', () {
    expect(demoPage('orbit', idea: 'signal'), isA<SignalIsle>());
    expect(demoPage('orbit', idea: 'typo'), isA<QuickStartPage>());
    expect(demoPage('typo'), isNull);
    expect(demoPage(null), isNull);
  });
}
