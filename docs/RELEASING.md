# Dayfold — Build and Release Process

## 1. Development validation

Pull requests targeting `main` run the Flutter validation workflow:

- Resolve pinned dependencies.
- Generate Drift source files.
- Format Dart source in the CI workspace.
- Run static analysis and automated tests.
- Build Android, Windows and Linux targets.
- Package each platform's installer/archive.
- Upload platform build artifacts to the workflow run.

Feature-branch pushes are not independently built; the pull-request event is the validation source for feature work. Newer runs for the same PR replace stale checks.

## 2. Development artifacts

Successful workflow runs upload:

| Platform | Artifacts |
|---|---|
| Android | `app-release.apk`, `app-release.aab` |
| Windows | `Dayfold-Setup-<version>.exe`, `Dayfold-Windows-x64-<version>-portable.zip` |
| Linux | `dayfold_<version>_<architecture>.deb`, `dayfold-linux-<flutter-architecture>-<version>-portable.tar.gz` |

The Debian package architecture is `amd64` for Flutter `x64` bundles and `arm64` for Flutter `arm64` bundles. Build the release bundle for the target architecture, then pass its path to `distribution/linux/build-deb.sh`:

```bash
flutter build linux --release
bash distribution/linux/build-deb.sh build/linux/arm64/release/bundle dist
```

Development artifacts are retained for 30 days. They are not signed public releases.

## 3. Creating a versioned release

Only create a version tag after the project release checklist is satisfied and the target commit is on `main`.

Example:

```bash
git checkout main
git pull --ff-only
git tag -a v0.1.0 -m "Dayfold 0.1.0"
git push origin v0.1.0
```

Pushing a `v*` tag runs the same validation and packaging jobs. Android files are staged at the release root so the verifier can locate them alongside Linux and Windows packages. If every required job succeeds and all expected files are present, the workflow creates a **draft GitHub Release** and attaches the APK, AAB, Windows installer, Windows portable archive, DEB, Linux portable archive and a `SHA256SUMS` file.

A maintainer must review the release notes, artifacts, checksums and installation results before publishing the draft.

Tags containing a hyphen, such as `v0.1.0-beta.1`, are marked as prereleases.

## 4. Release safety

Do not create a public release solely because the Flutter build completed. Before publishing:

- Verify the release commit and version.
- Install and launch each platform package on a clean test machine/device.
- Verify package dependencies and upgrade/uninstall behaviour.
- Confirm no production journal data is used in CI.
- Complete vault encryption and recovery acceptance tests before describing storage as secure.
- Complete sync, conflict, backup and restore acceptance tests before advertising cloud features.
- Sign Android and Windows release artifacts using protected signing credentials when ready.
- Publish checksums and release notes.

The first Phase 0 artifacts are development prototypes. They are not approved for sensitive journal data or production use.

## 5. Artifact retention

GitHub Actions artifacts are temporary and expire after the configured retention period. Published GitHub Releases are the durable distribution location after a maintainer publishes the reviewed draft.
