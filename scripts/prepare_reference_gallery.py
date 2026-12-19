"""Verify synthetic V1 references and prepare the committed mobile assets."""

from argparse import ArgumentParser
from collections import Counter
from hashlib import sha256
from io import BytesIO
from pathlib import Path
import json
import re

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
DATASET = ROOT / "datasets/synthetic_v1"
ASSETS = ROOT / "assets/reference_gallery"
LEVELS = ("easy", "medium", "hard", "expert")
CATEGORIES = {"animals", "botany", "food", "objects", "vehicles", "buildings", "worlds"}


def prepare():
    manifest = json.loads((DATASET / "manifest.json").read_text(encoding="utf-8"))
    if manifest["dataset"] != "synthetic_v1" or manifest["pilot"]:
        raise ValueError("Expected the full synthetic V1 manifest.")
    records = sorted(manifest["designs"], key=lambda record: LEVELS.index(record["drawing_difficulty"]))
    counts = Counter(record["drawing_difficulty"] for record in records)
    if counts != dict.fromkeys(LEVELS, 50) or len({record["id"] for record in records}) != 200:
        raise ValueError("Expected 50 unique references per difficulty and 200 IDs overall.")
    catalog = []
    files = {}
    for record in records:
        identity, difficulty = record["id"], record["drawing_difficulty"]
        title, category = record["title_tr"], record["category"]
        dims = (record["width"], record["height"])
        if not re.fullmatch(r"[a-z][a-z0-9_]*", identity) or category not in CATEGORIES or not title.strip():
            raise ValueError(f"Invalid mobile metadata for {identity}.")
        if any(type(value) is not int or value <= 0 for value in dims):
            raise ValueError(f"Invalid dimensions for {identity}.")
        relative = Path(difficulty, f"{identity}.webp")
        expected_source = Path("references", relative)
        source = DATASET / expected_source
        if record["reference_path"] != expected_source.as_posix() or not source.resolve().is_relative_to(DATASET):
            raise ValueError(f"Unexpected reference path for {identity}.")
        if not source.is_file():
            raise FileNotFoundError(
                f"{source} is missing. Run python -B tools/dataset_generator/generate.py first."
            )
        contents = source.read_bytes()
        actual_info = {"bytes": len(contents), "sha256": sha256(contents).hexdigest()}
        if actual_info != record["files"]["reference"]:
            raise ValueError(f"The reference bytes do not match the source manifest: {identity}.")
        with Image.open(BytesIO(contents)) as image:
            if image.format != "WEBP" or image.size != dims:
                raise ValueError(f"Unexpected encoding or dimensions for {identity}.")
            image.load()
        files[relative] = contents
        catalog.append({
            "id": identity,
            "titleTr": title,
            "category": category,
            "difficulty": difficulty,
            "width": dims[0],
            "height": dims[1],
            "assetPath": f"assets/reference_gallery/{relative.as_posix()}",
        })
    files[Path("catalog.json")] = (json.dumps(catalog, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
    return files


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Compare existing assets without writing files.")
    options = parser.parse_args()
    try:
        files = prepare()
        unexpected = {path.relative_to(ASSETS) for path in ASSETS.rglob("*.webp")} - files.keys()
        if unexpected:
            raise ValueError(f"Remove obsolete mobile references explicitly: {sorted(map(str, unexpected))}")
        for relative, contents in files.items():
            output = ASSETS / relative
            if not output.resolve().is_relative_to(ASSETS):
                raise ValueError(f"The output path escapes the gallery: {relative}.")
            if output.is_file() and output.read_bytes() == contents:
                continue
            if options.check:
                raise ValueError(f"The mobile asset is missing or out of sync: {relative}.")
            output.parent.mkdir(parents=True, exist_ok=True)
            output.write_bytes(contents)
    except (OSError, TypeError, KeyError, ValueError, AttributeError) as error:
        parser.exit(1, f"{error}\n")
    print(f"Verified {len(files) - 1} reference assets and catalog ({sum(map(len, files.values())):,} bytes).")


if __name__ == "__main__":
    main()
