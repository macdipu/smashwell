#version 460 core

#include <smashwell/vertex_inputs.glsl>

out vec3 fragPosition;
out vec3 fragNormal;
out vec4 fragDetail;
out vec2 fragPaint;

uniform SceneInfo {
  mat4 model;
  mat4 view_projection;
} scene;

void main() {
  vec4 position = scene.model * vec4(vertexPosition, 1.0);
  gl_Position = scene.view_projection * position;
  fragPosition = position.xyz;
  // Rigid moves and even scaling only, so no inverse transpose is needed.
  fragNormal = mat3(scene.model) * vertexNormal;
  fragPaint = vertexColor.gb;
  fragDetail = surfaceDetail(1.0);
}
