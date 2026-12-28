#include <flutter/runtime_effect.glsl>
#include "signal_light.glsl"

uniform vec4 uBody;     // world origin.xyz and world units per model pixel
uniform vec2 uYaw;      // cos, sin of model yaw in the world
uniform vec4 uTiles;    // first slice, count, atlas dimensions
uniform sampler2D uSurface;

void main() {
  // Invert SpriteStackPainter at 45 degrees. The topmost occupied sample
  // gives the position and normal of exactly the slice visible at this pixel.
  vec2 pixel = FlutterFragCoord().xy;
  const float pitch = 0.70710678;
  vec2 axis = unturn(vec2(0.0, 1.0), uTurn);
  vec2 base = unturn(vec2(pixel.x, pixel.y / pitch), uTurn);
  fragColor = vec4(0.0);
  for (int i = 0; i < 65; ++i) {
    float z = uTiles.y - 1.0 - float(i);
    if (z < 0.0) break;
    vec2 offset = base + z * axis;
    vec2 local = unturn(offset, uYaw) + 36.0;
    if (min(local.x, local.y) < 0.0 || max(local.x, local.y) >= 72.0) continue;
    float index = uTiles.x + z;
    vec2 tile = vec2(mod(index, 24.0), floor(index / 24.0));
    vec2 uv = (tile * 72.0 + floor(local) + 0.5) / uTiles.zw;
    vec3 surface = texture(uSurface, uv).rgb;
    if (surface.b == 0.0) continue;
    vec3 p = uBody.xyz + vec3(offset, z * pitch) * uBody.w;
    vec3 normal = decodeNormal(surface.rg);
    normal.xy = unturn(normal.xy, vec2(uYaw.x, -uYaw.y));
    fragColor = illuminate(p, normal, mix(0.55, 1.0, surface.b));
    break;
  }
}
