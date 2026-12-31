"""Puts the concept pictures of the screens together: Home, Playing, World select, Paused, Game over and
Settings in w01, Home in w14, a sheet of all of them and a sheet of the parts. Also measures them.

    python3 tools/assets/preview_screens.py --parts build/screens/parts --places build/screens/places \
        --daylight build/worlds/daylight --font Roboto-Black.ttf --out build/screens

It needs Google Chrome, which lays out the text and draws the pictures without a window. --chrome names
another place of it. Nothing of this goes into the app: the pictures show what Flutter is to draw later.
First run preview_valley.py (look plain, moment 2), preview_screen_parts.py and preview_screen_places.py.

All sizes are in dp, for a phone of 360 x 780 dp with 3 pixels for each. --check also draws Home and
Playing on a small phone of 720 x 1280 with normal text and with text of 130%.

Measured, and an error stops the script: contrast of each text with what lies behind it in the finished
picture (4.5 to 1), the size of all things to touch (48 dp), the safe area, and that no text is cut off
or leaves its plate.
"""

import argparse
import base64
import html
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
PHONE, SMALL = (360, 780, 3), (360, 640, 2)
SAFE_TOP, SAFE_BOTTOM = 34, 24  # A camera hole and the bar for gestures.
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

# plate: upper and lower colour. The rest are single colours.
THEMES = {
    "w01": {"plate": ("#F6FAFE", "#DCE9F6"), "lip": "#A9C3DD", "ink": "#10263B", "quiet": "#38506A",
            "line": "#0E2233", "gold": "#F5B52E", "goldLip": "#B97A10", "off": "#B4C6D8", "sign": "#FFF6E3",
            "veil": "#BCD6EE", "track": "#C7D8E8"},
    "w14": {"plate": ("#F3E9F7", "#D5C6EA"), "lip": "#9C86C4", "ink": "#26123F", "quiet": "#4B3569",
            "line": "#150C2E", "gold": "#F5B52E", "goldLip": "#B97A10", "off": "#B4A6CE", "sign": "#3A1238",
            "veil": "#3A2654", "track": "#C9BADF"}}

CSS = """
@font-face { font-family: Bold; src: url(FONT); }
* { box-sizing: border-box; margin: 0; padding: 0; }
html, body { width: 100%; height: 100%; overflow: hidden; }
body { font-family: Bold; color: var(--ink); -webkit-font-smoothing: antialiased; }
.screen { position: absolute; overflow: hidden; }
.behind { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; object-position: 50% 46%; }
.veil { position: absolute; inset: 0; background: var(--veil); }
.at { position: absolute; }
/* Letters with round corners: the outline of the same colour is drawn with round joins. */
.t { font-size: calc(var(--s) * var(--grow) * 1px); line-height: 1.12; white-space: nowrap; display: inline-block;
     -webkit-text-stroke: 0.045em currentColor; stroke-linejoin: round; paint-order: stroke fill; letter-spacing: 0.025em; }
.quiet { color: var(--quiet); }
.plate { position: absolute; border: 2.5px solid var(--line); border-radius: 22px;
     background: linear-gradient(115deg, #fff0 34%, #ffffffa0 35%, #ffffffa0 44%, #fff0 45%, #fff0 49%, #ffffff80 50%,
       #ffffff80 53%, #fff0 54%), linear-gradient(var(--plateA), var(--plateB));
     box-shadow: inset 0 0 0 2px #ffffffd0, inset 0 0 14px 3px #ffffff90, 0 5px 10px #1c2f5a52; }
.button { display: flex; align-items: center; justify-content: center; gap: 8px; border-radius: 18px;
     box-shadow: inset 0 0 0 2px #ffffffd0, inset 0 -5px 0 1px var(--lip), 0 5px 9px #1c2f5a52; padding: 1px 12px 5px; }
.round { border-radius: 50%; padding: 3px 0 4px; }
.gold { background: linear-gradient(#FFD766, var(--gold)); box-shadow: inset 0 0 0 2px #fff3c4d0,
     inset 0 -4px 0 1px var(--goldLip), 0 4px 8px #1c2f5a52; }
.pressed { transform: translateY(3px) scale(1.04, 0.92); filter: brightness(0.93); }
.pressed.button { box-shadow: inset 0 0 0 2px #ffffffd0, inset 0 -2px 0 1px var(--lip), 0 1px 3px #1c2f5a70; }
.icon { display: inline-block; background: currentColor; -webkit-mask-size: contain; mask-size: contain; flex: none; }
/* As if the lines of the icons were 20 instead of 14 of their 192 pixels, to go with the thick letters. */
.bold { filter: drop-shadow(0.4px 0.4px 0 var(--ic)) drop-shadow(-0.4px -0.4px 0 var(--ic)); display: inline-flex; flex: none; }
.cap { position: absolute; pointer-events: none; border-style: solid; border-color: transparent; }
.sign { position: absolute; border-style: solid; border-color: transparent; border-width: 0 84px; height: 136px; }
.sign > div { position: absolute; left: -44px; right: -44px; top: 42px; height: 68px; display: flex; align-items: center;
     justify-content: center; gap: 10px; color: var(--sign); }
.row { display: flex; align-items: center; min-height: 56px; padding: 0 14px; gap: 12px; }
.row + .row { border-top: 1.5px solid #7d9cd355; }
.row .grow { flex: 1; }
.switch { position: relative; width: 56px; height: 32px; border-radius: 16px; border: 2.5px solid var(--line); flex: none;
     background: var(--off); box-shadow: inset 0 3px 4px #0e223340; }
.switch i { position: absolute; top: 1.5px; left: 2px; width: 24px; height: 24px; border-radius: 50%;
     border: 2.5px solid var(--line); background: linear-gradient(#fff, #cfdeec); }
.switch.on { background: linear-gradient(#FFC93F, var(--gold)); }
.switch.on i { left: 25px; }
.choice { display: flex; border: 2.5px solid var(--line); border-radius: 16px; overflow: hidden; background: var(--track); }
.choice > div { flex: 1; min-height: 48px; display: flex; align-items: center; justify-content: center; }
.choice > div + div { border-left: 2px solid var(--line); }
.choice .on { background: linear-gradient(#FFD766, var(--gold)); }
.dot { width: 9px; height: 9px; border-radius: 50%; border: 2px solid var(--line); background: #ffffff90; }
.dot.on { background: var(--line); }
"""

