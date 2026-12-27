import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:megasprite/megasprite_atlas.dart';
import 'package:path/path.dart' as p;

/// {@template create_command}
/// `megasprite create`
///
/// Builds a sprite atlas from a directory of images and/or a sprite sheet,
/// using the same pipeline as the atlas creator UI.
/// {@endtemplate}
class CreateCommand extends Command<int> {
  /// {@macro create_command}
  CreateCommand({required Logger logger}) : _logger = logger {
    argParser
      ..addOption(
        'input',
        abbr: 'i',
        help: 'Directory of source images, scanned recursively. Optional '
            'if --sprite-sheet is given.',
      )
      ..addOption(
        'output',
        abbr: 'o',
        help: 'Destination: a .zip file path, or a directory for the '
            'descriptor and page images.',
        mandatory: true,
      )
      ..addOption(
        'base-name',
        abbr: 'n',
        help: 'Base name for the atlas descriptor and page images.',
        defaultsTo: AtlasArchive.descriptorBaseName,
      )
      ..addOption(
        'format',
        abbr: 'f',
        help: 'Atlas descriptor format.',
        allowed: _formats.keys,
        defaultsTo: _defaultFormat,
      )
      ..addOption(
        'max-size',
        abbr: 's',
        help: 'Atlas page size in pixels.',
        allowed: _sizePresets.keys,
        defaultsTo: '${AtlasBuilderConfig.defaultSizePreset.dimension}',
      )
      ..addOption(
        'padding',
        abbr: 'p',
        help: 'Padding in pixels around each sprite '
            '(${AtlasBuilderConfig.minPadding}-'
            '${AtlasBuilderConfig.maxPadding}).',
        defaultsTo: '${AtlasBuilderConfig.defaultPadding}',
      )
      ..addOption(
        'trim-tolerance',
        abbr: 't',
        help: 'Alpha threshold below which pixels are trimmed '
            '(${AtlasBuilderConfig.minTrimTolerance}-'
            '${AtlasBuilderConfig.maxTrimTolerance}).',
        defaultsTo: '${AtlasBuilderConfig.defaultTrimTolerance}',
      )
      ..addOption(
        'algorithm',
        abbr: 'a',
        help: 'Packing algorithm.',
        allowed: _algorithms.keys,
        defaultsTo: _defaultAlgorithm,
      )
      ..addOption(
        'scale',
        help: 'Scale percent applied to source images before packing '
            '($_minScalePercent-$_maxScalePercent).',
        defaultsTo: '${AtlasBuilderConfig.defaultScalePercent.round()}',
      )
      ..addOption(
        'animations',
        help: 'Animation manifest JSON file mapping animation names to '
            'sprite frames.',
      )
      ..addOption(
        'sprite-sheet',
        help: 'Path to a sprite sheet image to slice into a grid of '
            'sprites, identified as <sheet-name>/<row>_<column>.',
      )
      ..addOption(
        'sheet-columns',
        help: 'Sprite sheet grid columns. Required with --sprite-sheet.',
      )
      ..addOption(
        'sheet-rows',
        help: 'Sprite sheet grid rows. Required with --sprite-sheet.',
      )
      ..addOption(
        'sheet-name',
        help: 'Base identifier for sliced sprites and the auto-created '
            "animation. Defaults to the sprite sheet's file name.",
      )
      ..addOption(
        'sheet-fps',
        help: 'Frame rate for the animation auto-created from the sprite '
            'sheet.',
        defaultsTo: '${_defaultSheetFps.round()}',
      )
      ..addOption(
        'sheet-loop',
        help: 'Loop mode for the animation auto-created from the sprite '
            'sheet.',
        allowed: _loopModes.keys,
        defaultsTo: _defaultLoopMode,
      )
      ..addFlag(
        'sheet-skip-empty',
        help: 'Skip fully transparent cells when slicing the sprite sheet.',
        defaultsTo: true,
      )
      ..addFlag(
        'sheet-animation',
        help: 'Create an animation from the sliced sprite sheet frames, '
            'in row-major order. A sprite sheet is not always a sequence '
            'of animation frames, so this can be turned off.',
        defaultsTo: true,
      )
      ..addFlag(
        'rotation',
        help: 'Allow 90 degree sprite rotation for tighter packing.',
        defaultsTo: AtlasBuilderConfig.defaultAllowRotation,
      )
      ..addFlag(
        'keep-extensions',
        help: 'Keep file extensions in sprite identifiers.',
        negatable: false,
      )
      ..addFlag(
        'json',
        help: 'Print a machine readable JSON summary on success.',
        negatable: false,
      );
  }

  @override
  String get description =>
      'Build a sprite atlas from a directory of images and/or a sprite '
      'sheet.';

