"""The look of a world: how well things stand out in it, the colours of its screens, and the
endless worlds that a seed makes. Plain Python. The game has the same steps in Dart, in
lib/render/open_world/endless_world.dart, and must come to the same worlds.

    python3 tools/assets/lib/looks.py --seeds 10000

tests that many seeds against the limits in style.json. After a change of the steps or numbers,

    python3 tools/assets/lib/looks.py --write-values

writes the worlds again that a test on each side compares with its own. The rules and ranges are in style.json
under `openWorlds`, and in words in docs/style-old.md. Those under `standOut`, `screens` and
`endless` belong to the walled well, until the open kits replace it.
"""

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from colours import (between, contrast, distance, from_oklch, hexed, hue_gap,  # noqa: E402
                     oklch, rgb, wall_seen)

SCREEN_COLOURS = ("deep", "panel", "quiet", "button", "buttonText", "text", "light", "edge")
STONE_AWAY_M = 10.0
CLEARLY = 0.1  # The least difference() of two palettes that count as different.


# --- Standing out ----------------------------------------------------------------

def stand_out(style, main, dark, fog_brightness):
    """For glass, each gem and the ball: the smallest distance from the walls as the game shows
    them, near and far, in the light and away from it."""
    walls = [wall_seen(main, dark, fog_brightness, away, wrap)
             for away in (6, 20, 40) for wrap in (1.0, 0.7, 0.4)]
    things = {"glass": style["glass"]["glass"]["edgeColour"],
              **{name: gem["colour"] for name, gem in style["gems"].items()},
              "ball": style["items"]["ball"]["colour"]}
    return {name: min(distance(colour, wall) for wall in walls)
            for name, colour in things.items()}


def too_faint(style, main, dark, fog_brightness):
    """The things that do not stand out enough, each with its distance and the limit."""
    limits = style["standOut"]
    found = stand_out(style, main, dark, fog_brightness)
    return [(name, value, limits.get(name, limits["gems"])) for name, value in found.items()
            if value < limits.get(name, limits["gems"])]


def rim_gems(style, main):
    return [name for name, gem in style["gems"].items()
            if distance(gem["colour"], main) < style["gemRim"]["closeBelowDistance"]]


# --- Screens ---------------------------------------------------------------------

def screen_colours(style, main, dark, accent):
    """The colours of the screens in a world with these three colours.

    `stone` is the wall in full light, as the game shows it 10 m away. `panel`, `quiet` and
    `button` are lists from the top of the slab to its bottom."""
    rules = style["screens"]
    hues = {"main": oklch(main), "dark": oklch(dark), "accent": oklch(accent)}

    def made(rule):
        _, strength, hue = hues[rule["from"]]
        return from_oklch(rule["light"], min(strength * rule["strength"], rule["most"]), hue)

    stone = wall_seen(main, dark, style["fog"]["brightness"], STONE_AWAY_M)
    return {"stone": stone,
            **{name: [made(step) for step in rules[name]] if isinstance(rules[name], list)
               else made(rules[name]) for name in SCREEN_COLOURS}}


def ornament_tones(screen):
    """The colours of the three tones of an ornament."""
    return {"light": screen["light"], "middle": screen["edge"],
            "shade": between(screen["deep"], screen["edge"], 0.3)}


def text_contrasts(style, screen):
    """(text, slab, contrast) for every text on its slab. The see-through slabs lie on white,
    which is worse than anything the well can show behind them."""
    opacity = style["screens"]["slabOpacity"]
    pairs = [("text", "panel", opacity), ("text", "quiet", opacity), ("buttonText", "button", 1)]
    return [(text, slab, min(contrast(screen[text], between("#FFFFFF", colour, share))
                             for colour in screen[slab])) for text, slab, share in pairs]


# --- Endless ---------------------------------------------------------------------

class Pcg32:
    """The same numbers as SeededRandom in packages/smashwell_core."""

    def __init__(self, seed, stream=0):
        self.state, self.step = 0, (stream << 1 | 1) & 0xffffffffffffffff
        self.next()
        self.state = (self.state + seed) & 0xffffffffffffffff
        self.next()

    def next(self):
        old = self.state
        self.state = (old * 6364136223846793005 + self.step) & 0xffffffffffffffff
        word, turn = ((old >> 18 ^ old) >> 27) & 0xffffffff, old >> 59
        return (word >> turn | word << (-turn & 31)) & 0xffffffff

    def below(self, limit):
        reject = 0x100000000 % limit
        while True:
            value = self.next()
            if value >= reject:
                return value % limit

    def real(self, low, high):
        return low + (high - low) * (self.next() / 0x100000000)

    def pick(self, values):
        return values[self.below(len(values))]


