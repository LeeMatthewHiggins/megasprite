#include <flutter/runtime_effect.glsl>

uniform float uGridColumns;
uniform vec2 uAtlasSize;
uniform vec2 uPositionDataSize;
uniform float uCellSize;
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

  // A column contains one count followed by three texels per sprite.
  vec2 texel = 1.0 / uPositionDataSize;
  float u = (cellIndex + 0.5) * texel.x;
  float count = floor(texture(uPositionData, vec2(u, 0.5 * texel.y)).r * 255.0 + 0.5);

  fragColor = vec4(0.0);
  for (int i = 0; i < kMaxSpritesPerCell; i++) {
    if (float(i) >= count || fragColor.a >= 0.99) break;

    // Reject misses using just the position texel. The grid already clips
    // each fragment to this cell, including sprites spanning multiple cells.
    float row = float(i) * 3.0 + 1.5;
    vec4 pos = floor(texture(uPositionData, vec2(u, row * texel.y)) * 255.0 + 0.5);
    vec2 local = pixelInCell - (pos.rg - kSignedByteOffset);
    if (local.x < 0.0 || local.y < 0.0 || local.x >= pos.b || local.y >= pos.a) {
      continue;
    }

    vec4 origin = floor(texture(uPositionData, vec2(u, (row + 1.0) * texel.y)) * 255.0 + 0.5);
    vec4 size = floor(texture(uPositionData, vec2(u, (row + 2.0) * texel.y)) * 255.0 + 0.5);
    vec2 atlasPos = origin.rb + origin.ga * 256.0;
    vec2 atlasSize = size.rb + mod(size.ga, kRotationBitMask) * 256.0;

    vec2 uv = local / pos.ba;
    if (mod(size.g, kFlipYBitMask) >= kFlipXBitMask) uv.x = 1.0 - uv.x;
    if (size.g >= kFlipYBitMask) uv.y = 1.0 - uv.y;
    if (mod(size.g, kFlipXBitMask) >= kRotationBitMask) uv = vec2(1.0 - uv.y, uv.x);

    vec4 color = texture(uAtlasTexture, (atlasPos + uv * atlasSize) / uAtlasSize);
    fragColor = mix(fragColor, color, color.a);
  }
}
