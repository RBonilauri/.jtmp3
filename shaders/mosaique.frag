#version 460 core
#include <flutter/runtime_effect.glsl>
#include "commun.glsl"

// Losanges et carrés ; palette.frag les met en miroir.
#define FADE 0.974
vec2 warp(vec2 p) {
  float r = max(abs(p.x), abs(p.y));
  p *= 0.978-0.03*K;
  p *= rot(0.018*sin(T*0.19));
  return p+0.004*sign(sin(p.yx*14.0+T*0.6))*smoothstep(0.1, 0.6, r);
}

float sq(vec2 p, float e) {
  p=abs(p);
  return abs(max(p.x, p.y)-e);
}

float lo(vec2 p, float e) {
  p=abs(p);
  return abs(p.x+p.y-e);
}

vec2 ink(vec2 p) {
  float v = 0.0, h=0.0;
  for(int i=0;i<5;i++) {
    float k = float(i);
    vec2 o=vec2(0.2+k*0.17, 0.1+0.09*sin(T*0.5+k*1.7));
    vec2 q=(p-o)*rot(T*0.2+k);
    float e = 0.04+ch[i].y*0.075, n=ch[i].y*(0.75*smoothstep(0.014, 0.002, sq(q, e))+0.10*step(max(abs(q.x), abs(q.y)), e));
    v += n;
    h += n*(0.3+k*0.08);
  }
  float w = (wave(p.x*0.5+0.15))*0.16;
  vec2 z=p*rot(-0.35);
  float t = abs(fract(z.x*5.0)-0.5)*0.1;
  float l = smoothstep(0.014, 0.002, abs(z.y-t-w*(0.4+B)))*(0.12+B*0.55)*exp(-abs(z.x)*0.7);
  v += l;
  h += l*0.08;
  float s = S*S*0.7*smoothstep(0.03, 0.005, lo(p, 0.15+(1.0-S)*0.9));
  v += s;
  h += s*0.8;
  vec2 o=vec2(0.32+mn*0.5, 0.05);
  float m = M*0.8*smoothstep(0.055, 0.03, abs(p.x-o.x)+abs(p.y-o.y));
  v += m;
  h += m*0.6;
  return vec2(v, h/(v+0.001));
}

#include "trace.glsl"
