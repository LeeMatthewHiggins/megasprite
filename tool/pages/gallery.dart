const _repo = 'https://github.com/LeeMatthewHiggins/megasprite';
const _source = '$_repo/blob/main/example/lib';
const _guide = '$_repo/blob/main/example/README.md';

typedef _Entry = ({
  String id,
  String title,
  String source,
  String alt,
  String instructions,
});

const _games = <_Entry>[
  (
    id: 'signal-isle',
    title: 'Signal Isle',
    source: 'signal_isle',
    alt: 'Four scouts on the beach below two jungle radio towers',
    instructions: 'Tap to move or attack. Press G to aim a grenade. '
        'Destroy both relays and get your squad back to the beach.',
  ),
  (
    id: 'pocket-rally',
    title: 'Pocket Rally',
    source: 'pocket_rally',
    alt: 'Four miniature cars on the starting grid beside a stack of pancakes',
    instructions: 'Race across a breakfast table or an art desk. '
        'Use the arrow keys to drive and Space to slide around corners.',
  ),
  (
    id: 'ring-miner',
    title: 'Ring Miner',
    source: 'ring_miner',
    alt: 'A mining laser splits an asteroid above a blue planet',
    instructions: 'Aim with the mouse. Hold the left button for thrust '
        'and the right button to cut through an asteroid and collect ore.',
  ),
];

const _examples = <_Entry>[
  (
    id: 'surface-lab',
    title: 'Surface lab',
    source: 'surface_lab',
    alt: 'A stack of slices becomes a citrus kiosk with a rooftop sign',
    instructions: 'Drag to rotate and tilt a juice kiosk. Switch off the '
        'panels, sign or light to see how each part works.',
  ),
  (
    id: 'shadow-grid',
    title: 'Shadow grid',
    source: 'shadow_grid',
    alt: 'Lit ruins on islands in the shadow grid',
    instructions: 'Drag to stream islands into view. Tap the stone to cut '
        'a hole and see the shadows change.',
  ),
  (
    id: 'orbit',
    title: 'Orbit',
    source: 'quick_start',
    alt: 'A field of orbiting stars',
    instructions: 'Switch between Atlas and Shader to compare two ways '
        'of drawing the same moving stars.',
  ),
  (
    id: 'pack-and-reload',
    title: 'Pack and reload',
    source: 'atlas_round_trip',
    alt: 'Green, yellow and red coins drawn from a reloaded atlas',
    instructions: 'See three generated PNGs packed into a ZIP and drawn '
        'again from the archive. The demo runs automatically.',
  ),
  (
    id: 'drop-a-file',
    title: 'Drop a file',
    source: 'drop_demo',
    alt: 'Blue squares moving in a wave after a local image is dropped',
    instructions: 'On desktop, drag a local image or a single-page atlas '
        'ZIP into the window to animate 50 sprites.',
  ),
];

// In the same order as the frames on example/assets/ideas.png.
const _ideas = {
  'shadows': 'Shadow play',
  'watch': 'Night watch',
  'jelly': 'Jelly',
  'frost': 'Winter',
  'blueprint': 'Blueprint',
  'scatter': 'Disintegration',
  'hologram': 'Hologram',
  'anatomy': 'Under the shell',
  'carve': 'Shell damage',
  'scan': 'Pulse scan',
  'print': 'Light printer',
  'ember': 'Ember drift',
};

const _presets = {
  'pbr': 'Materials',
  'reflections': 'Reflections',
  'lights': 'Moving lights',
  'tiled': 'Tiled lights',
  'cuts': 'Spatial cuts',
  'pan': 'Fast pan',
};

final galleryAssets = [
  'tool/pages/gallery.css',
  'tool/pages/mark.svg',
  'example/assets/stacks.png',
  'example/assets/ideas.png',
  for (final game in _games) 'doc/${game.id}.png',
  for (final demo in _examples) 'doc/${demo.id}.png',
  'doc/atlas-creator.png',
];

String _card(_Entry entry, {bool game = false}) => '''
<article id="${entry.id}">
  <img src="${entry.id}.png" alt="${entry.alt}" loading="lazy">
  <h3><a href="examples/?demo=${entry.id}">${entry.title}<span aria-hidden="true">→</span></a></h3>
  <p>${entry.instructions}</p>
  <div class="links">
    ${game ? '<a href="$_guide#${entry.id}" aria-label="${entry.title} controls">Controls</a>' : ''}
    <a href="$_source/${entry.source}.dart" aria-label="${entry.title} source code">Source ↗</a>
  </div>
</article>''';