def endless_world(style, seed, number):
    """The look of endless world `number`, counted from 0, in a run with this seed.

    It depends on nothing else, so it can be made in any order. The seed fixes where hues, kits
    and brightness start. The number moves each of them on, so that worlds that follow each other
    always differ. Only small changes are left to luck."""
    rules, worlds = style["endless"], list(style["worlds"])
    last = oklch(style["worlds"][worlds[-1]]["main"])[2]
    run = Pcg32(seed, rules["runStream"])
    first_hue = last + run.real(rules["hueFromLastWorld"], 360 - rules["hueFromLastWorld"])
    first_band = run.below(len(rules["bands"]))
    # Never the last designed world's kit first: the first one is 1 to 23 steps on from it.
    step, first_kit = run.pick(rules["kitSteps"]), run.below(len(worlds) - 1)

    luck = Pcg32(seed, rules["worldStream"] + number)
    band_name = list(rules["bands"])[(first_band + number) % len(rules["bands"])]
    band = rules["bands"][band_name]
    kit = worlds[(first_kit + step * number) % len(worlds)]
    same = [w for w in worlds if w != kit
            and style["worlds"][w]["family"] == style["worlds"][kit]["family"]]
    guest = luck.pick(same)
    others = [w for w in worlds if w not in (kit, guest)]
    look = {
        "wallKit": kit,
        "guestKit": guest if luck.below(100) < rules["guestPercent"] else None,
        "guestWall": 1 + luck.below(4),
        "props": [f"{w}_prop_{1 + luck.below(3):02d}" for w in (kit, guest, luck.pick(others))],
        "ornament": kit,
    }
    for tries in range(1, rules["tries"] + 1):
        hue = (first_hue + rules["hueStep"] * number
               + luck.real(-rules["hueJitter"], rules["hueJitter"])) % 360
        light = luck.real(*band["light"])
        for zone in rules["zones"]:
            if hue_gap(hue, zone["hue"]) < zone["within"]:
                light = min(max(light, zone["least"]), zone["most"])
        main = from_oklch(light, luck.real(*band["strength"]), hue)
        towards = (rules["darkHue"] - hue + 180) % 360 - 180
        dark = from_oklch(luck.real(*band["darkLight"]), luck.real(*rules["darkStrength"]),
                          hue + towards * luck.pick(rules["darkTurns"]))
        accent = from_oklch(luck.real(*rules["accentLight"]), luck.real(*rules["accentStrength"]),
                            hue + luck.pick(rules["accentTurns"]))
        fog = round(luck.real(*rules["fogBrightness"]), 2)
        rims = rim_gems(style, main)
        if (len(rims) <= 1 and distance(main, accent) >= rules["accentFromMain"]
                and not too_faint(style, main, dark, fog)):
            break
    else:
        # So unlikely that the test has to find one: the colours of the kit, which are checked.
        own = style["worlds"][kit]
        main, dark, accent = own["main"], own["dark"], own["accent"]
        fog, rims = style["fog"]["brightness"], own["gemsNeedingRim"]
    words = rules["names"][band_name]
    sector = int((oklch(main)[2] - rules["nameHueStart"]) % 360 * len(words) / 360)
    look.update(main=main, dark=dark, accent=accent, fogBrightness=fog, gemsNeedingRim=rims,
                tries=tries, name=f"{words[sector]} {style['worlds'][kit]['endlessName']}")
    return look


# --- Open worlds -----------------------------------------------------------------

OPEN_SCREEN = ("fill", "line", "quietLine", "secondLine", "text", "number")


def _light_at(style, colour, most):
    """A light, no lighter than `most`. Yellow turns towards orange as it gets darker, because dark
    yellow looks like dirty olive."""
    glow = style["openWorlds"]["glow"]
    light, strength, hue = oklch(colour)
    darker = min(max(light - most, 0) / 0.3, 1)
    turn = glow["yellowTurn"] * max(0, 1 - hue_gap(hue, 95) / 30) * darker
    return from_oklch(min(light, most), min(strength, glow["strength"]), hue - turn)


