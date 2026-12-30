# Dayfold — Development Roadmap

**Status:** Initial delivery plan  
**Source of truth:** [Project specification](PROJECT_SPEC.md)

## Delivery rules

- Follow phase order; do not begin cloud sync before the encrypted local foundation is demonstrated.
- Every phase has observable exit criteria.
- Keep changes small and reviewable.
- Add tests with each feature.
- Record unverified assumptions and platform gaps.
- Never claim a build, test or security property that has not been verified.

## Phase 0 — Technical foundation

### Current implementation status

- **0A:** Flutter shell and Android, Windows and Linux package builds are in the repository. These are development builds, not public releases.
- **0B:** encrypted SQLite selection and Linux persistence/reopen tests are implemented. Native database runtime coverage on Android and Windows remains outstanding.
- **0C:** the recovery-envelope primitive, platform secure-storage adapter, vault session coordinator and encrypted database-session integration are implemented with tests. Linux CI exercises the encrypted database lifecycle. The dedicated native secure-storage workflow has passed its Linux Secret Service and Windows Credential Manager jobs. The Android Keystore test previously stopped before test execution because the hosted emulator could not boot; a draft CI-only TCG fallback fix is running now. Native encrypted-database runtime tests on Android and Windows, physical Android device validation and a complete clean-install acceptance drill remain outstanding.

### 0A. Repository and application shell
- Flutter project metadata and lint configuration.
- Android, Windows and Linux targets.
- Dayfold theme tokens and responsive application shell.
- Basic widget test and GitHub Actions validation.

### 0B. Local persistence proof
- Drift database setup and migrations.
- SQLite3MultipleCiphers build configuration.
- Runtime cipher verification.
- Database open/close/reopen tests on all three targets.

### 0C. Vault and secure-storage proof
- Random vault key generation.
- OS-protected device key material.
- Versioned recovery envelope.
- Payload encryption/decryption tests.
- Fresh-install recovery test.

**Exit criteria:** the same encrypted test vault can be created, closed and reopened on Android, Windows and Linux; a second clean installation can recover it with the recovery mechanism.

## Phase 1 — Offline journal MVP

**Status: local journal MVP implemented; encrypted backup/restore is in a separate validation increment.**

- Implemented in the merged local-journal increment: local vault onboarding, recovery-key export, device-key unlock, encrypted entry create/read/edit and soft delete.
- Entry titles and bodies are encrypted with an entry-specific authenticated-encryption envelope before being written to Drift.
- The journal database and vault profile use the platform application-support directory; device keys remain in OS secure storage.
- The editor currently uses explicit Save. Autosave and crash-safe draft recovery are not implemented.
- The current backup/restore increment adds a versioned encrypted snapshot of the journal rows, including deleted-entry markers, plus authenticated restore after validation. It is being tested separately and is not yet part of the merged release.
- Local search, tags, calendar history, attachments, trash restore UI and entry-level export/import remain outstanding.
- The recovery JSON still contains only the wrapped vault key. It is not a copy of journal entries. A new installation needs both the recovery JSON and a separate encrypted journal backup to recover the key and restore journal data.
- No cloud service or network connection is required by the local journal or backup workflow.

**Remaining exit criteria:** transactional autosave/draft recovery, search, tags, calendar, attachment support, trash/restore UI, entry-level export/import, native database runtime coverage on every target and an end-to-end offline acceptance test.

## Phase 2 — BYOC cloud foundation

- Provider-independent object-store and change-feed contracts.
- OAuth and OS-secure token storage.
- Google Drive adapter.
- Immutable encrypted operations and idempotent upload.
- Cursor persistence and retry policy.
- Cross-device vault recovery/pairing.
- Conflict detection and resolution.
- Independent encrypted snapshots and restore.

**Exit criteria:** two devices synchronise through Google Drive, concurrent edits are preserved, and a verified snapshot restores to a clean installation.

## Phase 3 — Provider expansion

Implement and test OneDrive, Dropbox, WebDAV and S3-compatible storage as separate increments. Each adapter must pass common contract tests and document provider limitations.

## Phase 4 — Optional managed cloud

- Supabase server-side schema and RLS.
- Managed authentication and device lifecycle.
- Encrypted operation/snapshot storage.
- Server-verified paid entitlement.
- Quotas, retention, observability and account deletion/export workflows.

Supabase is not introduced into the core application's local-only or BYOC paths.

## Phase 5 — Production release

- Android APK/AAB.
- Windows installer and portable ZIP.
- Linux DEB.
- Native-host CI packaging.
- Upgrade and migration tests.
- Security review and recovery drills.
- User-facing privacy, backup and support documentation.

macOS remains a future target after the three initial platforms are stable.
