"""Verify APK integrity and the pinned long-term Android signing certificate."""

import argparse
from pathlib import Path
import re
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apksigner", required=True)
    parser.add_argument("--apk", required=True)
    parser.add_argument(
        "--certificate",
        default=str(Path(__file__).resolve().parents[2] / "android/release-certificate.sha256"),
    )
    args = parser.parse_args()
    expected = Path(args.certificate).read_text().strip().lower()
    if not re.fullmatch(r"[0-9a-f]{64}", expected):
        raise SystemExit("Invalid pinned Android release certificate SHA-256")
    result = subprocess.run(
        [args.apksigner, "verify", "--print-certs", args.apk],
        capture_output=True, text=True,
    )
    if result.returncode:
        raise SystemExit("APK signature verification failed; refusing publication")
    certificates = re.findall(
        r"^(?:Signer #\d+ certificate|V\d+ Signer: certificate) "
        r"SHA-256 digest:\s*([0-9a-fA-F]{64})\s*$",
        result.stdout, re.MULTILINE,
    )
    if [value.lower() for value in certificates] != [expected]:
        raise SystemExit(
            "APK signing certificate differs from the pinned long-term certificate "
            f"(expected {expected}; found {', '.join(value.lower() for value in certificates) or 'none'}); "
            "use the configured release keystore. Refusing incompatible update."
        )
    print("APK signature verified: matches the pinned long-term signing certificate")


if __name__ == "__main__":
    main()
