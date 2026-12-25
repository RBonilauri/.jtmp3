#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// Recopie une image, pour savoir si le téléphone la retourne.
uniform vec2 uSize;
uniform sampler2D uImage;
out vec4 fragColor;

void main() {
  fragColor = texture(uImage, FlutterFragCoord().xy / uSize);
}
