#include "light_common.glsl"

// One triplet per authored material ID: roughness, metallic, emission.
// Palette changes never affect cell occupancy or the local shadow cache.
uniform float uMaterialView;
uniform vec3 uSandstone;
uniform vec3 uGold;
uniform vec3 uJade;
uniform vec3 uFoliage;
uniform vec3 uCrystal;
uniform vec3 uBand; // inclusive first slice, last slice and replacement ID
uniform sampler2D uMaterials;

float authoredId(vec2 uv, float x) {
  // The ID sheet is a third as wide. Centre the nearest lookup explicitly
  // so all three voxels in each RGB group address exactly the same texel.
  vec2 packedUV = (floor(uv * vec2(256.0,480.0)) + 0.5) / vec2(256.0,480.0);
  vec3 ids = texture(uMaterials,packedUV).rgb;
  float lane = mod(floor(x),3.0);
  return floor((lane < 1.0 ? ids.r : lane < 2.0 ? ids.g : ids.b)*255.0 + 0.5);
}

vec3 materialAt(vec2 uv, vec3 point) {
  float z = floor(point.z);
  float id = z >= uBand.x && z <= uBand.y ? uBand.z : authoredId(uv,point.x);
  return id == 2.0 ? uGold : id == 3.0 ? uJade : id == 4.0 ? uFoliage :
         id == 5.0 ? uCrystal : uSandstone;
}

vec3 linearRGB(vec3 c) {
  return mix(c/12.92, pow((c+0.055)/1.055,vec3(2.4)), step(vec3(0.04045),c));
}

vec3 displayRGB(vec3 light) {
  // Compress the linear HDR result once before sRGB encoding.
  vec3 c = max(light,vec3(0.0));
  c = clamp((c*(2.51*c+0.03))/(c*(2.43*c+0.59)+0.14),0.0,1.0);
  return mix(12.92*c, 1.055*pow(c,vec3(1.0/2.4))-0.055, step(vec3(0.0031308),c));
}

vec3 fresnel(vec3 f0, float cosine) {
  float x = 1.0-clamp(cosine,0.0,1.0);
  return f0 + (1.0-f0)*x*x*x*x*x;
}

// Cook-Torrance with GGX distribution, height-correlated Smith visibility
// (including the 1 / (4 NoV NoL) term), and Schlick Fresnel.
vec3 brdf(vec3 n, vec3 v, vec3 l, float nv, float nl,
          vec3 diffuse, vec3 f0, float alpha2) {
  vec3 sum = v+l;
  vec3 h = sum*inversesqrt(max(dot(sum,sum),0.00001));
  float nh = clamp(dot(n,h),0.0,1.0);
  float d = (1.0-nh*nh) + nh*nh*alpha2;
  float distribution = alpha2 / (3.14159265*d*d);
  float gv = nl*sqrt(nv*nv*(1.0-alpha2)+alpha2);
  float gl = nv*sqrt(nl*nl*(1.0-alpha2)+alpha2);
  float visibilityTerm = 0.5/max(gv+gl,0.0001);
  vec3 f = fresnel(f0,dot(v,h));
  return (1.0-f)*diffuse/3.14159265 + f*(distribution*visibilityTerm);
}

// A vertical face seen from above reflects down into the courtyard. Project
// the reflection onto the paving at z=3. Scale both the hit and the bounds
// by the downward cosine to avoid dividing by zero at the horizon.
vec3 environment(vec3 point, vec3 r, float rough) {
  float blur = rough*rough;
  float down = max(-r.z,0.0);
  float height = max(point.z-3.0,0.0);
  vec2 hit = (point.xy-48.5)*down + height*r.xy;
  vec2 edge = abs(hit)-vec2(41.5,38.5)*down;
  float spread = 0.5+blur*(height+10.0);
  float floorLight = 1.0-smoothstep(-spread,spread,max(edge.x,edge.y));
  floorLight *= smoothstep(0.0,0.12,down)*min(height,1.0);
  vec3 water = vec3(0.034,0.085,0.15) + vec3(0.25,0.17,0.08)*floorLight;

  // A shaft of cool light breaks up the reflection around the fluted columns.
  // Rough surfaces collect a wider range of directions with a softer peak.
  float shaft = dot(r,normalize(vec3(-0.72,0.60,-0.35)));
  float width = 0.04+0.29*blur;
  float d = width + 1.0-shaft;
  water += vec3(0.085,0.15,0.24)*width/(d*d);

  float band = 0.06+blur*0.74;
  float rim = 1.0-smoothstep(0.0,band,abs(r.z-0.16));
  vec3 sky = mix(water,vec3(0.68,0.79,1.05),smoothstep(-band,0.55+band,r.z));
  vec3 light = sky + vec3(1.7,1.55,1.3)*rim*(0.06/band);
  // Blur towards the mean radiance instead of fading reflections to black.
  return mix(light,vec3(0.32,0.40,0.50),blur*0.55);
}

