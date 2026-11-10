// The shutter: up to eight drawings of one frame, each across part of the
// time its shutter is open, averaged by the time each stands for. Motion
// blur on the GPU: the drawings never leave it, and one read-back follows.
// The colours are premultiplied, as the engine keeps them, so a weighted
// mean of them is the right mean of a see-through edge too.
#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
// The weights of drawings 0-3 and 4-7, summing to 1 (0 for a slot unused).
uniform vec4 uW0;
uniform vec4 uW1;

uniform sampler2D uS0;
uniform sampler2D uS1;
uniform sampler2D uS2;
uniform sampler2D uS3;
uniform sampler2D uS4;
uniform sampler2D uS5;
uniform sampler2D uS6;
uniform sampler2D uS7;

out vec4 fragColor;

void main() {
  // The centre of this pixel: every drawing is the frame's own size, so
  // each lookup lands on one pixel exactly.
  vec2 uv = FlutterFragCoord().xy / uSize;
  vec4 c = texture(uS0, uv) * uW0.x;
  c += texture(uS1, uv) * uW0.y;
  c += texture(uS2, uv) * uW0.z;
  c += texture(uS3, uv) * uW0.w;
  c += texture(uS4, uv) * uW1.x;
  c += texture(uS5, uv) * uW1.y;
  c += texture(uS6, uv) * uW1.z;
  c += texture(uS7, uv) * uW1.w;
  fragColor = c;
}
