"""Shows an open kit as the game's camera sees it, with glass, gems and the ball.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_kit.py -- --world w02 --out build/previews

writes w02_kit_1.png to _3.png, at the start, the middle and the end of the world, where the far
ground is 330, 240 and 150 m below. --sheet writes every model by itself instead, as the game's
camera sees it and from the side.

The colours are those of play. The formula of the surroundings is LAND of the prototype of T026c
with the layout of COLOR_0 from docs/assets.md, and `halo_material` is its HALO. Neither is in
shaders/smashwell on main yet, so no test compares them: change them when T029c does. Gems and
glass come from preview_well.py and preview.py. The fog of glass and gems is left out, so nothing
of them stands deeper than its start.

`Layout` says where things stand. It is a suggestion for the renderer, inside the limits for
triangles, draw calls, halos and points of docs/assets.md. It prints what it used.
"""

import argparse
import importlib
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import looks  # noqa: E402
import preview  # noqa: E402
import preview_well  # noqa: E402

SIZE = (1080, 2340)
REACH_M = 1.5 * preview_well.FOG_END_M  # Things are gone there.
GROUND_M = (330.0, 240.0, 150.0)
GROUND_CLEAR = 0.85  # How clear the far ground is at the edge of the view.
GLASS_CLEAR = 0.35  # The prototype shows flat glass this much clearer in dark places.
HALO_PEAK = 0.6  # Decided 2026-12-24: from 0.5 to 0.8.
PANES_M = (6.5, 14.0, 27.0, 33.5)
MODELS = asset_config.REPO / "assets" / "models"
KIT = "kit"


def screen(colour):
    return tuple(looks.rgb(colour))


def add_kit_attribute(obj):
    """Copies COLOR_0 to where land() reads it."""
    mesh = obj.data
    baked = mesh.color_attributes[0]
    layer = mesh.attributes.new(KIT, "FLOAT_VECTOR", baked.domain)
    for item, colour in zip(layer.data, baked.data):
        item.vector = colour.color[:3]


class Maths:
    """A new material and the functions to add nodes to it."""

    def __init__(self, name, blended=False):
        self.material = bpy.data.materials.new(name)
        self.material.use_nodes = True
        self.material.use_backface_culling = True
        if blended:
            self.material.surface_render_method = "BLENDED"
            self.material.use_transparency_overlap = True
        self.nodes, self.links = self.material.node_tree.nodes, self.material.node_tree.links
        self.nodes.clear()
        self.number, self.vector, self.dot = preview.node_maths(self.nodes, self.links)

    def mix(self, first, second, share):
        """Of two colours."""
        return self.vector("ADD", first, self.vector("SCALE", self.vector(
            "SUBTRACT", second, first), scale=share))

    def smoothstep(self, value, low, high):
        node = self.nodes.new("ShaderNodeMapRange")
        node.interpolation_type = "SMOOTHSTEP"
        self.links.new(value, node.inputs["Value"])
        node.inputs["From Min"].default_value, node.inputs["From Max"].default_value = low, high
        return node.outputs["Result"]

    def split(self, value):
        node = self.nodes.new("ShaderNodeSeparateXYZ")
        self.links.new(value, node.inputs[0])
        return node.outputs

    def attribute(self, name):
        node = self.nodes.new("ShaderNodeAttribute")
        node.attribute_name = name
        return node

    def distance(self):
        return self.nodes.new("ShaderNodeCameraData").outputs["View Distance"]

    def show(self, colour):
        surface = self.nodes.new("ShaderNodeEmission")
        self.links.new(colour, surface.inputs["Color"])
        self.links.new(surface.outputs[0], self.nodes.new("ShaderNodeOutputMaterial").inputs[0])
        return self.material


