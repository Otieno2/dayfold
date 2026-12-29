# Building Dayfold

## Toolchain

The CI workflow pins Flutter 3.50.4 (Dart 3.14.4). Use the same Flutter version locally when investigating formatting or dependency-resolution differences.

## Resolve and generate

From the repository root:

```bash
flutter pub get
dart run build_runner build
dart format lib test
```

## Validate

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

The committed `pubspec.lock` records the resolved package versions used by the application and CI. Do not delete it when changing dependencies; run `flutter pub get` and commit the updated lockfile together with the dependency change.

## Android secure-storage setup

Native runner directories are generated in CI. After generating them, apply the Android backup hardening before building:

```bash
python3 tool/configure_android_backup.py
python3 tool/test_configure_android_backup.py
```

This sets `android:allowBackup="false"` on the generated application manifest. It prevents device-protected secure-storage values from being copied into an Android backup without the corresponding platform key material.

## Release packages

The CI workflow builds Android APK/AAB, a Linux DEB and portable TAR.GZ, and a Windows installer and portable ZIP. A version tag beginning with `v` triggers the draft-release workflow after the validation and platform-build jobs succeed.
