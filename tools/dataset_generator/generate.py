"""Produce reproducible references, scenes, and ground-truth masks."""

from argparse import ArgumentParser
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from hashlib import sha256
from itertools import repeat
from pathlib import Path
import json
import os
import random
import unicodedata

import PIL
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont, ImageOps, features

from illustration import render_artwork


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
DEFAULT_OUTPUT = ROOT / "datasets" / "synthetic_v1"
LEVELS = {"easy": "Kolay", "medium": "Orta", "hard": "Zor", "expert": "Aşırı zor"}
CATEGORIES = {
    "animals": "Hayvanlar", "botany": "Bitkiler ve çiçekler",
    "food": "Meyveler ve yiyecekler", "objects": "Günlük nesneler",
    "vehicles": "Araçlar", "buildings": "Yapılar", "worlds": "Doğa ve fantastik temalar",
}
PER_LEVEL = dict(zip(CATEGORIES, (10, 10, 7, 8, 5, 5, 5)))
HELD_OUT = dict(zip(CATEGORIES, (2, 2, 1, 2, 1, 1, 1)))
BASE_SEED = 12024000
SIZES = ((1024, 1024), (1024, 864), (864, 1024))
BACKDROPS = (
    ("#e2eee4", "#89aca5", "#5f867e"),
    ("#f8e9d3", "#cfa583", "#a87969"),
    ("#dce6f1", "#91a6c0", "#637592"),
    ("#f1e3eb", "#c49bad", "#98758c"),
    ("#e8e8cc", "#a6ad79", "#737f57"),
    ("#e1eee9", "#97adaf", "#677f8b"),
)


@dataclass(frozen=True)
class Design:
    category: str
    level: str
    identity: str
    title: str
    seed: int
    profile: str
    test_group: str


def read_catalog():
    catalog = []
    ordinals = {}
    rows = (HERE / "catalog.txt").read_text(encoding="utf-8").splitlines()
    for row in rows:
        if not row or row.startswith("#"):
            continue
        category, level, identity, title = row.split("|")
        key = (category, level)
        index = ordinals.get(key, 0)
        ordinals[key] = index + 1
        profile_index = (index + list(CATEGORIES).index(category) + list(LEVELS).index(level)) % 4
        # Select fixed holdouts inside each category/level before rendering.
        ranking = list(range(PER_LEVEL[category]))
        random.Random(f"holdout-v1:{category}:{level}").shuffle(ranking)
        group = "held_out" if index in ranking[:HELD_OUT[category]] else "development"
        catalog.append(Design(category, level, identity, title, BASE_SEED + len(catalog),
                              list(LEVELS)[profile_index], group))
    if len(catalog) != 200 or len({item.identity for item in catalog}) != len(catalog):
        raise ValueError("Expected 200 individually identified designs.")
    return catalog


def read_artwork():
    recipes = {}
    for category in CATEGORIES:
        recipe = None
        for line in (HERE / "art" / f"{category}.art").read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("@"):
                recipe = (category, line[1:])
                if recipe in recipes:
                    raise ValueError(f"Duplicate drawing recipe: {recipe}")
                recipes[recipe] = []
            elif recipe is not None:
                recipes[recipe].extend(command.strip() for command in line.split(";"))
            else:
                raise ValueError(f"Expected a drawing recipe header in {category}.art")
    return recipes


def pilot_designs(catalog):
    selection = []
    for number, level in enumerate(LEVELS):
        categories = (*list(CATEGORIES)[:4], list(CATEGORIES)[4 + number % 3])
        for category in categories:
            selection.append(next(item for item in catalog if item.level == level
                                  and item.category == category and item.test_group == "development"))
    return selection


