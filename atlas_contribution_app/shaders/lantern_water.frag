#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 uSize;
uniform float uTime;
uniform float uMotion;
uniform vec4 uSource;
uniform sampler2D uLake;
out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float phase = uTime * 0.2617993878;
  // The shore and the frame stay still. Movement increases toward the viewer.
  float shore = clamp((0.735 - uSource.y) / uSource.w, 0.0, 0.7);
  float water = smoothstep(max(0.12, shore + 0.04), max(0.30, shore + 0.16), uv.y);
  float edge = smoothstep(0.0, 0.07, uv.x) * smoothstep(0.0, 0.07, 1.0 - uv.x)
      * smoothstep(0.0, 0.045, 1.0 - uv.y);
  float depth = 0.28 + uv.y * uv.y * 0.72;
  float waveA = sin(uv.y * 52.0 - phase * 3.0 + sin(uv.x * 4.0 + phase) * 0.45);
  float waveB = sin(uv.y * 109.0 + phase * 5.0 + uv.x * 9.0);
  float swell = sin(uv.y * 22.0 - phase * 2.0 + uv.x * 3.0);
  vec2 offset = vec2(waveA * 2.1 + waveB * 0.60, swell * 0.70 + waveB * 0.25);
  offset *= water * edge * depth * uMotion / uSize;
  vec2 photo = uSource.xy + clamp(uv + offset, 0.0, 1.0) * uSource.zw;
  vec4 color = texture(uLake, photo);
  float crest = pow(max(0.0, waveA * 0.60 + waveB * 0.40), 6.0);
  color.rgb += vec3(0.035, 0.027, 0.016) * crest * water * edge * depth * uMotion;
  fragColor = color;
}
