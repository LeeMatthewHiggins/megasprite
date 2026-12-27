#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec2 uDrift;
uniform float uTime;
out vec4 fragColor;

// The sky, gas bands and ring particles all use the same coarse pixel grid.
float grain(vec2 p) {
  vec3 f = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
  f += dot(f, f.yzx + 33.33);
  return fract((f.x + f.y) * f.z);
}

float clouds(vec2 p) {
  vec2 cell = floor(p);
  vec2 f = fract(p);
  f = f*f*(3.0-2.0*f);
  return mix(mix(grain(cell), grain(cell+vec2(1,0)), f.x),
             mix(grain(cell+vec2(0,1)), grain(cell+1.0), f.x), f.y);
}

vec3 space(vec2 p) {
  // A ragged diagonal dust cloud, with a second, colder emission nebula.
  vec2 v = vec2(p.x*0.011, (p.y+p.x*0.43)*0.021);
  float large = clouds(v);
  float detail = clouds(2.91*v + 1.8*large);
  float dust = 0.52*large + 0.31*detail + 0.17*clouds(v*8.9);
  float wisp = smoothstep(0.42,0.85,dust);
  vec3 tint = mix(vec3(0.025,0.112,0.21),vec3(0.18,0.09,0.33),
                  smoothstep(0.2,0.8,clouds(v*0.45+9.3)));
  vec3 sky = vec3(0.018,0.028,0.081) + tint*wisp;
  float star = grain(floor(p));
  sky += vec3(0.39,0.50,0.66)*smoothstep(0.992-0.008*wisp,1.0,star)*0.71;

  // Occasional four-point stars, kept clear of the cell boundary.
  vec2 cell = floor(p/47.0);
  float kind = grain(cell+43.2);
  vec2 center = floor(vec2(grain(cell+8.0),grain(cell+37.0))*38.0)+4.0;
  vec2 d = abs(mod(p,47.0)-center);
  float distance2 = dot(d,d);
  float blink = 0.90+0.10*sin(2.2*uTime+kind*70.0);
  float arms = (1.0-step(0.5,min(d.x,d.y)))*step(0.56,kind);
  float shine = (0.18+0.40*arms)*exp2(-0.36*distance2);
  shine += 0.65*(1.0-step(0.5,distance2));
  return sky + mix(vec3(0.50,0.83,1.0),vec3(1.0,0.67,0.55),
                   step(0.85,kind))*shine*blink;
}

// The projected equator is an ellipse. Its minor axis also determines the
// latitude of a point on the sphere and which half of the ring is nearer.
const float tilt = 0.19;

vec3 giant(vec2 p, float z, float day) {
  float latitude = 0.982*p.y - tilt*z;
  vec2 q = vec2(1.2*p.x+0.01*uTime,latitude*4.3);
  // Stretch and twist a small patch of the belt around the eye of a storm.
  vec2 vortex = (p-vec2(-0.49,-0.29))*vec2(4.5,11.0);
  float eye = dot(vortex,vortex);
  float wind = exp2(-eye*1.5);
  float twist = 3.4*wind;
  float a = latitude + 0.091*(dot(vortex,vec2(sin(twist),cos(twist)))
                              - vortex.y);
  a += 0.043*(clouds(q*3.4)-0.5) + 0.014*(clouds(q*9.0)-0.5);
  float belts = 0.50+0.22*sin(a*19.0)+0.14*sin(a*49.0+0.4)
              + 0.08*sin(a*85.0)+0.06*sin(a*176.0);
  float pearl = smoothstep(0.64,0.79,belts)+0.55*wind;
  vec3 lit = mix(vec3(0.055,0.29,0.49),vec3(0.14,0.77,0.78),belts);
  lit = mix(lit,vec3(0.68,0.93,0.88),0.56*pearl);
  vec3 night = vec3(0.042,0.043,0.15)+belts*vec3(0.057,0.069,0.13);
  vec3 color = mix(night,lit,smoothstep(-0.28,0.85,day));
  float rim = exp2(-7.5*z);
  color += vec3(0.13,0.68,0.83)*(0.15+0.85*max(day,0.0))*rim;
  color += vec3(0.69,1.0,0.97)*max(day,0.0)*exp2(-22.0*z*z);
  return color;
}

