#version 460 core
#include <flutter/runtime_effect.glsl>
#include "commun.glsl"

// Trois rideaux tirés vers le haut.
#define FADE 0.982
vec2 warp(vec2 p) {
  float n = noise(vec2(p.x*2.4+T*0.13, p.y*0.6-T*0.1))-0.5;
  return vec2(p.x+n*0.012, (p.y+0.98)*(0.982-0.006*K)-0.98);
}

vec2 ink(vec2 p) {
  float v = 0.0, h=0.0;
  for(int i=0;i<3;i++) {
    float k = float(i), lv=i==0?B:i==1?max(ch[0].y, ch[1].y):M;
    float y = -0.62+k*0.2+0.13*sin(p.x*(1.6+k*0.7)+T*(0.25+k*0.09)+k*2.0)+0.05*wave(p.x*0.5+0.5)*lv;
    float ray = 0.35+0.65*noise(vec2(p.x*(16.0+k*7.0)+T*0.5, k*9.0));
    float d = p.y-y;
    float l = (smoothstep(-0.012, 0.0, d)*exp(-max(d, 0.0)*15.0))*(0.16+lv*0.85)*ray;
    v += l;
    h += l*(0.12+k*0.2);
  }
  vec2 g=p*20.0;
  float s = H*0.5*step(0.97, hash2(floor(g)+nh))*smoothstep(0.13, 0.0, length(fract(g)-0.5))*step(-0.1, p.y);
  v += s;
  h += s*0.7;
  return vec2(v, h/(v+0.001));
}

#include "trace.glsl"
