#version 460 core
#include <flutter/runtime_effect.glsl>
#include "commun.glsl"

// Un pavage dont chaque morceau suit une note.
#define FADE 0.9
vec2 warp(vec2 p) {
  return p;
}

vec2 ink(vec2 p) {
  p *= rot(sin(T*0.07)*0.4);
  p *= 1.0-0.06*K;
  vec2 g=p*2.7, b=floor(g), f=fract(g), id=vec2(0.0), mr=vec2(0.0);
  float md = 9.0;
  for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++) {
    vec2 o=vec2(float(i), float(j)), c=b+o;
    vec2 r=o+0.5+0.36*sin(T*0.35+6.28*vec2(hash2(c), hash2(c+7.0)))-f;
    float d = dot(r, r);
    if(d<md) {
      md=d;
      mr=r;
      id=c;
    }
  }
  float ed = 9.0;
  for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++) {
    vec2 o=vec2(float(i), float(j)), c=b+o;
    vec2 r=o+0.5+0.36*sin(T*0.35+6.28*vec2(hash2(c), hash2(c+7.0)))-f;
    vec2 q=r-mr;
    if(dot(q, q)>0.001)ed=min(ed, dot(0.5*(mr+r), normalize(q)));
  }
  float k = hash2(id+3.0), lv=band(k*0.85+0.04);
  float w = floor(k*5.0);
  for(int i=0;i<5;i++)if(abs(float(i)-w)<0.5)lv=max(lv*0.8, ch[i].y);
  lv=0.13+0.75*lv*lv+0.25*K*step(0.8, k)+0.5*M*step(0.9, hash2(id+9.0));
  float shade = 0.75+0.35*noise(p*7.0+id)+0.25*exp(-md*3.0);
  float v = lv*shade*smoothstep(0.035, 0.075, ed)*0.42;
  return vec2(v, k*0.85+0.05*mr.x);
}

#include "trace.glsl"
