// Mesh: four colours, each pinned to a point that wanders on its own slow
// clock (cycles of 15 to 26 seconds), blended by inverse distance in OKLab
// with a little noise in the coordinates so the seams never sit straight.
// A pure function of uTime and uSeed. No derivatives (see silk.frag).
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uSeed;
uniform float uLight;
uniform vec3 uTop;
uniform vec3 uBottom;
uniform vec3 uA;
uniform vec3 uB;
uniform vec3 uC;

out vec4 fragColor;

float hash(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float toSrgb(float c) {
  c = clamp(c, 0.0, 1.0);
  return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1.0 / 2.4) - 0.055;
}

vec3 rgbOf(vec3 lab) {
  float l_ = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z;
  float m_ = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z;
  float s_ = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z;
  float l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_;
  return vec3(
    toSrgb(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    toSrgb(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    toSrgb(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s));
}

vec2 at(vec2 home, float i, float t) {
  float ph = uSeed * 0.37 + i * 1.9;
  return home + vec2(0.18 * sin(t * 0.4 + ph), 0.14 * cos(t * 0.33 + i * 1.3 + uSeed * 0.21));
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float t = uTime;
  vec2 w = uv + 0.07 * (vec2(noise(uv * 2.2 + vec2(t * 0.04, 3.1)),
                             noise(uv * 2.2 + vec2(7.7, t * 0.035))) - 0.5);
  vec3 c4 = uLight > 0.5 ? uTop : uBottom;
  vec2 p0 = at(vec2(0.2, 0.2), 0.0, t), p1 = at(vec2(0.85, 0.3), 1.0, t);
  vec2 p2 = at(vec2(0.3, 0.85), 2.0, t), p3 = at(vec2(0.8, 0.85), 3.0, t);
  vec2 s = vec2(1.0, 1.6);
  float d0 = length((w - p0) * s) + 0.02, d1 = length((w - p1) * s) + 0.02;
  float d2 = length((w - p2) * s) + 0.02, d3 = length((w - p3) * s) + 0.02;
  float k0 = 1.0 / (d0 * d0 * d0), k1 = 1.0 / (d1 * d1 * d1);
  float k2 = 1.0 / (d2 * d2 * d2), k3 = 1.0 / (d3 * d3 * d3);
  vec3 col = (uA * k0 + uB * k1 + uC * k2 + c4 * k3) / (k0 + k1 + k2 + k3);
  vec3 rgb = rgbOf(col);
  // Half a level of dither (the same every render) against banding.
  rgb += (hash(FlutterFragCoord().xy + uSeed) - 0.5) / 255.0;
  fragColor = vec4(rgb, 1.0);
}
