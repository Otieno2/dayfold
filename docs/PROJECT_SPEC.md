# Dayfold — Project Charter & Engineering Specification

**Document:** Project baseline v1.0  
**Product name:** Dayfold  
**Tagline:** Your days. Your thoughts. Your story.  
**Status:** Approved product direction; Phase 0 foundation in progress  
**Platforms:** Android, Windows, Linux  
**Future platform:** macOS

---

## 1. Product definition

Dayfold is a private, local-first personal journal for Android, Windows and Linux. It lets people write, organise, search, preserve, back up and synchronise their personal journal without making the application's own servers a requirement for ordinary use.

**Product promise: Your journal belongs to you.**

A user must be able to install Dayfold, create a local vault, write entries, search them, export them and keep using the application without creating a Dayfold account or connecting to the internet.

### Product principles

1. Local ownership: the user's journal is stored locally first.
2. Privacy by design: journal content is encrypted at rest and before it leaves a device.
3. Offline first: the core journal experience does not require an account or network connection.
4. Cloud independence: the core application does not depend on Dayfold-operated infrastructure.
5. Portability: users can export, migrate and recover their vaults.
6. Fair monetisation: payment buys managed-cloud convenience and infrastructure, not the right to write, read or export a journal.
7. Reliable synchronisation: concurrent changes are detected and preserved; no silent last-write-wins data loss.

## 2. Product and service modes

Dayfold has three user modes.

| Mode | Dayfold account | Cloud provider | Cost model |
|---|---|---|---|
| Local-only | Not required | None | Free |
| Personal cloud (BYOC) | Not required | User connects their own provider | Free Dayfold application; provider limits/charges still apply |
| Managed cloud | Required | Dayfold-operated Supabase service | Optional paid subscription |

### Local-only

- Create and unlock a local encrypted vault.
- Create, edit, browse, search and export entries.
- Manage tags, dates and attachments.
- No Dayfold account and no cloud connection.

### Personal cloud (Bring Your Own Cloud)

- The user authorises a storage provider directly through its supported OAuth or provider-specific flow.
- Dayfold stores encrypted vault data in a dedicated application folder or remote path.
- Backup and multi-device synchronisation are both supported.
- No Dayfold account, subscription or Supabase dependency is required.
- The user remains responsible for their provider account, quota and provider availability.

### Managed cloud

- Optional subscription service for users who do not want to configure storage.
- Supabase provides managed authentication, database and object storage infrastructure.
- The client uploads encrypted operations and encrypted snapshots; readable journal content and vault keys must not be sent to Supabase.
- Subscription entitlement and account status must be validated server-side. A local preference or client-side flag must never unlock paid features.
- Billing provider and pricing are intentionally undecided until the managed service is ready to launch.

**Boundary:** Supabase is a future managed-service implementation, not a dependency of the free local or BYOC application.

## 3. Brand foundation

### Brand personality

Calm, thoughtful, private, understated, dependable and human.

### Visual direction

- Deep forest green for the primary identity and important actions.
- Warm paper backgrounds for reading and writing surfaces.
- Soft charcoal for text.
- Muted sage for secondary accents and calm status elements.
- Generous spacing, legible typography and restrained decoration.

### Initial colour tokens

| Token | Hex | Intended use |
|---|---|---|
| forest | #263D36 | Primary brand, selected navigation, primary actions |
| paper | #F5EBDD | Warm light surface and writing canvas |
| charcoal | #34413C | Main text and dark surfaces |
| sage | #A8B7A0 | Secondary accent and calm status elements |

These are provisional design tokens. Contrast must be checked against WCAG before shipping, and dark-mode equivalents must be designed rather than mechanically inverted.

### Logo direction

A simple folded-page or layered-page mark. It should remain recognisable at small app-icon sizes and work in monochrome. The initial "D." wordmark is a placeholder concept, not a final logo asset.

### Typography direction

