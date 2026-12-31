# Draft cloud-sync implementation plan

**Status:** Draft for engineering review
**Scope:** Optional bring-your-own-cloud (BYOC) synchronization for Dayfold. This plan preserves local-only operation and treats encrypted backup as a separate feature.

## Goal and non-goals

Allow a user to pair devices through storage they control and distribute encrypted journal changes between those devices. A local save must succeed without network access. A cloud provider must never receive plaintext journal content or the unwrapped vault key. Concurrent edits must remain recoverable until the user resolves them. [Project specification](../PROJECT_SPEC.md#synchronisation-protocol) [Security requirements](../SECURITY.md#cloud-and-synchronisation)

This phase does not add a Dayfold account, require Supabase, synchronize SQLite database files, select conflict winners by timestamps, or treat a sync replica as a backup. Supabase remains a later managed-cloud adapter isolated from local-only and BYOC operation. [Roadmap](../ROADMAP.md)

## Current implementation and blockers

The current schema has mutable `journal_entries` rows with ciphertext, timestamps, an integer revision, and deletion state. Repository updates replace the encrypted payload. Deletion flips a flag. There is no immutable operation log, transactional outbox, device identity, cursor, provider contract, or conflict table. [Database](../../lib/core/database/dayfold_database.dart) [Repository](../../lib/core/journal/encrypted_journal_repository.dart)

The existing key derivation separates `database`, `entries`, `attachments`, and `backups`; sync operations need their own purpose and format version. `LocalVaultController` owns one local profile/database and constructs the repository. Introduce sync services at the application/domain layer rather than adding provider calls to screens. [Recovery service](../../lib/core/vault/vault_recovery_service.dart) [Local vault controller](../../lib/core/vault/local_vault_controller.dart)

Phase 0 still has native encrypted-database runtime and clean-install recovery acceptance work. Complete those gates before shipping cloud sync. Phase 1 still lists autosave/draft recovery, search, tags, calendar, export/import, database backup/restore, and offline acceptance as remaining local-MVP work. Sync development can begin with protocol prototypes, but provider rollout should wait for the local foundation and migration strategy. [Roadmap](../ROADMAP.md) [Local MVP](../LOCAL_JOURNAL_MVP.md)

## Target architecture

Keep the encrypted local Drift database as the device’s source of truth. Add an immutable operation log. Each successful content mutation and its outgoing operation commit atomically in one database transaction. A background or foreground `SyncCoordinator` reads the durable outbox after local commit; network latency never blocks the editor’s save path.

Separate protocol logic from provider APIs:

- `SyncCoordinator`: schedules local batch work, reports sync state, retries transient failures, and never handles widgets directly.
- `OperationRepository`: creates, validates, deduplicates, applies, and resolves operation records.
- `CloudObjectStore`: connects, disconnects, writes, reads, and lists opaque objects.
- `RemoteChangeSource`: discovers remote changes through provider feeds or listing/cursor mechanisms.
- Provider adapters: implement the two cloud contracts without deciding journal merge semantics.
- `ConflictResolver`: retains competing branches and creates a resolution operation after user action.

The project specification already proposes provider-independent object-store and change-source interfaces. Keep credentials inside platform secure storage and allow local journal use when a provider is disconnected or unavailable. [Cloud-provider abstraction](../PROJECT_SPEC.md#cloud-provider-abstraction)

## Local schema and write-path changes

Add a Drift migration with the following logical tables. Exact names can follow project conventions.

| Table | Required role |
|---|---|
| `sync_devices` | Stable random device ID and next per-device sequence; no user-identifying device label in remote metadata by default |
| `sync_operations` | Immutable operation ID, opaque entity ID, authenticated header, ciphertext, causal parents, local apply/upload status |
| `sync_cursors` | Provider and vault scoped change cursor, committed only after remote operations are safely applied |
| `sync_state` | Retry/backoff and user-visible status without journal content or secrets |
| `entry_conflicts` | Competing encrypted versions and causal lineage retained until a resolution event |

Change create, update, and delete operations so a single Drift transaction updates the materialized journal state and appends an immutable operation. Use compare-and-set parent revisions locally so a stale editor cannot overwrite newer local content silently. If a transaction fails, neither the visible entry change nor its outbox operation should partially commit.

For existing v1 vaults, create an idempotent baseline migration. Convert each current live row to a baseline create/update operation. Convert every soft-deleted row to a tombstone. Preserve existing entry IDs and timestamps. Record the migration version so a crash or retry cannot duplicate baseline operations. Rollback must leave the old database readable.

## Operation envelope and cryptographic rules

Each remote object is immutable and identified by a random operation ID. Candidate clear header fields are limited to what providers and devices need to route and deduplicate: protocol version, key version, opaque vault and device IDs, per-device sequence, opaque entity ID, random operation ID, and causal parent IDs. Authenticate a canonical encoding of every clear header field as associated data.

Encrypt operation type and all user-semantic data in the payload. That includes entry title/body, tags, mood, user-visible timestamps, attachment names, and content-bearing metadata. Avoid readable filenames and titles in provider object paths, custom metadata, logs, and diagnostic messages. Provider object names should be opaque. Encryption does not hide object size or the existence/timing of writes; document accepted metadata leakage before release.

Add a dedicated versioned `sync-operations` key derivation purpose. Do not reuse the entry, database, or backup key. Never upload the master key, a device key, or provider tokens. Apply authenticated data only after checking supported versions, sizes, canonical encoding, vault identity, and AEAD authentication. [Key lifecycle requirements](../SECURITY.md#key-lifecycle) [Cloud privacy requirements](../SECURITY.md#cloud-and-synchronisation)

## Causality, deduplication, and conflict behavior

Use a monotonically increasing sequence per stable random device ID and causal parent operation IDs. Provider timestamps and device wall clocks are hints for display only. They are not conflict winners.

- **Causally ordered edit:** apply it when its declared parent is the current version.
- **Concurrent edit/edit:** retain both branches and surface a conflict. The resolution is a new operation that names both branches as parents.
- **Delete:** represent it as a tombstone operation. Keep it long enough that stale devices cannot resurrect the entry.
- **Concurrent edit/delete:** retain both the edit and deletion. Define the user-facing resolution policy before provider release; do not silently choose either branch.
- **Duplicate delivery:** deduplicate by operation ID and make uploads idempotent.
- **Out-of-order delivery:** store dependencies until parents arrive or report a recoverable state; do not advance the provider cursor past unapplied changes.

Start with entry-level conflicts because the current encrypted payload treats title and body as one value. Field-level merge is a later protocol revision, not a requirement for the first provider.

## Provider-neutral sync cycle

1. Read a bounded batch of local pending operations.
2. Upload each operation at a stable object identity. Treat a repeated upload as success if the stored bytes match; surface ID collision with different bytes as an integrity error.
3. Request remote changes using the saved cursor or an initial listing.
4. Download objects to temporary memory or a protected staging area. Validate size limits, format, vault ID, key version, AEAD header, and ciphertext authentication.
5. In one local transaction, deduplicate and apply causally-ready operations, retain conflict branches, and persist the cursor only after the whole corresponding batch is safely applied.
6. Update local sync state and retry transient provider failures with bounded exponential backoff and jitter.

Support manual sync first. Background synchronization is best-effort and must not be required for durability. Show offline, pending, syncing, synced, needs-attention, and error states honestly.

## Delivery phases

| Phase | Deliverable | Exit gate |
|---|---|---|
| 0. Foundation | Finish native database/runtime checks, clean-install recovery, offline acceptance; write threat model and protocol decision record | Current vault can be created, closed, reopened, and recovered on supported platforms; local data remains available without network |
| 1. Local event model | Schema migration, stable device ID, immutable operations, atomic outbox writes, idempotent baseline migration | Existing v1 vaults migrate without data loss; simulated crash never separates a local mutation from its operation |
| 2. Protocol core | Envelope codec, key purpose, validation, causal apply, cursors, fake object store/change source | Deterministic tests pass for retries, duplication, reordering, malformed data, partial batches, and cursor rollback |
| 3. Conflict UX | Conflict list/detail, retained source versions, new resolution operation, delete/edit policy | Concurrent branches remain readable and survive restart; resolution never mutates away the original branches |
| 4. First BYOC adapter | OAuth/PKCE, narrow provider scope, Secret Service token storage, user-visible Dayfold folder, manual Google Drive sync | Two clean devices recover the same vault and converge on encrypted operations without a Dayfold account; provider outage leaves local read/write intact |
| 5. Independent backup | Encrypted versioned snapshots, manifest, verification, retention, restore preview and confirmation | Restore from a verified snapshot to a clean install; sync tombstones do not delete historical snapshots |
| 6. Provider expansion | OneDrive, Dropbox, WebDAV, and S3 adapters using common contract tests | Each adapter passes the same provider-independent suite and documents provider limitations |
| 7. Managed cloud | Separate Supabase adapter and paid-service boundary | BYOC/local code paths remain independent of managed auth, entitlement, and service availability |

The provider order and separation of sync and backup follow the current project roadmap and specification. [Roadmap](../ROADMAP.md) [Protocol specification](../PROJECT_SPEC.md#synchronisation-protocol) [Backup specification](../PROJECT_SPEC.md#backup-and-restore-protocol)

## Security and failure tests

Before the first adapter ships, require automated checks for:

- A local save succeeding when the provider is offline, revoked, slow, or out of quota.
- A process exit between local commit and upload, and between download and cursor commit.
- Idempotent repeated uploads and duplicate feed notifications.
- Missing parents, stale cursors, out-of-order batches, sequence gaps, and replayed tombstones.
- Wrong key, tampered header, tampered ciphertext, truncated object, oversized object, unknown version, wrong vault ID, and non-canonical encoding.
- Concurrent edit/edit and edit/delete on two offline devices, followed by sync in both orders and app restarts.
- No plaintext title, body, tags, mood, filename, recovery secret, key, or token in uploaded bytes outside ciphertext, object names, provider metadata, logs, or diagnostics.
- Token storage through native OS secure storage and disconnect/revocation without deleting local journal data.
- v1 migration preserving live and deleted entries, plus rollback after injected failure.
- Backup verification and clean-install restore independent of ordinary sync.

Use fake-provider tests on every change and run each native adapter’s storage and UI integration tests in CI. Do not describe sync or backup as production-ready until the conflict, recovery, provider-revocation, and restore gates pass. [Security test requirements](../SECURITY.md#required-security-tests)

## Decisions required before protocol freeze

1. **Causal representation:** per-device sequence plus operation parents is the proposed baseline. Decide whether the protocol needs a full causal frontier and how it compacts history.
2. **Deletion retention:** define tombstone retention and safe garbage collection when an offline device may return much later.
3. **Device revocation:** BYOC has no Dayfold server to stop an already-authorized device from reading copied ciphertext. Define user expectations and any re-key/re-encryption procedure.
4. **Recovery-envelope sharing:** decide whether users manually provide the recovery envelope on each new device or choose to copy it into BYOC storage. Explain offline passphrase guessing risk if it is stored remotely.
5. **Metadata budget:** approve which opaque IDs, sequence values, parent links, object sizes, and approximate activity patterns are visible to a provider.
6. **Provider folder lifecycle:** specify account switching, multiple vaults, external object deletion, provider quota errors, and whether disconnect leaves remote ciphertext untouched.
7. **Rotation and compaction:** define how key/format rotation creates new operations or snapshots before allowing long-lived synced vaults.

Record decisions in a versioned protocol document and add compatibility tests before changing the wire format.