String _ideasGrid() {
  final links = <String>[];
  for (final (i, idea) in _ideas.entries.indexed) {
    final x = i * 100 / (_ideas.length - 1);
    links.add('''
<a href="examples/?idea=${idea.key}">
  <span style="background-position: $x% 0"></span>${idea.value}
</a>''');
  }
  return links.join('\n');
}

String galleryHtml() => '''
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>MegaSprite · Flutter games, examples and Atlas Creator</title>
  <meta name="description" content="Play three Flutter games, explore twelve sprite effects and pack your own atlas with MegaSprite. Each demo includes Dart source.">
  <meta name="theme-color" content="#0b1220">
  <link rel="icon" href="mark.svg">
  <link rel="stylesheet" href="gallery.css">
</head>
<body>
  <header>
    <a class="brand" href="./"><img src="mark.svg" alt="" width="36" height="36">MegaSprite</a>
    <nav aria-label="Gallery">
      <a href="#games">Games</a>
      <a href="#ideas">Effects</a>
      <a href="#examples">Examples</a>
      <a href="#atlas-creator">Atlas Creator</a>
    </nav>
    <a href="$_repo" class="github">GitHub ↗</a>
  </header>

  <main>
    <section id="stack-lab" class="feature">
      <div>
        <p class="label">Interactive gallery</p>
        <h1>Sprite stacks<br>in <em>Flutter.</em></h1>
        <p>Drag to turn a lighthouse or a roadster. Pull the layers apart to see how flat sprites give each model depth.</p>
        <div class="links">
          <a class="button" href="examples/?demo=stack-lab">Open Stack lab</a>
          <a href="$_source/stack_lab.dart">Source ↗</a>
        </div>
      </div>
      <a href="examples/?demo=stack-lab" aria-label="Explore the models in Stack lab">
        <img src="stacks.png" width="1200" height="412" alt="Lighthouse, roadster and a translucent view of the lighthouse slices">
      </a>
    </section>

    <section id="games">
      <h2>Games</h2>
      <div class="cards games">
        ${_games.map((entry) => _card(entry, game: true)).join()}
      </div>
    </section>

    <section id="ideas">
      <div class="heading">
        <h2>Idea gallery</h2>
        <div class="links">
          <a href="examples/?demo=idea-gallery">Open gallery →</a>
          <a href="$_source/idea_gallery.dart">Source ↗</a>
        </div>
      </div>
      <p>Choose an effect, then drag the light, bend the tower or cut into a shell.</p>
      <div class="ideas">${_ideasGrid()}</div>
      <div class="presets">
        <h3>More experiments</h3>
        ${_presets.entries.map((item) => '<a href="examples/?idea=${item.key}">${item.value}</a>').join()}
      </div>
    </section>

    <section id="examples">
      <h2>Examples</h2>
      <div class="cards examples">
        ${_examples.map(_card).join()}
      </div>
    </section>

    <section id="atlas-creator" class="feature">
      <a href="atlas-creator/" aria-label="Launch Atlas Creator">
        <img src="atlas-creator.png" loading="lazy" alt="Sprite list and atlas preview in MegaSprite Atlas Creator">
      </a>
      <div>
        <p class="label">Browser editor</p>
        <h2>Atlas Creator</h2>
        <p>Drop in a sprite sheet or a set of images. Arrange the frames, preview your animation and export an atlas ZIP.</p>
        <div class="links">
          <a class="button" href="atlas-creator/">Open editor</a>
          <a href="$_repo/blob/main/tool/atlas_creator/README.md">Guide</a>
          <a href="$_repo/tree/main/tool/atlas_creator/lib">Source ↗</a>
        </div>
      </div>
    </section>
  </main>

  <footer>
    <span>MegaSprite · Flutter &amp; WebAssembly</span>
    <div class="links">
      <a href="examples/">All demos</a>
      <a href="$_guide">Guide</a>
      <a href="https://pub.dev/packages/megasprite">pub.dev ↗</a>
    </div>
  </footer>
</body>
</html>
''';
