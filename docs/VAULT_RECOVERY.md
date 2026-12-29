# Vault recovery envelope — design note

Status: prototype recovery-envelope implementation on `main`; platform device-key storage is being integrated separately.

## Purpose

Dayfold needs a portable way to recover the same vault on a new device without
sending the plaintext master key or the user's recovery passphrase to a cloud
provider. The recovery envelope wraps the random master vault key using a
key derived from a user-held recovery passphrase.

## Format v1

The JSON envelope contains:

- `formatVersion`: fixed at 1.
- `vaultId`: opaque vault identifier.
- `kdf`: Argon2id.
- `kdfMemoryKiB`: 19456 (19 MiB).
- `kdfIterations`: 2.
- `kdfParallelism`: 1.
- `cipher`: XChaCha20-Poly1305.
- `salt`: 16 random bytes, base64url without padding.
- `nonce`: 24 random bytes, base64url without padding.
- `cipherText`: encrypted 32-byte master vault key.
- `mac`: 16-byte authentication tag.

The KDF and cipher parameters are pinned in v1. Parsing remote envelope data
must reject unknown versions, algorithms, costs, lengths and non-canonical
base64url encodings before running Argon2id.

The vault identifier is authenticated as associated data for both Argon2id
and XChaCha20-Poly1305. Copying an envelope to another vault identifier must
not permit recovery.

## Key separation

HKDF-SHA256 derives 32-byte purpose-specific subkeys from the master vault key.
The prototype currently allow-lists the purposes `database`, `entries`,
`attachments` and `backups`. Distinct purpose strings and vault identifiers
produce distinct subkeys.

## Security boundaries

- The recovery passphrase is never serialized or persisted by this component.
- The plaintext master key is not included in the envelope.
- The envelope alone does not reveal the master key.
- Cloud providers receive only the encrypted envelope and encrypted vault data.
- Losing the recovery passphrase and all already-unlocked devices can make the
  vault unrecoverable. The application must explain and confirm this trade-off.
- A recovery phrase is not the managed-cloud account password.
- Database keys remain on each device in operating-system secure storage after
  the vault is unlocked.

## Prototype limitations

This is a cryptographic component proof-of-concept, not a completed vault or
production security review. Before release, Dayfold must:

1. Benchmark Argon2id on lower-end Android, Windows and Linux devices and tune
   parameters without accepting attacker-controlled KDF costs.
2. Move expensive derivation off the UI isolate where platform benchmarks
   show it is necessary.
3. Complete native runtime validation of the platform key-storage abstraction.
4. Integrate the `VaultSessionManager` with the local database and user-facing
   create/unlock/lock flows; define key rotation.
5. Add versioned migration and recovery tests, including corrupted backups.
6. Commission an independent cryptographic and application security review.
7. Test memory handling and avoid unnecessary copies of passphrases and keys.
