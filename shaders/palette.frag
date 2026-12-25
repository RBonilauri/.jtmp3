#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// Affiche une trace avec une palette qui tourne, en miroir si fold > 0.
uniform vec2 uSize;
uniform float uTime;
uniform float uZoom;
uniform float uFold;
uniform float uPalette;
uniform float uChroma;
uniform float uFlip;
uniform sampler2D uTrace;
out vec4 fragColor;

const float REACH = 1.6;
const float PI = 3.14159265;

vec3 hue(float t) {
  t = fract(t);
  if (uPalette < 0.5) return 0.5 + 0.5 * cos(2.0 * PI * (t + vec3(0.0, 0.33, 0.67)));
  if (uPalette < 1.5) return 0.5 + 0.5 * cos(2.0 * PI * (t * vec3(1.0, 0.8, 0.6) + vec3(0.55, 0.35, 0.1)));
  if (uPalette < 2.5) return vec3(0.55, 0.35, 0.2) + vec3(0.45, 0.4, 0.5) * cos(2.0 * PI * (t + vec3(0.0, 0.12, 0.45)));
  return vec3(0.35, 0.55, 0.65) + vec3(0.35, 0.45, 0.35) * cos(2.0 * PI * (t + vec3(0.6, 0.3, 0.0)));
}

void main() {
  vec2 p = (FlutterFragCoord().xy * 2.0 - uSize) / min(uSize.x, uSize.y) * uZoom;
  if (uFold > 0.5) {
    float a = atan(p.y, p.x) + uTime * 0.09;
    float w = PI / uFold;
    a = abs(mod(a, 2.0 * w) - w);
    p = vec2(cos(a), -sin(a)) * length(p);
  }
  vec2 uv = p / REACH * 0.5 + 0.5;
  uv.y = mix(uv.y, 1.0 - uv.y, uFlip);
  vec2 c = texture(uTrace, uv).rg;
  float v = c.x;
  vec3 o = hue(c.y + v * uChroma + uTime * 0.045) * smoothstep(0.0, 0.22, v) * (0.45 + v * 0.95);
  o = mix(vec3(dot(o, vec3(0.3, 0.5, 0.2))), o, 0.88) + vec3(pow(v, 7.0) * 0.45);
  fragColor = vec4(clamp(o, 0.0, 1.0), 1.0);
}
