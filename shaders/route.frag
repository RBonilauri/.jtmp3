#version 460 core
#include <flutter/runtime_effect.glsl>
#include "commun.glsl"

// Soleil, montagnes et route, sans image précédente.
void main() {
  vec2 p=(FlutterFragCoord().xy*2.0-R)/min(R.x, R.y);
  p.y=-p.y;
  float hz = -0.12;
  vec3 c=mix(vec3(0.16, 0.03, 0.24), vec3(0.02, 0.015, 0.09), clamp((p.y-hz)*0.9, 0.0, 1.0));
  vec2 g=p*14.0;
  c += vec3(0.8, 0.85, 1.0)*step(0.972, hash2(floor(g)))*smoothstep(0.13, 0.0, length(fract(g)-0.5))*(0.35+H*0.8)*step(0.25, p.y);
  vec2 s=p-vec2(0.0, 0.34);
  float r = 0.43+0.035*K+0.02*B, d=length(s);
  float cut = step(0.0, s.y)+step(0.28+0.35*clamp(-s.y/r, 0.0, 1.0), fract(s.y*15.0-T*0.25));
  vec3 sun=mix(vec3(1.0, 0.16, 0.5), vec3(1.0, 0.82, 0.3), clamp(s.y/r*0.5+0.55, 0.0, 1.0));
  c=mix(c, sun, smoothstep(0.008, -0.004, d-r)*min(cut, 1.0));
  c += sun*0.32*exp(-max(d-r, 0.0)*6.0)*(0.6+K*0.6);
  float x = abs(p.x), b=band(clamp(x*0.62+0.03, 0.0, 1.0)), j=noise(vec2(x*9.0, 1.0))*0.11, m=hz+smoothstep(0.12, 0.55, x)*(0.05+j+b*0.42);
  if(p.y<m&&p.y>=hz) {
    float e = (m-p.y);
    c=mix(vec3(0.05, 0.01, 0.12), vec3(0.25, 0.04, 0.33), clamp(e*3.0, 0.0, 1.0));
    float gx = abs(fract(p.x*11.0+p.y*3.0)-0.5), gy=abs(fract(p.y*13.0)-0.5);
    c += vec3(0.75, 0.15, 0.9)*(smoothstep(0.06, 0.0, gx)+smoothstep(0.07, 0.0, gy))*0.22;
  }
  c += vec3(0.35, 0.9, 1.0)*smoothstep(0.013, 0.0, abs(p.y-m))*step(0.13, x);
  if(p.y<hz) {
    float z = 0.32/(hz-p.y+0.012), w=p.x*z;
    c=vec3(0.035, 0.01, 0.09)+vec3(0.35, 0.04, 0.3)*exp(-(hz-p.y)*5.0);
    float lx = smoothstep(0.5-0.035*z*0.6-0.02, 0.5, abs(fract(w*1.6)-0.5)), lz=smoothstep(0.5-0.03*z-0.03, 0.5, abs(fract(z*1.7+drive*2.2)-0.5));
    c += mix(vec3(1.0, 0.15, 0.75), vec3(0.2, 0.85, 1.0), clamp(abs(w)*0.25, 0.0, 1.0))*max(lx, lz)*(0.35+B*0.55+K*0.35)*smoothstep(9.0, 1.5, z);
    c += vec3(1.0, 0.35, 0.5)*0.25*exp(-abs(p.x)*5.0)*exp(-(hz-p.y)*2.5);
  }
  fragColor=vec4(c, 1.0);
}
