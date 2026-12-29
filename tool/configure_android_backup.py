#!/usr/bin/env python3
"""Disable Android app backup for device-bound secure-storage material."""

from __future__ import annotations

import argparse
from pathlib import Path
import xml.etree.ElementTree as ET

ANDROID_NAMESPACE = "http://schemas.android.com/apk/res/android"
ANDROID_ALLOW_BACKUP = f"{{{ANDROID_NAMESPACE}}}allowBackup"


def configure_android_backup(manifest_path: Path) -> None:
    if not manifest_path.is_file():
        raise FileNotFoundError(f"Android manifest not found: {manifest_path}")

    tree = ET.parse(manifest_path)
    root = tree.getroot()
    application = root.find("application")
    if application is None:
        raise ValueError("Android manifest has no application element.")

    # Flutter's embedding check reads the literal "android:" attribute prefix.
    # Preserve it when serialising so flutterEmbedding metadata remains visible.
    ET.register_namespace("android", ANDROID_NAMESPACE)
    application.set(ANDROID_ALLOW_BACKUP, "false")
    tree.write(manifest_path, encoding="utf-8", xml_declaration=True)

    # Read back the written manifest so a malformed edit fails the build.
    verified_root = ET.parse(manifest_path).getroot()
    verified_application = verified_root.find("application")
    if (
        verified_application is None
        or verified_application.get(ANDROID_ALLOW_BACKUP) != "false"
    ):
        raise RuntimeError("Could not verify android:allowBackup=false.")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--manifest",
        type=Path,
        default=Path("android/app/src/main/AndroidManifest.xml"),
        help="Path to the generated Android application manifest.",
    )
    args = parser.parse_args()

    configure_android_backup(args.manifest)
    print(f"Configured android:allowBackup=false in {args.manifest}")


if __name__ == "__main__":
    main()
