#version 460 core

// Draws up to 32 separately moving parts in one draw call. The joint input
// holds the part number. 32 parts use 164 uniform vectors, under the 256 that
// every OpenGL ES 3 phone allows.
#define MAX_PARTS 32

#include <smashwell/vertex_inputs.glsl>

out vec3 fragPosition;
out vec3 fragNormal;
out vec4 fragDetail;
out vec2 fragPaint;

uniform BatchInfo {
  mat4 view_projection;
  mat4 models[MAX_PARTS];
  vec4 fades[MAX_PARTS];
} batch;

void main() {
  int part = int(vertexJoints.x);
  vec4 position = batch.models[part] * vec4(vertexPosition, 1.0);
  gl_Position = batch.view_projection * position;
  fragPosition = position.xyz;
  fragNormal = mat3(batch.models[part]) * vertexNormal;
  fragPaint = vertexColor.gb;
  fragDetail = surfaceDetail(batch.fades[part].x);
}
