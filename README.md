# Dayfold

**Your days. Your thoughts. Your story.**

Dayfold is a private, local-first personal journal for Android, Windows and Linux. It is designed around a simple principle: **your journal belongs to you**.

## Product modes

- **Local-only:** write, organise, search and export without an account or internet connection.
- **Personal cloud (BYOC):** connect storage that you control. Dayfold stores encrypted vault data there and supports backup and multi-device synchronisation.
- **Managed cloud:** an optional paid convenience service, planned for a later stage. Supabase will power this service only; it is not required by the free application.

## Platform targets

| Platform | Planned package |
|---|---|
| Android | APK / AAB |
| Windows | EXE installer; optional portable ZIP |
| Linux | DEB |
| macOS | Future target |

## Current status

The project is in **Phase 0: technical foundation**. The first repository milestone is a Flutter application shell and cross-platform validation. The encrypted vault, journal persistence and cloud providers are not yet implemented. Do not use this prototype for real private journal data.

## Engineering principles

1. Local writes must not wait for network requests.
2. Journal content and vault keys must never be uploaded in plaintext.
3. BYOC must not require a Dayfold account or Supabase.
4. Sync must preserve concurrent edits; no silent last-write-wins.
5. Backup and synchronisation are separate capabilities.
6. Export and recovery must remain available independently of a subscription.

## Repository guide

- [Project specification](docs/PROJECT_SPEC.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Security model](docs/SECURITY.md)
- [Development roadmap](docs/ROADMAP.md)

## Development

The project uses Flutter and Dart. Install the Flutter SDK that matches the version policy in the project specification, then run:

```bash
flutter doctor
flutter pub get
flutter analyze
flutter test
```

To generate platform folders if starting from a source-only checkout, use Flutter's platform creation workflow only after reviewing the existing repository layout. Do not overwrite tracked platform configuration.

Platform builds:

```bash
flutter build apk --release
flutter build windows --release
flutter build linux --release
```

Linux and Windows release artifacts require platform-specific packaging. A successful Flutter build is not itself proof that a DEB or installer is complete.

## Security notice

Dayfold is under active development. Encryption, key recovery, database migration, backup and synchronisation have not yet passed their release acceptance tests. Treat current builds as development prototypes.

## Contributing

Read the project specification and architecture documents before changing the storage, vault, cryptography or synchronisation design. Keep changes small, add tests, and report exactly which validation commands were run.
