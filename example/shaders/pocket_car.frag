#include <flutter/runtime_effect.glsl>

// Local stack space. As in Shadow play the first occupied cell supplies a
// baked normal and ambient visibility. Lighting stays in the rotating frame.
uniform vec2 uTurn;
uniform float uPitch;
uniform float uLift;
uniform vec2 uSun;
uniform float uNight;
uniform vec4 uOther;  // nearby headlight origin and forward axis
uniform float uBrake;
uniform sampler2D uColour;
uniform sampler2D uSurface;
out vec4 fragColor;

const int layerCount = 24;
vec2 address(vec2 xy, float z) {
  return (vec2(mod(z,8.0),floor(z/8.0))+xy/96.0)/vec2(8.0,3.0);
}
bool occupied(vec2 xy, float z) {
  return texture(uSurface,address(xy,z)).b > 0.0;
}
#include "first_surface.glsl"
bool outsideShadowVolume(vec3 p) {
  return p.z < 0.0 || p.z >= 24.0 || min(p.x,p.y)<0.0 || max(p.x,p.y)>=96.0;
}
bool blocksLight(vec3 p) {
  return occupied(floor(p.xy)+0.5,floor(p.z));
}
#include "stack_shadows.glsl"

void main() {
  vec3 p=firstSurface(FlutterFragCoord().xy);
  if (p.z < 0.0) {
    fragColor=vec4(0.0);
    return;
  }
  vec2 uv=address(p.xy,floor(p.z));
  vec3 base=texture(uColour,uv).rgb;
  vec3 data=texture(uSurface,uv).rgb;
  vec3 n=decodeNormal(data.rg);
  vec3 origin=p+0.56*n;
  vec3 sun=vec3(uSun,1.38);
  vec3 l=normalize(sun);
  float direct=max(dot(l,n),0.0)*visibility(origin,p+sun*48.0);
  float ao=0.56+0.44*data.b;
  vec3 sky=mix(vec3(.78,.79,.83),vec3(.38,.46,.66),uNight);
  vec3 key=mix(vec3(.41,.37,.30),vec3(.50,.50,.64),uNight);
  vec3 ink=base*(ao*sky+key*direct);
  // Lacquer highlights vary with heading, most visible on rounded edges.
  vec3 eye=normalize(vec3(uTurn.y*uLift,uTurn.x*uLift,uPitch));
  float shine=pow(max(0.,dot(n,normalize(l+eye))),24.);
  ink+=vec3(1.,.96,.87)*shine*direct*.26;
  vec2 ray=p.xy-uOther.xy;
  float distanceToLamp=length(ray);
  if(distanceToLamp<246.0 && distanceToLamp>0.01) {
    float cone=smoothstep(.84,.978,dot(ray/distanceToLamp,uOther.zw));
    vec3 lamp=vec3(uOther.xy,11.);
    if (cone>0. && visibility(origin,lamp)>0.) {
      float diffuse=max(0.,dot(n,normalize(lamp-p)));
      ink+=vec3(1.,.85,.54)*cone*(.14+.64*uNight)
           *(base+.2)*(.20+diffuse)*(1.-distanceToLamp/246.);
    }
  }
  float tail=step(p.x,17.)*step(9.,abs(p.y-48.))*step(.38,base.r-base.g);
  ink+=vec3(1.,.073,.017)*tail*(uBrake*.58+uNight*.22);
  if (p.x>78. && base.g>.73) ink+=vec3(.45,.45,.35)*uNight;
  fragColor=vec4(ink,1.);
}
