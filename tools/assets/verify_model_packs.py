"""Validate the on-demand model manifest against the local Pages payload before distribution."""
import hashlib
import json
import re
import shutil
import subprocess
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
RESOURCES = ROOT / "Earprint/Resources"
PACKS = ROOT / "docs/site/models"


def verify_model(entry, credits):
    slug = entry["id"]
    if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", slug):
        raise ValueError(f"Invalid model ID: {slug}")
    if not (RESOURCES / "ModelArt" / f"{slug}.png").is_file():
        raise ValueError(f"Missing artwork for {slug}")
    link = urlsplit(entry["source"])
    if link.scheme != "https" or link.hostname != "sketchfab.com" or not entry["author"].strip():
        raise ValueError(f"Missing source or author for {slug}")
    if entry.get("bundled"):
        asset = RESOURCES / "Models" / (entry["bundled"] + ".usdz")
        if entry.get("sha256") or entry["bytes"] != 0:
            raise ValueError(f"Bundled model has a download: {slug}")
    else:
        digest = entry["sha256"]
        if not re.fullmatch("[a-f0-9]{64}", digest):
            raise ValueError(f"Bad hash for {slug}")
        asset = PACKS / (digest + ".usdz")
        if not 0 < asset.stat().st_size == entry["bytes"] <= 32 * 1024 * 1024:
            raise ValueError(f"Wrong size for {slug}")
        if hashlib.sha256(asset.read_bytes()).hexdigest() != digest:
            raise ValueError(f"Digest mismatch for {slug}")
        if not any(all(value in block for value in (digest, entry["title"], entry["author"], entry["source"]))
                   for block in credits):
            raise ValueError(f"Missing attribution for {slug}")
    with zipfile.ZipFile(asset) as archive:
        if archive.testzip() or not archive.namelist()[0].endswith((".usd", ".usdc", ".usda")):
            raise ValueError(f"Invalid USDZ for {slug}")
    result = subprocess.run(["usdchecker", asset], text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if result.returncode or re.search(r"warning:|error:", result.stdout, re.I):
        raise ValueError(f"{slug}: {result.stdout}")
    return entry["bytes"]


def main():
    if not shutil.which("usdchecker"):
        raise SystemExit("Install the Xcode USD tools to run usdchecker.")
    catalog = json.loads((RESOURCES / "HeadphoneModels.json").read_text())
    if not catalog or len({m["id"] for m in catalog}) != len(catalog):
        raise ValueError("Model IDs must be unique and the catalog nonempty.")
    credits = (PACKS / "credits.txt").read_text()
    if "https://creativecommons.org/licenses/by/4.0/" not in credits:
        raise ValueError("Missing CC BY 4.0 license link.")
    blocks = credits.split("\n\n")
    with ThreadPoolExecutor(max_workers=3) as executor:
        sizes = list(executor.map(lambda entry: verify_model(entry, blocks), catalog))
    print(f"Verified {len(catalog)} models, {sum(bool(n) for n in sizes)} downloads, {sum(sizes):,} bytes.")


if __name__ == "__main__":
    main()
