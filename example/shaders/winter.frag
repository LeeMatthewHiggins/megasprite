#include <flutter/runtime_effect.glsl>

uniform vec2 uTurn;
uniform float uPitch;
uniform float uLift;
uniform float uTime;
uniform float uFrost;
uniform float uGlints;
uniform sampler2D uColour;
uniform sampler2D uField;
out vec4 fragColor;

const int layerCount = 48;
vec2 address(vec2 xy, float z) {
  vec2 tile = vec2(mod(z,8.0), floor(z/8.0));
  return (tile*96.0 + xy) / vec2(768.0,576.0);
}

bool occupied(vec2 xy, float z) {
  return texture(uField,address(xy,z)).r < 0.5;
}

#include "first_surface.glsl"

// Fixed to the model, so snow and individual sparkles stay on their ledges.
float seed(vec3 cell) {
  vec3 v = fract(cell * vec3(0.1031,0.1030,0.0973));
  v += dot(v,v.yzx + 33.33);
  return fract((v.x + v.y) * v.z);
}

vec3 dust(vec3 base, vec3 snow, vec3 p, float amount) {
  float phase = seed(p);
  float shine = smoothstep(0.70,1.0,sin(uTime*2.3 + phase*28.0));
  snow += vec3(0.23,0.20,0.15)*shine*step(0.72,phase)*uGlints;
  return base + amount*(snow-base);
}

