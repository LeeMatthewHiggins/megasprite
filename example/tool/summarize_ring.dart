// From example/ run dart tool/summarize_ring.dart pass-a.jsonl pass-b.jsonl
import 'dart:convert';
import 'dart:io';

typedef _Row = Map<String, Object?>;
typedef _Trials = Map<int, Map<String, List<_Row>>>;

const _modes = ['unlit', 'lights', 'shadows'];
// Compare the simulated flight, independent of when uploads became drawable.
const _workload = [
  'samples',
  'warmup',
  'width',
  'height',
  'displayHz',
  'dpr',
  'visibleMin',
  'visibleMax',
  'visibleMean',
  'strikes',
  'splits',
  'mined',
  'travel',
];

num _number(_Row row, String key) {
  final value = row[key];
  if (value is num && value.isFinite && value >= 0) return value;
  throw FormatException('Invalid or missing $key');
}

num _p95(_Row row, String key) {
  final times = row[key];
  if (times is! _Row) throw FormatException('Invalid or missing $key');
  return _number(times, 'p95') / 1000;
}

void _read(String file, _Trials trials) {
  final seen = <int, Set<String>>{};
  final lines = File(file).readAsLinesSync();
  for (final (index, line) in lines.indexed) {
    if (line.trim().isEmpty) continue;
    try {
      final row = jsonDecode(line);
      if (row is! _Row) throw const FormatException('Expected a JSON object');
      final n = row['requested'];
      final mode = row['mode'];
      if (n is! int || n < 0 || mode is! String || !_modes.contains(mode)) {
        throw FormatException('Invalid scene $n or mode $mode');
      }
      if (!(seen[n] ??= {}).add(mode)) {
        throw FormatException('Duplicate $n/$mode');
      }
      if (row['samples'] is! int ||
          _number(row, 'samples') == 0 ||
          row['timedFrames'] != row['samples']) {
        throw FormatException('Incomplete frame timings for $n/$mode');
      }
      if (row['clean120'] is! bool) {
        throw const FormatException('Invalid or missing clean120');
      }
      if (row['release'] != true || row['prepare'] is! bool) {
        throw const FormatException(
          'Expected release results with scheduling metadata',
        );
      }
      if (mode == 'unlit' && _number(row, 'litMean') != 0 ||
          mode != 'unlit' && _number(row, 'litMean') <= 0) {
        throw FormatException('Unexpected active lights for $n/$mode');
      }
      final scene = trials[n] ??= {};
      if (scene.isNotEmpty) {
        final ref = scene.values.first.first;
        if (row['prepare'] != ref['prepare'] ||
            (row['large'] == true) != (ref['large'] == true)) {
          throw FormatException('Mismatched flight or schedule for $n/$mode');
        }
      }
      for (final key in _workload) {
        final value = _number(row, key);
        if (scene.isNotEmpty && scene.values.first.first[key] != value) {
          throw FormatException('Mismatched $key for $n/$mode');
        }
      }
      (scene[mode] ??= []).add(row);
    } on FormatException catch (error) {
      throw FormatException('$file:${index + 1} ${error.message}');
    }
  }
  if (seen.isEmpty) throw FormatException('No trials in $file');
  for (final entry in seen.entries) {
    final missing = _modes.where((mode) => !entry.value.contains(mode));
    if (missing.isNotEmpty) {
      throw FormatException(
        '$file missing ${missing.join(', ')} for ${entry.key}',
      );
    }
  }
}

String _table(_Trials trials) {
  final out = StringBuffer()
    ..writeln('| Scene | Mode | Visible mean (range) | Drawn | Lit | FPS | '
        'Fresh Hz | Missed | Stale | Build p95 ms | Raster p95 ms | '
        'Cadence | Clean |')
    ..writeln('| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | '
        '---: | ---: | ---: | ---: | ---: |');
  for (final n in trials.keys.toList()..sort()) {
    for (final mode in _modes) {
      final rows = trials[n]![mode]!;
      final first = rows.first;
      String mean(String key) =>
          (rows.fold<num>(0, (sum, r) => sum + _number(r, key)) / rows.length)
              .toStringAsFixed(1);
      String runs(String key, int digits) => rows.map((r) {
            final value = key.endsWith('Us') ? _p95(r, key) : _number(r, key);
            return value.toStringAsFixed(digits);
          }).join(' / ');
      final clean = rows.where((r) => r['clean120'] == true).length;
      final cadence = rows.where((r) => r['cadence120'] == true).length;
      final label = n == 0
          ? 'Stock'
          : first['large'] == true
              ? '$n large'
              : '$n';
      final timing = first['prepare'] == true ? ' prepared' : '';
      out.writeln(
        '| $label$timing | $mode | ${mean('visibleMean')} '
        '(${first['visibleMin']}–${first['visibleMax']}) | '
        '${mean('drawnMean')} | ${mean('litMean')} | ${runs('fps', 2)} | '
        '${runs('freshHz', 2)} | ${runs('missedSlots120', 0)} | '
        '${runs('staleFrames', 0)} | ${runs('buildUs', 3)} | '
        '${runs('rasterUs', 3)} | $cadence/${rows.length} | $clean/${rows.length} |',
      );
    }
  }
  return out.toString();
}

void main(List<String> files) {
  if (files.isEmpty) {
    stderr.writeln('Usage: dart tool/summarize_ring.dart FILE.jsonl [...]');
    exitCode = 64;
    return;
  }
  try {
    final trials = _Trials();
    for (final file in files) {
      _read(file, trials);
    }
    stdout.write(_table(trials));
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 1;
  } on FileSystemException catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  }
}
