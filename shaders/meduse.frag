#version 460 core
#include <flutter/runtime_effect.glsl>
#include "commun.glsl"

// Une cloche, ses côtes et sept filaments.
#define FADE 0.962
vec2 warp(vec2 p) {
  return vec2(p.x+0.004*sin(p.y*7.0+T*1.4), p.y+0.009+0.012*K)*(1.0-0.004*B);
}

vec2 ink(vec2 p) {
  vec2 c=vec2(0.16*sin(T*0.31), 0.26+0.07*sin(T*0.5)+0.05*K);
  p -= c;
  p *= rot(0.18*sin(T*0.4));
  float w = 0.44-0.1*K+0.04*B, hgt=0.36+0.09*K;
  vec2 q=p/vec2(w, hgt);
  float r = length(q), a=atan(q.x, q.y), up=smoothstep(-0.12, 0.02, p.y+0.03*cos(q.x*14.0));
  float rim = smoothstep(0.07, 0.0, abs(r-1.0))*up*(0.22+B*0.5);
  float ribs = up*smoothstep(1.0, 0.75, r)*(pow(abs(cos(a*5.0)), 22.0)*(0.08+0.4*band(abs(a)*0.45+0.05))+0.035);
  float v = rim+ribs, h=rim*0.08+ribs*0.35;
  for(int i=0;i<7;i++) {
    float k = float(i)-3.0, y=-p.y;
    float x = k*w*0.27+(0.03+y*0.12)*sin(y*6.0-T*2.4+k*1.3)+wave(fract(y*0.4+0.1))*0.05*y;
    float lv = M;
    for(int j=0;j<5;j++)if(j==i)lv=ch[j].y;
    float l = smoothstep(0.016, 0.002, abs(p.x-x))*step(0.0, y)*smoothstep(1.05, 0.1, y)*(0.07+0.45*(i==5?M:i==6?B:lv));
    v += l;
    h += l*(0.45+0.05*k);
  }
  float s = S*S*0.35*glow(length(p)-0.35-(1.0-S)*0.7, 30.0);
  v += s;
  h += s*0.8;
  float m = M*0.5*glow(length(p-vec2(0.0, 0.12)), 20.0);
  v += m;
  h += m*0.6;
  return vec2(v, h/(v+0.001));
}

#include "trace.glsl"