// Neighbouring SDF samples pick out ledges and overhangs on the original
// beacon. The first air cell above a bough can be under another branch.
vec3 winter(vec3 p, vec3 paint, vec2 gradient, float top) {
  float z = p.z;
  float sky = 1.0;
  if (z < 47.0 && occupied(p.xy,z+1.0)) sky = 0.0;
  float light = clamp(0.54 + dot(gradient,vec2(-0.46,0.18)),0.0,1.0);
  float drift = 0.5 + 0.25*sin(0.43*p.x + 0.29*p.y)
                    + 0.25*sin(0.63*p.y - 0.18*p.x);
  float caps = smoothstep(0.02,0.40,uFrost);
  float deep = smoothstep(0.45,1.0,uFrost);
  // Deep snow fills the shaded steps between courses of roof tiles.
  vec3 snow = vec3(0.52,0.66,0.90)
            + vec3(0.40,0.28,0.11)*(0.58*top + 0.42*light)
            + vec3(0.10,0.08,0.03)*deep;
  vec2 tower = p.xy - vec2(54.0,39.0);
  float radius = length(tower);
  if (z < 8.0) {
    // Dark stone between the snow line and an icy tide mark.
    float slab = seed(vec3(floor(p.xy/4.0),0.0));
    vec3 rock = vec3(0.055,0.09,0.20)
              + vec3(0.20,0.23,0.31)*(light*0.48 + slab*0.52);
    float ice = 1.0 - smoothstep(0.0,1.8,z+1.8-uFrost*(2.9+drift*1.9));
    vec3 rim = vec3(0.14,0.34,0.57) + vec3(0.38,0.44,0.39)*light;
    rock = dust(rock,rim,p,ice);
    // A narrow step in a cliff should not turn into a bright horizontal stripe.
    vec2 inset = floor(p.xy-gradient*1.7)+0.5;
    float bank = occupied(inset,z+1.0) ? smoothstep(4.8,7.0,z+drift) : 1.0;
    return dust(rock,snow,p,sky*caps*bank*(0.58+0.42*top));
  }
  if (z == 8.0) {
    // Short shadows underneath the real ground contacts and nearby boughs.
    float shade = 0.0;
    for (int i=1;i<=6;++i) {
      float h = float(i);
      if (occupied(p.xy-vec2(floor(h*0.76),0.0),z+h)) {
        shade = 1.0-h*0.11;
        break;
      }
    }
    snow -= vec3(0.44,0.37,0.16)*shade;
    snow -= vec3(0.085,0.055,0.02)*drift;
    float path = step(0.78,paint.r);
    snow -= vec3(0.15,0.15,0.12)*path*(1.0-deep*0.7);
    // Spill from the keeper's two windows across the snow.
    float pool = 1.0-smoothstep(0.0,9.0,length((p.xy-vec2(34.0,55.0))*vec2(0.76,1.0)));
    snow += vec3(0.52,0.09,-0.36)*pool;
    float cover = smoothstep(0.02,0.38,uFrost-0.24*drift);
    return dust(paint*vec3(0.55,0.64,0.86),snow,p,cover);
  }
  if (paint.g > max(paint.r,paint.b)) {
    // Dark, layered firs with snow weighing down the upper boughs.
    vec3 pine = vec3(0.035,0.16,0.24) + vec3(0.05,0.19,0.18)*light;
    float bough = sky*(0.22 + 0.78*max(top,0.45*deep + 0.35*drift));
    return dust(pine,snow,p,caps*bough);
  }
  if (radius <= 11.5) {
    float sun = clamp(0.54+dot(tower/max(radius,1.0),vec2(-0.49,0.09)),0.0,1.0);
    vec3 iron = vec3(0.075,0.11,0.21)+vec3(0.09,0.14,0.21)*sun;
    if (z >= 46.0) return paint;
    if (z >= 41.0) {
      vec3 roof = vec3(0.52,0.09,0.19)+vec3(0.42,0.17,0.09)*sun;
      return dust(roof,snow,p,caps*sky*(z == 41.0 ? top : 1.0));
    }
    if (z >= 36.0) {
      if (paint.r < 0.5) return iron;
      return vec3(1.0,0.65,0.17)+vec3(0.0,0.32,0.45)*(1.0-abs(z-38.0)*0.4);
    }
    if (z >= 34.0 || z <= 10.0) {
      return dust(iron,snow,p,caps*sky*(0.55+top*0.45));
    }
    if (paint.b > paint.r) {
      if (z == 23.0 || z == 24.0) return vec3(1.0,0.72,0.20);
      return iron;
    }
    bool red = paint.g < paint.r*0.56;
    vec3 wall = red ? vec3(0.56,0.065,0.16)+vec3(0.44,0.20,0.12)*sun
                    : vec3(0.51,0.59,0.77)+vec3(0.47,0.34,0.14)*sun;
    wall *= 1.0-0.22*smoothstep(30.0,34.0,z);
    wall *= 1.0-vec3(0.15,0.085,0.0)*deep;
    return wall;
  }
  // Cottage, chimney, tree trunks. Keep the red fascia visible below the snow.
  if (z >= 15.0 && paint.r > 0.55) {
    vec3 cap = snow + vec3(0.09,0.095,0.04)*(1.0-top);
    return dust(paint*vec3(0.83,0.71,0.82),cap,p,caps*sky*(z == 15.0 ? top : 1.0));
  }
  if (paint.b > paint.r) {
    if (paint.g > 0.27) return vec3(1.0,0.83,0.35);
    return dust(vec3(0.12,0.18,0.29),snow,p,sky*caps);
  }
  vec3 wall = paint*vec3(0.36,0.42,0.65);
  if (p.y >= 54.0 && z <= 14.0) {
    float pane = 1.0-smoothstep(0.0,4.0,length(vec2(abs(p.x-34.0)-4.0,z-12.5)));
    wall += vec3(0.52,0.20,0.015)*pane;
  }
  return wall;
}

void main() {
  vec2 pixel = FlutterFragCoord().xy;
  vec3 hit = firstSurface(pixel);
  if (hit.z < 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  float z = floor(hit.z);
  vec2 uv = address(hit.xy,z);
  vec2 gradient = texture(uField,uv).gb * 2.0 - 1.0;
  // Is the ray inside the hit voxel at its top plane? Side faces stay cooler.
  vec2 q = vec2(pixel.x,(pixel.y+(z+0.5)*uLift)/uPitch);
  vec2 d = abs(vec2(dot(q,uTurn),dot(q,vec2(-uTurn.y,uTurn.x))) + 48.0 - hit.xy);
  float top = step(max(d.x,d.y),0.5);
  vec3 c = winter(vec3(hit.xy,z),texture(uColour,uv).rgb,gradient,top);
  fragColor = vec4(clamp(c,0.0,1.0),1.0);
}
