/// Render sprites from texture atlases with Flutter.
///
/// Start with `MegaSpriteLayer` for ordinary placement, or keep a
/// `MegaSpriteShaderPainter` and `SpriteBatch` for high update rates.
/// Use `SpriteGrid` to load and release resources as the camera moves.
/// Add `SpriteDirections` and `SpriteAnchors` to a 2D character, or share
/// `SpriteProjection` between stack slices, painted faces and attachments.
/// `AtlasBuilder` packs images and `ZipAtlasLoader` reads saved atlases.
library;

export 'src/animated_sprite.dart';
export 'src/animated_sprite_controller.dart';
export 'src/animated_sprite_loader.dart';
export 'src/atlas/atlas_build_progress.dart';
export 'src/atlas/atlas_builder.dart';
export 'src/atlas/atlas_builder_config.dart';
export 'src/atlas/atlas_page.dart';
export 'src/atlas/atlas_result.dart';
export 'src/atlas/image_trimmer.dart';
export 'src/atlas/isolate_atlas_builder.dart';
export 'src/builder/atlas_build_data.dart';
export 'src/builder/atlas_pipeline.dart';
export 'src/builder/image_codec.dart';
export 'src/builder/pixel_compositor.dart';
export 'src/builder/rect_packer.dart';
export 'src/builder/sprite_sheet_slicer.dart';
export 'src/mega_sprite_atlas_painter.dart';
export 'src/mega_sprite_layer.dart';
export 'src/mega_sprite_shader_painter.dart';
export 'src/models/animation_descriptor.dart';
export 'src/models/atlas_layout.dart';
export 'src/models/packed_sprite.dart';
export 'src/models/source_sprite.dart';
export 'src/models/sprite_frame.dart';
export 'src/models/trim_rect.dart';
export 'src/packing/max_rects_packer.dart';
export 'src/packing/packing_strategy.dart';
export 'src/painter_type.dart';
export 'src/serialization/animation_manifest.dart';
export 'src/serialization/atlas_archive.dart';
export 'src/serialization/atlas_deserializer.dart';
export 'src/serialization/atlas_serializer.dart';
export 'src/serialization/zip_atlas_exporter.dart';
export 'src/serialization/zip_atlas_loader.dart';
export 'src/sprite.dart';
export 'src/sprite_atlas.dart';
export 'src/sprite_batch.dart';
export 'src/sprite_directions.dart';
export 'src/sprite_effect.dart';
export 'src/sprite_grid.dart';
export 'src/sprite_metrics.dart';
export 'src/sprite_projection.dart';
export 'src/sprite_stack_painter.dart';
export 'src/sprite_surface_cache.dart';
export 'src/utils/megasprite_exception.dart';
