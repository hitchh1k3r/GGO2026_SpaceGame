#version 100

precision mediump float;

varying vec3 fragWorldPos;

uniform float time;
uniform vec3 viewPos;



// const vec3 FIELD_COLOR = vec3(0.05, 0.45, 1.00);
// const vec3 HOT_COLOR = vec3(0.55, 0.95, 1.00);
const vec3 FIELD_COLOR = vec3(0.25, 0.15, 1.00);
const vec3 HOT_COLOR = vec3(0.20, 1.00, 0.90);

const mat3 LATTICE_ROT = mat3( 0.7071068, -0.7071068,  0.0,
                               0.5773503,  0.5773503,  0.5773503,
                               0.4082483,  0.4082483, -0.8164966);

// Hash without Sine
// Original implementation by David Hoskins (2014)
// https://www.shadertoy.com/view/4djSRW
// Licensed under the MIT License.
float hash(vec3 p3) {
  p3  = fract(p3 * .1031);
  p3 += dot(p3, p3.zyx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

vec3 fcc_nearest(vec3 pos) {
  vec3 nearest = floor(pos + 0.5);
  if (mod(nearest.x + nearest.y + nearest.z, 2.0) > 0.5) {
    vec3 offset = pos - nearest;
    vec3 mag = abs(offset);
    if (mag.x > mag.y && mag.x > mag.z) {
      nearest.x += (offset.x > 0.0) ? 1.0 : -1.0;
    } else if (mag.y > mag.z) {
      nearest.y += (offset.y > 0.0) ? 1.0 : -1.0;
    } else {
      nearest.z += (offset.z > 0.0) ? 1.0 : -1.0;
    }
  }
  return nearest;
}

void main() {
  float visibility = smoothstep(3.0, 25.0, length(viewPos - fragWorldPos));

  if (visibility <= 0.001) {
    discard;
  }

  vec3 cell_pos = (LATTICE_ROT * fragWorldPos) / 3.4;
  vec3 cell_center = fcc_nearest(cell_pos);
  vec3 local_pos = abs(cell_pos - cell_center);

  float edge_dist = 1.0 - max(max(local_pos.x + local_pos.y,
                                  local_pos.y + local_pos.z),
                                  local_pos.x + local_pos.z);
  float grid_line = 1.0 - smoothstep(0.0, 0.15, edge_dist);

  vec3 cell_id = mod(cell_center, 256.0);
  float phase_rand = hash(cell_id);
  float speed_rand = hash(cell_id + 31.7);
  float cell_cycle = 0.5 * time * (0.5 + speed_rand) + 50.0 * phase_rand;
  float tick = floor(cell_cycle);
  float tick_frac = fract(cell_cycle);

  float is_active = step(0.4, hash(cell_id + vec3(17.13, 5.7, 9.1) * mod(tick, 97.0)));
  float pulse = is_active * exp(-3.0 * tick_frac) * smoothstep(0.0, 0.04, tick_frac);

  float rim = 1.0 - smoothstep(0.0, 0.57, edge_dist);
  float flash = pulse * (0.25 + 0.75 * rim);
  float intensity = (0.25 + 0.75 * pulse) * grid_line + flash;

  vec3 col = mix(FIELD_COLOR, HOT_COLOR, clamp(1.2 * pulse, 0.0, 1.0));
  float alpha = clamp(0.04 + intensity, 0.0, 1.0) * visibility;

  gl_FragColor = vec4(col * (0.6 + 0.8 * intensity), alpha);
}