#version 460 core
#include <flutter/runtime_effect.glsl>
#include "commun.glsl"

// Deux bras en spirale autour d'un cœur qui bat avec la basse.
#define FADE 0.968
vec2 warp(vec2 p) {
  float r = length(p);
  p *= 0.99-0.022*K*exp(-r*1.5);
  return p*rot(0.016/(r+0.35)+0.006*K);
}

vec2 ink(vec2 p) {
  float r = length(p), a=atan(p.y, p.x), s=a+log(r+0.06)*2.6+T*0.55, b=band(0.06+r*0.62);
  float w = wave(fract(r*0.7))*0.35, arm=pow(0.5+0.5*cos(s*2.0+w), 9.0)*smoothstep(1.35, 0.15, r)*(0.07+b*0.75);
  float n = noise(p*9.0+T*0.2);
  arm *= 0.45+n*0.9;
  float c = exp(-r*r*(38.0-B*20.0))*(0.16+B*0.5+K*0.35);
  vec2 g=p*17.0;
  float st = (H*0.9+0.05)*step(0.94, hash2(floor(g)+nh))*smoothstep(0.16, 0.0, length(fract(g)-0.5))*smoothstep(1.4, 0.3, r);
  float A = T*0.8;
  vec2 o=vec2(cos(A), sin(A))*(0.3+mn*0.45);
  float m = M*0.8*glow(length(p-o), 30.0);
  float q = S*S*0.45*glow(r-0.15-(1.0-S)*0.9, 26.0);
  float v = arm+c+st+m+q;
  return vec2(v, (arm*(0.15+r*0.35)+c*0.02+st*0.75+m*0.55+q*0.4)/(v+0.001));
}

#include "trace.glsl"
