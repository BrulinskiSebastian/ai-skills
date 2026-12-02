#!/usr/bin/env python3
"""Install the personal skill collection into Codex's user skill directory."""

import argparse
import filecmp
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[1]
OWN = ROOT / "skills"
CACHE = ROOT / ".cache"
NAME = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*\Z")


def git(directory, *args):
    return subprocess.check_output(
        ["git", "-C", str(directory), "-c", "core.hooksPath=/dev/null", *args]
    )


def external_skills(source):
    url, commit = source["url"], source["commit"]
    folders = [PurePosixPath(path) for path in source["paths"]]
    if not url.startswith("https://") or not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise ValueError(f"Expected an HTTPS Git URL and a full commit SHA: {url}")
    if any(p.is_absolute() or not all(NAME.fullmatch(part) for part in p.parts)
           or not p.name for p in folders):
        raise ValueError(f"Invalid skill path in {url}")
    source_id = hashlib.sha256(url.encode()).hexdigest()[:16]
    cache = CACHE / source_id / commit
    required = [cache / folder for folder in folders]
    for path in required:
        if path.exists() and not (path / "SKILL.md").is_file():
            raise ValueError(f"Incomplete local cache. Move this directory aside and retry: {path}")
    if all((path / "SKILL.md").is_file() for path in required):
        return required

    CACHE.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=CACHE) as temporary:
        staging = Path(temporary)
        git(staging, "init", "--quiet")
        print(f"Fetching {url} at {commit[:12]}", flush=True)
        git(staging, "fetch", "--quiet", "--depth=1", "--no-tags", url, commit)
        if git(staging, "rev-parse", "FETCH_HEAD").decode().strip() != commit:
            raise ValueError(f"Fetched an unexpected Git commit from {url}")
        for folder in folders:
            entries = git(staging, "ls-tree", "-r", "-z", commit, "--", str(folder))
            target = staging / "files" / folder
            for entry in entries.split(b"\0"):
                if not entry:
                    continue
                header, name = entry.split(b"\t", 1)
                mode, kind, oid = header.decode().split()
                if kind != "blob" or mode not in ("100644", "100755"):
                    raise ValueError(f"Expected a regular file in {folder}: {name!r}")
                path = target / PurePosixPath(name.decode()).relative_to(folder)
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(git(staging, "cat-file", "blob", oid))
                if mode == "100755":
                    path.chmod(0o755)
            if not (target / "SKILL.md").is_file():
                raise ValueError(f"SKILL.md missing from {folder} at {commit}")
        for folder, target in zip(folders, required):
            target.parent.mkdir(parents=True, exist_ok=True)
            if not target.exists():
                try:
                    (staging / "files" / folder).rename(target)
                except OSError:
                    if not (target / "SKILL.md").is_file():
                        raise
    return required


def same_contents(first, second):
    def files(directory):
        return {p.relative_to(directory) for p in directory.rglob("*")
                if p.is_file() and p.name != ".DS_Store"}

    return (first.is_dir() and files(first) == files(second)
            and all(filecmp.cmp(first / p, second / p, shallow=False) for p in files(second)))


def owned_link(link):
    if not link.is_symlink():
        return False
    target = link.resolve()
    return target.name == link.name and (target.is_relative_to(OWN) or target.is_relative_to(CACHE))


def install(destination):
    lock = json.loads((ROOT / "skills.lock.json").read_text())
    sources = [path for path in OWN.iterdir() if (path / "SKILL.md").is_file()]
    for external in lock["sources"]:
        sources.extend(external_skills(external))
    names = [path.name for path in sources]
    if len(set(names)) != len(names) or any(not NAME.fullmatch(name) for name in names):
        raise ValueError("Skill directory names must be valid and unique across the collection")

    changes = []
    conflicts = []
    for path in sorted(sources):
        link = destination / path.name
        if link.is_symlink() and link.resolve() == path.resolve():
            print(f"Already linked: {path.name}")
        elif owned_link(link) or (not link.exists() and not link.is_symlink()):
            changes.append((path, link))
        elif same_contents(link, path):
            print(f"Matching installation kept: {path.name}")
        else:
            conflicts.append(str(link))
    if conflicts:
        raise ValueError("Existing skills differ. Move them out of the scan directory and retry:\n"
                         + "\n".join(conflicts))

    destination.mkdir(parents=True, exist_ok=True)
    for path, link in changes:
        if not owned_link(link):
            link.symlink_to(path, target_is_directory=True)
        else:
            with tempfile.TemporaryDirectory(dir=destination, prefix=".ai-skills-") as temporary:
                replacement = Path(temporary) / link.name
                replacement.symlink_to(path, target_is_directory=True)
                replacement.replace(link)
        print(f"Linked: {path.name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--destination", type=Path, default=Path.home() / ".agents" / "skills",
                        help="override the global Codex directory, for example to test an install")
    args = parser.parse_args()
    try:
        install(args.destination.resolve())
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(f"ai-skills: {error}")


if __name__ == "__main__":
    main()
