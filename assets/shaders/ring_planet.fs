#version 100

precision mediump float;

varying vec3 fragNormal;
varying vec3 fragWorldPos;

uniform float time;

const vec3 LIGHT_DIRECTION = vec3(-0.408248, -0.816497, -0.408248);
const vec3 ICE_DEEP = vec3(0.10, 0.06, 0.22);
const vec3 ICE_PURPLE = vec3(0.27, 0.15, 0.48);
const vec3 ICE_BLUE = vec3(0.17, 0.30, 0.70);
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

vec3 rot_y(vec3 p, float a) {
  float c = cos(a);
  float s = sin(a);
  return vec3(c * p.x - s * p.z, p.y, s * p.x + c * p.z);
}

void main() {
  float t = 0.02 * time;

  vec3 norm = normalize(fragNormal);
  float lat = norm.y;

  vec3 spin_pos = rot_y(norm, mod(3.5 * t, 6.2831853));

  vec3 flow = vec3(1.5 * t, 0.5 * t, 1.0 * t);
  vec3 turb_pos = vec3(2.0 * spin_pos.x, 5.0 * lat, 2.0 * spin_pos.z) + flow;
  float turb = floor(4.0 * fbm(turb_pos)) / 4.0;

  float band_a = 0.5 + 0.5 * sin(7.0 * lat + 5.5 * turb);
  float band_b = 0.5 + 0.5 * sin(16.0 * lat + 8.8 * turb + 2.0);
  float bands = 0.7 * band_a + 0.3 * band_b;
  bands += 0.15 * (noise(30.0 * spin_pos + flow) - 0.5);

  float value = clamp(floor(5.0 * bands), 0.0, 4.0);
  vec3 col = ICE_DEEP;
  col = mix(col, ICE_PURPLE, step(0.5, value));
  col = mix(col, ICE_BLUE, step(1.5, value));
  col = mix(col, ICE_SKY, step(2.5, value));
  col = mix(col, ICE_WHITE, step(3.5, value));

  float cap = step(0.86 + 0.06 * turb, abs(lat));
  col = mix(col, ICE_WHITE, cap);

  float lighting = 0.4 * dot(norm, -LIGHT_DIRECTION) + 0.6;

  gl_FragColor = vec4(col * lighting, 1.0);
}