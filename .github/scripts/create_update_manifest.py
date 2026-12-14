"""Generate the public Android update manifest from the built source version."""

import argparse
import hashlib
import json
import re
from pathlib import Path
from urllib.parse import quote


def public_release_notes(body):
    """Keep authored release notes, excluding private GitHub-generated details."""
    text = body or ""
    text = re.split(
        r"(?mi)^(?:## (?:What's Changed|New Contributors)|\*\*Full Changelog\*\*|<!-- Release notes generated using)",
        text,
        maxsplit=1,
    )[0]
    return "\n".join(
        line for line in text.splitlines()
        if "github.com/meYesWho/fei-music/" not in line
    ).strip()


def create_manifest(
    *, version, app_version_code, release, repository, apk_bytes, force_update=False,
    apk_name="app-release.apk",
):
    if release.get("draft", False) or release.get("prerelease", False):
        raise ValueError("drafts and prereleases cannot create a stable update manifest")
    match = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)\+(\d+)", version)
    if not match:
        raise ValueError("pubspec version must contain major.minor.patch+build")
    major, minor, patch, build = match.groups()
    code = int(build)
    if code <= 0 or str(code) != str(app_version_code):
        raise ValueError("pubspec build number and AppConfig.appVersionCode differ")
    display = f"{major}.{minor}.{patch}"
    tag = release["tag_name"]
    if tag != f"v{display}":
        raise ValueError("release tag does not match the built application version")
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repository):
        raise ValueError("invalid releases repository")
    if not apk_bytes:
        raise ValueError("APK is empty")
    return {
        "platform": "android",
        "versionName": display,
        "versionCode": code,
        "updateContent": public_release_notes(release.get("body")),
        "downloadUrl": (
            f"https://github.com/{repository}/releases/download/"
            f"{quote(tag, safe='')}/{quote(apk_name, safe='')}"
        ),
        "forceUpdate": force_update,
        "releaseDate": release.get("published_at"),
        "apkSize": len(apk_bytes),
        "apkSha256": hashlib.sha256(apk_bytes).hexdigest(),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pubspec", default="pubspec.yaml")
    parser.add_argument("--app-config", default="lib/config/app_config.dart")
    parser.add_argument("--release", required=True)
    parser.add_argument("--repository", required=True)
    parser.add_argument("--apk", required=True)
    parser.add_argument("--apk-name", default="app-release.apk")
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    version = re.search(
        r"^version:\s*([^\s#]+)", Path(args.pubspec).read_text(), re.MULTILINE
    )
    code = re.search(
        r"appVersionCode\s*=\s*'([0-9]+)'", Path(args.app_config).read_text()
    )
    if not version or not code:
        raise ValueError("cannot read pubspec or AppConfig version")
    manifest = create_manifest(
        version=version.group(1),
        app_version_code=code.group(1),
        release=json.loads(Path(args.release).read_text()),
        repository=args.repository,
        apk_bytes=Path(args.apk).read_bytes(),
        apk_name=args.apk_name,
    )
    Path(args.output).write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    main()