def land(own, bright, light, haze, far_ground=False):
    """The surroundings, all in screen colours.

        slot = blue * 3, a whole number. own = the colour of slot 0, 1 or 2
        wrap = 0.5 + 0.5 * normal . light direction
        shade = own * mix(0.5, haze, 0.4)
        rgb = mix(shade, own, wrap * wrap * red)
        rgb = mix(rgb, light, green)       the light received: the colour of large glowing areas
        rgb = bright, if slot is 3         the colour of spots, lines and points
        near things: away = min(distance / (1.5 * fog end), 1)
                     hidden = away * (0.35 + 0.65 * away * (2 - away)), squared if slot is 3
        far ground:  aside = distance from the middle / depth
                     hidden = 1 - 0.85 * (0.08 + 0.92 * smoothstep(0.15, 0.6, aside))
        colour = mix(rgb, haze, hidden)"""
    m = Maths("land")
    number = m.number
    geometry = m.nodes.new("ShaderNodeNewGeometry")
    is_open, received, blue = m.split(m.attribute(KIT).outputs["Vector"])
    steps = [number("GREATER_THAN", blue, (n + 0.5) / 3) for n in range(3)]
    colours, fog = [screen(c) for c in own], screen(haze)
    mine = m.mix(m.mix(colours[0], colours[1], steps[0]), colours[2], steps[1])
    wrap = number("MULTIPLY_ADD", m.dot(geometry.outputs["Normal"], tuple(
        Vector(preview.GAME_LIGHT).normalized())), 0.5, 0.5)
    shade = m.vector("MULTIPLY", mine, tuple(0.5 + (v - 0.5) * 0.4 for v in fog))
    rgb = m.mix(shade, mine, number("MULTIPLY", number("MULTIPLY", wrap, wrap), is_open))
    rgb = m.mix(m.mix(rgb, screen(light), received), screen(bright), steps[2])
    if far_ground:
        # The direction to the camera, level and upright.
        x, y, up = m.split(geometry.outputs["Incoming"])
        level = number("SQRT", number("ADD", number("MULTIPLY", x, x), number("MULTIPLY", y, y)))
        aside = number("DIVIDE", level, number("MAXIMUM", up, 0.001))
        hidden = number("SUBTRACT", 1.0, number("MULTIPLY", GROUND_CLEAR, number(
            "MULTIPLY_ADD", m.smoothstep(aside, 0.15, 0.6), 0.92, 0.08)))
    else:
        away = number("MINIMUM", number("DIVIDE", m.distance(), REACH_M), 1.0)
        hidden = number("MULTIPLY", away, number("MULTIPLY_ADD", number(
            "MULTIPLY", away, number("SUBTRACT", 2.0, away)), 0.65, 0.35))
        # Glowing things are seen from further away.
        hidden = number("MULTIPLY", hidden, number("ADD", 1.0, number(
            "MULTIPLY", steps[2], number("SUBTRACT", hidden, 1.0))))
    return m.show(m.mix(rgb, fog, hidden))


