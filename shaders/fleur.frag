#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// Affiche la trace en six pétales, avec une palette qui tourne.
uniform vec2 uSize;
uniform float uTime;
uniform float uZoom;
uniform sampler2D uTrace;
out vec4 fragColor;

const float REACH = 1.6;
const float WEDGE = 0.5235987756;

void main() {
  vec2 p = (FlutterFragCoord().xy * 2.0 - uSize) / min(uSize.x, uSize.y) * uZoom;
  float a = atan(p.y, p.x) + uTime * 0.09;
  float r = length(p);
  a = abs(mod(a, 2.0 * WEDGE) - WEDGE);
  p = vec2(cos(a), sin(a)) * r;
  vec2 c = texture(uTrace, p / REACH * 0.5 + 0.5).rg;
  float v = c.x;
  vec3 hue = 0.5 + 0.5 * cos(6.2832 * (fract(c.y + v * 0.7 + uTime * 0.045) + vec3(0.0, 0.33, 0.67)));
  vec3 o = hue * smoothstep(0.0, 0.22, v) * (0.45 + v * 0.95);
  o = mix(vec3(dot(o, vec3(0.3, 0.5, 0.2))), o, 0.88) + vec3(pow(v, 7.0) * 0.45);
  fragColor = vec4(min(o, vec3(1.0)), 1.0);
}
