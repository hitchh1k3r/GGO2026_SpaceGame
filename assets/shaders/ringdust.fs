#version 100

precision mediump float;

varying vec3 fragWorldPos;

uniform float time;
uniform vec3 viewPos;

const float RING_INNER = 2350.0;
const float RING_OUTER = 2850.0;

const vec3 DUST_DARK = vec3(0.27, 0.15, 0.48);
const vec3 DUST_BLUE = vec3(0.17, 0.30, 0.70);
const vec3 ICE_SKY = vec3(0.38, 0.65, 0.92);
const vec3 ICE_WHITE = vec3(0.84, 0.94, 1.00);

// Hash without Sine
// Original implementation by David Hoskins (2014)
// https://www.shadertoy.com/view/4djSRW
// Licensed under the MIT License.
float hash(vec3 p3) {
  p3  = fract(p3 * .1031);
  p3 += dot(p3, p3.zyx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

// Noise - value - 3D
// Original implementation by Inigo Quilez (2013)
// https://www.shadertoy.com/view/4sfGzS
// Licensed under the MIT License.
float noise(vec3 x) {
  vec3 i = floor(x);
  vec3 f = fract(x);
  f = f*f*(3.0-2.0*f);

  return mix(mix(mix( hash(i+vec3(0,0,0)), 
                      hash(i+vec3(1,0,0)),f.x),
                 mix( hash(i+vec3(0,1,0)), 
                      hash(i+vec3(1,1,0)),f.x),f.y),
             mix(mix( hash(i+vec3(0,0,1)), 
                      hash(i+vec3(1,0,1)),f.x),
                 mix( hash(i+vec3(0,1,1)), 
                      hash(i+vec3(1,1,1)),f.x),f.y),f.z);
}

float fbm(vec3 p) {
  float v = 0.0;
  float a = 0.5;
  vec3 shift = vec3(100);
  for (int i = 0; i < 3; i++) {
    v += a * noise(p);
    p = p * 2.0 + shift;
    a *= 0.5;
  }
  return v;
}

void main() {
  float visibility = smoothstep(5.0, 50.0, length(viewPos - fragWorldPos));

  if (visibility <= 0.001) {
    discard;
  }

  float radius = length(fragWorldPos.xz);
  float height = abs(fragWorldPos.y);

  float edges = smoothstep(RING_INNER, RING_INNER + 150.0, radius)
              * (1.0 - smoothstep(RING_OUTER - 150.0, RING_OUTER, radius));
  float bands = smoothstep(0.25, 0.65, fbm(vec3(0.12 * radius, 3.0, 7.0)));
  float striations = 0.6 + 0.8 * noise(vec3(1.5 * radius, 1.0, 2.0));
  float radial = edges * bands * striations;

  float clumps = fbm(0.2 * fragWorldPos);
  float grain = noise(2.5 * fragWorldPos + 11.0);
  float value = radial * (0.4 + 1.2 * mix(clumps, grain, 0.3));

  if (value < 0.2) {
    discard;
  }

  value = clamp(floor(3.0 * value), 0.0, 3.0);
  vec3 col = DUST_DARK;
  col = mix(col, DUST_BLUE, step(0.5, value));
  col = mix(col, ICE_SKY, step(1.5, value));
  col = mix(col, ICE_WHITE, step(2.5, value));

  float alpha = 0.35 * (0.4 + 0.2 * value) * visibility;

  gl_FragColor = vec4(col, alpha);
}
