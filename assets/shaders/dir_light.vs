#version 100

attribute vec3 vertexPosition;
attribute vec3 vertexNormal;
attribute vec4 vertexColor;

uniform mat4 mvp;
uniform mat4 matNormal;

varying vec3 fragNormal;
varying vec4 fragColor;

void main()
{
    gl_Position = mvp * vec4(vertexPosition, 1.0);
    fragNormal = normalize(mat3(matNormal) * vertexNormal);
    fragColor = vertexColor;
}