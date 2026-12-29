"""Verify the measured source files, without trusting generated game assets."""
import argparse
import hashlib
import json
from pathlib import Path

import rasterio

from fetch_geo import BBOX, LAYERS, GRB, DHM


def validate(root: Path):
    info = json.loads((root / "provenance.json").read_text(encoding="utf-8"))
    if info.get("bbox") != list(BBOX) or info.get("crs") != "EPSG:31370":
        raise ValueError("Wrong area or coordinate reference system")
    if set(info.get("source", [])) != {GRB, DHM}:
        raise ValueError("Unexpected measured data sources")
    expected = {f"{layer}.json.gz" for layer in LAYERS} | {"dtm.tif", "dsm.tif"}
    for name in sorted(expected):
        recorded = info.get("sha256", {}).get(name)
        with (root / name).open("rb") as stream:
            actual = hashlib.file_digest(stream, "sha256").hexdigest()
        if recorded != actual:
            raise ValueError(f"Missing or mismatching SHA-256: {name}")
    for name in ("dtm.tif", "dsm.tif"):
        with rasterio.open(root / name) as ds:
            if (ds.crs.to_epsg() != 31370 or tuple(ds.bounds) != BBOX
                    or ds.res != (1., 1.) or (ds.width, ds.height) != (3800, 3800)):
                raise ValueError(f"Incorrect raster geometry: {name}")
    print(f"MEASURED SOURCE PASS: {len(expected)} hashed files, 3800 x 3800 m, 1 m DEM")


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("root", type=Path)
    validate(p.parse_args().root)