def halo_material(light):
    """Added light: value squared * peak * (1 - away squared) * clamp(distance * 0.15 - 0.6)."""
    m = Maths("halo", blended=True)
    number, distance = m.number, m.distance()
    away = number("MINIMUM", number("DIVIDE", distance, preview_well.FOG_END_M), 1.0)
    value = m.attribute(KIT).outputs["Fac"]
    share = number("MULTIPLY", number("MULTIPLY", value, value), HALO_PEAK)
    share = number("MULTIPLY", share, number("SUBTRACT", 1.0, number("MULTIPLY", away, away)))
    near = number("MULTIPLY_ADD", distance, 0.15, -0.6)
    share = number("MULTIPLY", share, number("MINIMUM", number("MAXIMUM", near, 0.0), 1.0))
    glow, total = m.nodes.new("ShaderNodeEmission"), m.nodes.new("ShaderNodeAddShader")
    glow.inputs["Color"].default_value = (*screen(light), 1)
    m.links.new(share, glow.inputs["Strength"])
    m.links.new(m.nodes.new("ShaderNodeBsdfTransparent").outputs[0], total.inputs[0])
    m.links.new(glow.outputs[0], total.inputs[1])
    m.links.new(total.outputs[0], m.nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return m.material


def game_metal(colour, mirrored_colour):
    """The METAL part of surface_color.glsl."""
    m = Maths("game metal")
    number, dot = m.number, m.dot
    geometry = m.nodes.new("ShaderNodeNewGeometry")
    normal, view = geometry.outputs["Normal"], geometry.outputs["Incoming"]
    facing = dot(normal, view)
    mirrored = m.vector("SUBTRACT", m.vector("SCALE", normal, scale=number(
        "MULTIPLY", 2.0, facing)), view)
    own, other = screen(colour), screen(mirrored_colour)
    up = dot(mirrored, (0.74, -0.62, 0.25))
    sky = m.mix(tuple(0.95 * v for v in own),
                tuple(a * (0.35 + 0.4 * b) for a, b in zip(own, other)), m.smoothstep(up, 0.0, 0.9))
    below = m.mix((0.04, 0.04, 0.04), tuple(0.9 * v for v in other),
                  m.smoothstep(number("MULTIPLY", up, -1.0), 0.05, 0.9))
    lamp = m.smoothstep(dot(mirrored, tuple(Vector(preview.GAME_LIGHT).normalized())), 0.93, 0.985)
    rim = number("SUBTRACT", 1.0, facing)
    rgb = m.vector("ADD", m.mix(below, sky, m.smoothstep(up, -0.2, 0.15)), m.vector(
        "SCALE", own, scale=number("MULTIPLY", 0.35, number("MULTIPLY", rim, rim))))
    rgb = m.vector("ADD", rgb, m.vector("SCALE", (1.0, 1.0, 1.0), scale=lamp))
    return m.show(m.vector("MINIMUM", rgb, (1.0, 1.0, 1.0)))


def load(path, attribute=True):
    obj = preview.add_asset(path)[0][0]
    if attribute:
        add_kit_attribute(obj)
    bpy.context.scene.collection.objects.unlink(obj)
    return obj


def put(obj, matrix, material):
    copy = obj.copy()
    copy.data = obj.data.copy()
    tools.set_material(copy, material)
    copy.matrix_world = matrix @ obj.matrix_world
    bpy.context.scene.collection.objects.link(copy)
    return copy


class Kit:
    """The models and colours of one world, in the light of one of its rooms."""

    def __init__(self, world, folder, style, room):
        self.style, self.own = style, style["openWorlds"]["worlds"][world]
        self.module = importlib.import_module(f"kits.{world}")
        self.models = {}
        for name in [n for names, _ in asset_config.groups(style).values() for n in names]:
            if name.startswith(f"{world}_") and asset_config.KIT_NAME.fullmatch(name):
                file = next((d / f"{name}.glb" for d in (folder, MODELS)
                             if (d / f"{name}.glb").is_file()), None)
                if file:
                    self.models[name[4:]] = load(file)
        haze, self.looks, self.halos = self.own["haze"], {}, {}
        for second in (False, True):
            share = room["second" if second else "glow"]
            own, light = looks.kit_colours(style, self.own, "mark", second)
            bright = looks.glow_seen(style, self.own["second" if second else "light"], True)
            light, bright = (looks.between(haze, colour, share) for colour in (light, bright))
            self.looks[second] = land(own, bright, light, haze)
            self.halos[second] = halo_material(bright)
            if not second:
                water, _ = looks.kit_colours(style, self.own, "ground")
                self.ground = land(water, bright, light, haze, far_ground=True)


class Layout:
    """Where the parts of a kit stand. Depths are metres below the start of the world, and every
    piece follows from its number.

    Two rows of landmarks go down, one above the shaft on the screen and one below it, a piece
    every 24 m, half a piece apart. The picture is narrow, so this is where they show best. A
    landmark that goes on keeps its place, others change sides. Props go around by the golden
    angle, closer at the sides than above and below."""
    SECTION = 24.0
    ROWS = ((math.radians(112), 7.4, 0.0), (math.radians(-68), 7.9, 12.0))
    LONE = 7.4  # Metres to a landmark that does not go on.
    PROP_EVERY = REACH_M / 26
    WARM = 0.7  # Landmarks and props have the second light only in rooms where it is this strong.

    def __init__(self, kit, room, seed=5):
        self.kit, self.room, self.seed = kit, room, seed
        self.used = {"triangles": 0, "draws": 0, "halos": 0, "points": 0}
        self.glows = []

    def _put(self, name, matrix, material):
        obj = self.kit.models.get(name)
        if obj:
            put(obj, matrix, material)
            self.used["triangles"] += len(obj.data.polygons)
            self.used["draws"] += 1

    def _glow(self, name, matrix, warm):
        for *spot, wide in self.kit.module.HALOS.get(name, ()):
            self.glows.append((matrix @ Vector(spot), wide, warm))

    def draw(self, camera, ground_m):
        """Puts everything in view of a camera at this depth into the scene, around z = -depth."""
        self._put("ground_01", Matrix.Translation((0, 0, -camera - ground_m)), self.kit.ground)
        marks = [n for n in self.room["landmarks"] if f"mark_{n:02d}" in self.kit.models]
        through = [n for n in marks if n in self.kit.module.GOES_ON]
        others = [n for n in marks if n not in through]
        for row, (angle, far, shift) in enumerate(self.ROWS):
            first = math.floor((camera - shift) / self.SECTION)
            for number in range(first, first + 5):
                if through and (row == 0 or not others):
                    mark, at = through[0], angle
                    warm = row == 1 and self.room["second"] >= self.WARM
                elif others:
                    mark, warm = others[number % len(others)], False
                    at, far = angle + (0.5 if number % 2 else -0.35), self.LONE
                else:
                    continue
                matrix = (Matrix.Translation((far * math.cos(at), far * math.sin(at),
                                              -shift - (number + 1) * self.SECTION))
                          @ Matrix.Rotation(at, 4, "Z"))
                self._put(f"mark_{mark:02d}", matrix, self.kit.looks[warm])
                self._glow(f"mark_{mark:02d}", matrix, warm)
        things = sorted(n for n in self.kit.models if n.startswith("thing"))
        first = math.ceil(camera / self.PROP_EVERY)
        for number in range(first, first + 26):
            luck = random.Random(self.seed * 1000 + number)
            if luck.random() > self.room["props"] or not things:
                continue
            name = things[luck.randrange(len(things))]
            reach = max(math.hypot(v.co.x, v.co.y) for v in self.kit.models[name].data.vertices)
            angle, far = number * 2.399963 + 0.6 * luck.random(), luck.uniform(5.2, 13)
            x, y = 0.62 * far * math.cos(angle), far * math.sin(angle)
            push = max(1, (asset_config.FREE_M + reach + 0.1) / math.hypot(x, y))
            matrix = (Matrix.Translation((x * push, y * push, -self.PROP_EVERY * (
                number + 0.6 * luck.random()))) @ Matrix.Rotation(luck.uniform(0, 6.283), 4, "Z"))
            warm = luck.random() < 0.3 and self.room["second"] >= self.WARM
            self._put(name, matrix, self.kit.looks[warm])
            self._glow(name, matrix, warm)
        for number, pane in enumerate(PANES_M):
            self._put("frame_01", Matrix.Translation((0, 0, -camera - pane))
                      @ Matrix.Rotation(1.2 + number * 2.399963, 4, "Z"), self.kit.looks[False])
        self._halos(camera)
        self._points(camera)

    def _halos(self, camera):
        """The nearest ones that stay under the limits for the share of the picture."""
        limits = self.kit.style["openWorlds"]["limits"]
        half = math.tan(math.radians(
            self.kit.style["sharedSizes"]["verticalFovDegrees"]["value"] / 2))
        across, together = half * SIZE[0] / SIZE[1], 0.0
        for spot, wide, warm in sorted(self.glows, key=lambda g: -g[0].z):
            away = -spot.z - camera
            if not 4 < away < preview_well.FOG_END_M or self.used["halos"] >= self.room["halos"]:
                continue
            if abs(spot.x) > across * away + wide or abs(spot.y) > half * away + wide:
                continue
            share = math.pi * wide ** 2 / (4 * half * across * away ** 2)
            if share > limits["haloShare"] or together + share > limits["haloShareTogether"]:
                continue
            together += share
            ring = [(wide * math.cos(math.pi * i / 6), wide * math.sin(math.pi * i / 6), 0)
                    for i in range(12)]
            fan = tools.mesh_object("halo", [(0, 0, 0), *ring],
                                    [(0, 1 + i, 1 + (i + 1) % 12) for i in range(12)])
            fan.data.attributes.new(KIT, "FLOAT", "POINT").data[0].value = 1.0
            fan.location = spot
            tools.set_material(fan, self.kit.halos[warm])
            self.used["halos"] += 1
            self.used["draws"] += 1
        self.used["halo share"] = round(together, 3)

    def _points(self, camera):
        """Fireflies: small flat pyramids of 4 triangles, a third of them in the first light."""
        luck, groups = random.Random(self.seed + 77), {False: ([], []), True: ([], [])}
        for number in range(self.room["points"]):
            depth = camera + 5 + 60 * (number + luck.random()) / self.room["points"]
            angle, far = number * 2.4 + luck.random(), luck.uniform(3.6, 9)
            size = luck.uniform(0.03, 0.07)
            x, y = 0.7 * far * math.cos(angle), far * math.sin(angle)
            push = max(1, asset_config.FREE_M / math.hypot(x, y))
            corners, faces = groups[number % 3 != 0]
            first = len(corners)
            corners += [(x * push, y * push, size - depth)] + [
                (x * push + size * a, y * push + size * b, -depth)
                for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))]
            faces += [(first, first + 1 + k, first + 1 + (k + 1) % 4) for k in range(4)]
        for warm, (corners, faces) in groups.items():
            obj = tools.mesh_object("points", corners, faces)
            for item in obj.data.attributes.new(KIT, "FLOAT_VECTOR", "POINT").data:
                item.vector = (1, 0, 1)
            tools.set_material(obj, self.kit.looks[warm])
            self.used["points"] += len(corners) // 5
            self.used["triangles"] += len(faces)
            self.used["draws"] += 1


