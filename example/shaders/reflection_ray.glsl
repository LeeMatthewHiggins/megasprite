// Return the first occupied cell along a unit-length reflection direction.
// R in air holds a conservative 3D clearance built from the slice SDFs.
// Close to geometry (including new openings) step across one cell boundary.
// A monotone ray crosses at most 96 + 96 + 40 grid planes.
vec3 reflectedHit(vec3 origin, vec3 ray) {
  vec3 axis = sign(ray);
  vec3 dt = 1.0/max(abs(ray),vec3(0.000001));
  vec3 p = origin;
  for (int i=0; i<232; ++i) {
    if (min(p.x,p.y)<0.0 || max(p.x,p.y)>=96.0 || p.z<0.0 || p.z>=40.0) break;
    vec3 cell = floor(p)+0.5;
    vec3 surface = texture(uSurface,address(cell.xy,floor(cell.z))).rgb;
    if (surface.b > 0.0) return cell;
    vec3 edge = (vec3(0.5)+axis*(cell-p))*dt;
    float boundary = min(edge.x,min(edge.y,edge.z));
    float clearance = floor(surface.r*255.0+0.5);
    p += ray*max(clearance,boundary+0.0002);
  }
  return vec3(-1.0);
}

// Intersect the camera ray with the near face of the first voxel. Starting
// at its centre would snap the reflection to the pitch of the floor tiles.
vec3 contactPoint(vec2 pixel, vec3 cell, vec3 v) {
  vec2 q = vec2(pixel.x,(pixel.y+(cell.z-0.5)*uLift)/uPitch);
  vec2 xy = vec2(dot(q,uTurn),dot(q,vec2(-uTurn.y,uTurn.x)))+48.0;
  vec3 p = vec3(xy,cell.z);
  vec3 edge = (vec3(0.5)+sign(v)*(cell-p))/max(abs(v),vec3(0.000001));
  return p+v*min(edge.x,min(edge.y,edge.z));
}

// Evaluate the secondary surface once, including live shadows, the local
// light map and emission. Its own indirect reflection uses the environment.
vec3 traceLight(vec2 pixel, vec3 point, vec3 n, vec3 v, float rough,
                float metallic, vec3 sky) {
  // Spend a ray only on smooth metal. Dielectrics keep their environment
  // highlights. The mask belongs to the visible voxel, not its slice.
  // Even the sharpest supported lobe (roughness 0.14) gathers some light
  // outside the centre ray. Use the environment for that wider contribution.
  float weight = metallic*(1.0-smoothstep(0.0,0.58,rough));
  if (weight <= 0.0 || dot(n,v) <= 0.0) return sky;
  // Octahedral RG8 encodes a level tile as (128,128).
  vec3 normal = n.z > 0.9999 ? vec3(0.0,0.0,1.0) : n;
  vec3 ray = reflect(-v,normal);
  vec3 start = contactPoint(pixel,point,v)+0.001*ray;
  vec3 hit = reflectedHit(start,ray);
  if (hit.z < 0.0 || all(equal(hit,point))) return sky;
  vec2 uv = address(hit.xy,floor(hit.z));
  vec3 surface = texture(uSurface,uv).rgb;
  vec3 secondary = decodeNormal(surface.xy);
  vec3 m = materialAt(uv,hit);
  vec3 base = texture(uColour,uv).rgb;
  float ao = mix(1.0,max(0.13,surface.b*surface.b),uAO);
  vec3 env = environment(hit,reflect(ray,secondary),max(0.14,m.x));
  // The clear segment to the hit already resolves visibility. Don't multiply
  // the returned light by the receiving tile's ambient occlusion again.
  vec3 light = radianceAt(hit,uv,secondary,base,ao,m,-ray,env*ao);
  return mix(sky,light,weight);
}
