#include <flutter/runtime_effect.glsl>

// Two immutable sheets, eight 96px tiles per row. Raster coordinates are
// relative to the centre of the bottom tile, in source pixels.
uniform vec2 uTurn;
uniform float uPitch;
uniform float uLift;
uniform float uLayers;
uniform float uMode;
uniform float uTime;
uniform float uA;
uniform float uB;
uniform vec2 uBeam;
uniform float uSpread;
uniform float uRepair;
uniform vec4 uCut0;
uniform vec4 uCut1;
uniform vec4 uCut2;
uniform vec4 uCut3;
uniform vec4 uCut4;
uniform vec4 uCut5;
uniform vec3 uDepthA;
uniform vec3 uDepthB;
uniform float uKick;
uniform float uBend;
uniform vec3 uBeamTint;
uniform sampler2D uColour;
uniform sampler2D uField;
out vec4 fragColor;

// Vertical scale controls how far an impact penetrates the stack.
float cavity(vec3 p, vec4 cut, float depth) {
  if (cut.w <= 0.0 || uRepair <= 0.0) return 200.0;
  vec3 delta = p - cut.xyz;
  delta.z /= depth;
  return length(delta) - cut.w * uRepair;
}

float nearestCut(vec3 p) {
  float d = cavity(p, uCut0, uDepthA.x);
  d = min(d, cavity(p, uCut1, uDepthA.y));
  d = min(d, cavity(p, uCut2, uDepthA.z));
  d = min(d, cavity(p, uCut3, uDepthB.x));
  d = min(d, cavity(p, uCut4, uDepthB.y));
  return min(d, cavity(p, uCut5, uDepthB.z));
}

// Returns premultiplied color. Exterior distance is positive.
vec4 illuminate(vec3 p, vec3 base, float edge, float light) {
  vec2 delta = p.xy - vec2(54.0, 39.0);
  float r = length(delta);
  float angle = dot(delta, uBeam) / max(r, 0.1);
  float lit = smoothstep(cos(uSpread * 1.55), cos(uSpread * 0.55), angle);
  vec3 dusk = mix(vec3(0.93,0.91,1.0), vec3(0.36,0.46,0.74), uB);
  vec3 c = base * dusk * (0.96 + light * 0.32);
  c += (vec3(0.10,0.17,0.32) - base * 0.12) * edge * uB;
  c += (base + 0.12) * uBeamTint * lit * (0.45 + uB * 0.55);
  // Keep the tower bands legible and light the cottage windows.
  if (p.z > 10.0 && r < 10.0) {
    c += base * vec3(0.18,0.14,0.12);
    if (p.z >= 36.0 && p.z <= 40.0 && base.r > 0.55) {
      c = mix(uBeamTint,vec3(1.0),lit*0.82);
    }
  }
  if (p.y > 54.0 && p.x < 40.0 && p.z >= 12.0 && p.z <= 13.0
      && p.y < 55.0 && base.b > base.r) c = vec3(1.0,0.74,0.24);
  return vec4(clamp(c, 0.0, 1.0), 1.0);
}

