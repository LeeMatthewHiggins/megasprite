#include <flutter/runtime_effect.glsl>

uniform float uGridColumns;
uniform vec2 uAtlasSize;
uniform vec2 uPositionDataSize;
uniform float uCellSize;
uniform vec2 uSharedSource;
uniform vec2 uSharedDestination;
uniform sampler2D uAtlasTexture;
uniform sampler2D uPositionData;

out vec4 fragColor;

const int kMaxSpritesPerCell = 255;
const float kSignedByteOffset = 128.0;
const float kRotationBitMask = 32.0;
const float kFlipXBitMask = 64.0;
const float kFlipYBitMask = 128.0;

void main() {
  vec2 pixelPos = FlutterFragCoord().xy;
  vec2 cellCoord = floor(pixelPos / uCellSize);
  float cellIndex = cellCoord.y * uGridColumns + cellCoord.x;
  vec2 pixelInCell = pixelPos - cellCoord * uCellSize;

  bool compact = uSharedDestination.x > 0.0;
  float stride = compact ? 1.0 : (uSharedSource.x > 0.0 ? 2.0 : 3.0);
#ifdef MEGASPRITE_OPAQUE_POSITIONS
  stride += 1.0;
#endif
  vec2 texel = 1.0 / uPositionDataSize;
  float u = (cellIndex + 0.5) * texel.x;
  float count = floor(texture(uPositionData, vec2(u, 0.5 * texel.y)).r * 255.0 + 0.5);

  fragColor = vec4(0.0);
  for (int i = 0; i < kMaxSpritesPerCell; i++) {
    if (float(i) >= count || fragColor.a >= 1.0) break;

    // As in drawRawAtlas, later submissions cover earlier ones. Visit the
    // front first so a fully opaque stack can skip all remaining samples.
    float slot = count - 1.0 - float(i);

    // Reject misses using just the position texel. The grid already clips
    // each fragment to this cell, including sprites spanning multiple cells.
    float row = slot * stride + 1.5;
    vec4 pos = floor(texture(uPositionData, vec2(u, row * texel.y)) * 255.0 + 0.5);
#ifdef MEGASPRITE_OPAQUE_POSITIONS
    vec2 extraUV = vec2(u, (row + stride - 1.0) * texel.y);
    vec3 extra = floor(texture(uPositionData, extraUV).rgb * 255.0 + 0.5);
    pos.a = extra.r;
#endif
    vec2 local = pixelInCell - (pos.rg - kSignedByteOffset);
    vec2 destSize = compact ? uSharedDestination : pos.ba;
    if (local.x < 0.0 || local.y < 0.0 || local.x >= destSize.x || local.y >= destSize.y) {
      continue;
    }

    vec2 atlasPos = pos.ba;
    if (!compact) {
      vec4 origin = floor(texture(uPositionData, vec2(u, (row + 1.0) * texel.y)) * 255.0 + 0.5);
#ifdef MEGASPRITE_OPAQUE_POSITIONS
      origin.a = extra.g;
#endif
      atlasPos = origin.rb + origin.ga * 256.0;
    }
    vec2 atlasSize = uSharedSource;
    vec2 uv = local / destSize;
    if (uSharedSource.x == 0.0) {
      vec4 size = floor(texture(uPositionData, vec2(u, (row + 2.0) * texel.y)) * 255.0 + 0.5);
#ifdef MEGASPRITE_OPAQUE_POSITIONS
      size.a = extra.b;
#endif
      atlasSize = size.rb + mod(size.ga, kRotationBitMask) * 256.0;
      if (mod(size.g, kFlipYBitMask) >= kFlipXBitMask) uv.x = 1.0 - uv.x;
      if (size.g >= kFlipYBitMask) uv.y = 1.0 - uv.y;
      if (mod(size.g, kFlipXBitMask) >= kRotationBitMask) uv = vec2(1.0 - uv.y, uv.x);
    }

    vec4 color = texture(uAtlasTexture, (atlasPos + uv * atlasSize) / uAtlasSize);
    // Flutter samples are premultiplied. Only the uncovered fraction of
    // this background layer contributes to the accumulated foreground.
    fragColor += (1.0 - fragColor.a) * color;
  }
}
