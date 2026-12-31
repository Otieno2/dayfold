# Local encryption and Linux Secret Service architecture

Dayfold uses two local encryption layers. XChaCha20-Poly1305 encrypts each journal title and body before they enter Drift, while SQLite3MultipleCiphers encrypts the SQLite database file. A random vault key stays in process memory while unlocked and has a device-local copy stored through the operating system credential service. On Linux, `flutter_secure_storage` reaches a Secret Service provider through libsecret and D-Bus. If the service is unavailable, Dayfold fails closed rather than writing vault keys to a plaintext file. [Implementation: `vault_recovery_service.dart`](../lib/core/vault/vault_recovery_service.dart), [`encrypted_journal_repository.dart`](../lib/core/journal/encrypted_journal_repository.dart), [`device_vault_key_store.dart`](../lib/core/vault/device_vault_key_store.dart), [`vault_database_session.dart`](../lib/core/vault/vault_database_session.dart)

![Dayfold local encryption and Linux Secret Service architecture](images/local-encryption-secret-service.png)

The editable diagram source is [`local-encryption-secret-service.mmd`](diagrams/local-encryption-secret-service.mmd).

## Components and trust boundaries

| Component | Responsibility | Stored or handled material |
|---|---|---|
| `LocalVaultController` | Owns the local profile, vault startup states, recovery export, lock/unlock, and journal repository lifetime | Vault ID, wrapped recovery envelope, state flags; no plaintext recovery passphrase |
| `VaultSessionManager` | Creates and recovers a master key, stores a device copy, derives purpose keys, and clears owned buffers on lock | Master key while unlocked and purpose-derived keys |
| `DeviceVaultKeyStore` | Validates and serializes one device-local vault-key value through a key-value port | Base64url transport representation of the 32-byte master key |
| `FlutterSecureKeyValueStore` | Adapts the `flutter_secure_storage` plugin to the key-value port | Delegated to the platform plugin; no file fallback |
| Linux Secret Service | Stores and retrieves the device-local key through libsecret and D-Bus | Credential item protected by the configured Secret Service provider |
| `VaultDatabaseSession` | Opens the keyed Drift database only after database setup succeeds; closes it before session lock | Derived database key and database handle |
| `EncryptedJournalRepository` | Validates, encrypts, decrypts, and maps journal rows | Clear title/body only in process during active operations; encrypted entry envelope in Drift |
| Drift / SQLite3MultipleCiphers | Stores entry rows and applies the configured database cipher | Encrypted `journal.db` under the application support directory |

The Linux adapter depends on the Secret Service D-Bus API. GNOME Keyring is the provider used in the Linux integration-test workflow. Other compatible providers may work, but Dayfold reports errors from the platform adapter instead of silently changing storage security. [Adapter implementation](../lib/core/vault/device_vault_key_store.dart) [Native test workflow](../.github/workflows/native-secure-storage.yml)

## Key hierarchy and recovery

### Master key and device-local copy

Vault creation generates a cryptographically random 32-byte master key. `VaultSessionManager` creates a recovery envelope before writing the key to device secure storage. The storage key is namespaced by vault ID. The stored value is base64url because the plugin accepts strings; base64 provides no confidentiality by itself. The operating-system credential service provides the protection. [Key store](../lib/core/vault/device_vault_key_store.dart) [Session manager](../lib/core/vault/vault_session_manager.dart)

### Recovery envelope

Recovery format version 1 wraps the master key with XChaCha20-Poly1305. Argon2id derives the 32-byte wrapping key from the user’s recovery passphrase. The v1 parameters are fixed at 19 MiB of memory, two iterations, and parallelism one. Each envelope carries a 16-byte salt, 24-byte nonce, 32-byte encrypted master-key payload, and 16-byte authentication tag. The vault ID is included in the derivation context and authenticated associated data. The parser rejects unsupported versions, algorithms, parameter values, malformed encodings, and incorrect field lengths before expensive derivation. [Recovery service](../lib/core/vault/vault_recovery_service.dart)

The profile stores the versioned recovery envelope and an export-state flag. The user-selected recovery file contains the same wrapped key material. It does not contain the journal database or journal entries. Restoring the key on a clean installation without a data backup therefore produces an empty journal. [Controller](../lib/core/vault/local_vault_controller.dart) [Local MVP status](LOCAL_JOURNAL_MVP.md)

### Purpose-separated keys

