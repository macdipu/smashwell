#ifndef SMASHWELL_SURFACE_COLOR_GLSL_
#define SMASHWELL_SURFACE_COLOR_GLSL_

// Shared by scene.frag and scene_batch.frag. Colours are display colours
// (sRGB), so a matte surface in full light shows exactly the colour from the
// style file.

uniform SurfaceLook {
  vec4 color;       // rgb, opacity
  // Glass and rims: rgb of the edge, strength (0 turns the edge off).
  // Walls: rgb of the light on their upper edges. Sparks: rgb of the glow.
  vec4 edge_color;
  vec4 fog_color;   // rgb, which surface it is: one of the numbers below
  vec4 camera;      // xyz, fog start in metres
  vec4 light;       // xyz direction towards the light, fog end in metres
  // Walls: rgb in the shade. Metal: rgb of the walls it mirrors, strength of
  // its dark outline.
  // Gem: xyz of its heart, then 1 / radius squared.
  // Glass: rgb of the dark line beside its edges, strength. Land: rgb of its
  // second colour. The third is edge_color, whose strength is over 0 for the
  // far ground: how clear it is at the edge of the view. Under 0, the third
  // colour glows.
  vec4 detail;
} look;

// The same numbers as SceneFinish in lib/render/scene_renderer.dart, in its
// order. RIM is only for the renderer's own copy of a gem.
#define MATTE 0.0
#define WALL 1.0
#define GLASS 2.0
#define METAL 3.0
#define GEM 4.0
#define SPARK 5.0
#define LAND 6.0
#define HALO 7.0
#define RIM 8.0

// Whether this draw is of one kind of surface. It is the same for every pixel
// of a draw call, so a phone runs only the branch it needs.
bool isSurface(float kind) {
  return abs(look.fog_color.a - kind) < 0.5;
}