CHECK = """
<pre id="found"></pre><script>
document.fonts.ready.then(() => {
  const box = e => { const r = e.getBoundingClientRect(); return [r.left, r.top, r.right, r.bottom]; };
  const out = {texts: [], taps: [], cut: []};
  for (const e of document.querySelectorAll('.t')) {
    const c = getComputedStyle(e).color.match(/[0-9.]+/g).slice(0, 3).map(Number), b = box(e);
    out.texts.push({text: e.textContent, box: b, colour: c, size: parseFloat(getComputedStyle(e).fontSize)});
    let p = e.closest('.fits'), q = p && box(p);
    if (!p) out.cut.push(e.textContent + ': on no plate');
    else if (b[0] < q[0] + 3 || b[1] < q[1] || b[2] > q[2] - 3 || b[3] > q[3]) out.cut.push(e.textContent);
    for (const o of document.querySelectorAll('.t')) if (o !== e) {
      const r = box(o); if (b[0] < r[2] && r[0] < b[2] && b[1] + 2 < r[3] && r[1] + 2 < b[3]) out.cut.push(e.textContent + ' x ' + o.textContent);
    }
  }
  for (const e of document.querySelectorAll('.tap')) out.taps.push({name: e.dataset.name || e.textContent.trim(), box: box(e)});
  document.getElementById('found').textContent = JSON.stringify(out);
});</script>
"""

MEASURE = """<!DOCTYPE html><pre id="found"></pre><script>
const texts = TEXTS, scale = SCALE, img = new Image();
const line = v => { v /= 255; return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); };
const light = (r, g, b) => 0.2126 * line(r) + 0.7152 * line(g) + 0.0722 * line(b);
img.onload = () => {
  const c = document.createElement('canvas'); c.width = img.naturalWidth; c.height = img.naturalHeight;
  const g = c.getContext('2d', {willReadFrequently: true}); g.drawImage(img, 0, 0);
  document.getElementById('found').textContent = JSON.stringify(texts.map(t => {
    const [a, b, x, y] = t.box.map(v => Math.round(v * scale));
    const d = g.getImageData(a, b, x - a, y - b).data, own = light(...t.colour);
    let least = 99;
    for (let i = 0; i < d.length; i += 4) {
      const l = light(d[i], d[i + 1], d[i + 2]);
      least = Math.min(least, (Math.max(l, own) + 0.05) / (Math.min(l, own) + 0.05));
    }
    return {text: t.text, least: Math.round(least * 100) / 100, size: t.size};
  }));
}; img.src = 'PICTURE';</script>"""


