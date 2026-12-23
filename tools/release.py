"""Build and publish the exact same World of Warcraft: Forever install archive."""

import argparse
from hashlib import sha256
import json
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
from tempfile import TemporaryDirectory
from urllib.error import HTTPError, URLError
from urllib.request import HTTPRedirectHandler, Request, build_opener
from uuid import uuid4
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / ".release"
CF_API = "https://wow.curseforge.com/api"
FOREVER_VERSION_TYPE = 88568
RECEIPT = "curseforge-upload.json"
ATTEMPT = "curseforge-attempt.json"


def build(tag):
    toc, = ROOT.glob("*.toc")
    text = toc.read_text(encoding="utf-8-sig")
    fields = dict(re.findall(r"^##\s*([^:\n]+):\s*(.+)$", text, re.MULTILINE))
    version = fields["Version"].strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise ValueError("The TOC version must have three numeric components.")
    if tag and tag != f"v{version}":
        raise ValueError(f"Tag {tag} does not match TOC version {version}.")

    interfaces = [value.strip() for value in fields["Interface"].split(",")]
    if any(not re.fullmatch(r"16\d{3}", value) for value in interfaces):
        raise ValueError("The TOC must declare WoW Forever interface versions (16xxx).")
    game_versions = [f"{int(value[0])}.{int(value[1:3])}.{int(value[3:])}" for value in interfaces]
    project_id = int(fields["X-Curse-Project-ID"])

    changelog = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    headings = re.split(r"(?m)^##\s+", changelog, maxsplit=2)
    if len(headings) < 2 or not re.match(rf"^{re.escape(version)}(?:\s|$)", headings[1]):
        raise ValueError(f"Add a current {version} section at the top of CHANGELOG.md.")
    notes = "## " + headings[1].strip() + "\n"

    toc_files = [line.strip().replace("\\", "/") for line in text.splitlines()
                 if line.strip() and not line.lstrip().startswith("#")]
    extra_files = (ROOT / "tools/release-files.txt").read_text(encoding="utf-8").splitlines()
    paths = [toc.name, *toc_files, *[line.strip() for line in extra_files if line.strip()]]
    tracked = set(subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).decode().split("\0"))
    if len(paths) != len(set(paths)):
        raise ValueError("Duplicate file in the release manifest.")
    for relative in paths:
        path = PurePosixPath(relative)
        if (path.is_absolute() or ".." in path.parts or relative not in tracked
                or not (ROOT / relative).is_file() or (ROOT / relative).is_symlink()):
            raise ValueError(f"Invalid or untracked release file: {relative}")

    OUTPUT.mkdir(exist_ok=True)
    archive = OUTPUT / f"{toc.stem}-{version}.zip"
    with ZipFile(archive, "w", compression=ZIP_DEFLATED, compresslevel=9) as package:
        for relative in sorted(paths):
            entry = ZipInfo(f"{toc.stem}/{relative}")
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            package.writestr(entry, (ROOT / relative).read_bytes(), compress_type=ZIP_DEFLATED, compresslevel=9)
    with ZipFile(archive) as package:
        if package.testzip() is not None:
            raise ValueError("The install ZIP failed its integrity check.")
    metadata = {
        "tag": f"v{version}",
        "title": f"{fields['Title']} {version}",
        "addon": toc.stem,
        "archive": archive.name,
        "sha256": sha256(archive.read_bytes()).hexdigest(),
        "project_id": project_id,
        "game_versions": game_versions,
        "changelog": notes,
    }
    (OUTPUT / "release.json").write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
    (OUTPUT / "notes.md").write_text(notes, encoding="utf-8")
    print(f"Built {archive.name}: {len(paths)} files, SHA-256 {metadata['sha256']}")


def read_release():
    metadata = json.loads((OUTPUT / "release.json").read_text(encoding="utf-8"))
    archive = OUTPUT / metadata["archive"]
    if sha256(archive.read_bytes()).hexdigest() != metadata["sha256"]:
        raise ValueError("The archive digest differs from the validated build.")
    return metadata, archive


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def curseforge_request(path, data=None, content_type=None):
    token = os.environ.get("CF_API_TOKEN")
    if not token:
        raise ValueError("Set the CF_API_TOKEN repository secret before publishing.")
    headers = {"X-Api-Token": token, "Accept": "application/json", "User-Agent": "Robn-addon-release/1"}
    if content_type:
        headers["Content-Type"] = content_type
    request = Request(CF_API + path, data=data, headers=headers)
    try:
        with build_opener(NoRedirect()).open(request, timeout=120) as response:
            return json.load(response)
    except HTTPError as exc:
        raise RuntimeError(f"CurseForge returned HTTP {exc.code} for {path}.") from None
    except (URLError, TimeoutError) as exc:
        raise RuntimeError(f"CurseForge request failed for {path}: {type(exc).__name__}.") from None