Use a highly legible sans-serif for navigation and controls. Use an optional readable serif or a carefully tuned sans-serif for the writing surface. Font licensing and offline bundling must be checked before adding font assets.

## 4. Supported platforms and packaging

| Platform | Initial distribution | Initial compatibility target |
|---|---|---|
| Android | APK and AAB | Flutter-supported Android versions; baseline to be pinned during scaffold |
| Windows | EXE installer; optional portable ZIP | Windows 10 and 11, x64 first |
| Linux | DEB | Debian and Ubuntu x64 first; ARM64 evaluated separately |
| macOS | Not in initial release | Future target |

Build and package each native desktop target on its matching runner/host. A packaging workflow must verify that the expected artifact exists; some packaging tools can skip a target on the wrong host while still returning a successful process exit code.

Linux packages must declare native runtime dependencies, including Libsecret where required by the secure-storage implementation. Windows installers must include the executable, runtime libraries and application resources; an isolated EXE is not assumed to be a complete portable application.

## 5. Recommended technology baseline

| Layer | Selection | Notes |
|---|---|---|
| UI framework | Flutter | One application codebase for Android, Windows and Linux |
| Language | Dart | Shared application and domain logic |
| Design system | Material 3 with Dayfold tokens | Responsive mobile and desktop layouts |
| State management | Riverpod | Feature state and dependency injection |
| Routing | GoRouter | Structured navigation |
| Local persistence | Drift + SQLite | Typed relational access, migrations and transactions |
| Database encryption | SQLite3MultipleCiphers through Drift native database | Must be enabled and verified at runtime |
| OS credential storage | flutter_secure_storage or reviewed platform-specific abstraction | Store device-wrapped key material, not journal content |
| Cryptographic API | Maintained Dart cryptography library behind an internal interface | Do not implement primitives ourselves |
| Connectivity | connectivity_plus plus actual request-result handling | Network availability does not guarantee API reachability |
| Background work | Platform-specific scheduling adapters | Android scheduling is best-effort |
| Packaging | Fastforge or platform-native packaging tools | Build on matching platform runners |
| CI | GitHub Actions | Separate Android, Windows and Linux jobs |

Pin exact SDK and dependency versions in the repository when the first scaffold is created. Do not blindly copy package versions from a planning document.

### Encryption implementation note

Drift's native database approach can use SQLite3MultipleCiphers. Configure the native SQLite build explicitly, set the database key before any database access, and verify at runtime that the encrypted SQLite cipher is actually present. This is a release-blocking test.

## 6. High-level application architecture

The application is divided into independent layers:

1. Presentation: Flutter screens, widgets, navigation and UI state.
2. Application/domain: journal use cases, vault rules, sync orchestration and backup workflows.
3. Local data: Drift repositories, database migrations, attachment files and the local operation log.
4. Security: vault key lifecycle, encryption, recovery and platform credential storage.
5. Cloud abstractions: provider-independent contracts for storage, change discovery and remote object metadata.
6. Provider adapters: Google Drive, OneDrive, Dropbox, WebDAV, S3-compatible storage and the future managed-cloud adapter.

The journal editor and repositories must not import provider SDKs or Supabase packages directly. They communicate through domain interfaces.

**Core rule:** A journal write is committed to the local encrypted database before cloud work starts. Cloud failure must not block writing or reading.

## 7. Functional scope

### Initial journal functionality

- Vault creation, unlock and lock.
- Create, edit, archive and delete journal entries.
- Draft autosave and crash-safe draft recovery.
- Plain text and Markdown-first writing; richer formatting can follow after the data model is stable.
- Dates, tags and optional mood metadata.
- Search over locally decrypted content without sending queries to a server.
- Calendar/history browsing.
- Encrypted attachments, initially images and common documents.
- Encrypted export, import and restore.
- Light and dark themes, accessible text sizing and responsive layouts.

### Not required for the first functional prototype