class Draw:
    """The parts of a screen as HTML."""

    def __init__(self, folders, world):
        self.folders, self.world = folders, world

    def file(self, kind, name):
        return (self.folders[kind] / name).resolve().as_uri()

    def text(self, words, size, more="", quiet=False):
        return (f'<span class="t{" quiet" if quiet else ""}" style="--s:{size};{more}">'
                f'{html.escape(words)}</span>')

    def icon(self, name, size, more=""):
        url = self.file("ui", f"ui_{name}_01.png")
        return (f'<span class="bold" style="--ic:currentColor"><span class="icon" style="width:{size}px;height:{size}px;-webkit-mask-image:url({url});'
                f'mask-image:url({url});{more}"></span></span>')

    def picture(self, kind, name, x, y, wide, more=""):
        return f'<img class="at" src="{self.file(kind, name)}" style="left:{x}px;top:{y}px;width:{wide}px;{more}">'

    def cap(self, x, y, wide, name="cap"):
        """Snow or paper on the upper edge of something wide dp wide that begins at (x, y)."""
        url = self.file("parts", f"{self.world}_{name}.png")
        ends, high, over, up = (45, 40, 11, 21) if name == "cap" else (70, 52, 13, 27)
        return (f'<div class="cap" style="left:{x - over}px;top:{y - up}px;width:{wide + 2 * over}px;height:{high}px;'
                f'border-width:0 {ends}px;border-image:url({url}) 0 {ends * 3} 0 {ends * 3} fill / 0 {ends}px stretch"></div>')

    def quiet(self, x, y, wide, high, icon, words, size=17, more="", cap=True):
        """A pale button with a sign and a word, and snow on it."""
        return (f'<div class="tap" data-name="{words}" style="position:absolute;left:{x}px;top:{y}px;width:{wide}px;'
                f'height:{high}px;{more}"><div class="plate button fits" style="inset:0">{self.icon(icon, 24)}'
                f'{self.text(words, size)}</div>{self.cap(0, 0, wide) if cap else ""}</div>')

    def round(self, x, y, size, icon, name, gold=False, more="", inner=""):
        url = self.file("parts", f"{self.world}_cap_round.png")
        k = size / 56
        return (f'<div class="tap" data-name="{name}" style="position:absolute;left:{x}px;top:{y}px;width:{size}px;'
                f'height:{size}px;{more}">{inner}<div class="plate button round{" gold" if gold else ""}" '
                f'style="inset:0">{self.icon(icon, round(size * 0.5))}</div>'
                f'<img src="{url}" style="position:absolute;left:{-8 * k:.1f}px;top:{-21 * k:.1f}px;'
                f'width:{72 * k:.1f}px"></div>')

    def sign(self, middle, y, wide, words, icon=None, size=30, pressed=False):
        """The main button. wide is that of the sign itself, without its shadow. y is its upper edge
        with the snow."""
        url = self.file("parts", f"{self.world}_sign.png")
        whole = wide + 28
        return (f'<div class="sign tap fits{" pressed" if pressed else ""}" data-name="{words}" style="'
                f'left:{middle - whole / 2}px;top:{y}px;width:{whole}px;border-image:url({url}) 0 252 0 252 fill / 0 84px '
                f'stretch"><div>{self.icon(icon, 30) if icon else ""}{self.text(words, size)}</div></div>')

    def plate(self, x, y, wide, high, inside, more="", kind=""):
        size = f"height:{high}px;" if high else ""
        return (f'<div class="plate fits {kind}" style="left:{x}px;top:{y}px;width:{wide}px;{size}{more}">'
                f'{inside}</div>')

    def switch(self, on):
        return f'<span class="switch{" on" if on else ""}"><i></i></span>'

    def balls(self, x, y, count, size=30):
        """The counter: a ball and a number. It grows with the number."""
        return (f'<div class="plate fits" style="left:{x}px;top:{y}px;height:52px;border-radius:26px;display:flex;'
                f'align-items:center;padding:0 14px 0 47px">{self.picture("parts", "ball.png", 4, 3.5, 40)}'
                f'{self.text(count, size)}</div>')


def ems(number):
    """About how wide a number is, as a share of its size."""
    return sum({",": 0.3, " ": 0.27, "m": 0.93}.get(c, 0.6) + 0.025 for c in number)


def home(d, wide, high, grow, best):
    small = high < 700
    name = 250 if small else 322
    top = SAFE_TOP - (4 if small else 0)
    below = top + name * 190 / 330 + (0 if small else 2)
    foot = high - SAFE_BOTTOM - 10
    words = d.icon("best", 24, "color:#C98A12;margin-top:-2px") + d.text("Best distance", 16) + d.text(best, 20)
    side = (wide - 32 - 14) / 2
    return "".join((
        f'<img class="behind" src="{d.file("places", d.world + "_home.png")}">',
        d.picture("parts", f"{d.world}_name.png", (wide - name) / 2, top, name),
        f'<div class="at" style="left:0;right:0;top:{below}px;display:flex;justify-content:center">'
        f'<div class="plate fits" style="position:relative;display:flex;align-items:center;gap:8px;padding:0 16px;'
        f'min-height:44px;border-radius:22px">{words}</div></div>',
        d.sign(wide / 2, foot - 56 - 18 - 122, 272, "Play", "play", 34),
        d.quiet(16, foot - 54, side, 54, "worlds", "Worlds"),
        d.quiet(30 + side, foot - 54, side, 54, "settings", "Settings")))


def playing(d, wide, high, grow, balls="37", distance="386 m"):
    top = SAFE_TOP + 8
    dots = "".join(f'<span class="dot{" on" if n < 5 else ""}"></span>' for n in range(8))
    parts = [f'<img class="behind" src="{d.file("daylight", "w01_plain_2.png")}">']
    parts.append(flight(d, 0.60 * wide, 0.325 * high, 34, top + 34))
    # The distance is in the middle of the screen as long as it fits there. If not, it moves over. Large
    # text makes the two counters grow by 15% at most, and a long distance only as far as there is room.
    count = 30 * min(grow, 1.15)
    room = wide - 24 - 52 - 12 - 29 - (66 + count * 0.625 * len(balls))
    away = min(22 * grow, room / ems(distance))
    parts += [
        f'<div class="at" style="left:12px;right:12px;top:{top}px;display:grid;grid-template-columns:minmax(max-content,1fr) auto '
        f'minmax(52px,1fr);gap:6px;height:52px"><div style="justify-self:start;position:relative">'
        + d.balls(0, 0, balls, count / grow).replace('class="plate fits" style="left:0px;top:0px;', 'class="plate fits" style="position:relative;')
        + f'</div><div class="plate fits" style="position:relative;display:flex;align-items:center;padding:0 12px;height:52px;'
        f'border-radius:26px">{d.text(distance, away / grow)}</div></div>',
        f'<div class="at" style="left:0;right:0;top:{top + 59}px;display:flex;justify-content:center">'
        f'<div class="plate gold fits" style="position:relative;display:flex;align-items:center;gap:8px;padding:2px 13px 6px;'
        f'min-height:34px;border-radius:17px">{d.text("Combo ×2", 16)}<span style="display:flex;gap:3px">{dots}</span>'
        f'</div></div>',
        d.round(wide - 12 - 52, top, 52, "pause", "Pause"),
        d.round(wide - 16 - 72, high - SAFE_BOTTOM - 16 - 72, 72, "feather", "Use Feather", True)]
    return "".join(parts)


