// Silk: slow domain-warped noise (f(p + fbm(p + fbm(p)))) folding
// the palette's colours over a gradient. A pure function of uTime and uSeed,
// so every frame of a render is the same each time. Colours arrive in OKLab
// and are mixed there. No derivatives: flutter_tester's SkSL rejects them.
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

float fbm(vec2 p) {
  float v = 0.0, a = 0.5;
  for (int i = 0; i < 4; i++) {
    v += a * noise(p);
    p = mat2(1.6, 1.2, -1.2, 1.6) * p;
    a *= 0.5;
  }
  return v;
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

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float aspect = uSize.y / uSize.x;
  vec2 o = vec2(fract(uSeed * 0.1173) * 40.0, fract(uSeed * 0.2919) * 40.0);
  vec2 p = vec2(uv.x, uv.y * aspect) * 0.85 + o;
  float t = uTime;
  vec2 q = vec2(fbm(p + vec2(0.0, t * 0.035)),
                fbm(p + vec2(5.2, 1.3) - vec2(t * 0.03, 0.0)));
  vec2 r = vec2(fbm(p + 2.0 * q + vec2(1.7, 9.2) + t * 0.02),
                fbm(p + 2.0 * q + vec2(8.3, 2.8) - t * 0.025));
  float f = fbm(p + 1.8 * r);
  vec3 col = mix(uTop, uBottom, uv.y);
  col = mix(col, uB, smoothstep(0.35, 0.8, q.x) * 0.55);
  col = mix(col, uA, smoothstep(0.35, 0.85, f) * (uLight > 0.5 ? 0.85 : 0.75));
  col = mix(col, uC, smoothstep(0.4, 0.9, r.y) * 0.4);
  // Light catching the folds: a soft bright band along each crest of the
  // field, as silk shows its sheen, stronger on a dark ground.
  float crest = smoothstep(0.42, 0.5, f) * (1.0 - smoothstep(0.5, 0.62, f));
  col.x += crest * (uLight > 0.5 ? 0.035 : 0.06);
  vec3 rgb = rgbOf(col);
  // Half a level of dither, from the pixel's place and the seed (the same
  // every render), so a slow gradient has no bands at eight bits.
  rgb += (hash(FlutterFragCoord().xy + uSeed) - 0.5) / 255.0;
  fragColor = vec4(rgb, 1.0);
}