- Social feeds or public profiles.
- AI analysis of journal content.
- Sharing entries publicly.
- Subscription billing.
- Managed Supabase accounts.
- Multiple additional cloud providers at once.

These features must not distract from the secure local journal and vault recovery path.

## 8. Vault and key-management model

Each vault has a random master vault key generated using a cryptographically secure random-number generator.

The design separates:

- Vault key: portable key material required to decrypt the user's vault on authorised devices.
- Device protection: platform-specific secure storage protects a device's local copy or wrapping key.
- Recovery envelope: the vault key is wrapped by a key derived from the user's recovery passphrase.
- Purpose-specific keys: derived from the master vault key using a documented key-derivation scheme and distinct context labels for database, entry payloads, attachments and backup manifests.

### Required safeguards

- Never store the recovery passphrase in plain text.
- Never hardcode encryption keys or provider secrets in source or application bundles.
- Use a unique nonce for every AEAD encryption under a given key.
- Include format and key versions in encrypted envelopes.
- Authenticate metadata that affects decryption or object interpretation.
- Keep recovery independent from the Dayfold account password.
- Make loss-of-recovery-secret consequences clear during onboarding.
- Do not claim that a vault is recoverable until a fresh-device restore test succeeds.
- Do not log plaintext titles, entry bodies, attachment names or recovery material.

### Cryptographic choices to validate in a proof of concept

- Argon2id for recovery-passphrase key derivation, with parameters calibrated to supported devices and stored in a versioned KDF header.
- HKDF for purpose-specific key derivation.
- An established authenticated-encryption implementation such as XChaCha20-Poly1305 or AES-256-GCM, selected after library/platform review.
- SQLite3MultipleCiphers for encrypted local database storage.

Do not ship custom cryptography. Document the selected cipher suite, nonce construction, KDF parameters, key rotation and format versioning before production data is stored.

## 9. Data model (initial logical model)

### Local database entities

| Entity | Key fields / purpose |
|---|---|
| vaults | vault_id, format version, creation metadata; no plaintext recovery secret |
| journal_entries | entry_id, encrypted content, local timestamps, revision metadata, deletion state |
| tags | Stable tag identifiers and encrypted or locally protected labels |
| entry_tags | Entry/tag relationships |
| attachments | Opaque attachment ID, encrypted file path, size, MIME hint and integrity metadata |
| devices | Device ID, device label, key/version metadata and registration state |
| sync_operations | Immutable local change records and causal metadata |
| sync_queue | Pending uploads/download processing and retry state |
| sync_cursors | Provider-specific change tokens/cursors |
| entry_conflicts | Concurrent versions awaiting review/resolution |
| backup_catalogue | Local knowledge of completed and verified backup versions |
| schema_migrations | Database migration history |

### Cloud-visible metadata

Cloud object names and metadata should use opaque random identifiers. Avoid journal titles, body text, mood labels, tags, readable attachment names and unnecessary timestamps/file sizes in provider-visible fields.

## 10. Synchronisation protocol

Synchronisation is provider-independent and based on immutable, encrypted operations.

### Operation envelope (logical fields)

- operation_id: globally unique random identifier; makes retries idempotent.
- vault_id: opaque vault identifier.
- device_id: stable random device identifier.
- sequence: monotonically increasing sequence for that device.
- entity_id: opaque entry or attachment identifier.
- operation_type: create, update, delete, tag change or attachment change.
- parent_revision / causal dependencies: identify the state on which the edit was based.
- encrypted_payload: authenticated ciphertext.
- format_version and key_version.

### Required behaviour

1. Commit local changes transactionally.
2. Add the operation to the local outbox in the same transaction.
3. Upload each operation idempotently using its operation ID as the stable object identity.
4. Download remote operations and apply them transactionally.
5. Maintain per-device sequence and causal metadata; do not rely solely on wall-clock timestamps.
6. Detect concurrent edits and preserve both branches.
7. Use deletion tombstones so deleted entries do not reappear from stale devices.
8. Retry transient failures with bounded exponential backoff and jitter.
9. Persist provider cursors only after the corresponding changes have been safely applied.
10. Verify integrity and authentication before applying any downloaded operation.

