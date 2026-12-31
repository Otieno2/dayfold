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

## Linux desktop build and integration tests

Install the Linux desktop dependencies, then build the app:

```bash
sudo apt-get install clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev libsecret-1-0
flutter build linux --release
bash distribution/linux/build-deb.sh build/linux/arm64/release/bundle dist
```

The package script also accepts an `x64` release bundle and maps it to Debian `amd64`. Build for the target architecture before packaging.

To exercise Linux Secret Service and the journal UI flow in a headless environment, install GNOME Keyring, D-Bus and Xvfb, then run:

```bash
sudo apt-get install gnome-keyring dbus-x11 xvfb
eval "$(dbus-launch --sh-syntax)"
echo "" | gnome-keyring-daemon --unlock --daemonize --components=secrets
xvfb-run -a flutter test integration_test/native_secure_storage_test.dart -d linux
xvfb-run -a flutter test integration_test/linux_journal_flow_test.dart -d linux
```

The secure-storage test exercises the Linux Secret Service adapter. The journal-flow test creates an entry through the desktop UI, saves it to the encrypted database, reopens the vault, and verifies the entry can be retrieved.

## Android secure-storage setup

Native runner directories are generated in CI. After generating them, apply the Android backup hardening before building:

```bash
python3 tool/configure_android_backup.py
python3 tool/test_configure_android_backup.py
```

This sets `android:allowBackup="false"` on the generated application manifest. It prevents device-protected secure-storage values from being copied into an Android backup without the corresponding platform key material.

## Release packages

The CI workflow builds Android APK/AAB, a Linux DEB and portable TAR.GZ, and a Windows installer and portable ZIP. A version tag beginning with `v` triggers the draft-release workflow after the validation and platform-build jobs succeed.
