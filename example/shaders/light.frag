#include "light_common.glsl"

void main() {
  vec3 point = firstSurface(FlutterFragCoord().xy);
  if (point.z < 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  vec2 uv = address(point.xy, floor(point.z));
  vec3 surface = texture(uSurface,uv).rgb;
  vec3 normal = decodeNormal(surface.xy);
  vec3 base = texture(uColour,uv).rgb;
  float ao = mix(1.0, max(0.13,surface.b*surface.b),uAO);
  fragColor = classic(point, uv, normal, base, ao);
}