def add_play(style, world, camera, gap_at=1):
    """Glass, gems and the ball around a camera at this depth, from the approved models."""
    glass = style["glass"]["glass"]
    clear = preview.game_glass("glass", glass["colour"], glass["opacity"] * GLASS_CLEAR,
                               glass["edgeColour"])
    panes = [load(MODELS / f"glass_{name}_whole.glb", attribute=False) for name in ("flat", "gap")]
    for number, pane in enumerate(PANES_M):
        put(panes[number == gap_at], Matrix.Translation((0, 0, -camera - pane))
            @ Matrix.Rotation(number * 1.9, 4, "Z"), clear)
    # Only the amber gem is made yet, so the others borrow its shape.
    gem = load(MODELS / "gem_amber_whole.glb", attribute=False)
    middle, radius = preview_well.heart_of(gem)
    white = preview.unlit("rim", asset_config.linear("#FFFFFF"))
    white.use_backface_culling = True
    for kind, x, y, depth in (("jade", 1.25, 1.3, 8.5), ("amber", -1.5, -1.7, 9.5),
                              ("star", -1.4, 1.7, 13), ("jade", -0.75, 0.9, 25),
                              ("amber", 0.9, -0.8, 24), ("jade", 1.9, -1.9, 17)):
        spot = Matrix.Translation((x, y, -camera - depth)) @ Matrix.Rotation(depth, 4, "Z")
        put(gem, spot, preview_well.game_gem(style["gems"][kind]["colour"], middle, radius))
        if kind == looks.open_rim(style, world):
            # The renderer's larger copy, of which only the far side is drawn.
            copy = put(gem, spot @ Matrix.Translation(middle) @ Matrix.Scale(1 + 0.06 / radius, 4)
                       @ Matrix.Translation(-middle), white)
            copy.data.flip_normals()
    ball = load(MODELS / "item_ball_01.glb", attribute=False)
    metal = game_metal(style["items"]["ball"]["colour"], world["haze"])
    for place in ((0.55, -1.5, -camera - 5.5), (0.3, 0.2, -camera - 21)):
        put(ball, Matrix.Translation(place), metal)