  @override
  String get name => 'create';

  final Logger _logger;

  static const String _defaultFormat = 'minimal-json';
  static const String _defaultAlgorithm = 'bssf';
  static const int _minScalePercent = 1;
  static const int _maxScalePercent = 1000;
  static const double _defaultSheetFps = 12;
  static const double _minSheetFps = 1;
  static const double _maxSheetFps = 1000;
  static const String _defaultLoopMode = 'forward';

  static const Map<String, SerializerFormat> _formats = {
    'minimal-json': SerializerFormat.minimalJson,
    'texture-packer': SerializerFormat.texturePackerJson,
    'yaml': SerializerFormat.yaml,
  };

  static final Map<String, AtlasSizePreset> _sizePresets = {
    for (final preset in AtlasSizePreset.values) '${preset.dimension}': preset,
  };

  static const Map<String, PackingAlgorithm> _algorithms = {
    'bssf': PackingAlgorithm.maxRectsBssf,
    'baf': PackingAlgorithm.maxRectsBaf,
    'shelf': PackingAlgorithm.shelf,
  };

  static const Map<String, LoopMode> _loopModes = {
    'forward': LoopMode.forward,
    'reverse': LoopMode.reverse,
    'pingPong': LoopMode.pingPong,
    'once': LoopMode.once,
  };

  static const Set<String> _imageExtensions = {
    '.png',
    '.jpg',
    '.jpeg',
    '.gif',
    '.webp',
    '.bmp',
  };

