#include <flutter/runtime_effect.glsl>

uniform vec2 uTurn;
uniform float uPitch;
uniform float uLift;
uniform float uShadows;
uniform float uAO;
uniform float uLampCount;
uniform float uLanterns;
uniform vec3 uLamp0;
uniform vec3 uColour0;
uniform vec3 uLamp1;
uniform vec3 uColour1;
uniform vec3 uLamp2;
uniform vec3 uColour2;
uniform vec3 uLamp3;
uniform vec3 uColour3;
uniform float uCompactRows;
uniform sampler2D uColour;
uniform sampler2D uSurface;
uniform sampler2D uHeights;
uniform sampler2D uLightMap;
uniform sampler2D uLookup;
out vec4 fragColor;

vec2 address(vec2 xy, float z) {
  vec2 tile = vec2(mod(z,8.0),floor(z/8.0));
  return (96.0*tile + xy) / vec2(768.0,480.0);
}

vec3 decodeNormal(vec2 rg) {
  vec2 f = 2.0*rg - 1.0;
  vec3 n = vec3(f,1.0-abs(f.x)-abs(f.y));
  float t = max(-n.z,0.0);
  n.xy -= sign(f)*t;
  return normalize(n);
}

// March in XY with a constant change of height. At steep angles advance in
// Z instead. A column range rejects empty space but cannot prove a hit.
// A second sample inside the range distinguishes stone from an archway.
float visibility(vec3 start, vec3 lamp) {
  vec3 delta = lamp-start;
  float steps = max(max(abs(delta.x),abs(delta.y)),abs(delta.z));
  vec3 step3 = delta/max(steps,1.0);
  for (int i=1; i<=96; ++i) {
    if (float(i) >= steps) break;
    vec3 p = start + step3*float(i);
    if (min(p.x,p.y)<0.0 || max(p.x,p.y)>=96.0 || p.z>=40.0 || p.z<0.0) break;
    vec2 xy = floor(p.xy)+0.5;
    float z = floor(p.z);
    vec2 bounds = floor(texture(uHeights, xy/96.0).rg*255.0 + 0.5);
    if (z >= bounds.x || z < bounds.y) continue;
    if (texture(uSurface, address(xy,z)).b > 0.0) return 0.0;
  }
  return 1.0;
}

const int layerCount = 40;
bool occupied(vec2 xy, float z) {
  return texture(uSurface, address(xy,z)).b > 0.0;
}

#include "first_surface.glsl"

// Local lighting has already been shadowed and integrated over direction.
vec3 localIrradiance(vec2 uv) {
  if (uLanterns < 0.5) return vec3(0.0);

  // Only exposed cells need updating. This indirection is immutable
  // until the next cut. The full rebuild reads the original atlas.
  vec2 lightUV = uv;
  if (uCompactRows > 0.0) {
    vec2 cell = floor(texture(uLookup,uv).rg*255.0+0.5);
    lightUV = (cell + 0.5) / vec2(256.0,uCompactRows);
  }
  return 2.0 * texture(uLightMap,lightUV).rgb;
}

// Original Shadow play response, also used for a paused A/B comparison.
vec4 classic(vec3 point, vec2 uv, vec3 normal, vec3 base, float ao) {
  float sky = 0.82 + 0.18*normal.z;
  vec3 ambient = vec3(0.43,0.57,0.89)*sky*ao;
  // All lamps reuse one camera hit, material, normal and ambient visibility.
  // Only the live, front-facing sources need individual visibility queries.
  vec3 direct = vec3(0.0);
  for (int i=0; i<4; ++i) {
    if (float(i) >= uLampCount) break;
    vec3 lamp = i==0 ? uLamp0 : i==1 ? uLamp1 : i==2 ? uLamp2 : uLamp3;
    vec3 tint = i==0 ? uColour0 : i==1 ? uColour1 : i==2 ? uColour2 : uColour3;
    vec3 ray = lamp - point;
    float dist2 = max(dot(ray,ray),0.01);
    float lambert = dot(normal,ray*inversesqrt(dist2));
    if (lambert <= 0.0) continue;
    float shadow = 1.0;
    if (uShadows > 0.5) shadow = visibility(point+normal*0.57,lamp);
    direct += tint*(2.15/(1.0 + dist2*0.00049))*lambert*shadow;
  }
  direct *= inversesqrt(max(1.0,uLampCount));
  direct += localIrradiance(uv);
  vec3 ink = base*(ambient + direct) + vec3(0.02,0.04,0.08)*ao;
  // Preserve hue where several lights overlap on pale paving. Compress
  // the highlight as a whole instead of clipping the channels separately.
  if (uLanterns > 0.5 || uLampCount > 1.5) {
    float peak = max(ink.r,max(ink.g,ink.b));
    float extra = max(0.0,peak-0.63);
    ink *= (0.63 + 0.37*extra/(0.37+extra))/max(peak,0.63);
  }
  return vec4(clamp(ink,0.0,1.0),1.0);
}