def flight(d, x0, y0, x1, y1):
    """A gem on its way to the counter, with where it was before, and a few sparkles."""
    out, bend = [], (x1 + 0.10 * (x0 - x1), y0 - 0.2 * (y0 - y1))
    for t, size, clear in ((0.0, 30, 0.25), (0.22, 28, 0.40), (0.44, 26, 0.62), (0.72, 28, 1.0)):
        x = (1 - t) ** 2 * x0 + 2 * t * (1 - t) * bend[0] + t * t * x1
        y = (1 - t) ** 2 * y0 + 2 * t * (1 - t) * bend[1] + t * t * y1
        out.append(d.picture("parts", "gem.png", x - size / 2, y - size / 2, size,
                             f"opacity:{clear};transform:rotate({round(t * 200)}deg)"))
        for n in range(2):
            a, r = 2.4 * n + t * 9, 15 + 5 * n
            out.append(sparkle(x + r * (0.8 if n else -0.7), y + r * (0.7 if a % 2 > 1 else -0.8), 9 - 2 * n, clear))
    return "".join(out)


def sparkle(x, y, size, clear=1.0):
    return (f'<svg class="at" style="left:{x - size}px;top:{y - size}px;opacity:{clear}" width="{2 * size}" '
            f'height="{2 * size}" viewBox="-10 -10 20 20"><path d="M0-9 2-2 9 0 2 2 0 9-2 2-9 0-2-2Z" fill="#FFE9A0" '
            f'stroke="#0E2233" stroke-width="1.4" stroke-linejoin="round"/></svg>')


WORLDS = (("w01", "Pine Village", "from 0 m", True), ("w02", "Moss Valley", "from 720 m", True),
          ("w03", "Lantern Lake", "from 1,548 m", True), ("w04", "Gull Cliffs", "from 2,484 m", False),
          ("w05", "Ember Fields", "from 3,528 m", False))


def world_select(d, wide, high, grow, worlds=None):
    size, gap = 104, 124
    first = high - SAFE_BOTTOM - 18 - size / 2
    middles = [(20 + size / 2 if n % 2 == 0 else wide - 20 - size / 2, first - n * gap) for n in range(len(WORLDS))]
    points = [(wide * 0.5, high + 30), *middles, (wide * 0.5, -40)]
    way = f"M{points[0][0]},{points[0][1]}"
    for (a, b), (x, y) in zip(points, points[1:]):
        way += f" C{a},{(b + y) / 2} {x},{(b + y) / 2} {x},{y}"
    parts = [
        f'<img class="behind" src="{d.file("places", "w01_home.png")}">',
        '<div class="veil" style="background:linear-gradient(#DCEAF6F2 0 26%, #D6E6F5D8 42%, #C9DDF199 100%)"></div>',
        f'<svg class="at" style="inset:0" width="{wide}" height="{high}" fill="none" stroke-linecap="round">'
        f'<path d="{way}" stroke="#7D9CD3" stroke-width="40" transform="translate(0 4)" opacity=".75"/>'
        f'<path d="{way}" stroke="#FFFFFF" stroke-width="37"/>'
        f'<path d="{way}" stroke="#C9D9EE" stroke-width="21"/>'
        f'<path d="{way}" stroke="#8FA9D6" stroke-width="5" stroke-dasharray="1 13"/></svg>']
    for n, ((key, name, start, is_open), (x, y)) in enumerate(zip(worlds or WORLDS, middles)):
        picture = d.file("places", "w01_home.png" if key == "w01" else f"{key}_small.png")
        here = key == "w01"
        ring = "0 0 0 4px var(--gold), 0 0 0 6.5px var(--line)" if here else "0 0 0 3.5px #fff, 0 0 0 6px var(--line)"
        look = "" if is_open else "filter:grayscale(.6);opacity:.30;"
        place = "background-size:330%;background-position:100% 61.5%" if here else "background-size:112%;background-position:50% 60%"
        lock = "" if is_open else (f'<div class="at" style="inset:0;display:flex;align-items:center;justify-content:center">'
                                   f'{d.icon("lock", 46, "color:var(--ink)")}</div>')
        words = d.text(name, 18) + "<br>" + (d.text(start, 14, "margin-top:3px", True) if is_open
                                            else d.text(f"Locked, {start}", 14, "margin-top:3px", True))
        left, plate = n % 2 == 0, wide - 40 - size - 6
        px = x + size / 2 + 6 if left else 20
        parts.append(
            f'<div class="tap" data-name="{name}" style="position:absolute;left:14px;width:{wide - 28}px;top:{y - 52}px;height:104px">'
            f'</div><div class="plate fits" style="left:{px}px;top:{y - 32}px;width:{plate}px;height:64px;padding:9px 16px;'
            f'text-align:{"left" if left else "right"}">{words}</div>'
            f'<div class="at" style="left:{x - 45}px;top:{y - 45}px;width:90px;height:90px;border-radius:50%;box-shadow:{ring},'
            f' 0 9px 14px #1c2f5a80;background:#DCE9F6"><div style="position:absolute;inset:0;border-radius:50%;'
            f'background-image:url({picture});{place};{look}"></div>{lock}</div>')
        if here:  # Where the last run ended.
            parts.append(d.picture("parts", "ball.png", x + 14, y + 16, 38))
        if is_open:
            url, k = d.file("parts", f"{d.world}_cap_round.png"), 1.76
            parts.append(f'<img class="at" src="{url}" style="left:{x - 36 * k}px;top:{y - 49 * k}px;width:{72 * k}px">')
    top = SAFE_TOP + 8
    parts += [
        '<div class="at" style="left:0;right:0;top:0;height:128px;background:linear-gradient(#DCEAF6 70%,#DCEAF600)"></div>',
        d.round(12, top, 52, "back", "Back"),
        d.plate(76, top, wide - 88, 0, d.text("World select", 22) + "<br>"
                + d.text("Runs from here do not count", 13, "margin-top:2px", True) + "<br>"
                + d.text("for your best distance", 13, "", True), "padding:8px 16px 9px")]
    return "".join(parts)