  @override
  Future<int> run() async {
    final results = argResults!;
    final json = results['json'] == true;

    final inputPath =
        results.wasParsed('input') ? results['input'] as String : null;
    final sheetPath = results.wasParsed('sprite-sheet')
        ? results['sprite-sheet'] as String
        : null;

    if (inputPath == null && sheetPath == null) {
      usageException('Provide at least one of "--input" or "--sprite-sheet".');
    }

    final sizePreset = _sizePresets[results['max-size']]!;
    final format = _formats[results['format']]!;
    final algorithm = _algorithms[results['algorithm']]!;
    final baseName = results['base-name'] as String;
    final padding = _intOption(
      results,
      'padding',
      min: AtlasBuilderConfig.minPadding,
      max: AtlasBuilderConfig.maxPadding,
    );
    final trimTolerance = _intOption(
      results,
      'trim-tolerance',
      min: AtlasBuilderConfig.minTrimTolerance,
      max: AtlasBuilderConfig.maxTrimTolerance,
    );
    final scalePercent = _intOption(
      results,
      'scale',
      min: _minScalePercent,
      max: _maxScalePercent,
    );

    final sprites = <SourceSprite>[];
    final identifiers = <String>{};

    if (inputPath != null) {
      final inputDir = Directory(inputPath);
      if (!inputDir.existsSync()) {
        usageException('Input directory not found: ${inputDir.path}');
      }

      final collected = _collectSprites(
        inputDir,
        keepExtensions: results['keep-extensions'] == true,
      );
      sprites.addAll(collected);
      identifiers.addAll(collected.map((sprite) => sprite.identifier));
    }

    String? sheetAnimationName;
    var sheetSprites = const <SourceSprite>[];

    if (sheetPath != null) {
      final sheetFile = File(sheetPath);
      if (!sheetFile.existsSync()) {
        usageException('Sprite sheet not found: $sheetPath');
      }

      final columns = _requiredPositiveIntOption(
        results,
        'sheet-columns',
        flagContext: '--sprite-sheet',
      );
      final rows = _requiredPositiveIntOption(
        results,
        'sheet-rows',
        flagContext: '--sprite-sheet',
      );
      final sheetName = (results['sheet-name'] as String?) ??
          p.basenameWithoutExtension(sheetFile.path);

      final SlicedSpriteSheet sliced;
      try {
        sliced = SpriteSheetSlicer.slice(
          bytes: sheetFile.readAsBytesSync(),
          baseIdentifier: sheetName,
          columns: columns,
          rows: rows,
          skipEmpty: results['sheet-skip-empty'] == true,
        );
      } on AtlasBuildException catch (e) {
        _logger.err(e.message);
        return ExitCode.data.code;
      }

      if (sliced.sprites.isEmpty) {
        _logger.err(
          'All cells of the sprite sheet are empty; nothing to import.',
        );
        return ExitCode.data.code;
      }

      for (final sprite in sliced.sprites) {
        if (!identifiers.add(sprite.identifier)) {
          usageException(
            'Sprite identifier "${sprite.identifier}" from the sprite '
            'sheet collides with an existing sprite. Pass --sheet-name to '
            "change the sheet's prefix.",
          );
        }
      }

      sprites.addAll(sliced.sprites);
      sheetSprites = sliced.sprites;

      if (!json) {
        _logger.info(
          'Sliced sprite sheet "$sheetName" into ${sliced.sprites.length} '
          'sprites (${sliced.cellWidth}x${sliced.cellHeight} each, '
          '${sliced.skippedEmptyCount} empty cells skipped)',
        );
      }

      if (results['sheet-animation'] == true) {
        // The sheet name is also the sprite identifier prefix (which may
        // include folders, e.g. "hero/walk"); the animation name itself
        // drops those, matching the atlas creator UI's convention.
        sheetAnimationName = sheetName.split('/').last;
      }
    }

    if (sprites.isEmpty) {
      _logger.err('No images found.');
      return ExitCode.noInput.code;
    }

    final List<AnimationDescriptor> animations;
    try {
      animations = [
        ..._loadAnimations(
          results['animations'] as String?,
          sprites.map((sprite) => sprite.identifier),
        ),
      ];
    } on FormatException catch (e) {
      _logger.err(e.message);
      return ExitCode.data.code;
    }

    if (sheetAnimationName != null) {
      final fps = _doubleOption(
        results,
        'sheet-fps',
        min: _minSheetFps,
        max: _maxSheetFps,
      );
      final loopMode = _loopModes[results['sheet-loop']]!;

      animations.add(
        AnimationDescriptor(
          name: _uniqueAnimationName(sheetAnimationName, animations),
          frames: [
            for (final sprite in sheetSprites)
              AnimationFrameDescriptor(spriteIdentifier: sprite.identifier),
          ],
          defaultFrameRate: fps,
          loopMode: loopMode,
        ),
      );
    }

    final pipeline = AtlasPipeline(
      sizePreset: sizePreset,
      padding: padding,
      allowRotation: results['rotation'] == true,
      trimTolerance: trimTolerance,
      packingAlgorithm: algorithm,
      scalePercent: scalePercent.toDouble(),
    );

    final progress = json
        ? null
        : _logger.progress('Building atlas from ${sprites.length} sprites');

    final AtlasBuildData data;
    try {
      final built = await pipeline.build(
        sprites,
        onProgress: progress == null
            ? null
            : (update) => progress.update(
                  '${update.phaseLabel} ${update.current}/${update.total}',
                ),
      );
      data = built.copyWith(animations: animations);
    } on MegaSpriteException catch (e) {
      if (progress == null) {
        _logger.err(e.message);
      } else {
        progress.fail(e.message);
      }
      return ExitCode.software.code;
    }

    progress?.complete(
      'Packed ${data.uniqueSpriteCount} unique sprites onto '
      '${data.pages.length} page(s)',
    );

    final layout = data.toLayout();
    final serializer = AtlasSerializer.create(format);
    final metadata = serializer.serialize(layout, '${baseName}_');
    final pageImages = [
      for (final page in data.pages)
        SpriteImageCodec.encodePng(page.pixels, page.width, page.height),
    ];

    final outputs = _writeOutputs(
      outputPath: _requiredOption(results, 'output'),
      baseName: baseName,
      format: format,
      metadata: metadata,
      metadataExtension: serializer.fileExtension,
      pageImages: pageImages,
    );

    _logSummary(data, layout, outputs, json: json);

    return ExitCode.success.code;
  }

  String _requiredOption(ArgResults results, String option) {
    if (!results.wasParsed(option)) {
      usageException('Option "--$option" is required.');
    }
    return results[option] as String;
  }

  int _intOption(
    ArgResults results,
    String option, {
    required int min,
    required int max,
  }) {
    final raw = results[option] as String;
    final value = int.tryParse(raw);
    if (value == null || value < min || value > max) {
      usageException('"--$option" must be an integer between $min and $max.');
    }
    return value;
  }

  double _doubleOption(
    ArgResults results,
    String option, {
    required double min,
    required double max,
  }) {
    final raw = results[option] as String;
    final value = double.tryParse(raw);
    if (value == null || !value.isFinite || value < min || value > max) {
      usageException('"--$option" must be a number between $min and $max.');
    }
    return value;
  }

  int _requiredPositiveIntOption(
    ArgResults results,
    String option, {
    required String flagContext,
  }) {
    if (!results.wasParsed(option)) {
      usageException('"--$option" is required when using $flagContext.');
    }
    final raw = results[option] as String;
    final value = int.tryParse(raw);
    if (value == null || value < 1) {
      usageException('"--$option" must be a positive integer.');
    }
    return value;
  }

  String _uniqueAnimationName(
    String baseName,
    List<AnimationDescriptor> existing,
  ) {
    if (!existing.any((animation) => animation.name == baseName)) {
      return baseName;
    }
    var index = 2;
    while (
        existing.any((animation) => animation.name == '${baseName}_$index')) {
      index++;
    }
    return '${baseName}_$index';
  }

