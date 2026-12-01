#version 100

precision mediump float;

uniform float intensity;
uniform float time;

// Hash without Sine
// Original implementation by David Hoskins (2014)
// https://www.shadertoy.com/view/4djSRW
// Licensed under the MIT License.
float hash(vec2 p2) {
  vec3 p3  = fract(vec3(p2.xyx) * .1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

void main() {
  vec2 px = floor(gl_FragCoord.xy / 5.0);
  float t = mod(floor(time * 30.0), 100.0);

  float value = hash(px + vec2(7.0*t, 13.0*t));
  float alpha = clamp(pow(intensity, 0.8), 0.0, 1.0);
  if (hash(px + time) > intensity) {
    alpha = 0.0;
  }

  gl_FragColor = vec4(value, value, value, alpha);
}
