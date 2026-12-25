#version 460 core
#include <flutter/runtime_effect.glsl>
#include "commun.glsl"

// Des hexagones partent du fond et foncent vers les bords.
#define FADE 0.991
float hex(vec2 p) {
  p=abs(p);
  return max(p.x*0.866+p.y*0.5, p.y);
}

vec2 warp(vec2 p) {
  vec2 c=vec2(sin(T*0.37), cos(T*0.29))*0.16;
  p -= c;
  p *= 0.952-0.035*K;
  p *= rot(0.012*sin(T*0.23));
  return p+c;
}

vec2 ink(vec2 p) {
  vec2 c=vec2(sin(T*0.37), cos(T*0.29))*0.16;
  p=(p-c)*rot(T*0.22);
  float a = atan(p.y, p.x), d=hex(p), e=0.075+0.05*B+loopWave(a)*0.03;
  float u = fract(T*2.2), l=smoothstep(0.012, 0.003, abs(d-e))*(K*K*1.2+smoothstep(0.16, 0.0, u)*(0.25+B*0.6));
  float v = l, h=l*(0.05+fract(T*0.13));
  for(int i=0;i<6;i++) {
    float t = float(i)*1.0472+0.5236;
    vec2 o=vec2(cos(t), sin(t))*e*1.1547;
    float n = 0.35*(0.3+B)*smoothstep(0.012, 0.003, length(p-o));
    v += n;
    h += n*0.3;
  }
  for(int i=0;i<5;i++) {
    float k = float(i), t=k*1.2566+T*0.3;
    vec2 o=vec2(cos(t), sin(t))*0.11;
    float n = ch[i].y*ch[i].y*0.55*smoothstep(0.016, 0.004, length(p-o));
    v += n;
    h += n*(0.35+k*0.09);
  }
  float s = S*S*0.9*smoothstep(0.02, 0.004, abs(d-0.13))*step(0.4, fract(a*0.955+0.2));
  v += s;
  h += s*0.8;
  return vec2(v, h/(v+0.001));
}

#include "trace.glsl"
