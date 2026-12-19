"""Render the small, human-authored illustration language used by the catalog."""

from math import cos, pi, radians, sin
import re

from PIL import Image, ImageDraw


PALETTE = {
    "n": "#283648", "d": "#69483e", "t": "#a26650", "r": "#d46755",
    "p": "#da8ba1", "o": "#ee9862", "a": "#f2b777", "y": "#e9c66b",
    "i": "#d3cb76", "g": "#678859", "l": "#9cb66b", "m": "#4b9385",
    "u": "#8dc7ba", "b": "#648fac", "s": "#a2bdca", "v": "#8e82ae",
    "e": "#c1a9cb", "c": "#f4e6ca", "w": "#fff7e7", "h": "#b4a698",
}
INK = "#303943"
# These are coordinates in the drawing, independent of the output resolution.
UNITS = 128
SCALE = 12
TOKEN = re.compile(r"[MLQCZ]|-?(?:\d+(?:\.\d+)?|\.\d+)")


def _ellipse(cx, cy, rx, ry, angle=0):
    rotation = radians(angle)
    cs, sn = cos(rotation), sin(rotation)
    return [
        (cx + rx * cos(t) * cs - ry * sin(t) * sn,
         cy + rx * cos(t) * sn + ry * sin(t) * cs)
        for i in range(64) for t in (2 * pi * i / 64,)
    ]


def _curve(start, controls):
    points = [start, *controls]
    if len(points) == 3:
        def weights(t):
            return ((1 - t) ** 2, 2 * t * (1 - t), t * t)
    else:
        def weights(t):
            return ((1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3)

    return [
        tuple(sum(w * point[axis] for w, point in zip(weights(i / 20), points))
              for axis in (0, 1))
        for i in range(1, 21)
    ]


def _paths(command):
    tokens = TOKEN.findall(command)
    if re.sub(r"[\s,]", "", command) != "".join(tokens):
        raise ValueError(f"Invalid path syntax: {command}")
    paths = []
    points = []
    while tokens:
        op = tokens.pop(0)
        if op == "Z":
            paths.append((points, True))
            points = []
            continue
        count = {"M": 2, "L": 2, "Q": 4, "C": 6}[op]
        if len(tokens) < count:
            raise ValueError(f"Missing path coordinate in {command}")
        values = [float(token) for token in tokens[:count]]
        del tokens[:count]
        vertices = list(zip(values[::2], values[1::2]))
        if op == "M":
            if points:
                paths.append((points, False))
            points = vertices
        elif op == "L":
            points.extend(vertices)
        else:
            points.extend(_curve(points[-1], vertices))
    if points:
        paths.append((points, False))
    return paths


def _leaf(x, y, end_x, end_y, radius):
    dx, dy = end_x - x, end_y - y
    length = (dx * dx + dy * dy) ** 0.5
    nx, ny = -dy * radius / length, dx * radius / length
    first, last = (x, y), (end_x, end_y)
    return [
        first,
        *_curve(first, ((x + dx * .29 + nx, y + dy * .29 + ny),
                        (x + dx * .75 + nx * .72, y + dy * .75 + ny * .72), last)),
        *_curve(last, ((x + dx * .75 - nx * .72, y + dy * .75 - ny * .72),
                       (x + dx * .29 - nx, y + dy * .29 - ny), first)),
    ]


def _shapes(command):
    if command[0] in "MLQCZ":
        return _paths(command)
    kind, *args = command.split()
    values = list(map(float, args))
    if kind == "e":
        return [(_ellipse(*values), True)]
    if kind == "p":
        if len(values) < 6 or len(values) % 2:
            raise ValueError(f"Invalid polygon: {command}")
        return [(list(zip(values[::2], values[1::2])), True)]
    if kind == "v":
        return [(_leaf(*values), True)]
    if kind == "r":
        left, top, right, bottom, *rounding = values
        radius = rounding[0] if rounding else 0
        points = []
        for x, y, angle in (
            (right - radius, top + radius, -90),
            (right - radius, bottom - radius, 0),
            (left + radius, bottom - radius, 90),
            (left + radius, top + radius, 180),
        ):
            for step in range(9):
                t = radians(angle + step * 90 / 8)
                points.append((x + cos(t) * radius, y + sin(t) * radius))
        return [(points, True)]
    if kind == "s":
        cx, cy, orbit, rx, ry, number, offset = values
        return [
            (_ellipse(cx + orbit * cos(radians(angle)), cy + orbit * sin(radians(angle)),
                      rx, ry, angle), True)
            for i in range(int(number)) for angle in (offset + i * 360 / number,)
        ]
    raise ValueError(f"Unknown shape command: {command}")


def _stroke(draw, points, color, width, closed):
    if len(points) < 2:
        raise ValueError("A stroke requires at least two points.")
    width = max(1, round(width * SCALE))
    if closed:
        points = [*points, points[0]]
    draw.line(points, fill=color, width=width, joint="curve")
    radius = width / 2
    for x, y in (points[0], points[-1]):
        draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=color)


def render_artwork(commands, level):
    """Return the cropped, transparent target layer before any background art."""
    layer = Image.new("RGBA", (UNITS * SCALE, UNITS * SCALE))
    draw = ImageDraw.Draw(layer)
    outlines = {"easy": 1.65, "medium": 1.28, "hard": .97, "expert": .82}
    for command in commands:
        paint, path = command.split(maxsplit=1)
        if "/" in paint:
            name, width = paint.split("/")
            stroke_color, stroke_width = PALETTE[name], float(width)
            fill = None
        elif paint == "x":
            fill, stroke_color, stroke_width = (0, 0, 0, 0), None, 0
        else:
            fill = PALETTE[paint.rstrip("!")]
            stroke_color = None if paint.endswith("!") else INK
            stroke_width = outlines[level]
        for points, closed in _shapes(path):
            pixels = [(round(x * SCALE), round(y * SCALE)) for x, y in points]
            if fill is not None:
                if not closed:
                    raise ValueError(f"Fill must be closed: {command}")
                draw.polygon(pixels, fill=fill)
            if stroke_color is not None:
                _stroke(draw, pixels, stroke_color, stroke_width, closed)
    bounds = layer.getchannel("A").getbbox()
    if bounds is None or min(bounds[:2]) < SCALE or max(bounds[2:]) > (UNITS - 1) * SCALE:
        raise ValueError("Artwork is empty or touches the edge of the drawing canvas.")
    return layer.crop(bounds)
