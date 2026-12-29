# Dayfold — Security and Privacy Requirements

**Status:** Design baseline; not a security audit or implementation claim  
**Parent document:** [Project specification](PROJECT_SPEC.md)

## Security objectives

Protect journal content, titles, moods, tags, attachments, vault keys, recovery material, OAuth tokens and device credentials. Minimise metadata leakage as well as protect content.

## Trust boundaries

- **Device:** application process, local database, attachment directory, OS credential store and device account. Device compromise and physical access while the vault is unlocked remain risks.
- **Personal cloud:** BYOC providers are untrusted for confidentiality and integrity. Treat remote objects and metadata as untrusted input.
- **Managed service:** Supabase may store and coordinate encrypted objects for paid users but must not receive plaintext journal content or vault keys.
- **Supply chain:** dependencies, build runners, signing keys, CI secrets and release artifacts are part of the security boundary.

## Key lifecycle

- Generate a cryptographically random vault master key.
- Derive independent purpose-specific keys with context/domain separation.
- Protect device-local key material using OS secure storage.
- Wrap portable vault key material using a key derived from the recovery passphrase.
- Version the envelope, KDF, parameters and cipher suite.
- Never store a recovery passphrase in plaintext.
- Never send the unwrapped vault key to a storage provider or managed service.
- Keep the recovery passphrase independent of the Dayfold account password.

Explain that loss of every recovery secret and every authorised device can make the vault unrecoverable.

## Cryptographic requirements

- Use maintained cryptographic libraries; do not implement primitives.
- Use authenticated encryption for every private payload.
- Guarantee nonce uniqueness for each key/cipher construction.
- Authenticate format version, key version, object identifier and metadata that affects interpretation.
- Use a password KDF intended for human passwords with calibrated, versioned parameters.
- Use separate derivation contexts for database, entry, attachment, operation and backup keys.
- Test wrong-key, tampered-ciphertext, truncated-object and version-mismatch cases.
- Define key rotation and migration before production data is stored.

Candidate technologies in the project specification require proof-of-concept validation before adoption.

## Local storage

- Explicitly enable the encrypted SQLite build and verify the cipher at runtime.
- Set the database key before any query or schema access.
- Fail closed if the expected cipher is unavailable.
- Keep database, WAL and temporary files in the protected application data directory.
- Encrypt attachment contents independently.
- Never export plaintext temporary files without an explicit user action and warning.

See [Device-protected vault key storage](DEVICE_KEY_STORAGE.md) for the current
platform adapter, native dependencies and known runtime-validation gaps.

## Cloud and synchronisation

- Use opaque remote object IDs and paths.
- Do not upload plaintext content, titles, moods, tag labels, attachment filenames or search terms.
- Encrypt operations and snapshots before upload.
- Authenticate and validate every downloaded object before applying it.
- Treat cloud cursors and timestamps as untrusted.
- Make writes idempotent and detect duplicated operation IDs.
- Preserve concurrent revision branches.
- Use deletion tombstones.
- Keep backup retention separate from ordinary sync deletion.

## OAuth and provider credentials

- Use supported OAuth flows and PKCE where applicable.
- Request narrow provider scopes.
- Never request a provider account password.
- Store refresh/access tokens in OS secure storage.
- Provide disconnect/revocation; local data must remain available.
- Never log tokens or secrets.

## Logging and diagnostics

Operational diagnostics may include error category, opaque operation ID, provider type, retry count and timing. Never log journal titles/body text, mood/tag values, recovery phrases, key material, OAuth tokens, attachment contents or decrypted rows.

## Required security tests

- Cipher availability passes in each release build.
- Database opened without the correct key cannot expose journal content.
- Tampered ciphertext is rejected.
- Wrong recovery passphrase fails without modifying local or cloud data.
- Recovery works on a clean installation.
- Cloud metadata does not reveal private content.
- Tokens do not appear in logs or exports.
- Provider revocation does not delete local data.
- Corrupted backup is rejected before restore.
- Conflicting edits preserve both versions.

## Honest security claims

Do not market Dayfold as "unhackable" or claim that encryption has been audited before independent review. During Phase 0, Dayfold is a development prototype and must not be used for real sensitive journal data.
