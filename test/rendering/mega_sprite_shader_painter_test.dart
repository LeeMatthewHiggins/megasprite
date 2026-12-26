import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite/megasprite.dart';

const _red = Sprite(
  sourceRect: Rect.fromLTWH(0, 0, 4, 4),
  rect: Rect.fromLTWH(0, 0, 4, 4),
);
const _blue = Sprite(
  sourceRect: Rect.fromLTWH(4, 0, 4, 4),
  rect: Rect.fromLTWH(0, 0, 4, 4),
);

Future<SpriteAtlas> _atlas() async {
  final recorder = PictureRecorder();
  Canvas(recorder)
    ..drawRect(_red.sourceRect, Paint()..color = const Color(0xffff0000))
    ..drawRect(_blue.sourceRect, Paint()..color = const Color(0xff0000ff));
  final picture = recorder.endRecording();
  final image = await picture.toImage(8, 4);
  picture.dispose();
  return SpriteAtlas(image: image);
}

Future<List<int>> _sample(Picture picture) async {
  final image = await picture.toImage(4, 4);
  final rgba = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  picture.dispose();
  return rgba.sublist(0, 4);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SpriteAtlas atlas;
  late FragmentShader shader;
  late MegaSpriteShaderPainter painter;
  final sprites = <Sprite>[];
  final encoded = <SpriteMetrics>[];
  final drawn = <(int, SpriteMetrics)>[];
  var requestedId = 0;

  setUp(() async {
    atlas = await _atlas();
    final program =
        await FragmentProgram.fromAsset('shaders/sprite_shader.frag');
    shader = program.fragmentShader();
    sprites
      ..clear()
      ..add(_red);
    encoded.clear();
    drawn.clear();
    requestedId = 1;
    var sceneId = 0;
    painter = MegaSpriteShaderPainter(
      atlas: atlas,
      shader: shader,
      sprites: sprites,
      cellSize: 16,
      onBeforePaint: () => sceneId = requestedId,
      frameId: () => sceneId,
      onMetricsUpdate: encoded.add,
      onFrameDrawn: (id, metrics) => drawn.add((id, metrics)),
    );
  });

  tearDown(() async {
    painter.dispose();
    await painter.pendingUpload;
    shader.dispose();
    atlas.dispose();
  });

  Picture paint([Size size = const Size(32, 16)]) {
    final recorder = PictureRecorder();
    painter.paint(Canvas(recorder), size);
    return recorder.endRecording();
  }

  test('tracks the generation drawn and its immutable coverage', () async {
    final first = paint();
    expect(drawn, isEmpty);
    await painter.pendingUpload;
    expect(await _sample(first), [0, 0, 0, 0]);

    expect(await _sample(paint()), [255, 0, 0, 255]);
    expect(encoded, hasLength(1));
    expect(drawn.single, (1, encoded.first));

    requestedId = 2;
    sprites
      ..clear()
      ..addAll(List.filled(256, _blue));
    final stale = paint();
    requestedId = 3;
    paint().dispose();
    expect(encoded, hasLength(2));
    expect(drawn.map((entry) => entry.$1), [1, 1, 1]);
    expect(drawn.last.$2.coverage!.droppedSprites, 0);
    expect(encoded.first.cellCounts, [1, 0]);
    expect(() => encoded.first.cellCounts[0]++, throwsUnsupportedError);
    await painter.pendingUpload;
    expect(await _sample(stale), [255, 0, 0, 255]);

    sprites.removeLast();
    expect(await _sample(paint()), [0, 0, 255, 255]);
    expect(drawn.last, (2, encoded[1]));
    expect(drawn.last.$2.coverage!.droppedSprites, 1);
    expect(drawn.last.$2.cellCounts, [255, 0]);
    await painter.pendingUpload;
    paint().dispose();
    expect(drawn.last, (3, encoded[2]));
    expect(drawn.last.$2.coverage!.droppedSprites, 0);
    expect(encoded, hasLength(3));
  });

  test('resizing invalidates old draws and pending uploads', () async {
    paint().dispose();
    await painter.pendingUpload;
    paint().dispose();
    expect(drawn, hasLength(1));

    // Transpose the grid without changing its number of cells.
    const tall = Size(16, 32);
    paint(tall).dispose();
    expect(drawn, hasLength(1));
    await painter.pendingUpload;
    paint(tall).dispose();
    expect(drawn.last.$2.gridColumns, 1);
    expect(drawn.last.$2.gridRows, 2);

    // Resize twice while an upload is in progress, returning to the old size.
    requestedId++;
    paint(tall).dispose();
    paint(const Size(32, 32)).dispose();
    paint(tall).dispose();
    await painter.pendingUpload;
    paint(tall).dispose();
    expect(drawn.map((entry) => entry.$1), [1, 1, 1]);
    await painter.pendingUpload;
    paint(tall).dispose();
    expect(drawn.last.$1, requestedId);
  });

  test('repaints without telemetry continue uploading new sprite data',
      () async {
    painter.dispose();
    painter = MegaSpriteShaderPainter(
      atlas: atlas,
      shader: shader,
      sprites: sprites,
      cellSize: 16,
    );
    paint().dispose();
    await painter.pendingUpload;
    sprites[0] = _blue;
    expect(await _sample(paint()), [255, 0, 0, 255]);
    await painter.pendingUpload;
    expect(await _sample(paint()), [0, 0, 255, 255]);
  });

  test('disposal releases the pending image without issuing a draw', () async {
    final original = Image.onCreate;
    final decoded = <Image>[];
    Image.onCreate = (image) {
      original?.call(image);
      decoded.add(image);
    };
    addTearDown(() => Image.onCreate = original);
    paint().dispose();
    painter.dispose();
    await painter.pendingUpload;
    expect(decoded, hasLength(1));
    expect(decoded.every((image) => image.debugDisposed), isTrue);
    expect(drawn, isEmpty);
    expect(atlas.image.debugDisposed, isFalse);
  });

  test('batch edits after paint cannot change a pending scaled draw', () async {
    painter.dispose();
    final batch = SpriteBatch(1);
    void update(double x, Rect source) {
      batch.setSprite(
        0,
        x: x,
        y: 3,
        width: 4,
        height: 4,
        sourceRect: source,
      );
    }

    update(15, _red.sourceRect); // Spans two cells.
    painter = MegaSpriteShaderPainter.batch(
      batch: batch,
      atlas: atlas,
      shader: shader,
      cellSize: 16,
      frameId: () => requestedId,
      onFrameDrawn: (id, metrics) => drawn.add((id, metrics)),
    );

    Future<void> checkDraw(int x, int color) async {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder)
        ..translate(7, 5)
        ..scale(2);
      painter.paint(canvas, const Size(32, 16));
      final picture = recorder.endRecording();
      addTearDown(picture.dispose);
      final image = await picture.toImage(78, 40);
      addTearDown(image.dispose);
      final pixels = (await image.toByteData())!;
      for (var i = 0; i < image.width * image.height; i++) {
        final dx = i % image.width - (7 + 2 * x);
        final dy = i ~/ image.width - 11;
        final inside = dx >= 0 && dx < 8 && dy >= 0 && dy < 8;
        expect(pixels.getUint32(i * 4), inside ? color : 0);
      }
    }

    paint().dispose();
    update(20, _blue.sourceRect);
    await painter.pendingUpload;
    await checkDraw(15, 0xff0000ff);
    expect(drawn.single.$2.cellCounts, [1, 1]);
    requestedId++;
    paint().dispose();
    await painter.pendingUpload;
    await checkDraw(20, 0x0000ffff);
    expect(drawn.last.$1, requestedId);
    expect(drawn.last.$2.cellCounts, [0, 1]);
  });

  test('detects unsupported grids before allocation', () {
    expect(
      MegaSpriteShaderPainter.supportsGrid(const Size(800, 500), 16),
      isTrue,
    );
    expect(MegaSpriteShaderPainter.supportsGrid(Size.zero, 16), isFalse);
    expect(
      MegaSpriteShaderPainter.supportsGrid(const Size(32, 16), 0),
      isFalse,
    );
    const huge = Size(1920, 1200);
    expect(MegaSpriteShaderPainter.supportsGrid(huge, 16), isFalse);
    final recorder = PictureRecorder();
    expect(() => painter.paint(Canvas(recorder), huge), throwsUnsupportedError);
    recorder.endRecording().dispose();
    expect(encoded, isEmpty);
  });
}
