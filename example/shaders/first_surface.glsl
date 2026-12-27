// Walk the grid at cell boundaries. Testing only the centre of each slice
// misses vertical faces at shallow viewing angles. The same walk is used
// by the temple picker. Supply layerCount and occupied() before including
// this file. A ray can cross at most 96 + 96 + layerCount cells.
vec3 stackSurface(vec2 pixel, float side) {
  float top = float(layerCount) - 0.001;
  vec2 p = vec2(pixel.x, (pixel.y+(top-0.5)*uLift)/uPitch);
  vec3 start = vec3(vec2(dot(p,uTurn),dot(p,vec2(-uTurn.y,uTurn.x)))+0.5*side,top);
  vec3 dir = vec3(-uTurn.yx*uLift/uPitch, -1.0);
  vec3 axis = sign(dir);
  vec3 dt = 1.0 / max(abs(dir),vec3(0.00001));
  // Enter at the near XY boundary if the top sample lies outside.
  vec2 entry = (0.5*side*(axis.xy - 1.0) - start.xy*axis.xy)*dt.xy;
  float t = max(0.0,max(entry.x,entry.y));
  start += dir*(t+0.0001);
  vec3 cell = floor(start);
  vec3 edge = (vec3(0.5)+axis*(cell+0.5-start))*dt;
  for (int i=0; i<192+layerCount; ++i) {
    if (cell.z<0.0 || min(cell.x,cell.y)<0.0 || max(cell.x,cell.y)>=side) break;
    if (occupied(cell.xy+0.5,cell.z)) return cell+0.5;
    vec3 nextAxis = step(edge, min(edge.yzx,edge.zxy));
    cell += axis*nextAxis;
    edge += dt*nextAxis;
  }
  return vec3(-1.0);
}

vec3 firstSurface(vec2 pixel) {
  return stackSurface(pixel,96.0);
}
