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

// 1 on the bevels and sides of glass, 0 on its flat top and bottom. This uses
// the normal from the model file, so a shard keeps its edges while it tumbles.
// Panes lie flat in their files, with y up.
float glassEdge() {
  return abs(vertexNormal.y) < 0.99 ? 1.0 : 0.0;
}

#endif
