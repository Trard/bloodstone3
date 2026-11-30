#!/usr/bin/env python3
"""Forced SSH command on rust1 for publishing immutable resource pack releases."""

import hashlib
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile


def digest(path):
    checksum = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            checksum.update(chunk)
    return checksum.hexdigest()


def receive(root, command, stream):
    if command == "check":
        if not root.is_dir() or not os.access(root, os.W_OK | os.X_OK):
            raise ValueError("Release directory is unavailable")
        print("Versioned release directory is ready")
        return

    match = re.fullmatch(r"publish ([A-Za-z0-9_%~-][A-Za-z0-9._%~-]*) ([a-f0-9]{64}) ([1-9][0-9]*)", command)
    if not match:
        raise ValueError("Expected a versioned pack upload")
    directory, expected_hash, size = match.groups()
    destination = root / directory
    destination.mkdir(mode=0o755, exist_ok=True)
    pack = destination / "BloodStone.zip"
    with tempfile.NamedTemporaryFile(dir=destination, prefix=".upload-") as temp:
        shutil.copyfileobj(stream, temp)
        temp.flush()
        path = Path(temp.name)
        if path.stat().st_size != int(size) or digest(path) != expected_hash:
            raise ValueError("Incomplete or corrupt upload")
        path.chmod(0o644)
        try:
            os.link(path, pack)
        except FileExistsError:
            if digest(pack) != expected_hash:
                raise ValueError("This tag already contains a different pack")
    print(f"Published {directory}/BloodStone.zip ({expected_hash})")


if __name__ == "__main__":
    try:
        receive(Path("/var/www/resources2.bloodstone.boo/public/releases"), os.environ.get("SSH_ORIGINAL_COMMAND", ""), sys.stdin.buffer)
    except (OSError, ValueError) as error:
        sys.exit(str(error))