// Returns premultiplied colour, because flame_3d blends
// `src * 1 + dst * (1 - src alpha)`. `detail` is surfaceDetail() from
// vertex_inputs.glsl, with the fade in front. tools/assets/preview.py copies
// the glass and preview_well.py the walls and gems, so change them together.
vec4 surfaceColor(vec3 position, vec3 raw_normal, vec4 detail) {
  float fade = detail.x;
  vec3 to_camera = look.camera.xyz - position;
  float distance_m = length(to_camera);
  vec3 normal = normalize(raw_normal);
  vec3 view_dir = to_camera / max(distance_m, 0.0001);

  // Walls cover most of the screen, so they come first and cost least. The
  // light wraps around: it falls smoothly to its least on the side away from
  // it, and a weak second light reaches that side, so that no large part of the
  // shaft is one flat colour. The sheen lies on edges that point up and in, and
  // glides over them as the camera falls.
  if (isSurface(WALL)) {
    float open = detail.w;
    float wrap = 0.5 + 0.5 * dot(normal, look.light.xyz);
    float near = 1.0 - min(distance_m / look.light.w, 1.0);
    near *= near;
    float sheen = max(dot(normal, normalize(view_dir + look.light.xyz)), 0.0);
    sheen *= sheen;
    sheen *= sheen;
    float fill = max(dot(normal, vec3(-0.74, 0.1, -0.66)), 0.0);
    vec3 rgb = mix(look.detail.rgb, look.color.rgb,
      (0.85 * wrap * wrap) * open);
    rgb = rgb * (0.2 + 0.6 * open)
      + look.edge_color.rgb
        * (((0.08 + 0.28 * sheen) * sheen + 0.12 * fill * fill) * open);
    // Colours are richer close to the camera.
    rgb += (rgb - dot(rgb, vec3(0.333))) * (0.35 * near);
    return vec4(mix(look.fog_color.rgb, rgb, near) * fade, fade);
  }

  // An open world covers most of the screen too. Things lose their colour to
  // the haze with distance, and are gone at 1.5 times the end of the fog.
  if (isSurface(LAND)) {
    float paint = floor(detail.w * 0.5 + 0.25);
    float open = clamp(detail.w - 2.0 * paint, 0.0, 1.0);
    vec3 own = paint < 0.5 ? look.color.rgb
      : paint < 1.5 ? look.detail.rgb : look.edge_color.rgb;
    float wrap = 0.5 + 0.5 * dot(normal, look.light.xyz);
    vec3 shade = own * mix(vec3(0.5), look.fog_color.rgb, 0.4);
    vec3 rgb = mix(shade, own, wrap * wrap * open);
    float haze;
    // 1 where it glows, which neither the light nor the shade changes.
    float glow = 0.0;
    if (look.edge_color.a < 0.0 && paint > 1.5) {
      glow = open;
      shade = look.color.rgb * mix(vec3(0.5), look.fog_color.rgb, 0.4);
      rgb = mix(mix(shade, look.color.rgb, wrap * wrap), own, glow);
    }
    if (look.edge_color.a > 0.0) {
      // The middle of the view stays calm, and hides where things appear.
      float aside = length(to_camera.xz) / max(to_camera.y, 0.001);
      haze = 1.0 - look.edge_color.a
        * (0.08 + 0.92 * smoothstep(0.15, 0.6, aside));
    } else {
      float away = min(distance_m / (1.5 * look.light.w), 1.0);
      haze = away * (0.35 + 0.65 * away * (2.0 - away));
      // Glowing things are seen from further away, like gems.
      haze *= mix(1.0, haze, glow);
    }
    return vec4(mix(rgb, look.fog_color.rgb, haze) * fade, fade);
  }

  // Added light only, so nothing behind it is hidden. It is gone where new
  // things appear, and close to the camera, where it would fill the screen.
  if (isSurface(HALO)) {
    float away = min(distance_m / (1.5 * look.light.w), 1.0);
    float glow = detail.w * detail.w * look.color.a * fade
      * (1.0 - away * away) * clamp(distance_m * 0.15 - 0.6, 0.0, 1.0);
    return vec4(look.color.rgb * glow, 0.0);
  }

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
    // With depth a pane gets clear in the middle of the shaft and bluer, so
    // that panes behind each other do not fill the well with white. It stays
    // easy to see near the wall.
    float far = clamp(distance_m * 0.1 - 0.4, 0.0, 1.0);
    float outer = min(dot(position.xz, position.xz) / 5.8, 1.0);
    alpha *= mix(1.05, 0.1 + 1.02 * outer * outer, far);
    rgb *= mix(vec3(1.0), vec3(0.75, 0.9, 1.0), far);

    // Under 0 the strength of the dark line makes the flat glass clearer, for
    // dark places, which it would fill with grey.
    alpha *= 1.0 + min(look.detail.a, 0.0);

    // More of the light above shows at flat angles. Two soft stripes, like the
    // reflection of a window, add light and leave the opacity alone. They end
    // softly to both sides.
    float slant = 1.0 - facing;
    vec3 mirrored = 2.0 * facing * normal - view_dir;
    float across = dot(mirrored.xz, vec2(0.8, 0.6));
    float along = dot(mirrored.xz, vec2(-0.6, 0.8));
    float stripe = max(1.0 - abs(across - 0.24) * 14.0, 0.0)
      + 0.6 * max(1.0 - abs(across - 0.36) * 50.0, 0.0);
    stripe *= max(1.0 - 1.6 * along * along, 0.0);
    float shine = slant * (0.25 + 0.6 * slant);
    rgb = mix(rgb, look.edge_color.rgb, shine);
    alpha = mix(alpha, 1.0, shine);

    // An edge is a band of thick glass: a bright line on its inner side, a
    // fainter one on its outer side, and a darker tint between them. Far away
    // the band is only a few pixels wide and turns into one bright line.
    float edge = detail.y * look.edge_color.a;
    float band = detail.z;
    float line = max(smoothstep(0.5, 0.75, band),
      0.6 * max(1.0 - 4.0 * band, 0.0));
    line = mix(line, 1.0, clamp((distance_m - 4.0) / 8.0, 0.0, 1.0));
    vec3 inside = look.color.rgb * vec3(0.3, 0.62, 0.72) * light;
    rgb = mix(rgb, mix(inside, look.edge_color.rgb, line), edge);
    alpha = mix(alpha, 0.65 + 0.35 * line, edge);
    // In front of something bright, a dark line on the outer third of the band
    // shows where the white one is. Only the open worlds use it.
    float white = smoothstep(0.3, 0.45, band);
    float dark = max(look.detail.a, 0.0) * edge;
    rgb = mix(rgb, mix(look.detail.rgb, look.edge_color.rgb, white), dark);
    alpha = mix(alpha, 1.0, dark);
    gleam = 0.2 * stripe * (1.0 - edge) * (1.0 - fog);
  } else if (isSurface(METAL)) {
    // What a polished ball mirrors: a sky that is brightest at the horizon, a
    // dark line, then the walls below, and one lamp.
    vec3 mirrored = 2.0 * facing * normal - view_dir;
    float up = dot(mirrored, vec3(0.74, 0.25, 0.62));
    vec3 sky = look.color.rgb * mix(vec3(0.95), 0.35 + 0.4 * look.detail.rgb,
      smoothstep(0.0, 0.9, up));
    vec3 walls = mix(vec3(0.04), look.detail.rgb * 0.9,
      smoothstep(0.05, 0.9, -up));
    float lamp = smoothstep(0.93, 0.985, dot(mirrored, look.light.xyz));
    float rim = 1.0 - facing;
    rgb = mix(walls, sky, smoothstep(-0.2, 0.15, up))
      + look.color.rgb * (0.35 * rim * rim) + lamp;
    // A dark outline in front of something bright. Only the open worlds use it.
    rgb = mix(rgb, look.detail.rgb * 0.15,
      max(look.detail.a, 0.0) * smoothstep(0.5, 0.65, rim));
  } else if (isSurface(GEM)) {
    // Every facet bends the line of sight its own way, so each shows the light
    // at the heart in another place, and none hides the facets.
    vec3 bent = refract(-view_dir, normal, 0.6);
    vec3 to_heart = look.detail.xyz - position;
    vec3 beside = to_heart - bent * dot(to_heart, bent);
    float glow = max(1.0 - 9.0 * dot(beside, beside) * look.detail.w, 0.0);
    // The far side of the crystal, seen through this facet, is cut in two.
    float cut = dot(beside, vec3(-normal.z, 0.0, normal.x)) / (0.006 * distance_m);
    cut = clamp(cut, -1.0, 1.0);
    // Two lamps from the side give each facet its own brightness. With depth
    // every facet gets brighter by the same, so that a small gem stands out.
    float tone = 0.16 + 0.55 * max(dot(normal, vec3(0.62, 0.48, 0.62)), 0.0)
      + 0.4 * max(dot(normal, vec3(-0.75, 0.6, 0.28)), 0.0)
      + 0.12 * cut + 0.25 * glow + min(0.005 * distance_m, 0.2);
    // Three more lamps around the shaft make leaning facets flash as the gem
    // turns. A facet that lies flat mirrors none of them.
    vec3 mirrored = 2.0 * facing * normal - view_dir;
    vec2 aside = mirrored.xz / max(length(mirrored.xz), 0.4);
    float flash = smoothstep(0.65, 1.0,
      aside.x * (aside.x * aside.x - 3.0 * aside.y * aside.y));
    vec3 deep = look.color.rgb * look.color.rgb * 0.55;
    rgb = mix(deep, look.color.rgb, clamp(tone, 0.0, 1.0))
      + 0.25 * glow * glow * glow
      + mix(look.color.rgb, vec3(1.0), 0.6) * (0.55 * flash);
    fog *= fog;
  } else if (isSurface(SPARK)) {
    // White hot in the middle, and gone at the tips. Hides little.
    float hot = detail.z;
    rgb = mix(look.edge_color.rgb, vec3(1.0), hot) * (0.4 + 0.6 * hot);
    return vec4(rgb * fade, 0.4 * fade);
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
