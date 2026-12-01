#version 100

precision mediump float;

varying vec3 fragNormal;
varying vec3 fragModelPos;
varying vec3 fragWorldPos;

uniform vec4 colDiffuse;
uniform float time;
uniform vec3 viewPos;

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

void main() {
  float t = 0.15 * time;

  vec3 norm = normalize(fragNormal);
  vec3 view_dir = normalize(viewPos - fragWorldPos);
  float view_dot = dot(norm, view_dir);

  float rim = 1.0 - smoothstep(0.24, 0.25, abs(view_dot));

  vec3 noise_pos = 0.12 * fragWorldPos;
  vec3 warp = vec3(noise(noise_pos + vec3(0.0, t, 3.1)),
                   noise(noise_pos + vec3(7.7, 0.0, t)),
                   noise(noise_pos + vec3(t, 11.3, 0.0))) - 0.5;
  warp *= 5.0;

  float ripple_x = 0.4 * sin(0.3 * fragWorldPos.x + 0.4 * time + 0.5 * warp.y)
                 + 0.6 * sin(3.15 * fragModelPos.x + 0.9 * time + 2.0 * warp.x);
  float ripple_y = 0.4 * sin(0.5 * fragWorldPos.y + 0.6 * time + 0.5 * warp.z)
                 + 0.6 * sin(2.70 * fragModelPos.y + 0.7 * time + 2.0 * warp.y);
  float ripple_z = 0.4 * sin(0.7 * fragWorldPos.z + 0.8 * time + 0.5 * warp.x)
                 + 0.6 * sin(3.90 * fragModelPos.z + 1.1 * time + 2.0 * warp.z);
  float ripple = abs(ripple_x + ripple_y + ripple_z);

  float line = 1.0 - smoothstep(0.11, 0.115, ripple);
  float glow = 1.0 - smoothstep(0.115, 1.0, ripple);
  float wave = clamp(line + 0.333 * glow, 0.0, 1.0);

  float facing = 0.5 + 0.5 * view_dot;
  float shade = 1.0 - (1.0 - facing) * (1.0 - facing);

  vec4 wave_col = colDiffuse;
  wave_col.rgb *= shade;
  wave_col.a *= wave * facing;

  gl_FragColor = mix(wave_col, colDiffuse, rim);
}