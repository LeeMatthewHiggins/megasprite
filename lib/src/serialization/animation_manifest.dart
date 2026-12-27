import 'dart:convert';

import 'package:megasprite/src/models/animation_descriptor.dart';
import 'package:megasprite/src/serialization/animation_timing.dart';

/// Parses an animation manifest JSON document into [AnimationDescriptor]s.
///
/// The manifest maps animation names to their frames:
///
/// ```json
/// {
///   "walk": {
///     "frames": ["hero/walk_0", "hero/walk_1"],
///     "frameRate": 12,
///     "loop": "forward"
///   },
///   "attack": {
///     "frames": [
///       {"sprite": "hero/attack_0", "duration": 80},
///       "hero/attack_1"
///     ],
///     "loop": "once"
///   },
///   "idle": {"frames": ["hero/idle_*"]}
/// }
/// ```
///
/// Frames may be sprite identifiers, objects with a per-frame `duration`
/// in milliseconds, or glob patterns using `*` that expand to all matching
/// sprite identifiers in natural sort order. A top level `animations` key
/// wrapping the map is also accepted.
abstract final class AnimationManifest {
  static const double _defaultFrameRate = 12;

  /// Parses [jsonContent], resolving frame identifiers and glob patterns
  /// against [availableSpriteIdentifiers].
  ///
  /// Throws [FormatException] when the manifest is malformed or references
  /// unknown sprites.
  static List<AnimationDescriptor> parse(
    String jsonContent, {
    required Iterable<String> availableSpriteIdentifiers,
  }) {
    final available = availableSpriteIdentifiers.toSet();

    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonContent);
    } on FormatException catch (e) {
      throw FormatException(
        'Animation manifest is not valid JSON: ${e.message}',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'Animation manifest must be a JSON object mapping names to animations',
      );
    }

    final animationsJson =
        decoded.containsKey('animations') ? decoded['animations'] : decoded;

    if (animationsJson is! Map<String, dynamic>) {
      throw const FormatException('"animations" must be a JSON object');
    }

    final animations = <AnimationDescriptor>[];
    for (final entry in animationsJson.entries) {
      animations.add(_parseAnimation(entry.key, entry.value, available));
    }

    return animations;
  }

  static AnimationDescriptor _parseAnimation(
    String name,
    dynamic json,
    Set<String> available,
  ) {
    if (json is! Map<String, dynamic>) {
      throw FormatException('Animation "$name" must be a JSON object');
    }

    final framesJson = json['frames'];
    if (framesJson is! List<dynamic> || framesJson.isEmpty) {
      throw FormatException(
        'Animation "$name" must declare a non-empty "frames" list',
      );
    }

    final frames = <AnimationFrameDescriptor>[];
    for (final frameJson in framesJson) {
      frames.addAll(_parseFrame(name, frameJson, available));
    }

    if (frames.isEmpty) {
      throw FormatException(
        'Animation "$name" resolved to zero frames',
      );
    }

    final frameRate = json['frameRate'] ?? json['fps'];
    if (frameRate is! num?) {
      throw FormatException('Animation "$name" has a non-numeric frame rate');
    }

    final animation = AnimationDescriptor(
      name: name,
      frames: frames,
      defaultFrameRate: frameRate?.toDouble() ?? _defaultFrameRate,
      loopMode: _parseLoopMode(name, json['loop']),
    );
    validateAnimationTiming(animation);
    return animation;
  }

  static List<AnimationFrameDescriptor> _parseFrame(
    String animationName,
    dynamic json,
    Set<String> available,
  ) {
    if (json is String) {
      if (json.contains('*')) {
        return _expandGlob(animationName, json, available);
      }
      _requireSprite(animationName, json, available);
      return [AnimationFrameDescriptor(spriteIdentifier: json)];
    }

    if (json is Map<String, dynamic>) {
      final sprite = json['sprite'];
      if (sprite is! String) {
        throw FormatException(
          'A frame of animation "$animationName" is missing its "sprite"',
        );
      }
      _requireSprite(animationName, sprite, available);

      final duration = json['duration'];
      if (duration is! int?) {
        throw FormatException(
          'Frame "$sprite" of animation "$animationName" has a non-integer '
          '"duration"',
        );
      }

      return [
        AnimationFrameDescriptor(
          spriteIdentifier: sprite,
          durationMs: duration,
        ),
      ];
    }

    throw FormatException(
      'Frames of animation "$animationName" must be sprite identifiers or '
      'objects with a "sprite" key',
    );
  }

  static List<AnimationFrameDescriptor> _expandGlob(
    String animationName,
    String pattern,
    Set<String> available,
  ) {
    final regex = RegExp(
      '^${pattern.split('*').map(RegExp.escape).join('.*')}\$',
    );

    final matches = available.where(regex.hasMatch).toList()
      ..sort(_compareNatural);

    if (matches.isEmpty) {
      throw FormatException(
        'Pattern "$pattern" of animation "$animationName" matches no sprites',
      );
    }

    return [
      for (final identifier in matches)
        AnimationFrameDescriptor(spriteIdentifier: identifier),
    ];
  }

  static void _requireSprite(
    String animationName,
    String identifier,
    Set<String> available,
  ) {
    if (!available.contains(identifier)) {
      throw FormatException(
        'Animation "$animationName" references unknown sprite "$identifier"',
      );
    }
  }

  static LoopMode _parseLoopMode(String animationName, dynamic value) {
    if (value == null) return LoopMode.forward;
    if (value is String) {
      for (final mode in LoopMode.values) {
        if (mode.name == value) return mode;
      }
    }
    final allowed = LoopMode.values.map((m) => m.name).join(', ');
    throw FormatException(
      'Animation "$animationName" has invalid loop mode "$value" '
      '(allowed: $allowed)',
    );
  }

  static int _compareNatural(String a, String b) {
    final digits = RegExp(r'\d+|\D+');
    final aParts = digits.allMatches(a).map((m) => m.group(0)!).toList();
    final bParts = digits.allMatches(b).map((m) => m.group(0)!).toList();

    final length =
        aParts.length < bParts.length ? aParts.length : bParts.length;
    for (var i = 0; i < length; i++) {
      final aPart = aParts[i];
      final bPart = bParts[i];
      final aNum = int.tryParse(aPart);
      final bNum = int.tryParse(bPart);

      int comparison;
      if (aNum != null && bNum != null) {
        comparison = aNum.compareTo(bNum);
      } else {
        comparison = aPart.compareTo(bPart);
      }
      if (comparison != 0) return comparison;
    }

    return aParts.length.compareTo(bParts.length);
  }
}
