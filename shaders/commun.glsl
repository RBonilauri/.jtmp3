// Ce que joue la musique, partagé par tous les visualizers.
precision highp float;

uniform vec2 R;       // taille
uniform float T;      // temps, en secondes
uniform float K;      // grosse caisse : 1 au coup, puis baisse
uniform float S;      // caisse claire
uniform float H;      // cymbales
uniform float B;      // basse
uniform float M;      // mélodie
uniform float mn;     // hauteur de la mélodie
uniform float nk;     // numéro du dernier coup de chaque sorte
uniform float ns;
uniform float nh;
uniform float drive;  // avance, plus vite sur les coups
uniform float flip;   // 1 si le téléphone retourne les images
uniform vec3 ch[5];   // accords : hauteur, force, place
uniform sampler2D prev;
uniform sampler2D sound;  // en haut la forme du son, en bas les fréquences

out vec4 fragColor;

const float PI = 3.14159265;
const float REACH = 1.6;

vec2 upright(vec2 uv) {
  return vec2(uv.x, mix(uv.y, 1.0 - uv.y, flip));
}

float hash2(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
    mix(hash2(i + vec2(0.0, 1.0)), hash2(i + 1.0), f.x),
    f.y);
}

mat2 rot(float a) {
  float c = cos(a);
  float s = sin(a);
  return mat2(c, -s, s, c);
}

float wave(float x) {
  return texture(sound, upright(vec2(clamp(x, 0.02, 0.98), 0.25))).r * 2.0 - 1.0;
}

float band(float x) {
  return texture(sound, upright(vec2(clamp(x, 0.02, 0.98), 0.75))).r;
}

// Forme du son enroulée en cercle, sans cassure.
float loopWave(float a) {
  float x = a / PI * 0.5 + 0.5;
  return mix(wave(x * 0.5), wave(1.0 - x * 0.5), x) * sin(x * PI) * 1.4
      + wave(0.5 + 0.45 * cos(a)) * 0.3;
}

float glow(float d, float w) {
  return exp(-abs(d) * w);
}