### Conflict policy

No silent last-write-wins. If two devices edit the same entry from the same parent revision, preserve both versions and show a conflict-resolution experience. A future merge editor can help the user combine them, but must not discard either source version automatically.

### Provider limitations

Provider APIs are not all realtime databases. BYOC synchronisation is near-real-time through change APIs, cursors, polling and foreground/background work. Android background scheduling is best-effort and controlled by the operating system. The UI must display sync state honestly and provide a manual sync action.

## 11. Backup and restore protocol

Backup and sync are separate systems.

- Sync distributes current changes among devices.
- Backup preserves independently recoverable historical snapshots.

### Backup requirements

- Manual and scheduled encrypted snapshots.
- Versioned manifest with format/key versions and object inventory.
- Integrity/authentication verification before restore.
- Retention policy that never deletes the only known-good backup.
- Restore preview and explicit user confirmation.
- Full-vault restore to a fresh installation.
- Where practical, selective entry/attachment recovery.
- Backup verification by reading back and validating uploaded objects.
- Do not automatically propagate ordinary sync deletions into all historical snapshots.

## 12. Cloud-provider abstraction

Separate object storage from change discovery. Some providers offer a proper change feed; others offer only object listing and metadata checks.

Suggested interfaces:

```dart
abstract interface class CloudObjectStore {
  Future<void> connect();
  Future<void> disconnect();
  Future<void> putObject({required String objectId, required List<int> bytes});
  Future<List<int>> getObject(String objectId);
  Future<List<RemoteObject>> listObjects({String? cursor});
  Future<void> deleteObject(String objectId);
}

abstract interface class RemoteChangeSource {
  Future<RemoteChangeBatch> getChanges({String? cursor});
}
```

### Provider rollout order

1. Google Drive.
2. OneDrive.
3. Dropbox.
4. WebDAV.
5. S3-compatible storage.
6. Supabase managed-cloud adapter for the paid service.

Use supported OAuth flows, narrow provider permissions and OS secure storage for refresh tokens. Never request or store a provider account password.

For Google Drive, do not use appDataFolder as the only durable backup location: Google documents that uninstalling the app from Drive deletes that folder. Prefer a clearly named, user-visible Dayfold folder for durable backups; use hidden app-specific storage only for suitable disposable configuration/cache data.

## 13. Managed-cloud boundary (future paid service)

The managed-cloud adapter is separate from BYOC adapters. It is activated only for users with a valid managed-cloud entitlement.

### Managed-service responsibilities

- User authentication.
- Subscription entitlement verification.
- Encrypted operation/object storage.
- Device registration and revocation.
- Sync coordination/notifications.
- Encrypted snapshot storage and retention.
- Quotas, service health and abuse protection.

### Security boundary

- Supabase service-role credentials stay only in trusted server-side functions/secrets.
- Client applications use publishable/anon credentials and authenticated sessions where applicable.
- Row Level Security must restrict every user-owned record and object.
- Server-side functions must validate user identity, vault ownership, device registration and paid entitlement.
- Supabase must never receive the plaintext master key or plaintext journal content.
- Account deletion and subscription cancellation policies must be documented before launch; users must be able to export their vault.

## 14. Proposed repository structure

