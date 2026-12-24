#ifndef SMASHWELL_SURFACE_COLOR_GLSL_
#define SMASHWELL_SURFACE_COLOR_GLSL_

// Shared by scene.frag and scene_batch.frag. Colours are display colours
// (sRGB), so a matte surface in full light shows exactly the colour from the
// style file.

uniform SurfaceLook {
  vec4 color;       // rgb, opacity
  vec4 edge_color;  // rgb, strength (0 turns the bright edge off)
  vec4 fog_color;   // rgb, which surface it is: one of the numbers below
  vec4 camera;      // xyz, fog start in metres
  vec4 light;       // xyz direction towards the light, fog end in metres
  // Metal: rgb of the walls it mirrors. Gem: xyz of its heart, then
  // 1 / radius squared.
  vec4 detail;
} look;

// The same numbers as SceneFinish in lib/render/scene_renderer.dart, in its
// order. RIM is only for the renderer's own copy of a gem.
#define MATTE 0.0
#define WALL 1.0
#define GLASS 2.0
#define METAL 3.0
#define GEM 4.0
#define RIM 5.0

// Whether this draw is of one kind of surface. It is the same for every pixel
// of a draw call, so a phone runs only the branch it needs.
bool isSurface(float kind) {
  return abs(look.fog_color.a - kind) < 0.5;
}

// Returns premultiplied colour, because flame_3d blends
// `src * 1 + dst * (1 - src alpha)`. Edges are plain edge_color, unlit and
// solid. tools/assets/preview.py copies the glass, so change both together.
vec4 surfaceColor(
  vec3 position, vec3 raw_normal, float fade, float glass_edge) {
  vec3 to_camera = look.camera.xyz - position;
  float distance_m = length(to_camera);
  vec3 normal = normalize(raw_normal);

  // Walls cover most of the screen, so they come first and cost least. Their
  // light wraps around: it falls smoothly to its least on the side away from
  // the light, so that no large part of the shaft is one flat colour. They
  // go from the world's main colour to its dark colour, in shadow and with
  // depth, and reach it where the fog ends.
  if (isSurface(WALL)) {
    float wrap = 0.5 + 0.5 * dot(normal, look.light.xyz);
    float light = 0.2 + 0.65 * wrap * wrap;
    float near = 1.0 - min(distance_m / look.light.w, 1.0);
    vec3 rgb = mix(look.fog_color.rgb, look.color.rgb, light * near * near);
    return vec4(rgb * fade, fade);
  }

  vec3 view_dir = to_camera / max(distance_m, 0.0001);
  float fog = clamp(
    (distance_m - look.camera.w) / max(look.light.w - look.camera.w, 0.0001),
    0.0, 1.0);

  // Both faces of some see-through things are drawn, so turn the normal towards
  // the camera.
  normal = dot(normal, view_dir) < 0.0 ? -normal : normal;
  float facing = dot(normal, view_dir);
  float light = 0.55 + 0.45 * max(dot(normal, look.light.xyz), 0.0);

  vec3 rgb = look.color.rgb * light;
  float alpha = look.color.a;
  // Light on top of the blended colour. It hides nothing that is behind.
  float gleam = 0.0;

  if (isSurface(GLASS)) {
    // More of the light above shows at flat angles. One soft stripe, like the
    // reflection of a window, adds light and leaves the opacity alone.
    float slant = 1.0 - facing;
    vec3 mirrored = 2.0 * facing * normal - view_dir;
    float stripe = max(
      1.0 - abs(dot(mirrored.xz, vec2(0.8, 0.6)) - 0.24) * 14.0, 0.0);
    float shine = slant * (0.25 + 0.6 * slant);
    float edge = glass_edge * look.edge_color.a;
    float bright = max(edge, shine);
    gleam = 0.2 * stripe * (1.0 - edge) * (1.0 - fog);
    rgb = mix(rgb, look.edge_color.rgb, bright);
    alpha = mix(alpha, 1.0, bright);
  } else if (isSurface(METAL)) {
    // What a polished ball mirrors: a bright sky, a dark band, then walls.
    vec3 mirrored = 2.0 * facing * normal - view_dir;
    float up = dot(mirrored, vec3(0.6, 0.52, 0.6));
    float sky = smoothstep(-0.15, 0.95, up);
    float walls = clamp(-0.05 - 2.2 * up, 0.0, 1.0);
    float glint = max(dot(mirrored, look.light.xyz), 0.0);
    glint *= glint;
    glint *= glint;
    glint *= glint;
    glint *= glint;
    glint *= glint;
    rgb = look.color.rgb * (0.26 + 0.7 * sky)
      + look.detail.rgb * walls * (0.25 + 0.6 * facing) + glint;
  } else if (isSurface(GEM)) {
    // Light at the heart: strongest where the line of sight passes nearest.
    vec3 heart = look.detail.xyz - look.camera.xyz;
    vec3 beside = heart - view_dir * dot(heart, view_dir);
    float glow = max(1.0 - 2.2 * dot(beside, beside) * look.detail.w, 0.0);
    glow *= glow;
    rgb = look.color.rgb * (0.1 + 0.9 * light + 0.3 * glow)
      + 0.4 * glow * glow;
    fog *= fog;
  } else if (isSurface(RIM)) {
    // A larger copy of the gem behind it, all in edge_color.
    rgb = look.edge_color.rgb;
    alpha = 1.0;
    fog *= fog;
  }

  rgb = mix(min(rgb, 1.0), look.fog_color.rgb, fog);
  alpha *= fade;
  return vec4(rgb * alpha + look.edge_color.rgb * (gleam * fade), alpha);
}

#endif
