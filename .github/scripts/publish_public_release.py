"""Mirror completed packages and a last-written update manifest to a public repo."""

import argparse
import json
import os
import re
import subprocess
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

from create_update_manifest import create_manifest, public_release_notes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repository", required=True)
    parser.add_argument("--release", required=True)
    parser.add_argument("--packages", default="dist")
    parser.add_argument("--force-update", action="store_true")
    args = parser.parse_args()
    token = os.environ.get("GH_TOKEN", "")
    if not token:
        raise ValueError("Configure the private source repo Actions secret RELEASES_TOKEN")
    if args.repository != "meYesWho/fei-music-releases":
        raise ValueError("unexpected public releases repository")
    root = f"https://api.github.com/repos/{args.repository}/"

    def api(path, method="GET", data=None, allow_missing=False):
        headers = {
            "Authorization": "Bearer " + token,
            "Accept": "application/vnd.github+json",
            "User-Agent": "fei-music-release",
            "X-GitHub-Api-Version": "2022-11-28",
        }
        body = None
        if data is not None:
            body = json.dumps(data).encode()
            headers["Content-Type"] = "application/json"
        url = root + path if path else root.rstrip("/")
        request = urllib.request.Request(url, body, headers, method=method)
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                return json.load(response)
        except urllib.error.HTTPError as error:
            if allow_missing and error.code == 404:
                return None
            raise RuntimeError(f"Public release request failed: HTTP {error.code}") from None

    repo = api("")
    if repo["private"]:
        raise ValueError("updates repository must be public")
    source = json.loads(Path(args.release).read_text())
    if source.get("draft", False):
        raise ValueError("private draft release must not be published publicly")
    source["body"] = public_release_notes(source.get("body"))
    tag = source["tag_name"]
    packages = Path(args.packages)
    other_files = [
        packages / name
        for name in (
            "fei-music-windows-x64.zip",
            "fei-music-ios-unsigned-app.zip",
            "fei-music-ios-unsigned.ipa",
        )
        if (packages / name).is_file() and (packages / name).stat().st_size > 0
    ]
    files = [packages / name for name in ("app-release.apk", "app-kuwo.apk") if (packages / name).is_file() and (packages / name).stat().st_size > 0]
    files.extend(other_files)
    if not files:
        raise ValueError("no completed packages to publish")
    manifests = []
    latest = api("releases/latest", allow_missing=True)
    latest_codes = {}
    for apk_name, manifest_name in (("app-release.apk", "update.json"), ("app-kuwo.apk", "update-kuwo.json")):
        apk = packages / apk_name
        if apk not in files or source.get("prerelease", False):
            continue
        latest_code = -1
        if latest:
            asset = next((a for a in latest["assets"] if a["name"] == manifest_name), None)
            if asset:
                with urllib.request.urlopen(asset["browser_download_url"], timeout=60) as response:
                    latest_manifest = json.load(response)
                latest_code = latest_manifest["versionCode"]
                if not isinstance(latest_code, int) or latest_code <= 0:
                    raise ValueError(f"existing latest {manifest_name} has an invalid build number")
        pubspec = re.search(r"^version:\s*([^\s#]+)", Path("pubspec.yaml").read_text(), re.M)
        code = re.search(r"appVersionCode\s*=\s*'([0-9]+)'", Path("lib/config/app_config.dart").read_text())
        if not pubspec or not code:
            raise ValueError("cannot read application version")
        manifest = create_manifest(
            version=pubspec.group(1), app_version_code=code.group(1),
            release=source, repository=args.repository, apk_bytes=apk.read_bytes(),
            force_update=args.force_update, apk_name=apk_name,
        )
        if manifest["versionCode"] == latest_code and latest and latest["tag_name"] != tag:
            raise ValueError("a different release already uses this Android versionCode")
        if manifest["versionCode"] < latest_code:
            raise ValueError(f"refusing to downgrade {manifest_name}")
        latest_codes[manifest_name] = latest_code
        manifests.append((manifest_name, manifest))
    public = api("releases/tags/" + urllib.parse.quote(tag, safe=""), allow_missing=True)
    if not public:
        page = 1
        while True:
            releases = api(f"releases?per_page=100&page={page}")
            public = next((r for r in releases if r["tag_name"] == tag), None)
            if public or len(releases) < 100:
                break
            page += 1
    if not public:
        public = api("releases", "POST", {
            "tag_name": tag, "target_commitish": repo["default_branch"],
            "name": source.get("name") or f"慧声飞扬 {tag}",
            "body": source.get("body") or "", "draft": True,
            "prerelease": source.get("prerelease", False),
        })
    command = ["gh", "release", "upload", tag, "--repo", args.repository, "--clobber"]
    subprocess.run([*command, *map(str, files)], check=True)
    for manifest_name, manifest in manifests:
        manifest_path = packages / manifest_name
        manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
        subprocess.run([*command, str(manifest_path)], check=True)
    make_latest = bool(manifests) and any(
        latest is None or manifest["versionCode"] >= latest_codes[name]
        for name, manifest in manifests
    )
    api(f"releases/{public['id']}", "PATCH", {
        "draft": False, "name": source.get("name") or f"慧声飞扬 {tag}",
        "body": source.get("body") or "", "prerelease": source.get("prerelease", False),
        "make_latest": "true" if make_latest else "false",
    })
    print(f"Public release uploaded: https://github.com/{args.repository}/releases/tag/{tag}")


if __name__ == "__main__":
    main()
