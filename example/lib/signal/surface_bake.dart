part of 'models.dart';

const _columnsAcross = 8;
const _columnWidth = _tile * _columnsAcross;
const _rowBytes = _tile * 4;
const _sliceWidth = _tile * FieldModels.atlasColumns;

Rect _columnRect(int index) => Rect.fromLTWH(
      index % _columnsAcross * _tile.toDouble(),
      index ~/ _columnsAcross * _tile.toDouble(),
      _tile.toDouble(),
      _tile.toDouble(),
    );

typedef _SurfaceSheets = ({Image surface, Image columns, List<double> radii});

// Read back once. Only the raster bytes and dimensions cross the isolate
// boundary. The UI isolate owns all pictures, painters and image handles.
Future<_SurfaceSheets> _bakeSurfaces(Image colour, List<int> counts) async {
  final bytes = await colour.toByteData();
  if (bytes == null) throw StateError('Could not read the model atlas');
  final data = await compute(
    _lightMaps,
    (rgba: Uint8List.sublistView(bytes), counts: counts),
    debugLabel: 'Signal Isle surface bake',
  );
  final images = await Future.wait(
    [
      uploadStackSheet(data.surface, width: _sliceWidth),
      uploadStackSheet(data.columns, width: _columnWidth),
    ],
    cleanUp: (image) => image.dispose(),
  );
  return (surface: images[0], columns: images[1], radii: data.radii);
}

typedef _BakeInput = ({Uint8List rgba, List<int> counts});
typedef _Maps = ({Uint8List surface, Uint8List columns, List<double> radii});

_Maps _lightMaps(_BakeInput input) {
  // After reading a form we can overwrite just its tiles with surface data.
  // This avoids a second full-size atlas allocation during the bake.
  final surface = input.rgba;
  final rows = (input.counts.length / _columnsAcross).ceil();
  final columns = Uint8List(rows * _columnWidth * _rowBytes);
  final radii = <double>[];
  var first = 0;
  for (final (index, layers) in input.counts.indexed) {
    final strip = _extract(surface, first, layers);
    final normals = bakeStackSurface(
      strip,
      side: _tile,
      layers: layers,
      columns: 1,
    );
    final rect = _columnRect(index);
    final base = (rect.top.toInt() * _columnWidth + rect.left.toInt()) * 4;
    _pack(surface, normals, first, columns, base);
    radii.add(_radius(columns, base));
    first += layers;
  }
  // Match the baker's opaque-air convention even in unused trailing tiles.
  final capacity = surface.length ~/ (_rowBytes * _tile);
  for (var index = first; index < capacity; index++) {
    var row = _sliceOrigin(index);
    for (var y = 0; y < _tile; y++) {
      for (var x = 3; x < _rowBytes; x += 4) {
        surface[row + x] = 255;
      }
      row += _sliceWidth * 4;
    }
  }
  return (surface: surface, columns: columns, radii: radii);
}

int _sliceOrigin(int index) =>
    (index ~/ FieldModels.atlasColumns * _sliceWidth +
        index % FieldModels.atlasColumns) *
    _rowBytes;

// A single vertical strip always has complete rows. Let the gallery baker
// pad each volume independently so the last plane of one stack never
// contributes to the gradient or ambient occlusion of the next stack.
Uint8List _extract(Uint8List pixels, int first, int layers) {
  final strip = Uint8List(_rowBytes * _tile * layers);
  var write = 0;
  for (var z = 0; z < layers; z++) {
    var read = _sliceOrigin(first + z);
    for (var y = 0; y < _tile; y++) {
      strip.setRange(write, write + _rowBytes, pixels, read);
      read += _sliceWidth * 4;
      write += _rowBytes;
    }
  }
  return strip;
}

void _pack(
  Uint8List surface,
  Uint8List strip,
  int first,
  Uint8List columns,
  int base,
) {
  var read = 0;
  for (var z = 0; read < strip.length; z++) {
    var write = _sliceOrigin(first + z);
    for (var y = 0; y < _tile; y++) {
      surface.setRange(write, write + _rowBytes, strip, read);
      final row = base + y * _columnWidth * 4;
      for (var x = 0; x < _rowBytes; x += 4) {
        if (strip[read + x + 2] == 0) continue;
        final p = row + x;
        if (columns[p + 3] == 0) columns[p + 1] = z;
        columns[p + 2] = z + 1;
        columns[p + 3] = 255;
      }
      read += _rowBytes;
      write += _sliceWidth * 4;
    }
  }
}

// The height tile is the union of all occupied XY positions. For an even
// side length each far corner has integer distances from the tile centre.
double _radius(Uint8List columns, int base) {
  const half = _tile ~/ 2;
  var farthest = 0;
  for (var y = 0; y < _tile; y++) {
    final row = base + y * _columnWidth * 4;
    final dy = y < half ? half - y : y + 1 - half;
    for (var x = 0; x < _tile; x++) {
      if (columns[row + x * 4 + 3] == 0) continue;
      final dx = x < half ? half - x : x + 1 - half;
      farthest = math.max(farthest, dx * dx + dy * dy);
    }
  }
  return math.sqrt(farthest);
}
