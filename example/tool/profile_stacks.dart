import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show SizedBox, WidgetsBinding, runApp;
import 'package:megasprite_example/stacks/renderer.dart';
import 'package:megasprite_example/stacks/sheets.dart';

const _size = 320;
final _views = [
  for (final depth in [8, 24, 48])
    for (final style in [
      StackStyle.atlas,
      StackStyle.plain,
      StackStyle.bevel,
      StackStyle.contour,
    ])
      StackView(layers: depth, style: style),
  const StackView(layers: 48, crt: true),
];

String _label(StackView view) =>
    '${view.layers} ${view.style.label}${view.crt ? ' + CRT' : ''}';

/// Times a single offscreen stack through completion of the RGBA readback.
void main() {
  runApp(const SizedBox());
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      if (!kProfileMode) throw StateError('Build this tool in profile mode');
      final program = await StackRenderer.loadProgram();
      final sheets = await StackSheets.bake(StackModel.beacon);
      try {
        final renderer = StackRenderer(sheets, program);
        try {
          for (var pass = 1; pass <= 2; pass++) {
            final results = await _measure(renderer, pass);
            stdout.writeln(jsonEncode(results));
          }
        } finally {
          renderer.dispose();
        }
      } finally {
        sheets.dispose();
      }
      await stdout.flush();
      exit(0);
    } on Object catch (error, stack) {
      stderr.writeln('$error\n$stack');
      exit(1);
    }
  });
}

Future<Map<String, Object>> _measure(StackRenderer renderer, int pass) async {
  final count = _views.length;
  final angles = 8 * count;
  final samples = {for (final view in _views) view: <int>[]};
  final minimum = {for (final view in _views) view: _size * _size};
  final timer = Stopwatch();
  // Warm up one rotation of the trial order, then give each case eight
  // turns in each timing position. Reverse the order in the second pass.
  for (var tick = -count; tick < angles; tick++) {
    final yaw = 2 * math.pi * tick / (tick < 0 ? count : angles);
    for (var i = 0; i < count; i++) {
      final view = _views[(tick + (pass.isOdd ? i : -i)) % count];
      timer
        ..reset()
        ..start();
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder)
        ..translate(_size / 2, _size / 2 + 48)
        ..scale(2);
      renderer.draw(canvas, view, yaw);
      final picture = recorder.endRecording();
      final Image image;
      try {
        image = await picture.toImage(_size, _size);
      } finally {
        picture.dispose();
      }
      final ByteData? data;
      try {
        data = await image.toByteData();
        timer.stop();
      } finally {
        image.dispose();
      }
      if (data == null) throw StateError('RGBA readback failed');
      var visible = 0;
      for (var p = 3; p < data.lengthInBytes; p += 4) {
        if (data.getUint8(p) != 0) visible++;
      }
      if (visible < 1024) {
        throw StateError('${_label(view)} at $yaw has only $visible pixels');
      }
      if (tick >= 0) {
        samples[view]!.add(timer.elapsedMicroseconds);
        minimum[view] = math.min(minimum[view]!, visible);
      }
    }
  }

  Map<String, int> summary(StackView view) {
    final values = samples[view]!..sort();
    int percentile(double p) => values[(values.length * p).ceil() - 1];
    return {
      'p50Us': percentile(.50),
      'p95Us': percentile(.95),
      'minVisible': minimum[view]!,
    };
  }

  return {
    'pass': pass,
    'warmup': count,
    'angles': angles,
    'size': _size,
    'results': {for (final view in _views) _label(view): summary(view)},
  };
}
