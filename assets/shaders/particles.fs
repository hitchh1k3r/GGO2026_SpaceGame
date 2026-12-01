#version 100

#extension GL_OES_standard_derivatives : enable
precision mediump float;

varying vec2 fragTexCoord;
varying vec4 fragColor;

void main() {
  // shape id (0 solid, 1 ring, 2 soft) is encoded as +2.0 per id on U
  float shape = floor(0.5 * fragTexCoord.x);
  vec2 uv = 2.0 * vec2(fragTexCoord.x - 2.0 * shape, fragTexCoord.y) - 1.0;

  float dist = length(uv);
#ifdef GL_OES_standard_derivatives
  float edge_width = max(fwidth(dist), 0.0001);
#else
  float edge_width = 0.03;
#endif

  float alpha;
  if (shape < 0.5) {
    alpha = 1.0 - smoothstep(1.0 - 2.0 * edge_width, 1.0, dist);
  } else if (shape < 1.5) {
    alpha = 1.0 - smoothstep(0.0, 0.05, abs(dist - 0.95));
  } else {
    alpha = 1.0 - smoothstep(0.3, 1.0, dist);
  }

  if (alpha <= 0.003) {
    discard;
  }

  gl_FragColor = vec4(fragColor.rgb, fragColor.a * alpha);
}