def fit_subject(layer, size, design):
    scale = min(size[0] * .82 / layer.width, size[1] * .80 / layer.height)
    layer = layer.resize((round(layer.width * scale), round(layer.height * scale)), Image.Resampling.LANCZOS)
    shades = {"easy": 14, "medium": 24, "hard": 32, "expert": 38}
    shading = Image.linear_gradient("L").resize(layer.size).point(
        lambda value: 255 - value * shades[design.level] // 255
    )
    if design.level in {"hard", "expert"}:
        rng = random.Random(design.seed + 930)
        grain = Image.frombytes("L", (113, 113), bytes(rng.randrange(231, 256) for _ in range(113 ** 2)))
        shading = ImageChops.multiply(shading, grain.resize(layer.size, Image.Resampling.BILINEAR))
    alpha = layer.getchannel("A")
    toned = ImageChops.multiply(layer.convert("RGB"), Image.merge("RGB", (shading, shading, shading)))
    toned.putalpha(alpha)
    position = ((size[0] - layer.width) // 2, (size[1] - layer.height) // 2)
    return toned, position


def reference_background(size):
    lum = Image.linear_gradient("L").resize(size)
    return ImageOps.colorize(lum, "#fbf7ed", "#e8e4d8")


def main_fill(subject):
    sample = subject.resize((48, 48), Image.Resampling.BOX).convert("RGBA")
    histogram = {}
    for red, green, blue, alpha in sample.get_flattened_data():
        if alpha < 235:
            continue
        color = (red // 16 * 16 + 8, green // 16 * 16 + 8, blue // 16 * 16 + 8)
        histogram[color] = histogram.get(color, 0) + 1
    return max(histogram, key=histogram.get)


def scene_background(size, design, subject):
    width, height = size
    rng = random.Random(design.seed)
    profile = list(LEVELS).index(design.profile)
    top, bottom, accent = BACKDROPS[rng.randrange(len(BACKDROPS))]
    if profile >= 2:
        tone = main_fill(subject)
        # Keep the same local color family in the two challenging tiers.
        top = tuple(min(247, (channel * 4 + 224) // 5 + 15) for channel in tone)
        bottom = tuple(max(17, (channel * 7 + 104) // 8 - 18) for channel in tone)
    scene = ImageOps.colorize(Image.linear_gradient("L").resize(size), top, bottom).convert("RGBA")
    overlay = Image.new("RGBA", size)
    draw = ImageDraw.Draw(overlay)
    # Sweeping floor or horizon bands leave a recognizable, quiet setting.
    horizon = round(height * (.64 + rng.random() * .12))
    draw.polygon([(0, horizon), (width * .45, horizon - height * .075),
                  (width, horizon + height * .08), (width, height), (0, height)],
                 fill=(*Image.new("RGB", (1, 1), accent).getpixel((0, 0)), 57 + profile * 6))
    draw.ellipse((-width * .21, -height * .35, width * .56, height * .26),
                 fill=(255, 247, 225, 37 + profile * 4))
    if profile >= 1:
        for i in range(7 + profile * 4):
            x = rng.randrange(-width // 10, width)
            y = rng.randrange(-height // 12, height)
            w = rng.randrange(width // 12, width // 4)
            h = rng.randrange(height // 16, height // 5)
            color = (244, 231, 212, 33 + profile * 11) if i % 3 else (37, 47, 55, 24 + profile * 12)
            if (i + design.seed) % 3:
                draw.ellipse((x, y, x + w, y + h), fill=color)
            else:
                draw.rounded_rectangle((x, y, x + w, y + h), radius=max(2, h // 5), fill=color)
    if profile == 3:
        step = max(20, width // 29)
        for x in range(-height, width + height, step):
            draw.line((x, height, x + height // 2, 0), fill=(250, 241, 211, 49), width=2)
        for _ in range(115):
            x, y = rng.randrange(width), rng.randrange(height)
            radius = rng.randrange(2, max(3, width // 85))
            draw.ellipse((x, y, x + radius, y + radius), fill=(28, 39, 47, 58))
    return Image.alpha_composite(scene, overlay)


def compose_outputs(subject, position, size, design):
    alpha = subject.getchannel("A")
    coverage = Image.new("L", size)
    coverage.paste(alpha, position)
    mask = coverage.point([0] * 128 + [255] * 128, mode="L")
    reference = reference_background(size).convert("RGBA")
    scene = scene_background(size, design, subject)
    outline_shadow = Image.new("L", size)
    offset = 12 + list(LEVELS).index(design.profile) * 7
    outline_shadow.paste(alpha, (position[0] + offset, position[1] + offset))
    outline_shadow = outline_shadow.filter(ImageFilter.GaussianBlur(offset // 2 + 1))
    shadow = Image.new("RGBA", size, "#212936")
    shadow.putalpha(outline_shadow.point(lambda value: value * (46 + offset) // 255))
    scene.alpha_composite(shadow)
    reference.alpha_composite(subject, position)
    scene.alpha_composite(subject, position)
    return reference.convert("RGB"), scene.convert("RGB"), mask


def file_info(path):
    data = path.read_bytes()
    return {"bytes": len(data), "sha256": sha256(data).hexdigest()}


def save_design(output, design, artwork):
    size = SIZES[(design.seed + list(LEVELS).index(design.level)) % len(SIZES)]
    try:
        source = render_artwork(artwork, design.level)
    except (KeyError, ValueError) as error:
        raise ValueError(f"Invalid drawing {design.identity}: {error}") from error
    subject, position = fit_subject(source, size, design)
    reference, scene, mask = compose_outputs(subject, position, size, design)
    paths = {
        "reference": f"references/{design.level}/{design.identity}.webp",
        "scene": f"scenes/{design.level}/{design.identity}.webp",
        "mask": f"masks/{design.level}/{design.identity}.png",
    }
    for path in paths.values():
        (output / path).parent.mkdir(parents=True, exist_ok=True)
    reference.save(output / paths["reference"], quality=88, method=6)
    scene.save(output / paths["scene"], lossless=True, quality=88, method=4)
    mask.save(output / paths["mask"], optimize=True)
    return {
        "id": design.identity, "title_tr": design.title,
        "category": design.category, "drawing_difficulty": design.level,
        "segmentation_difficulty": design.profile, "width": size[0], "height": size[1],
        "reference_path": paths["reference"], "scene_path": paths["scene"], "mask_path": paths["mask"],
        "target_bbox_xyxy": list(mask.getbbox()), "seed": design.seed,
        "generation_method": "authored-vector-layers-v1",
        "source": f"tools/dataset_generator/art/{design.category}.art",
        "license": "Original project artwork; no separate redistribution license specified.",
        "test_group": design.test_group,
        "files": {name: file_info(output / path) for name, path in paths.items()},
    }


def plain_label(value):
    return unicodedata.normalize("NFKD", value.replace("ı", "i")).encode("ascii", "ignore").decode()


def contact_sheet(output, records, title, filename, columns):
    tile_width, tile_height = 198, 176
    inset, header = 20, 78
    rows = (len(records) + columns - 1) // columns
    sheet = Image.new("RGB", (columns * tile_width + inset * 2, rows * tile_height + header + inset), "#eeeee6")
    draw = ImageDraw.Draw(sheet)
    draw.rectangle((0, 0, sheet.width, header - 16), fill="#25372f")
    draw.text((inset, 14), plain_label(title), font=ImageFont.load_default(size=27), fill="#fbf6e6")
    draw.text((inset, 45), f"FOTOGRAF CIZIM  /  SYNTHETIC V1  /  {len(records)}",
              font=ImageFont.load_default(size=11), fill="#d5dfcc")
    label_font = ImageFont.load_default(size=13)
    for index, record in enumerate(records):
        x = inset + index % columns * tile_width
        y = header + index // columns * tile_height
        right = x + tile_width - 9
        draw.rounded_rectangle((x, y, right, y + tile_height - 8), radius=8, fill="#fffdf5")
        with Image.open(output / record["reference_path"]) as source:
            thumb = ImageOps.contain(source, (tile_width - 21, tile_height - 39), Image.Resampling.LANCZOS)
            sheet.paste(thumb, ((x + right - thumb.width) // 2, y + 6 + (tile_height - 39 - thumb.height) // 2))
        draw.text((x + 9, y + tile_height - 28), plain_label(record["title_tr"]),
                  font=label_font, fill="#263d32")
    output_file = output / "contacts" / filename
    output_file.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(output_file, quality=90, method=6)


def save_titles(output, records):
    lines = ["# Synthetic V1 görsel başlıkları", ""]
    for level, title in LEVELS.items():
        lines.extend([f"## {title}", ""])
        for category, category_title in CATEGORIES.items():
            names = [record["title_tr"] for record in records
                     if record["drawing_difficulty"] == level and record["category"] == category]
            lines.append(f"- **{category_title}** · {', '.join(names)}")
        lines.append("")
    (output / "titles.md").write_text("\n".join(lines), encoding="utf-8", newline="\n")


def generate(output, pilot=False):
    catalog = read_catalog()
    recipes = read_artwork()
    if set(recipes) != {(item.category, item.identity) for item in catalog}:
        raise ValueError("The artwork definitions do not match the planned catalog.")
    selection = pilot_designs(catalog) if pilot else catalog
    records = []
    artwork = [recipes[item.category, item.identity] for item in selection]
    with ThreadPoolExecutor(max_workers=min(4, os.cpu_count() or 1)) as pool:
        results = pool.map(save_design, repeat(output), selection, artwork)
        for number, record in enumerate(results, 1):
            records.append(record)
            if number % 25 == 0:
                print(f"{number}/{len(selection)} designs", flush=True)
    manifest = {
        "dataset": "synthetic_v1", "pilot": pilot, "seed_base": BASE_SEED,
        "renderer": {"pillow": PIL.__version__, "libwebp": features.version_module("webp")},
        "mask_rule": "Final target alpha >= 128 maps to 255; other pixels map to 0. Scene shadows are excluded.",
        "bbox_rule": "Integer source pixels, left/top inclusive and right/bottom exclusive.",
        "designs": records,
    }
    (output / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
                                          encoding="utf-8", newline="\n")
    if pilot:
        contact_sheet(output, records, "Kalite pilotu", "pilot.webp", 5)
    else:
        for level, title in LEVELS.items():
            contact_sheet(output, [r for r in records if r["drawing_difficulty"] == level],
                          title, f"{level}.webp", 10)
        save_titles(output, records)
    print(f"Generated {len(records)} designs in {output}")


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--pilot", action="store_true")
    options = parser.parse_args()
    if options.pilot and options.output.resolve() == DEFAULT_OUTPUT.resolve():
        parser.error("Use a separate --output directory for the pilot.")
    generate(options.output, options.pilot)