def near_gem(style, colour):
    """The gem that this light would look like in its small and bright form, or None."""
    glow = style["openWorlds"]["glow"]
    shown = _light_at(style, colour, glow["smallLight"])
    away, name = min((distance(shown, gem["colour"]), name) for name, gem in style["gems"].items())
    return name if away < glow["nearGem"] else None


def is_small(style, part):
    """Whether a glowing part counts as a spot, line, rim or point and may be brighter."""
    return part["width"] <= style["openWorlds"]["glow"]["smallWidth"][part["on"]]


def glow_seen(style, colour, small=False):
    """A light as things that glow show it in play. Large areas are darker than gems, balls and
    glass. Small ones are bright, unless their colour is near that of a gem."""
    glow = style["openWorlds"]["glow"]
    bright = small and not near_gem(style, colour)
    return _light_at(style, colour, glow["smallLight" if bright else "largeLight"])


def gap_ring(style, world):
    """The colour of the ring at the opening of a gap pane: the first light of the world that is
    not near a gem, or else the main light mixed with white."""
    for name in ("light", "second"):
        if not near_gem(style, world[name]):
            return glow_seen(style, world[name], True)
    return between(_light_at(style, world["light"], 0.8), "#FFFFFF",
                   style["openWorlds"]["glow"]["gapRingWhite"])


def _added(under, light, share):
    return hexed(a + share * b for a, b in zip(rgb(under), rgb(light)))


def behind(style, world, room=None):
    """Every colour of a larger area that can be behind a gem, a ball or glass in play. A room
    dims large areas and halos, not small things."""
    glow = style["openWorlds"]["glow"]
    grounds, lights, halos = [world["groundColour"], world["groundColour2"]], [], []
    # The thing that glows hides the bright middle of its halo.
    shows = glow["haloPeak"][1] * (1 - glow["haloCovered"]) ** 2
    for name, share in (("light", "glow"), ("second", "second")):
        dimmed = room[share] if room else 1
        lights.append(between(world["haze"], glow_seen(style, world[name]), dimmed))
        halos += [_added(ground, glow_seen(style, world[name], True), shows * dimmed)
                  for ground in grounds]
    return [*grounds, world["haze"], *lights, *halos]


def open_stand_out(style, world, room=None, small=False):
    """The smallest distance of glass, each gem, each power-up and the ball from all of that, or
    from the small bright things."""
    things = {"glass": ("glass", style["glass"]["glass"]["edgeColour"]),
              **{name: ("gems", gem["colour"]) for name, gem in style["gems"].items()},
              **{name: ("ball" if name == "ball" else "powerUps", item["colour"])
                 for name, item in style["items"].items()}}
    seen = ([glow_seen(style, world[name], True) for name in ("light", "second")] if small
            else behind(style, world, room))
    return {name: (group, min(distance(colour, other) for other in seen))
            for name, (group, colour) in things.items()}


def faint_before(style, colour):
    """The things that do not stand out enough before a large area of this colour, each with its
    distance and the limit."""
    limits = style["openWorlds"]["standOut"]
    things = [("glass", "glass", style["glass"]["glass"]["edgeColour"]),
              *((name, "gems", gem["colour"]) for name, gem in style["gems"].items()),
              *((name, "ball" if name == "ball" else "powerUps", item["colour"])
                for name, item in style["items"].items())]
    found = [(name, distance(colour, own), limits[group]) for name, group, own in things]
    return [one for one in found if one[1] < one[2]]


def open_too_faint(style, world, room=None):
    faint = []
    for small, limits in ((False, "standOut"), (True, "standOutSmall")):
        limits = style["openWorlds"][limits]
        faint += [(name, value, limits[group])
                  for name, (group, value) in open_stand_out(style, world, room, small).items()
                  if group in limits and value < limits[group]]
    return faint


def before_door(style):
    """[(thing, group in standOut, distance)] of everything that can be in front of a door, from
    the door in full light. In the game its faces are a little darker, which is further away."""
    door = style["mechanical"]["door"]["colour"]
    things = [("glass", "glass", style["glass"]["glass"]["edgeColour"]),
              *((name, "gems", gem["colour"]) for name, gem in style["gems"].items()),
              *((name, "ball" if name == "ball" else "powerUps", item["colour"])
                for name, item in style["items"].items())]
    return [(name, group, distance(door, colour)) for name, group, colour in things]


def open_rim(style, world):
    """The one gem that gets the white rim in this world, or None."""
    found = open_stand_out(style, world)
    name = min(style["gems"], key=lambda gem: found[gem][1])
    return name if found[name][1] < style["openWorlds"]["rimBelow"] else None