// Sum in linear light so a reflected surface is tone mapped only once.
vec3 radianceAt(vec3 point, vec2 uv, vec3 n, vec3 base, float ao, vec3 m,
                vec3 v, vec3 incoming) {
  float nv = clamp(dot(n,v),0.001,1.0);
  // A narrow lobe can fall entirely between adjacent voxel centres.
  float rough = max(0.14,m.x);
  float alpha2 = rough*rough*rough*rough;
  vec3 albedo = linearRGB(base);
  vec3 f0 = mix(vec3(0.04),albedo,m.y);
  vec3 diffuse = albedo*(1.0-m.y);
  vec3 direct = vec3(0.0);
  for (int i=0; i<4; ++i) {
    if (float(i) >= uLampCount) break;
    vec3 lamp = i==0 ? uLamp0 : i==1 ? uLamp1 : i==2 ? uLamp2 : uLamp3;
    vec3 tint = i==0 ? uColour0 : i==1 ? uColour1 : i==2 ? uColour2 : uColour3;
    vec3 ray = lamp-point;
    float dist2 = max(dot(ray,ray),0.01);
    vec3 l = ray*inversesqrt(dist2);
    float nl = dot(n,l);
    if (nl <= 0.0) continue;
    if (uShadows > 0.5 && visibility(point+n*0.57,lamp) < 0.5) continue;
    vec3 radiance = linearRGB(tint)*(6.0/(1.0+dist2*0.00065));
    direct += brdf(n,v,l,nv,nl,diffuse,f0,alpha2)*radiance*nl;
  }

  // Local light maps retain no incoming directions. Their linear multipliers
  // already include the surface cosine and shadows, so apply only diffuse.
  vec3 f = fresnel(f0,nv);
  vec3 indirect = (1.0-f)*diffuse;
  vec3 sky = vec3(0.16,0.24,0.42)*(0.68+0.32*n.z);
  // Approximate microsurface masking separately from the directional blur.
  vec3 reflection = incoming*f/(1.0+rough*rough);
  // Incoming radiance already includes visibility along the specular ray.
  vec3 ambient = indirect*sky*ao + reflection;
  return direct + indirect*localIrradiance(uv) + ambient + albedo*m.z*4.0;
}

#ifdef TRACE_REFLECTIONS
#include "reflection_ray.glsl"
#endif

void main() {
  vec3 point = firstSurface(FlutterFragCoord().xy);
  if (point.z < 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  vec2 uv = address(point.xy,floor(point.z));
  vec3 surface = texture(uSurface,uv).rgb;
  vec3 n = decodeNormal(surface.xy);
  vec3 base = texture(uColour,uv).rgb;
  float ao = mix(1.0,max(0.13,surface.b*surface.b),uAO);
  if (uMaterialView < 0.0) {
    fragColor = classic(point,uv,n,base,ao);
    return;
  }
  vec3 m = materialAt(uv,point);
  vec3 rgb;
  if (uMaterialView < 0.5) {
    vec3 v = normalize(vec3(uTurn.yx*uLift,uPitch));
    float rough = max(0.14,m.x);
    vec3 incoming = environment(point,reflect(-v,n),rough)*ao;
#ifdef TRACE_REFLECTIONS
    incoming = traceLight(FlutterFragCoord().xy,point,n,v,rough,m.y,incoming);
#endif
    rgb = displayRGB(radianceAt(point,uv,n,base,ao,m,v,incoming));
  } else if (uMaterialView < 1.5) {
    rgb = base;
  } else if (uMaterialView < 2.5) {
    rgb = n*0.5+0.5;
  } else {
    rgb = vec3(uMaterialView < 3.5 ? m.x : uMaterialView < 4.5 ? m.y : m.z);
  }
  fragColor = vec4(rgb,1.0);
}
