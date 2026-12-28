// Both passes use island coordinates. Only the receiver projection changes
// as the camera turns. A texel is two world units in both horizontal axes.
uniform vec4 uLamp;    // centre.xyz and reach
uniform vec4 uEnergy;  // RGB and whether to trace shadows
uniform vec2 uTurn;    // cos, sin of camera angle
uniform sampler2D uField;
out vec4 fragColor;

vec2 unturn(vec2 p, vec2 angle) {
  return vec2(dot(p, angle), dot(p, vec2(-angle.y, angle.x)));
}

vec3 columnAt(vec2 p) {
  vec2 uv = (floor(p * 0.5) + 0.5) / vec2(720.0, 450.0);
  return texture(uField, uv).rgb * 255.0;
}

// With a maximum reach of 280, three world units per step keep even the
// longest ray inside the shared marcher's budget of 96 steps.
const float stride = 3.0;

bool outsideShadowVolume(vec3 cell) {
  vec2 p = cell.xy * stride;
  return min(p.x, p.y) < 0.0 || p.x >= 1440.0 || p.y >= 900.0;
}

bool blocksLight(vec3 cell) {
  vec3 p = cell * stride;
  vec3 h = columnAt(p.xy);
  return p.z < h.r - 0.5 || (p.z >= h.g && p.z < h.b);
}

#include "stack_shadows.glsl"

vec4 illuminate(vec3 p, vec3 normal, float ambient) {
  vec3 delta = uLamp.xyz - p;
  float d2 = dot(delta, delta);
  float f = d2 / (uLamp.w * uLamp.w);
  if (f >= 1.0) return vec4(0.0);
  vec3 dir = delta * inversesqrt(max(0.01, d2));
  // A small wrap around the terminator keeps low, grazing shots visible.
  float diffuse = max(0.0, 0.8 * dot(normal, dir) + 0.2);
  if (diffuse <= 0.0) return vec4(0.0);
  if (uEnergy.w > 0.5 && d2 > 81.0) {
    // Bias away from the receiver and stop just before the glowing barrel.
    vec3 start = p + normal * 1.8 + dir;
    vec3 endPoint = uLamp.xyz - dir * 5.0;
    if (visibility(start / stride, endPoint / stride) == 0.0) return vec4(0.0);
  }
  float falloff = (1.0 - f) * (1.0 - f) / (1.0 + 4.0 * f);
  vec3 energy = uEnergy.rgb * (diffuse * falloff * ambient);
  // Screen blending composes independent lights without darkening daylight.
  vec3 glow = 1.0 - exp2(-energy);
  return vec4(glow, max(glow.r, max(glow.g, glow.b)));
}