def open_screen(style, world):
    """The colours of the buttons and texts in an open world."""
    rules, made = style["openWorlds"]["screens"], {}
    for name in OPEN_SCREEN:
        rule = rules[name]
        _, strength, hue = oklch(world[rule["from"]])
        made[name] = from_oklch(rule["light"], min(strength * rule["strength"], rule["most"]), hue)
    return {**made, "low": rules["low"]}


def open_contrasts(style, screen):
    """(text, contrast) for each text on its fill, with white behind the fill, which is the worst
    that the game can put there."""
    rules = style["openWorlds"]["screens"]
    places = [(name, rules["fillOpacity"]) for name in ("text", "number")]
    places += [(name, rules["playOpacity"]) for name in ("text", "number", "low")]
    return [(name, contrast(screen[name], between("#FFFFFF", screen["fill"], opacity)))
            for name, opacity in places]


def endless_open(style, seed, number):
    """The open place `number`, counted from 0, in a run with this seed. The first kit gives the
    ground, its glowing thing, the frame and the buttons, a second one a landmark."""
    old, rules, worlds = style["endless"], style["openWorlds"]["endless"], list(style["worlds"])
    kits = endless_world(style, seed, number)
    run = Pcg32(seed, old["runStream"] + 2)
    gap = old["hueFromLastWorld"]
    first = oklch(style["openWorlds"]["worlds"][worlds[-1]]["light"])[2] + run.real(gap, 360 - gap)
    luck = Pcg32(seed, old["worldStream"] + 100000 + number)
    for tries in range(1, old["tries"] + 1):
        hue = (first + old["hueStep"] * number
               + luck.real(-old["hueJitter"], old["hueJitter"])) % 360
        light = from_oklch(luck.real(*rules["light"]), luck.real(*rules["strength"]), hue)
        second = from_oklch(luck.real(*rules["secondLight"]), luck.real(*rules["secondStrength"]),
                            hue + luck.pick(rules["secondTurns"]))
        level, turn = luck.real(*rules["groundLight"]), luck.pick(rules["groundTurns"])
        tint = luck.real(*rules["groundStrength"])
        look = {"light": light, "second": second,
                "groundColour": from_oklch(level, tint, hue + turn),
                "groundColour2": from_oklch(level + rules["groundStep"], tint, hue + turn + 25),
                "haze": from_oklch(luck.real(*rules["hazeLight"]),
                                   luck.real(*rules["hazeStrength"]), hue + turn)}
        if not open_too_faint(style, look):
            break
    else:
        own = style["openWorlds"]["worlds"][kits["wallKit"]]
        look = {key: own[key] for key in look}
    words = rules["names"]
    word = words[int((oklch(look["light"])[2] - old["nameHueStart"]) % 360 * len(words) / 360)]
    kit = kits["wallKit"]
    return {**look, "kit": kit, "landmarkKit": kits["guestKit"], "propKits": [
        name[:3] for name in kits["props"]], "tries": tries,
        "name": f"{word} {style['openWorlds']['worlds'][kit]['endlessName']}"}


VALUES = Path(__file__).resolve().parent / "endless_values.txt"
SHARED = [(seed, number) for seed in range(30) for number in range(4)]
SHARED += [(seed, number) for seed in (2**32 - 1, 2**31, 1767225600)
           for number in (0, 1, 23, 24, 137, 100000)]


def endless_line(style, seed, number):
    """One endless world as a line of text, for the test in Dart."""
    walls, place = endless_world(style, seed, number), endless_open(style, seed, number)
    kits = [walls["wallKit"], walls["guestKit"] or "-",
            *(name.replace("_prop_", "/") for name in walls["props"])]
    return " ".join([str(seed), str(number), *kits,
                     walls["main"], walls["dark"], walls["accent"], f"{walls['fogBrightness']:.2f}",
                     "+".join(walls["gemsNeedingRim"]) or "-", str(walls["tries"]),
                     *(place[key] for key in
                       ("light", "second", "groundColour", "groundColour2", "haze")),
                     open_rim(style, place) or "-", gap_ring(style, place), str(place["tries"]), place["name"]])


def endless_values(style, places=SHARED):
    return "".join(endless_line(style, *place) + "\n" for place in places)


