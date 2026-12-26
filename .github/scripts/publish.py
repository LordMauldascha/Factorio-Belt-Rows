"""Publish a tagged version of the mod to the Factorio mod portal.

Usage: publish.py build TAG OUTPUT_DIR    build the mod zip from a tag, print its path
       publish.py portal TAG ZIP          upload the zip to the mod portal

Environment variables for "portal":
  FACTORIO_API_KEY   API key with the usages Publish Mods, Upload Mods and Edit Mods
  GITHUB_REPOSITORY  owner/name, set by GitHub Actions
  DRY_RUN            "true" to only show what would happen
  UPDATE_DETAILS     "true" to also update the details of an already published mod
"""

import json
import os
import re
import subprocess
import sys
import zipfile
from pathlib import Path

import requests

PORTAL = os.environ.get("MOD_PORTAL_URL", "https://mods.factorio.com")
CATEGORY = "utilities"
LICENSE = "default_mit"
TAGS = ["logistics"]
# Everything in the repository is part of the mod, except for these paths.
NOT_IN_MOD = [".github", ".gitignore", ".tests", "README.md"]
TIMEOUT = 60


def git(*args):
    return subprocess.run(["git", *args], check=True, capture_output=True).stdout


def read_info(tag):
    info = json.loads(git("show", f"{tag}:info.json").decode("utf-8"))
    if tag.removeprefix("v") != info["version"]:
        sys.exit(f"Tag {tag} does not match version {info['version']} in info.json.")
    return info


def build(tag, output_dir):
    info = read_info(tag)
    folder = info["name"]
    path = Path(output_dir) / f"{folder}_{info['version']}.zip"
    path.parent.mkdir(parents=True, exist_ok=True)
    exclude = [f":(exclude){name}" for name in NOT_IN_MOD]
    git("archive", "--format=zip", f"--prefix={folder}/", "-o", str(path), tag, "--", ".", *exclude)
    print(path)


def check_zip(path, info):
    with zipfile.ZipFile(path) as archive:
        zipped = json.loads(archive.read(f"{info['name']}/info.json").decode("utf-8"))
    if (zipped["name"], zipped["version"]) != (info["name"], info["version"]):
        sys.exit(f"{path} contains {zipped['name']} {zipped['version']}, expected {info['name']} {info['version']}.")


def portal_description(tag, repository):
    """Turn the README into markdown that works outside of GitHub."""
    text = git("show", f"{tag}:README.md").decode("utf-8").replace("\r\n", "\n")
    raw = f"https://raw.githubusercontent.com/{repository}/{tag}/"
    blob = f"https://github.com/{repository}/blob/{tag}/"

    def image(match):
        attributes = dict(re.findall(r'(\w+)="([^"]*)"', match.group(0)))
        source = attributes["src"]
        if "://" not in source:
            source = raw + source
        return f"![{attributes.get('alt', '')}]({source})"

    # The portal shows the title and has its own download button.
    text = re.sub(r"^# .*\n", "", text, flags=re.MULTILINE)
    text = re.sub(r"^## Installation\n.*?(?=^## |\Z)", "", text, flags=re.MULTILINE | re.DOTALL)
    text = re.sub(r"<img\b[^>]*>", image, text)
    text = re.sub(r"</?(?:div|sub)\b[^>]*>", "", text).replace("&nbsp;", "")
    text = re.sub(r"\]\((?!\w+:|#)([^)]+)\)", lambda m: f"]({blob}{m[1]})", text)
    text = re.sub(r"^[ \t]+$", "", text, flags=re.MULTILINE)
    return re.sub(r"\n{3,}", "\n\n", text).strip() + "\n"


def published_versions(name):
    """Return the versions on the portal, or None if the mod does not exist there."""
    response = requests.get(f"{PORTAL}/api/mods/{name}", timeout=TIMEOUT)
    if response.status_code == 404:
        return None
    response.raise_for_status()
    return [release["version"] for release in response.json()["releases"]]


def post(step, url, **kwargs):
    response = requests.post(url, timeout=TIMEOUT, **kwargs)
    try:
        result = response.json()
    except ValueError:
        result = {}
    if not response.ok or "error" in result:
        sys.exit(f"{step} failed ({response.status_code}): {result.get('error')}: {result.get('message')}")
    print(f"{step}: ok")
    return result


def portal(tag, zip_path):
    info = read_info(tag)
    check_zip(zip_path, info)
    name, version = info["name"], info["version"]
    repository = os.environ["GITHUB_REPOSITORY"]
    api_key = os.environ.get("FACTORIO_API_KEY", "").strip()

    versions = published_versions(name)
    first = versions is None
    upload = first or version not in versions
    details = first or os.environ.get("UPDATE_DETAILS") == "true"

    print(f"Mod: {name} {version}")
    print(f"On the portal: {'no' if first else ', '.join(versions)}")
    print(f"Upload zip: {'yes, as a new mod' if first else 'yes, as a new version' if upload else 'no, already there'}")
    print(f"Set details: {'yes' if details else 'no'}")
    description = portal_description(tag, repository)

    if os.environ.get("DRY_RUN") == "true":
        print(f"API key: {'set' if api_key else 'missing'}")
        print(f"\nDescription for the portal:\n\n{description}")
        print("Dry run, nothing was uploaded.")
        return
    if not api_key:
        sys.exit("The secret FACTORIO_API_KEY is missing in the repository settings.")

    headers = {"Authorization": f"Bearer {api_key}"}
    source_url = f"https://github.com/{repository}"

    if upload:
        endpoint = "init_publish" if first else "releases/init_upload"
        start = post("Request upload", f"{PORTAL}/api/v2/mods/{endpoint}", headers=headers, data={"mod": name})
        fields = {}
        if first:
            fields = {
                "description": description,
                "category": CATEGORY,
                "license": LICENSE,
                "source_url": source_url,
            }
        with open(zip_path, "rb") as file:
            files = {"file": (Path(zip_path).name, file, "application/zip")}
            post("Upload zip", start["upload_url"], data=fields, files=files)

    if details:
        post("Set details", f"{PORTAL}/api/v2/mods/edit_details", headers=headers, data={
            "mod": name,
            "title": info["title"],
            "summary": info["description"],
            "description": description,
            "category": CATEGORY,
            "tags": TAGS,
            "license": LICENSE,
            "homepage": info["homepage"],
            "source_url": source_url,
        })

    print(f"Done: {PORTAL}/mod/{name}")


if __name__ == "__main__":
    commands = {"build": build, "portal": portal}
    if len(sys.argv) != 4 or sys.argv[1] not in commands:
        sys.exit(__doc__)
    commands[sys.argv[1]](sys.argv[2], sys.argv[3])