HKDF-SHA256 derives independent 32-byte keys from the master key. The derivation context includes the vault ID and purpose string. Current purposes are `database`, `entries`, `attachments`, and `backups`. The code allow-lists purposes to prevent accidental reuse across subsystems. A future sync protocol needs a separately named and versioned operation key; it must not reuse the entry or backup key. [Recovery service](../lib/core/vault/vault_recovery_service.dart)

## Journal entry encryption

Before a write, the repository validates title and body limits, encodes both fields in a UTF-8 JSON payload, and encrypts the payload with XChaCha20-Poly1305 using the `entries` key. The entry ID is associated data, binding ciphertext to that row identity. The serialized envelope contains a format version, cipher name, nonce, ciphertext, and authentication tag. The row stores that envelope as a BLOB. Reads validate the envelope version, cipher, base64url form, nonce size, and tag size. They authenticate and decrypt before parsing the title and body strings. [Repository](../lib/core/journal/encrypted_journal_repository.dart)

The entry envelope authenticates the entry ID. Row timestamps, integer revision, and deletion state are not included in that application-layer envelope. The database cipher protects the local database at rest. Any future cloud protocol must authenticate every remote header field that influences routing, ordering, or conflict resolution instead of relying on the local database cipher.

The repository clears its transient UTF-8 payload and derived entry-key buffer after encryption and decryption. This is best-effort memory hygiene; Dart, plugin, native database, and cryptography-library copies cannot be guaranteed to be zeroized by the application. [Repository](../lib/core/journal/encrypted_journal_repository.dart) [Session manager](../lib/core/vault/vault_session_manager.dart)

## Encrypted database opening and lock order

The vault session derives the `database` key and serializes it as base64url for Drift’s SQLite connection. `DayfoldDatabase` configures SQLite3MultipleCiphers to use `chacha20` and sets the key before schema access. `VaultDatabaseSession` forces a database read to trigger the lazy setup and checks that the keyed database opens before exposing it to the app. On lock, it closes Drift first and then locks the vault session. Failed opens close the candidate database and lock the vault before returning the error. [Database](../lib/core/database/dayfold_database.dart) [Database session](../lib/core/vault/vault_database_session.dart)

The profile and encrypted journal database live under `<application-support>/Dayfold/`. The profile includes the recovery envelope and onboarding state. The device master-key copy is held separately by the Secret Service provider. The recovery file is user-selected and may live outside the application support directory.

## Linux Secret Service behavior

The production call chain is:

1. `DeviceVaultKeyStore` validates the vault ID and 32-byte key, then encodes the key as unpadded base64url for the plugin string API.
2. `FlutterSecureKeyValueStore` calls `flutter_secure_storage` to read, write, or delete the item.
3. The Linux plugin uses libsecret to communicate with `org.freedesktop.secrets` over the user D-Bus session.
4. A Secret Service provider, such as GNOME Keyring, stores or returns the credential.
5. Dayfold decodes and validates the returned value before using it to unlock the vault.

Missing service, unavailable or locked keyring, malformed item data, and provider errors do not trigger a plaintext fallback. The controller maps keyring-related failures to a message asking the user to unlock or start the Linux keyring. Local journal data remains on disk; Dayfold does not delete it when key storage is unavailable. [Storage adapter](../lib/core/vault/device_vault_key_store.dart) [Controller error mapping](../lib/core/vault/local_vault_controller.dart)

## Test coverage and remaining assurance work

The normal Flutter test suite covers encrypted repository reads and writes, database close/reopen, key recovery, wrong passphrases, and device-key validation. The native Linux secure-storage integration test writes, reads, isolates, and deletes uniquely namespaced key items using the real platform adapter. The Linux journal-flow integration test drives the desktop UI through entry creation, editing, and saving, then locks and reopens the database and verifies the updated title and body. [Journal tests](../test/core/journal/encrypted_journal_repository_test.dart) [Secure-storage integration test](../integration_test/native_secure_storage_test.dart) [Linux journal-flow integration test](../integration_test/linux_journal_flow_test.dart)

These tests validate implementation paths; they are not an independent cryptographic audit. Release work still needs native database runtime checks on supported platforms, recovery drills on clean installs, tampered/truncated/version-mismatch coverage for every encrypted format, migration and key-rotation policy, and an independent security review. The project’s [security requirements](SECURITY.md) and [roadmap](ROADMAP.md) define those release gates.
