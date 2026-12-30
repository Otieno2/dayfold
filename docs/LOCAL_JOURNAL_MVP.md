# Local journal MVP — current implementation

**Status:** first functional slice, subject to CI and platform verification  
**Scope:** local-only journal; no account, cloud provider or Supabase dependency

## First launch

1. Start Dayfold. The app creates an application-support directory and checks for a local vault profile.
2. On a new installation, enter and confirm a recovery passphrase of at least 12 characters.
3. Save the generated Dayfold recovery JSON file to a location you control.
4. After the key file has been saved, Dayfold opens the encrypted local journal database.
5. Use **New entry** to write an entry. Select **Save** to commit it locally.

The passphrase is not stored by Dayfold. Losing the passphrase and every unlocked device can make the vault key unrecoverable.

## Available interactions

- Create a local vault.
- Save the encrypted recovery-key envelope.
- Unlock the existing vault through the device's OS secure-storage integration.
- Import a recovery-key envelope and unlock its vault.
- Create, list, edit and soft-delete journal entries.
- Lock the vault; the database is closed before the in-memory vault session is cleared.
- Reopen the same local encrypted database after a device unlock.

Entry changes are committed when the user selects **Save**. There is no autosave or crash-recovery draft yet.

## Local storage layout

The application uses the platform application-support directory, with a Dayfold subdirectory:

- `vault-profile.json`: opaque vault identifier, the encrypted recovery envelope and a flag recording whether the user exported the recovery file.
- `journal.db`: encrypted SQLite database using SQLite3MultipleCiphers.
- Device-local master-key material: platform secure storage (Android Keystore-backed storage, Windows native credential protection, or Linux Secret Service).

The profile file contains no plaintext master key or recovery passphrase. The journal table stores opaque entry IDs, timestamps, revision/deletion metadata and an encrypted payload. Titles and bodies are encrypted together with XChaCha20-Poly1305. The envelope carries its format version, nonce, ciphertext and authentication tag; the opaque entry ID is authenticated as associated data.

## Recovery-key limitation

The JSON recovery file contains the wrapped master vault key. **It does not contain the journal database or journal entries.**

A recovery file can restore access to an existing matching encrypted database. On a clean installation where that database is absent, importing the recovery file creates an empty local database. Encrypted database backup, export/import and multi-device restore are separate future work and must not be implied by the key-recovery flow.

## Linux requirements

Linux device-key storage uses Secret Service through libsecret. A Secret Service provider (for example, an unlocked GNOME Keyring session) must be running. If it is unavailable, Dayfold reports the problem and does not fall back to writing the key in plaintext.

The DEB declares GTK and libsecret runtime dependencies. A user session still needs a working Secret Service provider.

## Not yet implemented

- Autosave and draft recovery.
- Search, tags, calendar/history browsing and attachments.
- Trash/restore UI.
- Encrypted journal database backup and import.
- BYOC storage, synchronisation and conflict resolution.
- Managed cloud service.
- Independent application and cryptographic security review.

Do not use the current prototype as the sole store for irreplaceable or highly sensitive journal content.