def start_scene(world, samples):
    tools.clear_scene()
    preview.set_up_render(samples, see_through=True)
    backdrop = bpy.data.worlds.new("haze")
    backdrop.use_nodes = True
    backdrop.node_tree.nodes["Background"].inputs[0].default_value = (*screen(world["haze"]), 1)
    bpy.context.scene.world = backdrop


def game_camera(style, depth=0.0):
    camera = preview.add_camera()
    camera.location.z = -depth
    camera.data.sensor_fit, camera.data.lens_unit = "VERTICAL", "FOV"
    camera.data.angle = math.radians(style["sharedSizes"]["verticalFovDegrees"]["value"])
    camera.data.clip_start, camera.data.clip_end = 0.3, 5000
    return camera


def sheet(args, style, world):
    """Every model twice: from high above, where the game's camera is, and from the side."""
    start_scene(world, args.samples)
    kit = Kit(args.world, args.dir, style, style["openWorlds"]["rooms"][2])
    camera = game_camera(style)
    camera.data.angle = math.radians(35)
    for name, obj in kit.models.items():
        if args.only and name not in args.only:
            continue
        corners = [v.co for v in obj.data.vertices]
        low = Vector([min(v[i] for v in corners) for i in range(3)])
        high = Vector([max(v[i] for v in corners) for i in range(3)])
        middle, size = (low + high) / 2, (high - low).length / 2
        ground = name.startswith("ground")
        shown = put(obj, Matrix(), kit.ground if ground else kit.looks[args.second])
        for label, slope in (("top", 89 if ground else 68), ("side", 50 if ground else 22)):
            slope, turn = math.radians(slope), math.radians(args.turn)
            way = Vector((math.cos(turn) * math.cos(slope), math.sin(turn) * math.cos(slope),
                          math.sin(slope)))
            camera.location = middle + way * size / math.sin(math.radians(17.5))
            camera.rotation_euler = (-way).to_track_quat("-Z", "Y").to_euler()
            preview.render(args.out / f"{args.world}_{name}_{label}.png", (640, 640))
        bpy.data.objects.remove(shown)