def state(d, icon, name, on, x):
    """A round switch with a word and its state."""
    return (f'<div class="at tap" data-name="{name}" style="left:{x}px;top:0;width:92px;height:104px;text-align:center">'
            f'<div class="plate button round{" gold" if on else ""}" style="left:20px;top:0;width:52px;height:52px;'
            f'{"" if on else "background:var(--off);"}">{d.icon(icon, 27, "" if on else "opacity:.75")}</div>'
            f'<div style="position:absolute;left:0;right:0;top:58px">{d.text(name, 14)}<br>'
            f'{d.text("On" if on else "Off", 14, "margin-top:2px", True)}</div></div>')


def paused(d, wide, high, grow):
    tall, x = 432, 16
    y = (high - tall) / 2 + 14
    inner = wide - 2 * x
    pill = (inner - 5 - 28 - 12) / 2
    inside = "".join((
        f'<div style="text-align:center;margin-top:31px">{d.text("Paused", 30)}</div>',
        d.sign(inner / 2 - 2.5, 74, 262, "Resume", "play", 29),
        d.quiet(14, 226, pill, 52, "restart", "Restart", 16),
        d.quiet(26 + pill, 226, pill, 52, "home", "Home", 16),
        f'<div class="at" style="left:18px;right:18px;top:299px;height:2px;border-radius:1px;background:#7d9cd366"></div>',
        '<div class="at" style="left:14px;top:315px">', state(d, "music", "Music", True, 0),
        state(d, "sound", "Sound", True, 101), state(d, "vibration", "Vibration", False, 202), "</div>"))
    return "".join((
        f'<img class="behind" src="{d.file("daylight", "w01_plain_2.png")}">', '<div class="veil" style="opacity:.42"></div>',
        d.plate(x, y, inner, tall, inside, "border-radius:28px"), d.cap(x, y + 3, inner, "cap_wide")))


def game_over(d, wide, high, grow, distance="612 m", best="1,684 m", world="Pine Village"):
    x, y, tall = 16, 124, 316
    inner = wide - 2 * x

    def line(top, icon, words, value):
        return (f'<div class="at" style="left:18px;right:18px;top:{top}px;height:50px;display:flex;align-items:center;gap:9px">'
                f'{d.icon(icon, 26, "color:#B97A10")}{d.text(words, 15, "", True)}<span style="flex:1"></span>'
                f'{d.text(value, 18)}</div>')
    inside = "".join((
        f'<div style="text-align:center;margin-top:34px">{d.text("Game over", 26)}</div>',
        f'<div style="text-align:center;margin-top:14px">{d.text("Distance", 15, "", True)}</div>',
        f'<div style="text-align:center;margin-top:-2px">{d.text(distance, min(72, (inner - 36) / ems(distance)))}</div>',
        '<div class="at" style="left:18px;right:18px;top:196px;height:2px;background:#7d9cd366"></div>',
        line(200, "best", "Best distance", best),
        '<div class="at" style="left:18px;right:18px;top:251px;height:2px;background:#7d9cd366"></div>',
        line(254, "worlds", "World", world)))
    foot, side = high - SAFE_BOTTOM - 10, (wide - 32 - 14) / 2
    return "".join((
        f'<img class="behind" src="{d.file("daylight", "w01_plain_1.png")}">', '<div class="veil" style="opacity:.42"></div>',
        d.plate(x, y, inner, tall, inside, "border-radius:28px"), d.cap(x, y + 3, inner, "cap_wide"),
        d.sign(wide / 2, foot - 56 - 18 - 122, 290, "Play again", "restart", 30),
        d.quiet(16, foot - 54, side, 54, "home", "Home"), d.quiet(30 + side, foot - 54, side, 54, "settings", "Settings")))


