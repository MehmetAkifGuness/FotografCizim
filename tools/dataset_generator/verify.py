"""Validate dataset structure, mask integrity and independent reproducibility."""

from argparse import ArgumentParser
from collections import Counter
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
import json

from PIL import Image

from generate import (
    CATEGORIES, DEFAULT_OUTPUT, HELD_OUT, LEVELS, PER_LEVEL,
    file_info, generate, pilot_designs, read_catalog,
)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def verify_image(output, item, role, seen_images, seen_masks):
    image_dir, extension, mode = {
        "reference": ("references", "webp", "RGB"),
        "scene": ("scenes", "webp", "RGB"),
        "mask": ("masks", "png", "L"),
    }[role]
    relative = f"{image_dir}/{item['drawing_difficulty']}/{item['id']}.{extension}"
    require(item[f"{role}_path"] == relative, f"Unexpected manifest path: {relative}")
    full_path = output / relative
    require(full_path.resolve().is_relative_to(output) and full_path.is_file(), f"Missing or unsafe path: {relative}")
    require(item["files"][role] == file_info(full_path), f"Size or hash mismatch: {relative}")
    with Image.open(full_path) as image:
        expected_format = {"webp": "WEBP", "png": "PNG"}[extension]
        require(image.format == expected_format and image.mode == mode, f"Wrong encoding: {relative}")
        require(image.size == (item["width"], item["height"]), f"Incorrect dimensions: {relative}")
        image.load()
        if role == "mask":
            require(image.getextrema() == (0, 255) and len(image.getcolors(256)) == 2,
                    f"Mask is empty, completely filled, or non-binary: {relative}")
            require(list(image.getbbox()) == item["target_bbox_xyxy"], f"Incorrect target bounds: {relative}")
        seen = seen_masks if role == "mask" else seen_images
        content = sha256(f"{mode}:{image.size}:".encode() + image.tobytes()).hexdigest()
        require(content not in seen, f"Duplicate decoded image: {relative} and {seen.get(content)}")
        seen[content] = relative
    return relative


def verify(output, pilot):
    output = output.resolve()
    manifest = json.loads((output / "manifest.json").read_text(encoding="utf-8"))
    items = manifest["designs"]
    catalog = read_catalog()
    planned = pilot_designs(catalog) if pilot else catalog
    require(manifest["dataset"] == "synthetic_v1" and manifest["pilot"] == pilot, "Unexpected dataset identity.")
    require(len(items) == len(planned), f"Expected {len(planned)} records.")
    require(len({item["id"] for item in items}) == len(items), "Duplicate design IDs.")
    require(len({item["title_tr"].casefold() for item in items}) == len(items), "Duplicate design titles.")
    seen_images = {}
    seen_masks = {}
    paths = set()
    for item, design in zip(items, planned):
        require(
            (item["id"], item["title_tr"], item["category"], item["drawing_difficulty"],
             item["segmentation_difficulty"], item["seed"], item["test_group"])
            == (design.identity, design.title, design.category, design.level, design.profile,
                design.seed, design.test_group),
            f"Metadata differs from the planned design: {design.identity}",
        )
        require(
            max(item["width"], item["height"]) == 1024 and min(item["width"], item["height"]) > 0,
            f"Wrong canvas size: {design.identity}",
        )
        require(item["source"] == f"tools/dataset_generator/art/{design.category}.art",
                f"Wrong source: {design.identity}")
        require(item["generation_method"] == "authored-vector-layers-v1" and item["license"],
                f"Missing creation or license information: {design.identity}")
        paths.update(verify_image(output, item, role, seen_images, seen_masks)
                     for role in ("reference", "scene", "mask"))

    actual = {path.relative_to(output).as_posix()
              for folder in ("references", "scenes", "masks")
              for path in (output / folder).rglob("*") if path.is_file()}
    require(paths == actual, "Unexpected or missing asset files in the generated directories.")
    contacts = ["pilot.webp"] if pilot else [f"{level}.webp" for level in LEVELS]
    for name in contacts:
        with Image.open(output / "contacts" / name) as contact:
            contact.verify()
        paths.add(f"contacts/{name}")
    if not pilot:
        require((output / "titles.md").is_file(), "The title index was not generated.")
        paths.add("titles.md")
        full_distribution = Counter((item["drawing_difficulty"], item["category"]) for item in items)
        held_out_distribution = Counter((item["drawing_difficulty"], item["category"]) for item in items
                                        if item["test_group"] == "held_out")
        require(full_distribution == {(level, category): PER_LEVEL[category] for level in LEVELS for category in CATEGORIES},
                "Uneven drawing tier/category distribution.")
        require(held_out_distribution == {(level, category): HELD_OUT[category] for level in LEVELS for category in CATEGORIES},
                "Wrong held-out distribution.")
        require(Counter(item["segmentation_difficulty"] for item in items) == dict.fromkeys(LEVELS, 50),
                "Uneven segmentation difficulty distribution.")
    paths.add("manifest.json")
    print(f"Verified {len(items)} designs, {len(seen_images)} distinct RGB assets, "
          f"{len(seen_masks)} distinct binary masks and {len(contacts)} contact sheets.")
    return paths


def verify_reproduction(output, paths, pilot):
    with TemporaryDirectory(prefix="synthetic-v1-") as directory:
        replica = Path(directory)
        generate(replica, pilot)
        for path in sorted(paths):
            require(file_info(output / path) == file_info(replica / path),
                    f"Independent reproduction mismatch: {path}")
    print(f"Independent regeneration matched SHA-256 for all {len(paths)} deliverables.")


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--pilot", action="store_true")
    parser.add_argument("--reproduce", action="store_true")
    options = parser.parse_args()
    filenames = verify(options.output, options.pilot)
    if options.reproduce:
        verify_reproduction(options.output, filenames, options.pilot)
