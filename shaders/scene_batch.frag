#version 460 core

in vec3 fragPosition;
in vec3 fragNormal;
in vec4 fragDetail;

out vec4 outColor;

#include <smashwell/surface_color.glsl>

void main() {
  outColor = surfaceColor(fragPosition, fragNormal, fragDetail);
}
