# Device-protected vault key storage

**Status:** Phase 0C implementation increment; not a security audit.

## Purpose

Each authorised installation needs a local copy of the vault master key so it can
open its local encrypted database without asking the user to re-enter the
recovery passphrase every time. The portable recovery envelope remains the
cross-device recovery mechanism. Device key storage and portable recovery are
separate capabilities.

## Implementation boundary

`DeviceVaultKeyStore` depends on the small `SecureKeyValueStore` interface.
Production uses `FlutterSecureKeyValueStore`, an adapter over
`flutter_secure_storage`. Tests use an in-memory backend and never invoke a
native platform channel.

The stored value is a 32-byte random master vault key encoded as canonical
unpadded base64url to fit the plugin's string API. Base64 is not encryption.
Confidentiality and integrity are provided by the platform plugin implementation.
The namespace includes a format version and an opaque vault ID; it does not
contain a title, email address or other user-identifying metadata.

The adapter validates vault IDs and key lengths, rejects malformed stored
values, and lets native secure-storage errors propagate. It has no plaintext
file, shared-preferences or environment-variable fallback.

## Platform dependencies

- **Android:** `flutter_secure_storage` 11.2.0 defaults to RSA-OAEP key
  wrapping and AES-GCM storage encryption. Android API 23 is the plugin minimum.
  The generated application manifest must set `android:allowBackup="false"`
  so Android backup cannot copy device-bound encrypted preferences without the
  corresponding Keystore material.
- **Windows:** the plugin stores encrypted values in the application support
  directory and protects the encryption key through Windows Credential
  Manager. Its Windows build requires the C++ ATL components from Visual Studio
  Build Tools.
- **Linux:** the plugin uses libsecret and the desktop Secret Service. Runtime
  requires both the libsecret library and a running Secret Service provider
  (for example GNOME Keyring or KDE Wallet). If that service is unavailable,
  the vault key must not be written to an alternative plaintext location.

References:
- [flutter_secure_storage package](https://pub.dev/packages/flutter_secure_storage)
- [Linux implementation requirements](https://pub.dev/documentation/flutter_secure_storage_linux/latest/)
- [Windows implementation details](https://pub.dev/documentation/flutter_secure_storage_windows/latest/)

## Lifecycle rules

1. Generate the master key with the cryptography service.
2. Create and verify a recovery envelope before treating a new vault as
   recoverable.
3. Store the device copy through `DeviceVaultKeyStore`.
4. Derive the database key from the master key using the existing
   `database` purpose label.
5. On a fresh installation, recover the master key from the recovery envelope,
   then store a new device-local copy.
6. Locking must clear active in-memory key material. Removing a device key is a
   separate action and must not delete the encrypted database or recovery
   envelope.

The current increment implements only the storage adapter and its input/output
validation. It does not yet provide user-facing create/unlock/lock flows,
biometric prompts, key rotation, memory-zeroisation guarantees or fresh-device
recovery acceptance tests.

## Validation still required

The CI test suite verifies the adapter contract using an in-memory backend.
Native integration tests must still write, read and delete a test key on actual
Android, Windows and Linux hosts. Linux CI must include a Secret Service
provider; a successful compile alone does not prove that a desktop keyring is
available. Do not use this prototype with real private journal content.
