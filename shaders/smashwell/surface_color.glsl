#ifndef SMASHWELL_SURFACE_COLOR_GLSL_
#define SMASHWELL_SURFACE_COLOR_GLSL_

// Shared by scene.frag and scene_batch.frag. Colours are display colours
// (sRGB), so a flat surface shows exactly the colour from the style file.

uniform SurfaceLook {
  vec4 color;       // rgb, opacity
  vec4 edge_color;  // rgb, strength (0 turns the bright edge off)
  vec4 fog_color;   // rgb, 1 to draw only a gem's rim
  vec4 camera;      // xyz, fog start in metres
  vec4 light;       // xyz direction towards the light, fog end in metres
} look;

// Returns premultiplied colour, because flame_3d blends
// `src * 1 + dst * (1 - src alpha)`. Edges are plain edge_color, unlit and
// solid. tools/assets/preview.py copies this formula, so change both together.
vec4 surfaceColor(
  vec3 position, vec3 raw_normal, float fade, float glass_edge) {
  vec3 to_camera = look.camera.xyz - position;
  float distance_m = length(to_camera);
  vec3 view_dir = to_camera / max(distance_m, 0.0001);

  // Both faces of glass are drawn, so turn the normal towards the camera.
  vec3 normal = normalize(raw_normal);
  normal = dot(normal, view_dir) < 0.0 ? -normal : normal;

  float light = 0.55 + 0.45 * max(dot(normal, look.light.xyz), 0.0);
  // The rim is a larger copy of the gem behind it, all in edge_color.
  float rim = look.fog_color.a;
  float edge = max(glass_edge * look.edge_color.a, rim);

  vec3 rgb = mix(look.color.rgb * light, look.edge_color.rgb, edge);
  float alpha = mix(look.color.a, 1.0, edge) * fade;

  float fog = clamp(
    (distance_m - look.camera.w) / max(look.light.w - look.camera.w, 0.0001),
    0.0, 1.0);
  rgb = mix(rgb, look.fog_color.rgb, fog);

  return vec4(rgb * alpha, alpha);
}

#endif
