#include <flutter/runtime_effect.glsl>

// Screen axes in model pixels. All tiles share one rigid transform.
uniform vec2 uAtlasSize;
uniform vec2 uRotation;    // cosine, sine
uniform float uPitch;      // vertical foreshortening
uniform float uStep;       // projected lift per layer
uniform float uBottom;
uniform float uTop;
uniform float uTile;
uniform float uSpread;
uniform float uMode;       // 0 = RGBA, 1 = bevel, 2 = contour, 3 = field
uniform float uWidth;
uniform float uCrt;
uniform sampler2D uColor;
uniform sampler2D uField;
out vec4 fragColor;

vec4 shadeLayer(vec2 uv, float z) {
  if (uMode < 0.5) return texture(uColor, uv);

  vec3 data = texture(uField, uv).rgb;
  float d = (data.r - 0.5) * 2.0 * uSpread;
  if (uMode < 1.5) {
    if (d >= 0.0) return vec4(0.0);
    // The field gradient points out of the silhouette. Rotate it with
    // the model but keep the light fixed to the top left of the stage.
    vec2 g = data.gb * 2.0 - 1.0;
    vec2 n = vec2(dot(g, vec2(uRotation.x, -uRotation.y)), dot(g, uRotation.yx));
    float edge = 1.0 - smoothstep(0.0, uWidth * 2.5, -d);
    float light = dot(n, vec2(-0.83, -0.55)) * edge;
    vec4 color = texture(uColor, uv);
    color.rgb = color.rgb * (1.0 + 0.37 * light - 0.13 * edge)
              + vec3(0.18, 0.20, 0.22) * max(light, 0.0) * color.a;
    return vec4(clamp(color.rgb, vec3(0.0), vec3(color.a)), color.a);
  }
  float band = 1.0 - smoothstep(uWidth * 0.4, uWidth + 0.35, abs(d));
  if (uMode < 2.5) {
    // The interior is transparent, so lower slices can show through.
    float t = z / max(uTop, 1.0);
    vec3 ink = mix(vec3(0.19, 0.32, 1.0), vec3(0.14, 1.0, 0.84), t);
    if (mod(z, 5.0) < 0.5) ink = mix(ink, vec3(0.89, 1.0, 0.99), 0.5);
    float a = 0.48 * band + 0.08 * max(0.0, 1.0 - abs(d) / 4.0);
    return vec4(ink * a, a);
  }
  // Distance inspection. Coral inside, blue outside, ivory at the edge.
  float a = 1.0 - smoothstep(uSpread - 1.0, uSpread, d);
  vec3 ink = d < 0.0 ? vec3(0.96, 0.28, 0.21) : vec3(0.08, 0.42, 0.99);
  ink *= 0.58 + 0.25 * cos(d * 2.4);
  return vec4(mix(ink, vec3(1.0, 0.98, 0.81), band) * a, a);
}

// Applied exactly once after all layers have been composited.
vec4 finishStack(vec4 rgba, vec2 pixel) {
  if (uCrt < 0.5) return rgba;
  float row = mod(floor(pixel.y * 2.0), 3.0);
  float scan = row < 1.0 ? 0.63 : 1.0;
  vec3 phosphor = vec3(0.88, 1.0, 0.94) * scan;
  return vec4(rgba.rgb * phosphor, rgba.a);
}

void main() {
  vec2 pixel = FlutterFragCoord().xy;
  vec4 accum = vec4(0.0);
  float columns = uAtlasSize.x / uTile;
  for (int i = 0; i < 48; ++i) {
    float z = uTop - float(i);
    if (z < uBottom || accum.a >= 1.0) break;
    vec2 p = vec2(pixel.x, (pixel.y + (z - uBottom) * uStep) / uPitch);
    // Undo the view rotation and address the centre of the source pixel.
    vec2 xy = vec2(dot(p, uRotation), dot(p, vec2(-uRotation.y, uRotation.x)))
              + 0.5 * uTile;
    if (min(xy.x, xy.y) < 0.0 || max(xy.x, xy.y) >= uTile) continue;
    vec2 tile = vec2(mod(z, columns), floor(z / columns));
    vec2 uv = (tile * uTile + floor(xy) + 0.5) / uAtlasSize;
    accum += (1.0 - accum.a) * shadeLayer(uv, z);
  }
  fragColor = finishStack(accum, pixel);
}
