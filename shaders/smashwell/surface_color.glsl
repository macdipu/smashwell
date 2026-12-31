#ifndef SMASHWELL_SURFACE_COLOR_GLSL_
#define SMASHWELL_SURFACE_COLOR_GLSL_

// Shared by scene.frag and scene_batch.frag. Colours are display colours
// (sRGB), so a matte surface in full light shows exactly the colour from the
// style file.

uniform SurfaceLook {
  vec4 color;       // rgb, opacity
  // Glass and rims: rgb of the edge, strength (0 turns the edge off).
  // Walls: rgb of the light on their upper edges. Sparks: rgb of the glow.
  // Land: rgb of the parts that glow. Halos: where the ring is, or 0.
  vec4 edge_color;
  vec4 fog_color;   // rgb, which surface it is: one of the numbers below
  vec4 camera;      // xyz, fog start in metres
  vec4 light;       // xyz direction towards the light, fog end in metres
  // Walls: rgb in the shade. Metal: rgb of the walls it mirrors.
  // Gem: xyz of its heart, then 1 / radius squared.
  // Glass: 1 if it is frosted, otherwise 0.
  // Halos: xyz of the middle, then 1 / radius. Land: rgb of the second colour,
  // and the haze over the far ground, or -1. Sky: rgb at 15 degrees.
  // Rimmed glass: rgb of the dark line, 1 if frosted. Steel and pearl: rgb of
  // the dark tone.
  vec4 detail;
  // Land: rgb of the third colour. Sky: rgb just over the horizon. Rimmed
  // glass: how wide the dark and the bright line are, xz of the middle of the
  // pane. Its radius is in edge_color.a.
  vec4 land_third;
  vec4 land_received;  // Land: rgb of the light near parts that glow
  // Only for scenery and sky, the turned world of docs/architecture.md:
  vec4 sun;       // xyz direction towards the sun, metres to the full haze
  vec4 sunlight;  // rgb, how much haze the middle of the picture gets
  // rgb of the light in the shade. The last value is the veil, for walls, land
  // and halos too: 1 hides all surroundings in haze.
  vec4 shade;
  vec4 up;        // xyz up in the land, least haze over a backdrop or -1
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
#define SCENERY 8.0
#define SKY 9.0
#define RIMMED_GLASS 10.0
#define STEEL 11.0
#define PEARL 12.0
#define RIM 13.0

// Whether this draw is of one kind of surface. It is the same for every pixel
// of a draw call, so a phone runs only the branch it needs.
bool isSurface(float kind) {
  return abs(look.fog_color.a - kind) < 0.5;
}

// Returns premultiplied colour, because flame_3d blends
// `src * 1 + dst * (1 - src alpha)`. `detail` is surfaceDetail() from
// vertex_inputs.glsl, with the fade in front, and `paint` is the green and
// blue of the vertex colour. tools/assets/preview.py copies
// the glass and preview_well.py the walls and gems, so change them together.
vec4 surfaceColor(vec3 position, vec3 raw_normal, vec4 detail, vec2 paint) {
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
    near *= near * (1.0 - look.shade.w);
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

  // Ground, pieces and backdrop of the turned world, by day. The corners say
  // the same as those of land. In full sun a face shows its own colour.
  if (isSurface(SCENERY)) {
    float slot = paint.y * 3.0;
    vec3 own = slot < 0.5 ? look.color.rgb
      : slot < 1.5 ? look.detail.rgb : look.land_third.rgb;
    float open = detail.w;
    float direct = max(dot(normal, look.sun.xyz), 0.0);
    float above = 0.7 + 0.3 * dot(normal, look.up.xyz);
    vec3 rgb = own * open
      * (look.shade.rgb * above + look.sunlight.rgb * direct);
    rgb = mix(min(rgb, 1.0), look.edge_color.rgb, step(2.5, slot));
    float haze;
    if (look.up.w < 0.0) {
      float way = min(distance_m / look.sun.w, 1.0);
      haze = way * way * (3.0 - 2.0 * way);
    } else {
      // It is as far as the sky, so its height counts. Its foot is all haze,
      // as the end of the ground is.
      haze = mix(1.0, look.up.w,
        smoothstep(0.05, 0.24, -dot(view_dir, look.up.xyz)));
    }
    // More in the middle, so that it is calm behind far panes and gems.
    float beside = length(position.xz) / distance_m;
    haze = 1.0 - (1.0 - haze) * (1.0 - look.shade.w)
      * (1.0 - look.sunlight.w * exp(-beside * beside * 30.0));
    return vec4(mix(rgb, look.fog_color.rgb, haze) * fade, fade);
  }

  // From the haze at the horizon through two colours to the one high up.
  if (isSurface(SKY)) {
    float height = -dot(view_dir, look.up.xyz);
    vec3 rgb = mix(look.land_third.rgb, look.detail.rgb,
      smoothstep(0.02, 0.26, height));
    rgb = mix(rgb, look.color.rgb, smoothstep(0.16, 0.72, height));
    rgb = mix(look.fog_color.rgb, rgb,
      smoothstep(-0.02, 0.1, height) * (1.0 - look.shade.w));
    return vec4(rgb, 1.0);
  }

  // The ground and things of an open world. Blue says which of four colours a
  // face has, green how much light of glowing things falls on it and red its
  // baked shadow.
  if (isSurface(LAND)) {
    float slot = paint.y * 3.0;
    float glows = step(2.5, slot);
    vec3 own = slot < 0.5 ? look.color.rgb
      : slot < 1.5 ? look.detail.rgb : look.land_third.rgb;
    float open = detail.w;
    // Wraps around, like the light on walls, so that no side is flat.
    float wrap = 0.5 + 0.5 * dot(normal, look.light.xyz);
    float side = max(dot(normal, vec3(-0.74, 0.1, -0.66)), 0.0);
    vec3 lit = own * ((0.35 + 0.75 * wrap + 0.2 * side) * (0.35 + 0.65 * open))
      + look.land_received.rgb * paint.x;
    vec3 rgb = mix(lit, look.edge_color.rgb, glows);
    float haze;
    if (look.detail.w < 0.0) {
      // All of it at four fifths of the way to the end of the fog.
      float way = min(distance_m / (0.8 * look.light.w), 1.0);
      haze = way * (0.4 + 0.6 * way);
      haze = mix(haze, way * way * way, glows);
    } else {
      // More in the middle, so that it is calm behind gems and glass.
      float beside = length(position.xz) / distance_m;
      float middle = exp(-beside * beside * 30.0);
      haze = 1.0 - (1.0 - look.detail.w * mix(1.0, 0.5, glows))
        * (1.0 - 0.6 * middle);
    }
    haze = 1.0 - (1.0 - haze) * (1.0 - look.shade.w);
    return vec4(mix(rgb, look.fog_color.rgb, haze) * fade, fade);
  }

  // Soft light, bright in the middle or on a ring around it, and 0 at the edge.
  // Alpha 0 adds it to what is behind.
  if (isSurface(HALO)) {
    float out_there = distance(position.xz, look.detail.xz) * look.detail.w;
    float ring = look.edge_color.a;
    float strength = out_there < ring ? out_there / max(ring, 0.0001)
      : (1.0 - out_there) / (1.0 - ring);
    strength = max(strength, 0.0);
    strength *= strength * (1.0 - look.shade.w);
    return vec4(look.color.rgb * (strength * look.color.a), 0.0);
  }

  // The game's glass by day, as in preview_valley.py. Around it go two lines: a
  // dark one outside and a bright one inside it. One of them stands out from
  // whatever is behind.
  if (isSurface(RIMMED_GLASS)) {
    vec2 out_there = position.xz - look.land_third.zw;
    float r = length(out_there);
    float slant = 1.0 - abs(dot(normal, view_dir));
    float far = clamp(distance_m * 0.1 - 0.4, 0.0, 1.0);
    float outer = min(r * r / 8.4, 1.0);
    float frosted = look.detail.w;
    vec3 rgb = mix(look.color.rgb, vec3(0.851, 0.945, 0.984),
      smoothstep(0.5, 3.0, 1.4 - 0.5 * out_there.x - 0.8 * out_there.y));
    float alpha = look.color.a * mix(0.95, 0.35 + 0.65 * outer * outer, far);
    // Thick glass at the edge has more of its own colour.
    float deep = smoothstep(2.25, 2.87, r);
    rgb = mix(rgb, vec3(0.243, 0.576, 0.710), 0.75 * deep);
    alpha += 0.24 * deep;
    // Two soft stripes, like the light of a window.
    float along = 0.8 * out_there.x + 0.6 * out_there.y;
    float stripe = 0.26 * (1.0 - smoothstep(0.23, 0.42, abs(along + 0.95)))
      + 0.2 * (1.0 - smoothstep(0.055, 0.1, abs(along + 0.12)));
    stripe *= (1.0 - smoothstep(2.2, 2.75, r)) * (1.0 - 0.75 * far);
    rgb = mix(rgb, vec3(1.0), 1.8 * stripe);
    alpha += stripe;
    // Frosted glass hides what is behind it from every distance.
    rgb = mix(rgb, look.color.rgb, frosted);
    alpha = min(mix(alpha, mix(look.color.a, 1.0, 0.5), frosted), 1.0);
    float shine = slant * (0.25 + 0.6 * slant);
    rgb = mix(rgb, vec3(1.0), shine);
    alpha = mix(alpha, 1.0, shine);
    // The sides of holes and cracks.
    rgb = mix(rgb, look.edge_color.rgb, detail.y);
    alpha = mix(alpha, 0.95, detail.y);
    // The lines get wider far away, so that each keeps about two pixels, and
    // they end softly over less than one, or they would be too faint far away.
    float wider = 1.0 + 0.55 * smoothstep(14.0, 40.0, distance_m);
    float soft = max(0.006, 0.0003 * distance_m);
    float dark = look.edge_color.a - look.land_third.x * wider;
    float bright = dark - look.land_third.y * wider;
    float line = smoothstep(bright - soft, bright + soft, r);
    rgb = mix(rgb, look.edge_color.rgb, line);
    alpha = mix(alpha, 0.98, line);
    rgb = mix(rgb, look.detail.rgb, smoothstep(dark - soft, dark + soft, r));
    // Panes that are not yet to be hit stay in the haze, or their rims would
    // line up into a tube. The last metres bring them in from nothing.
    float thick = smoothstep(look.camera.w, look.light.w - 2.0, distance_m);
    rgb = mix(rgb, look.fog_color.rgb, 0.65 * thick);
    alpha *= (1.0 - 0.72 * thick * (1.0 - frosted))
      * (1.0 - smoothstep(look.light.w - 10.0, look.light.w, distance_m));
    alpha *= fade;
    return vec4(rgb * alpha, alpha);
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

    // Frosted glass has to hide what is behind it until the camera is there. So
    // it is the same at every distance, and takes away most of what still
    // shows: at the 85% of its colour, the lines of other glass could be read
    // through it.
    alpha = mix(alpha, mix(look.color.a, 1.0, 0.87), look.detail.x);
    rgb = mix(rgb, look.color.rgb * light, look.detail.x);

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
  } else if (isSurface(STEEL)) {
    // Polished: the bright sky above, a sharp line, and dark land below, which
    // also goes around the edge. The same whatever is behind it.
    float up = dot(normal, look.up.xyz)
      + 0.25 * dot(2.0 * facing * normal - view_dir, look.up.xyz);
    vec3 sky = mix(look.color.rgb,
      mix(look.color.rgb, vec3(0.561, 0.706, 0.855), 0.55),
      smoothstep(0.05, 0.9, up));
    vec3 land = mix(look.detail.rgb,
      mix(look.detail.rgb, vec3(0.431, 0.561, 0.710), 0.55),
      smoothstep(0.0, 0.85, -up));
    rgb = mix(land, sky, smoothstep(-0.05, 0.03, up));
    rgb = mix(rgb, vec3(1.0),
      smoothstep(0.95, 0.985, dot(normal, vec3(-0.42, 0.55, -0.72))));
    rgb = mix(look.detail.rgb, rgb, smoothstep(0.26, 0.42, facing));
  } else if (isSurface(PEARL)) {
    // The ring covers half of the disc.
    rgb = mix(look.detail.rgb, look.color.rgb,
      smoothstep(0.667, 0.747, facing));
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
    // A larger copy of the gem behind it, all in edge_color. Its fade is the
    // alpha of color.
    rgb = look.edge_color.rgb;
    fog *= fog;
  }

  rgb = mix(min(rgb, 1.0), look.fog_color.rgb, fog);
  alpha *= fade;
  return vec4(rgb * alpha + look.edge_color.rgb * (gleam * fade), alpha);
}

#endif
