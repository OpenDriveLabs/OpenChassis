"""Validate a tagged build and upload only missing assets to its existing release."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

FILES = ("OpenChassis.rbxm", "OpenChassis-TelemetryDashboard.rbxm", "OpenChassis-Demo.rbxl")


def gh(*args):
    return subprocess.check_output(["gh", *args])


def digest(data):
    if not data:
        raise ValueError("Empty artifact")
    return "sha256:" + hashlib.sha256(data).hexdigest()


def synchronize(repo, tag, sha, folder, upload=False, call=gh):
    if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9.-]+)?", tag):
        raise ValueError("Unexpected tag")
    if not re.fullmatch("[0-9a-f]{40}", sha):
        raise ValueError("Expected a full release commit")
    root = f"repos/{repo}"
    expected = {name: digest((folder / name).read_bytes()) for name in FILES}

    def inspect():
        commit = json.loads(call("api", f"{root}/commits/refs/tags/{tag}"))
        if commit["sha"] != sha:
            raise ValueError("Release tag moved")
        release = json.loads(call("api", f"{root}/releases/tags/{tag}"))
        if release["tag_name"] != tag or release["draft"] or not release["published_at"]:
            raise ValueError("Expected an existing published release")
        assets = {}
        for asset in release["assets"]:
            name = asset["name"]
            if name not in expected:
                continue
            if name in assets or asset["state"] != "uploaded" or asset["digest"] != expected[name]:
                raise ValueError(f"Conflicting or incomplete artifact {name}")
            assets[name] = asset
        return release["id"], assets

    release_id, assets = inspect()
    for name in FILES:
        if name in assets:
            continue
        if not upload:
            raise ValueError(f"Missing artifact {name}")
        current_id, current = inspect()
        if current_id != release_id or name in current:
            raise ValueError("Release changed concurrently")
        call("release", "upload", tag, str(folder / name), "--repo", repo)
    current_id, assets = inspect()
    if release_id != current_id or set(assets) != set(FILES):
        raise ValueError("Incomplete release")
    for name, asset in assets.items():
        data = call("api", f"{root}/releases/assets/{asset['id']}", "-H", "Accept: application/octet-stream")
        if len(data) != asset["size"] or digest(data) != expected[name]:
            raise ValueError(f"Download verification failed for {name}")
    if inspect() != (release_id, assets):
        raise ValueError("Release changed during verification")
    return expected


if __name__ == "__main__":
    args = argparse.ArgumentParser()
    args.add_argument("--repo", required=True)
    args.add_argument("--tag", required=True)
    args.add_argument("--sha", required=True)
    args.add_argument("--folder", type=Path, default=Path.cwd())
    args.add_argument("--upload", action="store_true")
    print(json.dumps(synchronize(**vars(args.parse_args())), indent=2))
