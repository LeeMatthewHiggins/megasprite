import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:megasprite/megasprite_atlas.dart';
import 'package:megasprite_cli/src/cli_failure.dart';
import 'package:path/path.dart' as p;

class CreateCommand extends Command<int> {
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
        help: 'Print one JSON result or a JSON error on stderr.',
        negatable: false,
      );
  }

  @override
  String get description =>
      'Build a sprite atlas from a directory of images and/or a sprite '
      'sheet.';

  @override
  String get name => 'create';

  @override
  bool get takesArguments => false;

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
    final paths = _validatePaths(results);
    final pipeline = _pipeline(results);
    final (sprites, animations) = _loadInputs(results);
    final json = results.flag('json');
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
      if (progress == null) throw CliFailure(ExitCode.software, e.message);
      progress.fail(e.message);
      return ExitCode.software.code;
    }

    progress?.complete(
      'Packed ${data.uniqueSpriteCount} unique sprites onto '
      '${data.pages.length} page(s)',
    );

    final layout = data.toLayout();
    final outputs = _writeOutputs(
      outputPath: paths.outputPath,
      baseName: paths.baseName,
      format: _formats[results['format']]!,
      data: data,
      layout: layout,
    );
    _logSummary(data, layout, outputs, json: json);
    return ExitCode.success.code;
  }

  ({String outputPath, String baseName}) _validatePaths(ArgResults results) {
    final outputPath = _requiredOption(results, 'output');
    if (outputPath.trim().isEmpty) usageException('--output cannot be empty.');
    if (!results.wasParsed('input') && !results.wasParsed('sprite-sheet')) {
      usageException('Provide at least one of "--input" or "--sprite-sheet".');
    }
    final baseName = results.option('base-name')!;
    if (baseName.trim().isEmpty || baseName.contains(RegExp(r'[/\\]'))) {
      usageException('Use a file name without directories for --base-name.');
    }
    return (outputPath: outputPath, baseName: baseName);
  }

  AtlasPipeline _pipeline(ArgResults results) {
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

    return AtlasPipeline(
      sizePreset: _sizePresets[results['max-size']]!,
      padding: padding,
      allowRotation: results.flag('rotation'),
      trimTolerance: trimTolerance,
      packingAlgorithm: _algorithms[results['algorithm']]!,
      scalePercent: scalePercent.toDouble(),
    );
  }

  (List<SourceSprite>, List<AnimationDescriptor>) _loadInputs(
    ArgResults results,
  ) {
    final inputPath = results.option('input');
    final sprites = inputPath == null
        ? <SourceSprite>[]
        : _collectSprites(
            Directory(inputPath),
            keepExtensions: results.flag('keep-extensions'),
          );
    final sheetPath = results.option('sprite-sheet');
    final sheet = sheetPath == null
        ? null
        : _loadSheet(results, File(sheetPath), sprites);
    if (sheet != null) sprites.addAll(sheet.sprites);
    if (sprites.isEmpty) {
      throw const CliFailure(ExitCode.noInput, 'No images found.');
    }

    final animations = _loadAnimations(
      results.option('animations'),
      sprites.map((sprite) => sprite.identifier),
    );
    if (sheet != null && results.flag('sheet-animation')) {
      // Sprite IDs retain the folder prefix. The editor names clips by leaf.
      final name = _uniqueAnimationName(sheet.name.split('/').last, animations);
      animations.add(
        AnimationDescriptor(
          name: name,
          frames: [
            for (final sprite in sheet.sprites)
              AnimationFrameDescriptor(spriteIdentifier: sprite.identifier),
          ],
          defaultFrameRate: _doubleOption(
            results,
            'sheet-fps',
            min: _minSheetFps,
            max: _maxSheetFps,
          ),
          loopMode: _loopModes[results['sheet-loop']]!,
        ),
      );
    }
    return (sprites, animations);
  }

  ({String name, List<SourceSprite> sprites}) _loadSheet(
    ArgResults results,
    File sheetFile,
    List<SourceSprite> existing,
  ) {
    if (!sheetFile.existsSync()) {
      usageException('Sprite sheet not found: ${sheetFile.path}');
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
    final sheetName = results.option('sheet-name') ??
        p.basenameWithoutExtension(sheetFile.path);

    final SlicedSpriteSheet sliced;
    try {
      sliced = SpriteSheetSlicer.slice(
        bytes: sheetFile.readAsBytesSync(),
        baseIdentifier: sheetName,
        columns: columns,
        rows: rows,
        skipEmpty: results.flag('sheet-skip-empty'),
      );
    } on AtlasBuildException catch (e) {
      throw CliFailure(ExitCode.data, e.message);
    }

    if (sliced.sprites.isEmpty) {
      throw const CliFailure(
        ExitCode.data,
        'All cells of the sprite sheet are empty.',
      );
    }

    final identifiers = existing.map((sprite) => sprite.identifier).toSet();
    for (final sprite in sliced.sprites) {
      if (!identifiers.add(sprite.identifier)) {
        usageException(
          'Sprite identifier "${sprite.identifier}" from the sprite '
          'sheet collides with an existing sprite. Pass --sheet-name to '
          "change the sheet's prefix.",
        );
      }
    }

    if (!results.flag('json')) {
      _logger.info(
        'Sliced sprite sheet "$sheetName" into ${sliced.sprites.length} '
        'sprites (${sliced.cellWidth}x${sliced.cellHeight} each, '
        '${sliced.skippedEmptyCount} empty cells skipped)',
      );
    }

    return (name: sheetName, sprites: sliced.sprites);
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
    if (!inputDir.existsSync()) {
      usageException('Input directory not found: ${inputDir.path}');
    }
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
    if (manifestPath == null) return [];

    final file = File(manifestPath);
    if (!file.existsSync()) {
      usageException('Animation manifest not found: $manifestPath');
    }

    try {
      return List.of(
        AnimationManifest.parse(
          file.readAsStringSync(),
          availableSpriteIdentifiers: spriteIdentifiers,
        ),
      );
    } on FormatException catch (e) {
      throw CliFailure(ExitCode.data, e.message);
    }
  }

  List<String> _writeOutputs({
    required String outputPath,
    required String baseName,
    required SerializerFormat format,
    required AtlasBuildData data,
    required AtlasLayout layout,
  }) {
    final serializer = AtlasSerializer.create(format);
    final metadata = serializer.serialize(layout, '${baseName}_');
    final pageImages = [
      for (final page in data.pages)
        SpriteImageCodec.encodePng(page.pixels, page.width, page.height),
    ];

    final metadataExtension = serializer.fileExtension;
    if (outputPath.toLowerCase().endsWith('.zip')) {
      if (format == SerializerFormat.yaml && !argResults!.flag('json')) {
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
