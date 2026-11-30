"""Check the optimized archive against BetterModel and all overlays in the checkout."""

import json
from pathlib import Path
import sys
from zipfile import ZipFile


def verify(pack):
    with ZipFile(pack) as archive:
        included = set(archive.namelist())
        metadata = json.loads(archive.read("pack.mcmeta"))
        overlays = json.loads(Path("pack.mcmeta").read_bytes())["overlays"]["entries"]
        if metadata["overlays"]["entries"] != overlays or any("formats" not in entry for entry in overlays):
            raise ValueError("Archive overlay metadata is incomplete")
        for directory in ["assets/bettermodel", *(entry["directory"] for entry in overlays)]:
            expected = {p.as_posix() for p in Path(directory).rglob("*") if p.is_file()}
            missing = sorted(expected - included)
            if not expected or missing:
                raise ValueError(f"Incomplete {directory}: {len(missing)} missing, first entries: {missing[:10]}")
        corrupt = archive.testzip()
        if corrupt:
            raise ValueError(f"Failed CRC check: {corrupt}")


if __name__ == "__main__":
    verify(sys.argv[1])