def settings(d, wide, high, grow):
    inner, top = wide - 32, SAFE_TOP + 8

    def row(name, on):
        return (f'<div class="row tap" data-name="{name}">{d.text(name, 17)}<span class="grow"></span>'
                f'{d.text("On" if on else "Off", 14, "", True)}{d.switch(on)}</div>')
    choice = "".join(f'<div class="tap{" on" if n == 1 else ""}" data-name="Effects {name}">{d.text(name, 15)}</div>'
                     for n, name in enumerate(("Low", "Medium", "High")))
    first = row("Music", True) + row("Sound", True) + row("Vibration", True)
    second = (f'<div style="padding:11px 14px 12px">{d.text("Effects quality", 17)}'
              f'<div class="choice" style="margin-top:7px">{choice}</div></div>'
              f'<div class="row tap" data-name="Single effects" style="border-top:1.5px solid #7d9cd355">'
              f'{d.text("Single effects", 17)}<span class="grow"></span>{d.icon("back", 22, "transform:scaleX(-1)")}</div>'
              + row("Shake", True) + row("Flashes", True) + row("Reduced motion", False))
    side = (inner - 14) / 2
    y1, y2 = top + 76, top + 76 + 189 + 25
    y3 = y2 + 346 + 10
    return "".join((
        f'<img class="behind" src="{d.file("places", "w01_home.png")}">', '<div class="veil" style="opacity:.55"></div>',
        d.round(12, top, 52, "back", "Back"),
        d.plate(76, top + 2, 160, 48, d.text("Settings", 24), "padding:8px 18px;border-radius:24px"),
        d.plate(16, y1, inner, 0, first, "padding-top:14px"), d.cap(16, y1 + 3, inner, "cap_wide"),
        d.plate(16, y2, inner, 0, second, "padding-top:14px"), d.cap(16, y2 + 3, inner, "cap_wide"),
        d.quiet(16, y3, side, 50, "privacy", "Privacy", 16, cap=False),
        d.quiet(30 + side, y3, side, 50, "credits", "Credits", 16, cap=False)))


SCREENS = {
    "w01_home": ("w01", lambda d, *a: home(d, *a, "1,684 m")), "w01_playing": ("w01", playing),
    "w01_world_select": ("w01", world_select), "w01_paused": ("w01", paused),
    "w01_game_over": ("w01", game_over), "w01_settings": ("w01", settings),
    "w01_playing_longest": ("w01", lambda d, *a: playing(d, *a, "104", "38,124 m")),
    "w01_game_over_longest": ("w01", lambda d, *a: game_over(d, *a, "38,124 m", "38,124 m", "Lagoon Lanterns")),
    "w01_world_select_longest": ("w01", lambda d, *a: world_select(d, *a, [
        (key, "Clockwork Drop", "from 38,124 m", is_open) for key, _, _, is_open in WORLDS])),
    "w14_home": ("w14", lambda d, *a: home(d, *a, "17,240 m"))}


def parts_sheet(d, night):
    """All parts with their names, in both worlds."""
    def label(x, y, words):
        return f'<div class="at fits" style="left:{x - 4}px;top:{y}px;padding:0 6px">{d.text(words, 13)}</div>'

    def column(one, x, name):
        ink = "#FFFFFF" if one.world == "w14" else "#10263B"
        def tag(y, words, dx=0):  # noqa: E306
            return (f'<div class="at" style="left:{x + 24 + dx}px;top:{y}px;color:{ink};font-size:13px">{words}</div>')
        behind = "#2A1F58" if one.world == "w14" else "linear-gradient(#8FBEE9,#DCE9F6)"
        colours = "".join(f"--{k}:{v};" for k, v in flat(THEMES[one.world]).items())
        return "".join((
            f'<div class="at" style="left:{x}px;top:0;width:620px;height:1150px;background:{behind}"></div>'
            f'<div style="{colours}color:var(--ink)">',
            f'<div class="at" style="left:{x + 24}px;top:20px;color:{ink};font-size:22px">{name}</div>',
            tag(62, "Main button: normal"), one.sign(x + 162, 76, 262, "Play", "play", 34),
            tag(62, "pressed", 300), one.sign(x + 458, 76, 262, "Play", "play", 34, True),
            tag(222, "Quiet button: normal"), one.quiet(x + 24, 260, 150, 54, "settings", "Settings"),
            tag(222, "pressed", 180), f'<div class="at pressed" style="left:{x + 204}px;top:260px;width:150px;height:54px">'
            + one.quiet(0, 0, 150, 54, "settings", "Settings") + "</div>",
            tag(326, "Round button, pressed, power-up held"), one.round(x + 30, 374, 52, "pause", "Pause"),
            f'<div class="at pressed" style="left:{x + 112}px;top:374px;width:52px;height:52px">'
            + one.round(0, 0, 52, "pause", "Pause") + "</div>",
            one.round(x + 200, 370, 72, "feather", "Feather", True),
            tag(456, "Plate, with switches on and off"),
            one.plate(x + 24, 494, 328, 0, "".join(
                f'<div class="row">{one.text(n, 17)}<span class="grow"></span>{one.text(s, 14, "", True)}{one.switch(o)}</div>'
                for n, s, o in (("Sound", "On", True), ("Shake", "Off", False))), "padding-top:12px"), one.cap(x + 24, 497, 328, "cap_wide"),
            tag(644, "Ball counter: normal, 5 balls or fewer, distance"),
            one.balls(x + 24, 668, "37"),
            one.plate(x + 146, 668, 104, 52, one.picture("parts", "ball.png", 4, 3.5, 40)
                      + f'<div class="at" style="left:3px;top:2.5px;width:42px;height:42px;border:3px solid #C22234;border-radius:50%"></div>'
                      + one.text("4", 30, "position:absolute;left:52px;top:7px;color:#B3122A"), "border-radius:26px"),
            one.plate(x + 268, 668, 112, 52, one.text("386 m", 22), "border-radius:26px;padding:11px 0;text-align:center"),
            tag(744, "Combo, and a gem that flies to the counter"),
            one.plate(x + 24, 768, 200, 34, f'{one.text("Combo ×2", 16)}<span style="display:flex;gap:3px">'
                      + "".join(f'<span class="dot{" on" if n < 5 else ""}"></span>' for n in range(8)) + "</span>",
                      "display:flex;align-items:center;justify-content:center;gap:8px;border-radius:17px;padding-bottom:3px", "gold"),
            one.balls(x + 24, 824, "38"), flight(one, x + 330, 948, x + 60, 852),
            tag(978, "One choice of three"),
            f'<div class="at" style="left:{x + 24}px;top:1002px;width:328px"><div class="choice">'
            + "".join(f'<div class="{"on" if n == 1 else ""}">{one.text(t, 15)}</div>'
                      for n, t in enumerate(("Low", "Medium", "High"))) + "</div></div>",
            tag(1074, "Icons of the game now, with thicker lines"), "".join(
                f'<div class="at" style="left:{x + 24 + 42 * n}px;top:1098px;color:{ink}">{one.icon(i, 28)}</div>'
                for n, i in enumerate(("play", "restart", "home", "best", "worlds", "lock", "music", "vibration", "burst", "rain"))),
            "</div>"))
    return column(d, 0, "Snow village (w01)") + column(night, 620, "Paper town (w14)")


