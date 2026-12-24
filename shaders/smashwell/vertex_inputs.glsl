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

// What the file of a model says about a vertex, after the fade in x:
//
// y: 1 on the bevels and sides of glass, 0 on its flat top and bottom. This
//    uses the normal from the model file, so a shard keeps its edges while it
//    tumbles. Panes lie flat in their files, with y up.
// z: where on such an edge, from 0 at its outer side to 1 at the flat glass.
//    The bevel and the side of a pane are both 0.025 m high and meet at y 0.
// w: the baked shadow, from 0 in the shade to 1 in the open.
vec4 surfaceDetail(float fade) {
  return vec4(
    fade * usedVertexAlpha(),
    abs(vertexNormal.y) < 0.99 ? 1.0 : 0.0,
    min(abs(vertexPosition.y) / 0.025, 1.0),
    vertexColor.r);
}

// What the model of an open kit says as well (docs/assets.md): how much light of
// glowing things falls on the vertex, and which of its colours it has, 0 to 2
// for its own and 3 for the one that glows.
vec2 kitDetail() {
  return vec2(vertexColor.g, vertexColor.b * 3.0);
}

#endif
