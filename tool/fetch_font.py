#!/usr/bin/env python3
"""Fetch the bundled Tajawal Arabic font (OFL-1.1) into assets/fonts/.

The font binaries are intentionally NOT committed to git (the repo is
text-only), so CI runs this script before building. Every file is
verified against a pinned SHA-256; if upstream ever changes, the build
fails loudly instead of silently shipping a different font.

Source: https://github.com/google/fonts/tree/main/ofl/tajawal
License text is committed at assets/fonts/OFL-Tajawal.txt.
"""
import hashlib
import pathlib
import sys
import urllib.request

BASE = "https://raw.githubusercontent.com/google/fonts/main/ofl/tajawal"
FILES = {
    "Tajawal-Regular.ttf":
        "6882892da3e03527d5db2bbab3b48bde6ef2e878a43f522d1a4eebda90010a19",
    "Tajawal-Medium.ttf":
        "1ff8bd943a261c9dd7906bdb1993cab87b6d925a7fb5f848cdb51ed301531090",
    "Tajawal-Bold.ttf":
        "0342ab6b74b6bd1b4b5bf7beda45a9734a2b3147a31e8a3a45b6a3417a52d9d7",
    "Tajawal-ExtraBold.ttf":
        "3d1298b747c22579f9e1bdeb0d4165064cb17f7e66145e2f43f9deb12ad7a2cf",
}


def main() -> int:
    root = pathlib.Path(__file__).resolve().parent.parent
    dest_dir = root / "assets" / "fonts"
    dest_dir.mkdir(parents=True, exist_ok=True)
    for name, expected_sha in FILES.items():
        dest = dest_dir / name
        if dest.exists():
            actual = hashlib.sha256(dest.read_bytes()).hexdigest()
            if actual == expected_sha:
                print(f"OK (cached) {name}")
                continue
        url = f"{BASE}/{name}"
        print(f"Downloading {url}")
        with urllib.request.urlopen(url, timeout=60) as response:
            data = response.read()
        actual = hashlib.sha256(data).hexdigest()
        if actual != expected_sha:
            print(
                f"ERROR: SHA-256 mismatch for {name}\n"
                f"  expected {expected_sha}\n"
                f"  actual   {actual}",
                file=sys.stderr,
            )
            return 1
        dest.write_bytes(data)
        print(f"OK {name} ({len(data)} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