def flat(theme):
    return {"plateA": theme["plate"][0], "plateB": theme["plate"][1], **{k: v for k, v in theme.items() if k != "plate"}}


class Chrome:
    def __init__(self, program, folder):
        self.program, self.folder = program, folder

    def run(self, name, page, wide, high, scale, shot=None):
        path = self.folder / f"{name}.html"
        path.write_text(page, encoding="utf-8")
        args = [self.program, "--headless=new", "--disable-gpu", "--no-first-run", "--hide-scrollbars",
                "--allow-file-access-from-files", f"--user-data-dir={self.folder / 'chrome'}",
                f"--window-size={max(wide, 500)},{high}", f"--force-device-scale-factor={scale}",
                f"--screenshot={shot}" if shot else "--dump-dom", path.as_uri()]
        done = subprocess.run(args, capture_output=True, text=True, timeout=120)
        if shot and not Path(shot).exists():
            sys.exit(f"Chrome made no picture of {name}: {done.stderr[-500:]}")
        return done.stdout

    def found(self, name, page, *size):
        out = self.run(name, page, *size)
        words = html.unescape(re.search(r'<pre id="found">(.*?)</pre>', out, re.S)[1])
        if words[:1] not in "[{" or not words:
            sys.exit(f"{name}: Chrome said {words!r}")
        return json.loads(words)


def page(font, world, body, wide, high, grow=1.0, more="", behind="#000"):
    colours = "".join(f"--{k}:{v};" for k, v in flat(THEMES[world]).items())
    return (f'<!DOCTYPE html><meta charset="utf-8"><style>{CSS.replace("FONT", font.resolve().as_uri())}{more}</style>'
            f'<body style="{colours}--grow:{grow};background:{behind}"><div class="screen" style="left:0;top:0;width:{wide}px;'
            f'height:{high}px">{body}</div>')


def crop(chrome, source, target, wide, high, scale):
    """Chrome has no window under 500 dp wide, so the screen is cut out of a wider picture."""
    width, height = wide * scale, high * scale
    out = chrome.run("crop", f"""<!DOCTYPE html><pre id="found"></pre><script>
        const img = new Image(); img.onload = () => {{
        const c = document.createElement('canvas'); c.width = {width}; c.height = {height};
        c.getContext('2d').drawImage(img, 0, 0);
        document.getElementById('found').textContent = c.toDataURL('image/png').split(',')[1]; }}; img.src = '{source.as_uri()}';</script>""", 600, 400, 1)
    target.write_bytes(base64.b64decode(re.search(r'<pre id="found">(.*?)</pre>', out, re.S)[1]))


