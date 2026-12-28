part of 'island.dart';

// Keep the parser and its source spans out of the terrain bake isolate.
// A validated map contains only immutable Dart lists, points and props.
final class _MapReader {
  _MapReader(this.file, String text, Set<String> keys) {
    final Object? data = loadYaml(text, sourceUrl: Uri.parse(file));
    _root = _mapping('', data, keys);
  }

  final String file;
  late final YamlMap _root;

  Never fail(String path, String reason) =>
      throw FormatException('$file $path — $reason');

  YamlMap _mapping(String path, Object? raw, Set<String> keys) {
    if (raw is! YamlMap) fail(path, 'Expected a mapping');
    for (final key in raw.keys) {
      if (!keys.contains(key)) fail(path, 'Unknown key "$key"');
    }
    return raw;
  }

  double _number(String path, Object? value) {
    if (value is! num || !value.isFinite) {
      fail(path, 'Expected a finite number');
    }
    return value.toDouble();
  }

  Offset _point(String path, Object? value) {
    if (value is! YamlList || value.length != 2) fail(path, 'Expected [x, y]');
    final p =
        Offset(_number('$path.x', value[0]), _number('$path.y', value[1]));
    if (!(Offset.zero & const Size(Island.width, Island.height)).contains(p)) {
      fail(path, 'Position $p lies outside the island map');
    }
    return p;
  }

  List<T> _list<T>(
    String path,
    Object? value,
    T Function(String, Object?) read, {
    int minimum = 0,
  }) {
    if (value is! YamlList) fail(path, 'Expected a list');
    if (value.length < minimum) fail(path, 'Expected at least $minimum points');
    return List<T>.unmodifiable([
      for (var i = 0; i < value.length; i++) read('$path[$i]', value[i]),
    ]);
  }

  Offset point(String key) => _point(key, _root[key]);

  List<Offset> points(String key, {int minimum = 0}) =>
      _list(key, _root[key], _point, minimum: minimum);

  List<List<Offset>> trails() => _list(
        'trails',
        _root['trails'],
        (path, trail) => _list(path, trail, _point, minimum: 2),
      );

  List<Prop> props() => _list('props', _root['props'], _prop);

  static final _models = Model.values.asNameMap();

  Prop _prop(String path, Object? value) {
    final data = _mapping(path, value, const {'model', 'at', 'yaw', 'scale'});
    final model = _models[data['model']];
    if (model == null) fail('$path.model', 'Unknown model "${data['model']}"');
    final p = _point('$path.at', data['at']);
    double optional(String key, double fallback) =>
        data.containsKey(key) ? _number('$path.$key', data[key]) : fallback;
    final scale = optional('scale', 1);
    if (scale <= 0) fail('$path.scale', 'Expected a positive scale');
    return Prop(model, p.dx, p.dy, optional('yaw', 0), scale);
  }
}
