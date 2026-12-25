// Image précédente déformée par warp() et assombrie, plus l'encre de ink().
// Rouge : intensité, vert : place dans la palette.
vec2 old(vec2 uv) {
  return texture(prev, upright(uv)).rg;
}

void main() {
  vec2 p = (FlutterFragCoord().xy / R * 2.0 - 1.0) * REACH;
  p.y = -p.y;
  vec2 q = warp(p);
  vec2 uv = vec2(q.x, -q.y) / REACH * 0.5 + 0.5;
  vec2 px = 0.9 / R;
  vec2 c = old(uv) * 0.6
      + 0.1 * (old(uv + vec2(px.x, 0.0))
      + old(uv - vec2(px.x, 0.0))
      + old(uv + vec2(0.0, px.y))
      + old(uv - vec2(0.0, px.y)));
  vec2 i = ink(p);
  c.x = max(c.x * FADE - 0.0014, 0.0);
  c.y = mix(c.y, i.y, clamp(i.x * 1.6, 0.0, 1.0));
  float n = min(i.x, 1.0);
  c.x = max(c.x, n * 0.85) + 0.32 * n * (1.0 - c.x) * (1.0 - c.x);
  fragColor = vec4(clamp(c, 0.0, 1.0), 0.0, 1.0);
}