```text
dayfold/
├── android/
├── linux/
├── windows/
├── assets/
│   ├── fonts/
│   ├── icons/
│   └── images/
├── lib/
│   ├── main.dart
│   ├── app/
│   │   ├── app.dart
│   │   ├── router.dart
│   │   └── theme/
│   ├── core/
│   │   ├── database/
│   │   ├── crypto/
│   │   ├── vault/
│   │   ├── secure_storage/
│   │   ├── sync/
│   │   ├── backup/
│   │   ├── cloud/
│   │   │   ├── contracts/
│   │   │   └── providers/
│   │   └── diagnostics/
│   ├── features/
│   │   ├── onboarding/
│   │   ├── vault_unlock/
│   │   ├── journal/
│   │   ├── editor/
│   │   ├── calendar/
│   │   ├── search/
│   │   ├── tags/
│   │   ├── attachments/
│   │   ├── cloud_settings/
│   │   └── preferences/
│   └── shared/
│       ├── widgets/
│       └── models/
├── managed-cloud/
│   └── supabase/
│       ├── migrations/
│       ├── functions/
│       └── tests/
├── test/
│   ├── unit/
│   ├── integration/
│   ├── sync/
│   ├── security/
│   └── fixtures/
├── docs/
│   ├── PROJECT_SPEC.md
│   ├── ARCHITECTURE.md
│   ├── SECURITY.md
│   ├── VAULT_FORMAT.md
│   ├── SYNC_PROTOCOL.md
│   ├── BACKUP_PROTOCOL.md
│   ├── DATABASE_SCHEMA.md
│   ├── PROVIDER_ADAPTERS.md
│   ├── THREAT_MODEL.md
│   └── ROADMAP.md
├── distribution/
│   ├── android/
│   ├── linux/
│   └── windows/
├── .github/
│   └── workflows/
├── analysis_options.yaml
├── pubspec.yaml
└── README.md
```

The managed-cloud directory is isolated. The main Flutter application must not require Supabase packages to build or run in local-only and BYOC modes.

## 15. UI and navigation scope

### Main areas

- Today: recent entries and quick-write action.
- Journal: entry list and reading view.
- Calendar: browse by date.
- Search: full-text search over local decrypted content.
- Cloud: provider connection, sync status, backup history and device list.
- Settings: vault security, appearance, export/import and application preferences.

### Editor priorities

- Fast launch into writing.
- Autosave with visible saved/draft state.
- Comfortable typography and line length.
- Keyboard-first desktop editing.
- Touch-friendly mobile editing.
- No network request in the critical save path.

### Desktop layout

Use a responsive three-pane layout when there is enough width: navigation, entry list and editor/reader. Collapse gracefully to a two-pane or single-pane layout at smaller widths.

### Mobile layout

Use compact clear navigation, a prominent new-entry action and a distraction-free full-screen editor.

## 16. Quality, privacy and release requirements

### Data safety tests

- Kill the app during an edit; previously committed data remains.
- Restart the app offline; all local entries remain readable after vault unlock.
- Attempt to open the database without a key; content is not readable.
- Verify the encrypted SQLite cipher is present in release builds on every platform.
- Corrupt an encrypted object; authentication fails and the app does not apply it.
- Interrupt an upload; retry does not create a duplicate logical operation.
- Edit the same entry offline on two devices; both branches survive sync.
- Restore a backup to a clean installation and compare entry/attachment counts and integrity.
- Lose access to a provider temporarily; local writing remains unaffected.
- Revoke provider authorisation; the app reports the state and keeps local data.

### Privacy tests

- No plaintext entry content in logs, analytics, crash reports or cloud metadata.
- No secrets in source control or release artifacts.
- No Supabase service-role key in the client.
- OAuth tokens are held in OS secure storage.
- Permission scopes are documented and minimally sufficient.
- Exports are encrypted by default when intended for cloud transfer; plain exports require a deliberate user action and warning.

### Performance and UX

- Journal list remains responsive with a large local dataset.
- Search runs locally.
- Editor autosave is debounced but commits reliably.
- Expensive encryption, attachment and sync tasks do not block the UI thread.
- Cloud state is visible: local-only, pending, syncing, synced, needs attention or error.

## 17. Development phases

### Phase 0 — Technical proof of concept