def draw(chrome, font, folders, name, size, grow, out, key):
    """One screen: its picture, and what was measured in it."""
    world, build = SCREENS[key]
    wide, high, scale = size
    body = build(Draw(folders, world), wide, high, grow)
    raw = chrome.folder / f"{name}_raw.png"
    raw.unlink(missing_ok=True)
    chrome.run(name, page(font, world, body, wide, high, grow), wide, high, scale, raw)
    crop(chrome, raw, out / f"{name}.png", wide, high, scale)
    found = chrome.found(name + "_check", page(font, world, body + CHECK, wide, high, grow), wide, high, scale)
    bare = chrome.folder / f"{name}_bare.png"
    bare.unlink(missing_ok=True)
    chrome.run(name + "_bare", page(font, world, body, wide, high, grow, ".t{visibility:hidden}"), wide, high, scale, bare)
    texts = chrome.found(name + "_measure", MEASURE.replace("PICTURE", bare.as_uri()).replace(
        "TEXTS", json.dumps(found["texts"])).replace("SCALE", str(scale)), 600, 400, 1)
    faults = [f"cut off or on no plate: {t}" for t in found["cut"]]
    faults += [f"contrast {t['least']}: {t['text']}" for t in texts if t["least"] < 4.5]
    for tap in found["taps"]:
        a, b, x, y = tap["box"]
        if x - a < 47.9 or y - b < 47.9:
            faults.append(f"small to touch: {tap['name']} {x - a:.0f} x {y - b:.0f}")
        if a < 0 or x > wide or b < SAFE_TOP - 1 or y > high - SAFE_BOTTOM + 1:
            faults.append(f"outside the safe area: {tap['name']} {b:.0f} to {y:.0f}")
    least = min(texts, key=lambda t: t["least"])
    small = min(found["taps"], key=lambda t: min(t["box"][2] - t["box"][0], t["box"][3] - t["box"][1]))["box"]
    print(f"{name:32} least contrast {least['least']:5.2f} ({least['text']}), smallest text "
          f"{min(t['size'] for t in texts):.0f} dp, smallest touch {small[2] - small[0]:.0f} x {small[3] - small[1]:.0f} dp")
    for fault in faults:
        print(f"  FAULT {fault}")
    return texts, faults


def sheet(chrome, font, out):
    """All screens side by side."""
    names = (("w01_home", "Home"), ("w01_playing", "Playing"), ("w01_world_select", "World select"),
             ("w01_paused", "Paused"), ("w01_game_over", "Game over"), ("w01_settings", "Settings"),
             ("w14_home", "Home, night world (w14)"))
    cells = "".join(f'<div style="width:270px"><img src="{(out / (n + ".png")).resolve().as_uri()}" style="width:270px;'
                    f'border-radius:20px;display:block"><div style="font-size:19px;margin-top:10px">{t}</div></div>'
                    for n, t in names)
    body = f'<div style="display:flex;gap:24px;padding:28px;color:#10263B">{cells}</div>'
    path = out / "screens_sheet.png"
    path.unlink(missing_ok=True)
    chrome.run("sheet", page(font, "w01", body, 2090, 680, behind="#E9EEF4"), 2090, 680, 1.5, path)


def main():
    parser = argparse.ArgumentParser(prog="preview_screens.py")
    for name in ("parts", "places"):
        parser.add_argument(f"--{name}", type=Path, default=REPO / "build/screens" / name)
    parser.add_argument("--daylight", type=Path, default=REPO / "build/worlds/daylight")
    parser.add_argument("--font", type=Path, required=True, help="Roboto-Black.ttf of the Flutter SDK")
    parser.add_argument("--out", type=Path, default=REPO / "build/screens")
    parser.add_argument("--chrome", default=CHROME)
    parser.add_argument("--only", default="", help="names of screens, or sheets")
    parser.add_argument("--check", type=Path, help="folder for the pictures of the small phone")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    folders = {"parts": args.parts, "places": args.places, "daylight": args.daylight, "ui": REPO / "assets" / "ui"}
    folder, faults, measured = Path(tempfile.mkdtemp(prefix="screens_")), [], {}
    chrome = Chrome(args.chrome, folder)
    wanted = args.only.split(",") if args.only else [*SCREENS, "sheets"]
    for key in SCREENS:
        if key in wanted and not key.endswith("longest"):
            measured[key], more = draw(chrome, args.font, folders, key, PHONE, 1.0, args.out, key)
            faults += more
    if args.check:
        args.check.mkdir(parents=True, exist_ok=True)
        for key in ("w01_home", "w14_home", "w01_playing", "w01_playing_longest", "w01_game_over_longest",
                    "w01_world_select_longest"):
            for size, tag in ((PHONE, "phone"), (SMALL, "small")):
                for grow in (1.0, 1.3):
                    if key in ("w01_game_over_longest", "w01_world_select_longest") and (size is SMALL or grow > 1):
                        continue  # These scroll there, which a picture does not show.
                    if size is SMALL or grow > 1 or key.endswith("longest"):
                        name = f"{key}_{tag}_{round(grow * 100)}"
                        measured[name], more = draw(chrome, args.font, folders, name, size, grow, args.check, key)
                        faults += more
    if "sheets" in wanted:
        sheet(chrome, args.font, args.out)
        path = args.out / "parts_sheet.png"
        path.unlink(missing_ok=True)
        body = parts_sheet(Draw(folders, "w01"), Draw(folders, "w14"))
        chrome.run("parts", page(args.font, "w01", body, 1240, 1150), 1240, 1150, 2, path)
    if args.check:
        (args.check / "measured.json").write_text(json.dumps(measured, indent=1, ensure_ascii=False))
    shutil.rmtree(folder, ignore_errors=True)
    if faults:
        sys.exit(f"{len(faults)} faults")


if __name__ == "__main__":
    main()
