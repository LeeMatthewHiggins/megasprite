#include <flutter/runtime_effect.glsl>

// All distances are in the current fragment's unprojected voxel grid.
uniform vec2 uTurn;
uniform float uPitch;
uniform float uLift;
uniform float uSide;
uniform float uShadows;
uniform vec4 uBeam;        // muzzle.xy, end.xy
uniform vec4 uJets;        // two hot gas cores
uniform vec4 uPower;       // beam, impact, port, starboard
uniform vec4 uCaster0;     // tile centre and relative rotation
uniform vec4 uCaster1;
uniform vec2 uCasterSize;
uniform vec3 uRange;
uniform sampler2D uColour;
uniform sampler2D uSurface;
uniform sampler2D uNeighbour0;
uniform sampler2D uNeighbour1;
out vec4 fragColor;

const int layerCount = 18;

vec2 address(vec2 xy, float z, float side) {
  vec2 tile = vec2(mod(z,6.0),floor(z/6.0));
  return (tile + xy/side) / vec2(6.0,3.0);
}

bool occupied(vec2 xy, float z) {
  return texture(uSurface,address(xy,z,uSide)).b > 0.0;
}

#include "first_surface.glsl"

bool inside(vec2 xy, float side) {
  return min(xy.x,xy.y) >= 0.0 && max(xy.x,xy.y) < side;
}

bool outsideShadowVolume(vec3 p) {
  // A ray leaving this fragment may still intersect the other half.
  return p.z < 0.0 || p.z >= float(layerCount)
      || (uCasterSize.x == 0.0 && !inside(p.xy,uSide));
}

vec2 casterCell(vec2 p, vec4 caster, float side) {
  vec2 d = p - caster.xy;
  return vec2(dot(d,caster.zw),dot(d,vec2(-caster.w,caster.z))) + 0.5*side;
}

bool blocksLight(vec3 p) {
  float z = floor(p.z);
  if (inside(p.xy,uSide) && occupied(floor(p.xy)+0.5,z)) return true;
  if (uCasterSize.x == 0.0) return false;
  vec2 q = casterCell(p.xy,uCaster0,uCasterSize.x);
  if (inside(q,uCasterSize.x)) {
    vec2 uv = address(floor(q)+0.5,z,uCasterSize.x);
    if (texture(uNeighbour0,uv).b > 0.0) return true;
  }
  if (uCasterSize.y == 0.0) return false;
  q = casterCell(p.xy,uCaster1,uCasterSize.y);
  if (!inside(q,uCasterSize.y)) return false;
  return texture(uNeighbour1,address(floor(q)+0.5,z,uCasterSize.y)).b > 0.0;
}

#include "stack_shadows.glsl"

vec3 lamps(vec3 point, vec3 n) {
  vec3 direct = vec3(0.0);
  for (int i=0; i<4; ++i) {
    float power = i==0 ? uPower.x : i==1 ? uPower.y : i==2 ? uPower.z : uPower.w;
    if (power <= 0.0) continue;
    vec3 lamp;
    vec3 tint;
    float reach;
    if (i == 0) {
      // Closest point on the *finite* beam. This keeps both cut faces hot
      // as the tip advances, and stops at the first surviving column.
      vec2 axis = uBeam.zw-uBeam.xy;
      float t = dot(point.xy-uBeam.xy,axis)/max(dot(axis,axis),0.0001);
      lamp = vec3(uBeam.xy+axis*clamp(t,0.0,1.0),12.0);
      tint = vec3(1.0,0.21,0.025);
      reach = uRange.x;
    } else if (i == 1) {
      // Incandescent ejecta fan up above the lip of the cut.
      lamp = vec3(uBeam.zw,21.0);
      tint = vec3(1.0,0.27,0.035);
      reach = uRange.y;
    } else {
      lamp = vec3(i==2 ? uJets.xy : uJets.zw,22.0);
      tint = vec3(0.015,0.43,1.0);
      reach = uRange.z;
    }
    vec3 ray = lamp-point;
    float d2 = max(dot(ray,ray),0.001);
    float f = d2/(reach*reach);
    if (f >= 1.0) continue;
    float lambert = dot(n,ray*inversesqrt(d2));
    if (lambert <= 0.0) continue;
    if (uShadows > 0.5 && visibility(point + 0.57*n,lamp) < 0.5) continue;
    float falloff = (1.0-f)*(1.0-f)/(1.0+7.0*f);
    direct += tint*(power*lambert*falloff);
  }
  return direct;
}

void main() {
  vec3 p = stackSurface(FlutterFragCoord().xy,uSide);
  if (p.z < 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  vec2 uv = address(p.xy,floor(p.z),uSide);
  vec3 base = texture(uColour,uv).rgb;
  vec3 surface = texture(uSurface,uv).rgb;
  // Preserve the painted starlight. AO affects this indirect term only.
  vec3 ink = base * (0.72 + 0.28*surface.b*surface.b);
  if (dot(uPower,vec4(1.0)) > 0.0) {
    vec3 light = lamps(p,decodeNormal(surface.rg));
    // A small neutral response keeps the dark mineral faces legible.
    vec3 response = light*(0.47+0.53*base);
    vec3 glow = 1.0-exp2(-response);
    float peak = max(glow.r,max(glow.g,glow.b));
    ink = ink*(1.0-0.38*peak) + glow*(1.0-0.62*ink);
  }
  fragColor = vec4(ink,1.0);
}