vec4 tissue(vec3 p, vec3 c, float id, float edge, float light) {
  float heart = pow(0.5 + 0.5 * sin(uTime * 6.7), 6.0);
  float pulse = 0.5 + 0.5 * sin(uTime * 2.6);
  if (uMode > 2.5) {
    // X-ray. Transparent exterior contours leave room for the skeleton.
    float x = (0.5 + 0.5 * sin(uTime * 1.32)) * 106.0 - 5.0;
    float wave = 1.0 - smoothstep(0.0, 4.0 + 32.0*uA, abs(p.x-x));
    float alpha = edge * (0.022 + 0.12*uB) + 0.004*uB;
    vec3 ink = mix(vec3(0.02,0.34,0.91), vec3(0.26,1.0,0.98), wave);
    if (id == 4.0) {
      ink = mix(vec3(0.38,0.78,1.0), vec3(0.96,1.0,1.0), wave);
      alpha = 0.38 + wave * 0.34;
    } else if (id == 5.0) {
      ink = vec3(1.0,0.12,0.36) + vec3(0.0,0.5,0.27) * heart;
      alpha = 0.75;
    } else if (id >= 6.0 && id <= 7.0) {
      ink = mix(vec3(0.26,0.24,0.95), c, wave);
      alpha = 0.055 + 0.19*wave;
    }
    alpha = min(1.0, alpha * (1.0 + wave));
    return vec4(ink * alpha, alpha);
  }

  float alpha = 1.0;
  float rim = 0.0;
  if (uMode < 1.5) {
    vec2 center = (p.xy - vec2(55.0,48.0))/vec2(26.0,20.0);
    float shell = length(center) - uA;
    if (p.z >= 10.0 && uA > 0.0) {
      if (shell < 0.0) {
        if (id <= 3.0) return vec4(0.0);
        // Vary transmitted light through a stack of bone voxels.
        if (id == 4.0) alpha = uB*uB;
      } else if (id == 1.0) {
        rim = 1.0-smoothstep(0.0,0.065,shell);
      }
    }
  } else {
    float cut = nearestCut(p);
    if (cut < 0.0) return vec4(0.0);
    rim = (1.0 - smoothstep(0.0,1.8,cut)) * min(1.0,uRepair*5.0);
    if (id == 3.0) c *= 0.58;
  }
  c = c * (0.96 + 0.24 * light - 0.05*edge + 0.06*sin(p.z*0.19));
  if (id == 5.0) c += vec3(0.20,0.46,0.12)*heart;
  if (id == 6.0) c += vec3(0.15,0.10,0.06)*pulse;
  if (id == 4.0) c *= 0.93 + 0.09*cos(p.z + p.y*0.3);
  c = mix(c, vec3(1.0,0.92,0.46), rim);
  return vec4(clamp(c, 0.0, 1.0)*alpha, alpha);
}

vec4 bodywork(vec3 p, vec3 c, float edge, float light) {
  c *= 0.94 + 0.38*light;
  if (uMode < 4.5) {
    float layer = p.z - uA * (uLayers+3.0) + 1.5;
    if (layer > 1.0) {
      float a = edge * uB * 0.34;
      return vec4(vec3(0.16,0.68,1.0)*a, a);
    }
    c = mix(c, vec3(0.58,1.0,0.98), smoothstep(-2.0,0.6,layer));
  } else {
    float heat = sin(p.y*.34 + p.z*.16) * 5.0
        + sin(p.x*.29 - p.z*.68 + p.y*.25) * 2.5
        + sin(p.y*.11 + p.x*.09 + p.z*.24)*7.0;
    float d = p.x + heat*uB - mix(-10.0,106.0,uA) - edge;
    if (d < 0.0) return vec4(0.0);
    c = mix(vec3(1.0,0.15,0.01), c, smoothstep(1.0, 8.0, d));
    c += vec3(0.3,0.85,0.38) * (1.0 - smoothstep(0.0,2.6,d));
  }
  return vec4(clamp(c, 0.0, 1.0), 1.0);
}

// Inverse transform for each slice. The island stays anchored while the
// tower bends. A tap sends a second, damped wave from the base to the roof.
vec2 jellyOffset(float z) {
  float h = max(0.0, (z-8.0)/39.0);
  float phase = uTime*3.6 - h*2.6;
  float t = max(0.0, uKick - 0.23*h);
  float kick = t < 2.0 ? 16.0*sin(t*14.0)*exp2(-3.4*t) : 0.0;
  float bend = uA*(11.0*sin(phase) + 2.8*sin(phase*2.0+0.4)) + kick + uBend;
  float squash = uA*2.2*cos(phase*2.0) + abs(kick)*0.23;
  return h*vec2(bend, squash);
}

