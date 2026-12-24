#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// Image précédente déformée et assombrie. Rouge : intensité, vert : teinte.
// Le dessin est symétrique de haut en bas : certains téléphones retournent
// les images intermédiaires, cela ne se voit donc pas.
uniform vec2 uSize;
uniform float uTime;
uniform float uKick;
uniform sampler2D uTrace;
out vec4 fragColor;

const float REACH = 1.6;

void main() {
  vec2 p = (FlutterFragCoord().xy / uSize * 2.0 - 1.0) * REACH;
  float side = p.y < 0.0 ? -1.0 : 1.0;
  p.y = abs(p.y);
  float r = length(p);
  p *= 0.982 - 0.03 * uKick;
  float a = 0.02 * sin(uTime * 0.17 + r * 3.0);
  p = vec2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y);
  p += 0.006 * vec2(sin(p.y * 7.0 - uTime), sin(p.x * 5.0 + uTime * 0.7));
  p.y *= side;
  vec2 uv = p / REACH * 0.5 + 0.5;
  vec2 px = 0.9 / uSize;
  vec2 c = texture(uTrace, uv).rg * 0.6
      + 0.1 * (texture(uTrace, uv + vec2(px.x, 0.0)).rg
      + texture(uTrace, uv - vec2(px.x, 0.0)).rg
      + texture(uTrace, uv + vec2(0.0, px.y)).rg
      + texture(uTrace, uv - vec2(0.0, px.y)).rg);
  fragColor = vec4(max(c.x * 0.972 - 0.0014, 0.0), c.y, 0.0, 1.0);
}
