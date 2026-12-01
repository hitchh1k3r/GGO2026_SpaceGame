#version 100

precision mediump float;

varying vec3 fragNormal;
varying vec3 fragWorldPos;

uniform float time;

const vec3 LIGHT_DIRECTION = vec3(-0.408248, -0.816497, -0.408248);

const vec3 CLOUD_LIGHT = vec3(0.88, 0.93, 0.98);
const vec3 CLOUD_DARK  = vec3(1.00, 1.00, 1.00);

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

float sample_clouds(vec3 norm, float t) {
  vec3 cloud_pos = rot_y(norm, mod(0.65 * t, 6.2831853));
  vec3 flow = vec3(1.0 * t, 0.6 * t, 0.8 * t);
  cloud_pos = vec3(cloud_pos.x, 1.4 * cloud_pos.y, cloud_pos.z) * 45.0 + flow;
  return mix(fbm(cloud_pos), noise(4.0 * cloud_pos + 5.0), 0.18);
}

void main() {
  float t = 0.02 * time;

  vec3 norm = normalize(fragNormal);

  float clouds = sample_clouds(norm, t);

  if (clouds < 0.47) {
    discard;
  }

  vec3 col = mix(CLOUD_LIGHT, CLOUD_DARK, step(0.47+0.05, clouds));

  // we can see from about 0.5 to 0.8 ... so we remap 0.55..0.75 to 0..1
  float lighting = max(0.0, min(1.0, 5.0*(dot(norm, -LIGHT_DIRECTION)-0.55)));

  gl_FragColor = vec4(col * lighting, 1.0);
}
