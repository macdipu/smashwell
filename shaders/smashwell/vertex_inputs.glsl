#ifndef SMASHWELL_VERTEX_INPUTS_GLSL_
#define SMASHWELL_VERTEX_INPUTS_GLSL_

// flame_3d packs these six inputs into every vertex, in this order. The shader
// compiler rejects a vertex shader that leaves one of them unread.
in vec3 vertexPosition;
in vec2 vertexTexCoord;
in vec4 vertexColor;
in vec3 vertexNormal;
in vec4 vertexJoints;
in vec4 vertexWeights;

// The vertex alpha, always 1 for our models. The second value is never the
// smaller one; it only keeps the otherwise unused inputs alive.
float usedVertexAlpha() {
  return min(vertexColor.a,
    2.0 + abs(vertexTexCoord.x) + vertexJoints.x + vertexWeights.x);
}

#endif
