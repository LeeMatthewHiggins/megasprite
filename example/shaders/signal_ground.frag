#include <flutter/runtime_effect.glsl>
#include "signal_light.glsl"

void main() {
  vec2 pixel = FlutterFragCoord().xy;
  // Pick the highest visible slice, including the vertical faces of cliffs.
  // This is IslandView.screenToWorld in projected canvas coordinates.
  float z = 30.0;
  vec2 p = vec2(0.0);
  for (int i = 0; i < 16; ++i) {
    p = unturn(pixel + vec2(0.0, z), uTurn);
    if (columnAt(p).r + 0.5 >= z) break;
    z -= 2.0;
  }
  // Span two of the beach ramp's nine-unit terraces. The slope reads as
  // continuous in grazing light, while shadow rays use the original steps.
  vec2 stepX = vec2(9.0, 0.0);
  vec2 stepY = vec2(0.0, 9.0);
  vec3 n = vec3(columnAt(p-stepX).r - columnAt(p+stepX).r,
                columnAt(p-stepY).r - columnAt(p+stepY).r, 18.0);
  fragColor = illuminate(vec3(p, z), normalize(n), 1.0);
}
