#version 460 core
#include <flutter/runtime_effect.glsl>
#include "commun.glsl"

// Une gerbe par coup, placée au hasard du numéro du coup.
#define FADE 0.978
vec2 warp(vec2 p) {
  return vec2(p.x*0.998, p.y+0.0045);
}

float burst(vec2 p, float t, float id, float n) {
  float a = atan(p.y, p.x)+id*2.4, r=length(p), c=6.2832/n, i=floor(a/c), f=(fract(a/c)-0.5)*c;
  float far = (1.0-t*t)*(0.5+0.3*hash2(vec2(i, id)))+0.02;
  return smoothstep(0.03, 0.008, length(vec2((r-far)*0.6, f*r)))*(0.35+0.65*t);
}

vec2 ink(vec2 p) {
  float v = 0.0, h=0.0;
  vec2 a=vec2((hash2(vec2(nk, 1.7))-0.5)*1.3, 0.05+0.5*hash2(vec2(nk, 4.1)));
  float k = burst(p-a, K, nk, 26.0)*1.3*step(0.07, K);
  v += k;
  h += k*hash2(vec2(nk, 8.0));
  vec2 b=vec2((hash2(vec2(ns, 2.3))-0.5)*1.4, -0.05+mn*0.7);
  float s = burst(p-b, S, ns+50.0, 18.0)*1.3*step(0.07, S);
  v += s;
  h += s*hash2(vec2(ns, 5.0));
  float fl = K*K*K*0.3*glow(length(p-a), 20.0)+S*S*S*0.25*glow(length(p-b), 20.0);
  v += fl;
  h += fl*0.15;
  vec2 g=p*18.0;
  float c = H*0.8*step(0.965, hash2(floor(g)+nh))*smoothstep(0.18, 0.0, length(fract(g)-0.5))*step(-0.2, p.y);
  v += c;
  h += c*0.6;
  return vec2(v, h/(v+0.001));
}

#include "trace.glsl"
