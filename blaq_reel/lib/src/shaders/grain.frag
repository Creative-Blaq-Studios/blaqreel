// Grain: a little noise from a hash of the pixel and the moment, drawn in
// the frame so a still has the same grain as its frame in the video. Two
// hashes make a triangular spread in -1..1; light grain where it is above 0,
// dark where below, as premultiplied colour over the ground.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uAmount;

out vec4 fragColor;

float hash(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

void main() {
  vec2 p = floor(FlutterFragCoord().xy);
  vec2 o = vec2(fract(uTime * 0.61803) * 911.0, fract(uTime * 0.41421) * 577.0);
  float n = hash(p + o) + hash(p.yx + o.yx + 17.0) - 1.0;
  float a = abs(n) * uAmount;
  fragColor = n > 0.0 ? vec4(a, a, a, a) : vec4(0.0, 0.0, 0.0, a);
}