vec3 rings(vec3 sky, vec2 p, float dust, float footprint) {
  vec2 plane = vec2(p.x,p.y/tilt);
  float r = length(plane);
  if (r < 1.2 || r > 5.12) return sky;
  float ice = grain(vec2(floor(96.0*r),8.0));
  float striae = 0.58 + 0.15*sin(41.0*r) + 0.12*sin(106.0*r) + 0.30*ice;
  float broad = smoothstep(1.4,1.65,r)*(1.0-smoothstep(2.05,2.57,r));
  float outer = smoothstep(2.62,2.71,r)*(1.0-smoothstep(3.3,5.1,r));
  // Keep narrow ringlets continuous even when the projected ring is small.
  float width = max(0.034,footprint);
  float line = 1.0-smoothstep(0.0,max(0.055,width),abs(r-1.34));
  line += 1.0-smoothstep(0.0,max(0.048,width),abs(r-2.44));
  line += 0.57*(1.0-smoothstep(0.0,width,abs(r-3.39)));
  float opacity = (0.55*broad+0.22*outer+0.66*line)*striae;
  opacity *= 0.72 + 0.48*dust;
  // The planet blocks low sunlight across the nearer, right-hand arc.
  float eclipse = smoothstep(0.27,1.12,p.x)*step(0.0,p.y);
  vec3 light = mix(vec3(0.32,0.60,0.77),vec3(0.64,0.50,0.78),
                   0.5+0.5*sin(r*5.9));
  return mix(sky,light+line*0.28,opacity*(1.0-0.78*eclipse));
}

void main() {
  float unit = clamp(floor(min(uSize.x,uSize.y)/320.0),2.0,3.0);
  vec2 cell = floor(FlutterFragCoord().xy/unit);
  vec2 pixel = (cell+0.5)*unit;
  vec2 uv = pixel/uSize;
  float portrait = max(uSize.y-uSize.x,0.0);
  float radius = min(0.273*uSize.x+0.07*portrait,0.36*min(uSize.x,uSize.y));
  vec2 center = vec2(uSize.x-0.51*radius,0.62*radius+0.16*portrait);
  center -= 0.12*radius*uDrift/(radius+length(uDrift));
  vec2 s = (pixel-center)/radius;
  vec2 p = vec2(0.925*s.x-0.38*s.y,0.38*s.x+0.925*s.y);
  float d = length(p);
  float day = dot(p,vec2(-0.54,-0.84));
  vec2 stars = cell + floor(0.35*uDrift/unit);
  float dust = grain(cell+floor(uDrift/unit)+177.0);
  vec3 color;
  if (d <= 1.0) {
    color = giant(p,sqrt(max(0.0,1.0-d*d)),day);
  } else {
    color = space(stars);
    float halo = 0.21*exp2(-6.0*(d-1.0))+0.58*exp2(-60.0*(d-1.0));
    color += vec3(0.14,0.68,0.90)*halo*(0.18+max(day/d,0.0));
  }
  if (d > 1.0 || p.y > 0.0) color = rings(color,p,dust,unit/(radius*tilt));

  // Fade the sky under the instruments and around the reticle.
  float hud = smoothstep(0.0,0.15,min(uv.y,1.0-uv.y));
  float focus = smoothstep(0.03,0.31,length(uv-0.5));
  color *= (0.34+0.66*hud)*(0.47+0.53*focus);
  float checker = mod(cell.x+cell.y,2.0);
  color = floor(color*45.0 + 0.26 + checker*0.48)/45.0;
  fragColor = vec4(clamp(color,0.0,1.0),1.0);
}
