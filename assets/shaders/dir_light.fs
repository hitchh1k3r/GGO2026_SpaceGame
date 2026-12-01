#version 100

precision mediump float;

varying vec3 fragNormal;
varying vec4 fragColor;

uniform vec4 colDiffuse;

const vec3 LIGHT_DIRECTION = vec3(-0.408248, -0.816497, -0.408248);

void main() {
    vec3 normal = normalize(fragNormal);

    float lighting = 0.5 * dot(normal, -LIGHT_DIRECTION) + 0.5;

    vec4 albedo = colDiffuse * fragColor;

    gl_FragColor = vec4(albedo.rgb * lighting, albedo.a);
}