// A solid sugar skin surrounds a tinted, transmitting core. Preserve the
// original bands, windows and roof pattern when mapping the art to sweets.
vec4 jelly(vec3 p, vec3 c, vec2 normal, float edge) {
  float value = max(c.r, max(c.g,c.b));
  vec3 dye = vec3(0.22,0.12,0.55);
  if (p.z < 7.0) {
    dye = mix(vec3(0.18,0.05,0.52),vec3(0.88,0.33,0.98),p.z/7.0);
  } else if (c.g > c.r) {
    if (c.g > c.b) dye = vec3(0.06,0.94,0.74);
  } else if (p.z >= 36.0 && p.z <= 40.0) {
    dye = vec3(1.0,0.83,0.18);
  } else if (c.g < c.r*0.56) {
    dye = vec3(1.0,0.045,0.35);
  } else {
    dye = vec3(1.0,0.78,0.98);
  }
  dye *= 0.54+0.52*value;
  float gloss = max(dot(normal,vec2(-0.60,0.80)),0.0);
  float shine = edge*smoothstep(0.80,0.98,gloss);
  dye += vec3(0.25,0.44,0.52)*edge*edge + vec3(0.77)*shine;
  float alpha = mix(1.0,0.06+0.23*edge+0.43*shine,uB);
  return vec4(clamp(dye,0.0,1.0)*alpha,alpha);
}

// In the unfinished section only the signed-distance contour of a slice
// contributes. A bright seam marks the horizontal construction plane.
vec4 blueprint(vec3 p, vec3 c, float edge, float light) {
  float height = p.z - (uA*51.0-2.0);
  float seam = 1.0-smoothstep(0.0,1.65,abs(height));
  if (height < 0.0) {
    vec3 solid = c*(0.93+0.3*light) + edge*vec3(0.03,0.09,0.15);
    return vec4(mix(solid,vec3(0.68,1.0,1.0),seam),1.0);
  }
  float major = 1.0-step(1.0,mod(p.z,4.0));
  float guide = max(1.0-step(1.0,mod(p.x,8.0)),1.0-step(1.0,mod(p.y,8.0)));
  float alpha = min(1.0, uB*(edge*(0.21+0.67*major)+guide*0.025) + seam);
  vec3 rgb = mix(vec3(0.05,0.67,1.0),vec3(0.64,1.0,1.0),max(seam,major*0.67));
  return vec4(rgb*alpha,alpha);
}

// A diagonal break front, perturbed in all three axes. Slices separate
// into small groups and carry their original paint away with them.
float breakup(vec3 p) {
  return (p.x-48.0)*0.58 - (p.y-48.0)*0.34 + p.z*0.88
       + 5.0*sin(p.y*0.31+p.x*0.13) + 3.0*sin(p.x*0.48-p.z*0.24)
       + mix(-67.0,66.0,uA);
}

vec4 shatter(vec3 p, vec3 c, float edge, float light) {
  vec3 cell = floor(p/vec3(3.0,3.0,2.0));
  float seed = fract(dot(cell,vec3(0.4587,0.3425,0.767)));
  float heat = breakup(p) + (seed-0.5)*10.0;
  if (heat > 8.0 + seed*12.0) return vec4(0.0);
  vec3 paint = c*(0.90+0.34*light);
  float crack = smoothstep(-7.0,-0.5,heat);
  vec3 ember = mix(vec3(1.0,0.21,0.045),vec3(1.0,0.98,0.6),
                   1.0-smoothstep(0.0,4.0,abs(heat)));
  float alpha = 1.0-smoothstep(4.0,21.0,heat);
  vec3 colour = mix(paint,ember,crack*(0.72+0.28*edge));
  return vec4(clamp(colour,0.0,1.0)*alpha,alpha);
}

vec4 hologram(vec3 p, float edge, float light, float interference) {
  float delta = abs(p.z - (mod(uTime*14.0+20.0,61.0)-6.0));
  float wave = 1.0-smoothstep(0.0,5.0,delta);
  float ridge = 1.0-step(1.0,mod(p.z,3.0));
  float alpha = (0.015+edge*(0.21+0.18*ridge)+0.13*wave)*(0.1+1.3*uA);
  vec3 ink = mix(vec3(0.19,0.93,1.0),vec3(0.76,0.26,1.0),
                 0.52+0.46*sin(p.z*0.16+uTime));
  ink += vec3(0.11,0.33,0.32)*(light+ridge) + 0.65*wave;
  ink = mix(ink,vec3(1.0,0.25,0.65),interference);
  return vec4(clamp(ink,0.0,1.0)*alpha,alpha);
}