def curseforge_versions(metadata):
    versions = curseforge_request("/game/wow/versions")
    if not isinstance(versions, list):
        raise ValueError("CurseForge did not return a game-version list.")
    result = []
    for name in metadata["game_versions"]:
        matches = [version["id"] for version in versions
                   if version.get("gameVersionTypeID") == FOREVER_VERSION_TYPE and version.get("name") == name]
        if len(matches) != 1:
            raise ValueError(f"CurseForge does not have a unique Forever {name} version.")
        result.append(matches[0])
        print(f"CurseForge Forever {name}: game version ID {matches[0]}")
    return result


def upload_curseforge(metadata, archive, version_ids):
    payload = {
        "displayName": metadata["title"],
        "gameVersions": version_ids,
        "releaseType": "release",
        "changelog": metadata["changelog"],
        "changelogType": "markdown",
        "isMarkedForManualRelease": False,
    }
    boundary = uuid4().hex
    prefix = (f'--{boundary}\r\nContent-Disposition: form-data; name="metadata"\r\n'
              'Content-Type: application/json; charset=utf-8\r\n\r\n').encode()
    file_header = (f'\r\n--{boundary}\r\nContent-Disposition: form-data; name="file"; '
                   f'filename="{archive.name}"\r\nContent-Type: application/zip\r\n\r\n').encode()
    body = prefix + json.dumps(payload).encode() + file_header + archive.read_bytes() + f"\r\n--{boundary}--\r\n".encode()
    response = curseforge_request(f"/projects/{metadata['project_id']}/upload-file", body,
                                  f"multipart/form-data; boundary={boundary}")
    if not isinstance(response, dict) or not isinstance(response.get("id"), int):
        raise ValueError("CurseForge did not return a file ID. Check the author dashboard before retrying.")
    return response["id"]


def gh(*arguments, **kwargs):
    return subprocess.run(["gh", *arguments], cwd=ROOT, check=True, text=True, **kwargs)


def publish(metadata, archive):
    tag = metadata["tag"]
    if os.environ.get("GITHUB_REF") != f"refs/tags/{tag}":
        raise ValueError("Publication requires the matching version tag.")

    versions = curseforge_versions(metadata)
    existing = subprocess.run(["gh", "release", "view", tag, "--json", "assets,isDraft"], cwd=ROOT,
                              text=True, capture_output=True)
    if existing.returncode:
        if "release not found" not in existing.stderr.lower():
            raise RuntimeError("Could not determine whether the GitHub release already exists.")
        gh("release", "create", tag, str(archive), "--verify-tag", "--title", metadata["title"],
           "--notes-file", str(OUTPUT / "notes.md"))
    else:
        release = json.loads(existing.stdout)
        if release["isDraft"]:
            raise ValueError("A draft release already exists for this tag. Review it before rerunning.")
        if not any(asset["name"] == archive.name for asset in release["assets"]):
            gh("release", "upload", tag, str(archive))

    with TemporaryDirectory() as folder:
        downloaded = Path(folder)
        gh("release", "download", tag, "--pattern", archive.name, "--dir", folder)
        if sha256((downloaded / archive.name).read_bytes()).hexdigest() != metadata["sha256"]:
            raise ValueError("Existing GitHub release ZIP differs from the validated build.")

        release = json.loads(gh("release", "view", tag, "--json", "assets", capture_output=True).stdout)
        assets = {asset["name"] for asset in release["assets"]}
        if RECEIPT in assets:
            gh("release", "download", tag, "--pattern", RECEIPT, "--dir", folder)
            previous = json.loads((downloaded / RECEIPT).read_text(encoding="utf-8"))
            if (previous.get("sha256") == metadata["sha256"]
                    and previous.get("project_id") == metadata["project_id"] and previous.get("file_id")):
                print(f"Already submitted to CurseForge as file {previous['file_id']}.")
                return
            raise ValueError("The existing CurseForge upload receipt does not match this release.")
        if ATTEMPT in assets:
            raise ValueError("A CurseForge upload may already have been attempted. Check the author dashboard before retrying.")

        # Record the attempt before POSTing so an interrupted upload cannot be repeated blindly.
        attempt = OUTPUT / ATTEMPT
        receipt = OUTPUT / RECEIPT
        state = {"sha256": metadata["sha256"], "project_id": metadata["project_id"], "file_id": None}
        attempt.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")
        gh("release", "upload", tag, str(attempt))
        file_id = upload_curseforge(metadata, archive, versions)
        state["file_id"] = file_id
        receipt.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")
        print(f"CurseForge accepted file ID {file_id} for moderation.", flush=True)
        gh("release", "upload", tag, str(receipt))
        gh("release", "delete-asset", tag, ATTEMPT, "--yes")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("build", "check", "publish"))
    parser.add_argument("--tag", help="Require the TOC version to match this vX.Y.Z tag.")
    args = parser.parse_args()
    if args.mode == "build":
        build(args.tag)
        return
    metadata, archive = read_release()
    if args.mode == "check":
        curseforge_versions(metadata)
    else:
        publish(metadata, archive)


if __name__ == "__main__":
    main()