def main():
    parser = argparse.ArgumentParser(prog="preview_kit.py")
    parser.add_argument("--world", choices=asset_config.WORLDS, default="w02")
    parser.add_argument("--room", type=int, choices=range(1, 7),
                        help="its light and landmarks, default 1, 4 and 6 for the 3 depths")
    parser.add_argument("--sheet", action="store_true", help="every model by itself")
    parser.add_argument("--only", nargs="+", help="models of the sheet, such as mark_01")
    parser.add_argument("--second", action="store_true", help="the sheet in the second light")
    parser.add_argument("--turn", type=float, default=-60, help="of the camera of the sheet")
    parser.add_argument("--no-play", action="store_true", help="without glass, gems and ball")
    parser.add_argument("--depths", type=float, nargs="+", default=[6.0, 111.0, 208.0],
                        help="metres of the camera below the start")
    parser.add_argument("--width", type=int, default=SIZE[0])
    parser.add_argument("--name", default="kit")
    parser.add_argument("--samples", type=int, default=24)
    parser.add_argument("--dir", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    parser.add_argument("--out", type=tools.folder,
                        default=asset_config.REPO / "build" / "previews")
    args = parser.parse_args(tools.script_args())
    style, manifest = asset_config.load()
    asset_config.require_blender(manifest)
    args.out.mkdir(parents=True, exist_ok=True)
    world, limits = style["openWorlds"]["worlds"][args.world], style["openWorlds"]["limits"]
    if args.sheet:
        sheet(args, style, world)
        return
    for number, depth in enumerate(args.depths):
        room = style["openWorlds"]["rooms"][(args.room or (1, 4, 6)[number % 3]) - 1]
        start_scene(world, args.samples)
        layout = Layout(Kit(args.world, args.dir, style, room), room)
        layout.draw(depth, GROUND_M[number % 3])
        if not args.no_play:
            add_play(style, world, depth)
        game_camera(style, depth)
        preview.render(args.out / f"{args.world}_{args.name}_{number + 1}.png",
                       (args.width, round(args.width * SIZE[1] / SIZE[0])))
        print(f"Room {room['name']}, camera at {depth:g} m: {layout.used}, limits "
              f"{limits['triangles']} triangles, {limits['drawCalls']} draw calls")


if __name__ == "__main__":
    main()
