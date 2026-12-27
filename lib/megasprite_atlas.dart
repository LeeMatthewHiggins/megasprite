/// Flutter-free atlas building toolkit.
///
/// Everything exported here is pure Dart, so it can be used from command
/// line tools and servers via `dart run` — no Flutter runtime required.
/// The `megasprite_cli` tool and the atlas creator UI both build atlases
/// through this library.
library;

export 'src/atlas/atlas_build_progress.dart';
export 'src/atlas/atlas_builder_config.dart';
export 'src/builder/atlas_build_data.dart';
export 'src/builder/atlas_pipeline.dart';
export 'src/builder/image_codec.dart';
export 'src/builder/pixel_compositor.dart';
export 'src/builder/rect_packer.dart';
export 'src/builder/sprite_sheet_slicer.dart';
export 'src/models/animation_descriptor.dart';
export 'src/models/atlas_layout.dart';
export 'src/models/source_sprite.dart';
export 'src/models/trim_rect.dart';
export 'src/packing/free_rect.dart';
export 'src/serialization/animation_manifest.dart';
export 'src/serialization/atlas_archive.dart';
export 'src/serialization/atlas_deserializer.dart';
export 'src/serialization/atlas_serializer.dart';
export 'src/utils/megasprite_exception.dart';
export 'src/utils/pixel_utils.dart';
