#version 100

attribute vec3 vertexPosition;
attribute vec3 vertexNormal;

uniform mat4 mvp;
uniform mat4 matModel;
uniform mat4 matNormal;

varying vec3 fragNormal;
varying vec3 fragModelPos;
varying vec3 fragWorldPos;

void main()
{
    gl_Position = mvp * vec4(vertexPosition, 1.0);
    fragNormal = normalize(mat3(matNormal) * vertexNormal);
    fragModelPos = vertexPosition;
    fragWorldPos = (matModel * vec4(vertexPosition, 1.0)).xyz;
}