def test_open(style, seeds, count):
    """Tries many seeds and returns the faults."""
    least, faults, near, texts, most = {}, [], [], [], 0
    for seed in range(seeds):
        before = {**style["openWorlds"]["worlds"]["w24"], "kit": "w24"}
        for number in range(count):
            look = endless_open(style, seed, number)
            most = max(most, look["tries"])
            for name, (_, value) in open_stand_out(style, look).items():
                least[name] = min(least.get(name, 9), value)
            faults += [(seed, number, bad) for bad in open_too_faint(style, look)]
            near.append(distance(before["light"], look["light"]))
            if (near[-1] < style["endless"]["neighbourDistance"]
                    or before["kit"] == look["kit"]):
                faults.append((seed, number, "like the world before it", round(near[-1], 3)))
            texts.append(min(c for _, c in open_contrasts(style, open_screen(style, look))))
            if texts[-1] < style["openWorlds"]["screens"]["leastContrast"]:
                faults.append((seed, number, "text", round(texts[-1], 2)))
            before = look
    print("open: least distance " + ", ".join(f"{k} {v:.3f}" for k, v in least.items()))
    print(f"open: {most} tries at most, {min(near):.3f} from the world before, "
          f"text {min(texts):.2f} at least, faults {len(faults)}", *faults[:20], sep="\n  ")
    return faults


def difference(first, second):
    """How different the colours of two worlds look: the largest of the three distances counts
    whole for the walls and a third for the dark colour and the accent."""
    return max(distance(first["main"], second["main"]), distance(first["dark"], second["dark"]) / 3,
               distance(first["accent"], second["accent"]) / 3)


def main():
    parser = argparse.ArgumentParser(prog="looks.py")
    parser.add_argument("--seeds", type=int, default=10000)
    parser.add_argument("--worlds", type=int, default=4, help="in a row, for each seed")
    parser.add_argument("--write-values", nargs="?", const=VALUES, type=Path,
                        help="write the worlds that the test in Dart compares")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else None)
    style = json.loads((Path(__file__).resolve().parents[1] / "style.json").read_text("utf-8"))
    if args.write_values:
        args.write_values.write_text(endless_values(style), "utf-8", newline="\n")
        return
    rules = style["endless"]
    least, faults, tries, neighbours, texts = {}, [], [], [], []
    palettes, shapes = [], set()
    for seed in range(args.seeds):
        before = {**style["worlds"]["w24"], "wallKit": "w24"}
        for number in range(args.worlds):
            look = endless_world(style, seed, number)
            tries.append(look["tries"])
            if look["tries"] == rules["tries"]:
                faults.append((seed, number, "used the last try"))
            for name, value in stand_out(style, look["main"], look["dark"],
                                         look["fogBrightness"]).items():
                least[name] = min(least.get(name, 9), value)
            for bad in too_faint(style, look["main"], look["dark"], look["fogBrightness"]):
                faults.append((seed, number, bad))
            gap = distance(before["main"], look["main"])
            neighbours.append(gap)
            if gap < rules["neighbourDistance"] or before["wallKit"] == look["wallKit"]:
                faults.append((seed, number, "like the world before it", round(gap, 3)))
            if len(look["gemsNeedingRim"]) > 1:
                faults.append((seed, number, "two gems need a rim"))
            worst = min(c for *_, c in text_contrasts(style, screen_colours(
                style, look["main"], look["dark"], look["accent"])))
            texts.append(worst)
            if worst < style["screens"]["leastContrast"]:
                faults.append((seed, number, "text", round(worst, 2)))
            shapes.add((look["wallKit"], look["guestKit"]))
            # A palette is new if it differs from all found so far this clearly.
            if all(difference(look, p) >= CLEARLY for p in palettes):
                palettes.append(look)
            before = look
    print(f"{args.seeds} seeds, {len(tries)} worlds")
    print("least distance from the walls: "
          + ", ".join(f"{k} {v:.3f}" for k, v in least.items()))
    print(f"tries: {sum(tries) / len(tries):.2f} on average, {max(tries)} at most")
    print(f"distance from the world before: {min(neighbours):.3f} at least")
    print(f"text contrast: {min(texts):.2f} at least")
    print(f"clearly different palettes: {len(palettes)}, wall mixes: {len(shapes)}")
    print(f"faults: {len(faults)}", *faults[:20], sep="\n  ")
    faults += test_open(style, args.seeds, args.worlds)
    sys.exit(bool(faults))


if __name__ == "__main__":
    main()
