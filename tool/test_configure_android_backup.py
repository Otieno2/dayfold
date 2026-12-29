#!/usr/bin/env python3
"""Unit tests for the generated Android manifest hardening helper."""

from __future__ import annotations

from pathlib import Path
import tempfile
import unittest
import xml.etree.ElementTree as ET

from configure_android_backup import (
    ANDROID_ALLOW_BACKUP,
    configure_android_backup,
)


class ConfigureAndroidBackupTests(unittest.TestCase):
    def test_disables_backup_and_preserves_other_application_attributes(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "AndroidManifest.xml"
            manifest.write_text(
                """<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <application android:label="Dayfold" android:allowBackup="true" />
</manifest>
""",
                encoding="utf-8",
            )

            configure_android_backup(manifest)

            application = ET.parse(manifest).getroot().find("application")
            self.assertIsNotNone(application)
            assert application is not None
            self.assertEqual(application.get(ANDROID_ALLOW_BACKUP), "false")
            self.assertIn('android:allowBackup="false"', manifest.read_text(encoding="utf-8"))
            self.assertEqual(
                application.get("{http://schemas.android.com/apk/res/android}label"),
                "Dayfold",
            )

    def test_missing_application_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "AndroidManifest.xml"
            manifest.write_text("<manifest />", encoding="utf-8")

            with self.assertRaises(ValueError):
                configure_android_backup(manifest)

    def test_missing_manifest_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "missing.xml"

            with self.assertRaises(FileNotFoundError):
                configure_android_backup(manifest)


if __name__ == "__main__":
    unittest.main()