1. Scaffold Flutter app for Android, Windows and Linux.
2. Verify Drift database operations on all three targets.
3. Enable SQLite3MultipleCiphers and verify cipher availability at runtime.
4. Generate, store and retrieve a device-wrapped vault key using OS secure storage.
5. Encrypt/decrypt a test journal payload and attachment.
6. Produce a fresh-install recovery test using a recovery envelope.

**Exit criteria:** an encrypted local vault can be created, closed and reopened on all three targets, and a test vault can be recovered on a second device using the recovery mechanism.

### Phase 1 — Offline journal MVP

- Onboarding and vault unlock.
- Entry create/edit/archive/delete.
- Autosave and draft recovery.
- Local search, tags and calendar/history.
- Basic responsive UI.
- Encrypted export/import.

**Exit criteria:** a user can use Dayfold indefinitely without an account or network connection.

### Phase 2 — BYOC foundation and first provider

- Provider contracts.
- OAuth and secure token storage.
- Google Drive adapter.
- Immutable encrypted operations.
- Change discovery and cursor persistence.
- Multi-device recovery and pairing.
- Conflict detection and resolution UI.
- Versioned snapshots and restore.

**Exit criteria:** two devices can synchronise and restore a vault through Google Drive without silent data loss.

### Phase 3 — BYOC provider expansion

- OneDrive.
- Dropbox.
- WebDAV.
- S3-compatible storage.
- Provider-specific reliability tests.

### Phase 4 — Managed cloud service

- Supabase server-side schema, RLS and storage.
- Managed account and device lifecycle.
- Subscription entitlement checks.
- Encrypted managed sync and backups.
- Service quotas, observability and deletion/export flows.

### Phase 5 — Release hardening

- Android APK/AAB.
- Windows EXE installer and portable package.
- Linux DEB.
- Cross-platform CI builds on matching runners.
- Upgrade, migration, recovery and security testing.
- Release documentation and support policy.

## 18. First engineering milestone: acceptance checklist

The first milestone is complete only when all of the following are demonstrated:

- [ ] Flutter application builds for Android, Windows and Linux.
- [ ] One responsive shell runs on each target.
- [ ] Drift can create, read, update and migrate the local database on each target.
- [ ] Release builds use the encrypted SQLite variant.
- [ ] Runtime cipher verification passes on each target.
- [ ] A random vault key is generated securely.
- [ ] Device-specific key material is stored using the platform secure-storage mechanism.
- [ ] A journal test payload can be encrypted and decrypted.
- [ ] A vault recovery envelope can be created and opened in a separate clean test installation.
- [ ] No cloud login or Supabase project is required for the proof of concept.

Do not begin the full cloud sync engine until this milestone passes.

## 19. Open decisions intentionally deferred

- Final logo artwork and font licensing.
- Official reverse-domain application identifiers and publisher identity.
- Exact Android minimum SDK after the pinned Flutter SDK is selected.
- Exact cryptographic cipher suite after package and platform validation.
- Final sync conflict-resolution UX.
- Provider-specific OAuth app registrations and redirect URIs.
- Backup retention defaults and storage quotas.
- Managed-cloud subscription pricing and payment processor.
- macOS release timing.

These are tracked decisions, not reasons to block the offline proof of concept.

## 20. External technical references

- Flutter supported platforms: https://docs.flutter.dev/reference/supported-platforms
- Drift: https://pub.dev/packages/drift
- Drift database encryption: https://github.com/simolus3/drift/blob/develop/docs/content/platforms/encryption.md
- Flutter secure storage: https://pub.dev/packages/flutter_secure_storage
- Fastforge packaging: https://fastforge.dev/docs/packaging
- Google Drive application data folder: https://developers.google.com/workspace/drive/api/guides/appdata

---

**Dayfold engineering principle:** The journal must remain useful without Dayfold-operated servers. Cloud is a choice, not a dependency.