void main() {
  vec2 pixel = FlutterFragCoord().xy;
  vec4 accum = vec4(0.0);
  bool turtle = uMode > 0.5 && uMode < 3.5;
  bool gel = uMode > 6.5 && uMode < 7.5;
  bool debris = uMode > 9.5 && uMode < 10.5;
  float glitch = 0.0;
  if (uMode > 10.5) {
    float band = floor(pixel.y*0.38);
    float noise = fract(sin(band*7.21+floor(uTime*11.0)*1.47)*413.37);
    glitch = uB*smoothstep(0.96-uB*0.15,1.0,noise);
    pixel.x += glitch*sin(band*4.17)*12.0;
  }
  vec2 sheet = vec2(768.0,12.0*uLayers);
  for (int i=0; i<48; ++i) {
    float z = uLayers - 1.0 - float(i);
    if (z < 0.0 || accum.a >= 0.999) break;
    vec2 position = pixel;
    if (gel) position -= jellyOffset(z);
    vec2 q = vec2(position.x, (position.y + z*uLift) / uPitch);
    vec2 local = vec2(dot(q,uTurn),dot(q,vec2(-uTurn.y,uTurn.x))) + 48.0;
    if (debris) {
      float phase = floor(z*0.5)*17.06;
      float amount = uB*smoothstep(-4.0,21.0,breakup(vec3(local,z)));
      local -= vec2(4.0+8.0*sin(phase),-8.0+5.0*cos(phase))*amount;
    }
    vec2 xy = floor(local) + 0.5;
    if (min(xy.x,xy.y) < 0.0 || max(xy.x,xy.y) >= 96.0) continue;
    vec2 tile = vec2(mod(z,8.0), floor(z/8.0));
    vec2 uv = (tile * 96.0 + xy) / sheet;
    vec3 f = texture(uField,uv).rgb;
    if (f.r >= 0.5) continue;
    float packedY = floor(f.b*255.0+0.5);
    vec2 g = vec2(f.g, turtle ? floor(packedY/16.0)/15.0 : f.b)*2.0 - 1.0;
    float d = (f.r - 0.5)*16.0;
    float edge = 1.0-smoothstep(0.0, 2.25, -d);
    vec2 normal = vec2(dot(g,vec2(uTurn.x,-uTurn.y)), dot(g,uTurn.yx));
    float light = edge*dot(normal,vec2(-0.72,-0.68));
    vec3 c = texture(uColour,uv).rgb;
    vec3 p = vec3(xy,z);
    vec4 sampleColor;
    if (uMode < 0.5) {
      sampleColor = illuminate(p,c,edge,light);
    } else if (turtle) {
      sampleColor = tissue(p,c,mod(packedY,16.0),edge,light);
    } else if (uMode < 6.5) {
      sampleColor = bodywork(p,c,edge,light);
    } else if (uMode < 7.5) {
      sampleColor = jelly(p,c,normal,edge);
    } else if (uMode < 9.5) {
      sampleColor = blueprint(p,c,edge,light);
    } else if (debris) {
      sampleColor = shatter(p,c,edge,light);
    } else {
      sampleColor = hologram(p,edge,light,glitch);
    }
    accum += (1.0-accum.a)*sampleColor;
  }
  if (uMode >= 3.0 && uMode <= 4.0) {
    float line = mod(floor(pixel.y*2.0),4.0);
    accum.rgb *= line < 1.0 ? 0.82 : 1.0;
  }
  if (uMode > 10.5) {
    float line = 0.88+0.12*sin(pixel.y*4.7-uTime*2.2);
    accum.rgb *= line;
  }
  fragColor = accum;
}