  List<SourceSprite> _collectSprites(
    Directory inputDir, {
    required bool keepExtensions,
  }) {
    final files = inputDir
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .where((file) => _isSpriteFile(inputDir, file))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    final fileByIdentifier = <String, String>{};
    final sprites = <SourceSprite>[];

    for (final file in files) {
      final relative = _posixRelativePath(inputDir, file);
      final identifier =
          keepExtensions ? relative : p.posix.withoutExtension(relative);

      final existing = fileByIdentifier[identifier];
      if (existing != null) {
        usageException(
          'Sprite identifier "$identifier" maps to both "$existing" and '
          '"${file.path}". Rename one, or pass --keep-extensions.',
        );
      }

      fileByIdentifier[identifier] = file.path;
      sprites.add(
        SourceSprite(
          identifier: identifier,
          imageBytes: file.readAsBytesSync(),
        ),
      );
    }

    return sprites;
  }

  bool _isSpriteFile(Directory inputDir, File file) {
    final relative = _posixRelativePath(inputDir, file);
    final segments = p.posix.split(relative);
    if (segments.any((segment) => segment.startsWith('.'))) {
      return false;
    }
    return _imageExtensions.contains(p.extension(file.path).toLowerCase());
  }

  String _posixRelativePath(Directory inputDir, File file) {
    final relative = p.relative(file.path, from: inputDir.path);
    return p.posix.joinAll(p.split(relative));
  }

  List<AnimationDescriptor> _loadAnimations(
    String? manifestPath,
    Iterable<String> spriteIdentifiers,
  ) {
    if (manifestPath == null) return const [];

    final file = File(manifestPath);
    if (!file.existsSync()) {
      usageException('Animation manifest not found: $manifestPath');
    }

    return AnimationManifest.parse(
      file.readAsStringSync(),
      availableSpriteIdentifiers: spriteIdentifiers,
    );
  }

  List<String> _writeOutputs({
    required String outputPath,
    required String baseName,
    required SerializerFormat format,
    required String metadata,
    required String metadataExtension,
    required List<Uint8List> pageImages,
  }) {
    if (outputPath.toLowerCase().endsWith('.zip')) {
      if (format == SerializerFormat.yaml) {
        _logger.warn(
          'YAML descriptors inside zips cannot be loaded by ZipAtlasLoader; '
          'prefer a JSON format.',
        );
      }

      final zipBytes = AtlasArchive.encode(
        metadata: metadata,
        metadataExtension: metadataExtension,
        pageImages: pageImages,
        imageBaseName: '${baseName}_',
      );

      File(outputPath)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(zipBytes);
      return [outputPath];
    }

    final outputDir = Directory(outputPath)..createSync(recursive: true);
    final outputs = <String>[];

    final metadataFile = File(
      p.join(outputDir.path, '$baseName.$metadataExtension'),
    )..writeAsStringSync(metadata);
    outputs.add(metadataFile.path);

    for (var i = 0; i < pageImages.length; i++) {
      final imageFile = File(p.join(outputDir.path, '${baseName}_$i.png'))
        ..writeAsBytesSync(pageImages[i]);
      outputs.add(imageFile.path);
    }

    return outputs;
  }

  void _logSummary(
    AtlasBuildData data,
    AtlasLayout layout,
    List<String> outputs, {
    required bool json,
  }) {
    final efficiencyPercent = layout.overallEfficiency * 100;

    if (json) {
      _logger.info(
        jsonEncode({
          'pages': data.pages.length,
          'sprites': data.totalSpriteCount,
          'uniqueSprites': data.uniqueSpriteCount,
          'duplicates': data.duplicateCount,
          'animations': [for (final anim in data.animations) anim.name],
          'efficiencyPercent':
              double.parse(efficiencyPercent.toStringAsFixed(2)),
          'outputs': outputs,
        }),
      );
      return;
    }

    final firstPage = data.pages.first;
    _logger
      ..info(
        'Sprites: ${data.totalSpriteCount} '
        '(${data.uniqueSpriteCount} unique, '
        '${data.duplicateCount} duplicates)',
      )
      ..info(
        'Pages: ${data.pages.length} at '
        '${firstPage.width}x${firstPage.height}',
      )
      ..info('Packing efficiency: ${efficiencyPercent.toStringAsFixed(1)}%');

    if (data.animations.isNotEmpty) {
      _logger.info(
        'Animations: ${data.animations.map((a) => a.name).join(', ')}',
      );
    }

    for (final output in outputs) {
      _logger.info('Wrote $output');
    }
  }
}
