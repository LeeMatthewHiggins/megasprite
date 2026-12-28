// Shared by Shadow play, Ring Miner and Signal Isle. The surface bake encodes a unit
// normal in two bytes by folding the lower half of the octahedron.
vec3 decodeNormal(vec2 rg) {
  vec2 f = 2.0*rg - 1.0;
  vec3 n = vec3(f,1.0-abs(f.x)-abs(f.y));
  float t = max(-n.z,0.0);
  n.xy -= sign(f)*t;
  return normalize(n);
}

// March one cell at a time along the dominant axis. Each scene supplies
// its occupancy query and an exit test for the region containing casters.
float visibility(vec3 start, vec3 lamp) {
  vec3 delta = lamp-start;
  float steps = max(max(abs(delta.x),abs(delta.y)),abs(delta.z));
  vec3 step3 = delta/max(steps,1.0);
  for (int i=1; i<=96; ++i) {
    if (float(i) >= steps) break;
    vec3 p = start + step3*float(i);
    if (outsideShadowVolume(p)) break;
    if (blocksLight(p)) return 0.0;
  }
  return 1.0;
}
