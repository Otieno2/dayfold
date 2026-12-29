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
`flutter_secure_storage`. Unit tests use an in-memory backend and do not invoke
a native platform channel. A dedicated integration test exercises the
production adapter against the real platform plugin.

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

## Vault session coordinator

`VaultSessionManager` coordinates the recovery and device-key components.

- `createVault` generates the master key, creates the recovery envelope,
  stores the device copy, then activates an in-memory session. It refuses to
  overwrite an existing device key for the same vault ID.
- `unlockWithDeviceKey` opens a session from the existing device-protected
  copy and reports when no copy exists.
- `unlockWithRecovery` validates the recovery passphrase, writes a new
  device-protected copy, and then activates the session. It supports a clean
  installation with an empty device key store.
- `derivePurposeKey` returns only a purpose-specific subkey, not the master
  key. Callers must clear returned key buffers when finished.
- `lock` clears the manager-owned in-memory master-key buffer and leaves both
  the device key and recovery envelope untouched.

The recovery envelope is returned to the caller; this service does not yet
persist or export it. The application must make saving the recovery envelope a
required, verified onboarding step before a new vault is treated as recoverable.

The manager's memory clearing is best-effort only. Dart, the runtime and native
cryptographic code may create copies that this service cannot guarantee to
erase.

## Encrypted database session integration

`VaultDatabaseSession` owns the ordering between the unlocked vault and
`DayfoldDatabase`.

- It derives the existing `database` purpose key from the active vault session.
- It passes a short-lived base64url representation to the database factory and
  clears the derived byte buffer afterward.
- It forces Drift to open the database before publishing it to callers. The
  database setup must select and verify the configured SQLite cipher, set the
  key, and read the encrypted schema.
- It closes the Drift database before calling `VaultSessionManager.lock()`.
- A failed database open locks the manager and does not expose the candidate
  database.
- Device-key and recovery unlock paths both open the same existing database;
  recovery does not create a new empty database.

The application must save and verify the recovery envelope returned during
vault creation before treating the vault as recoverable. The database session
does not persist or export that envelope.

The application must not bypass this service by opening `DayfoldDatabase`
directly from a feature screen. It must also stop outstanding repository work
before requesting a lock. App lifecycle auto-lock, user-facing onboarding,
biometric prompts, key rotation and guaranteed process-wide memory
zeroisation remain outstanding.

The database-key string passed into Drift cannot be explicitly zeroised by Dart.
The underlying database connection also retains its native key state until
closed; this is why database close precedes vault locking.

## Native integration validation

The dedicated `Native secure-storage integration tests` workflow runs the same
integration test against the production plugin on three native targets:

- **Android:** API 35 emulator, using the Android secure-storage implementation.
  The generated manifest is hardened with `android:allowBackup="false"`.
- **Windows:** Windows runner, using the plugin's Windows native implementation
  and runner-user credential store.
- **Linux:** actual Linux desktop app under Xvfb, with a D-Bus session and an
  unlocked GNOME Keyring Secret Service.

The test creates random 32-byte test keys and unique temporary vault IDs. It
uses two adapter instances to verify write/read, checks that separate vault IDs
remain isolated, deletes the test records and clears its in-memory test key
buffers. It never calls `deleteAll()` and does not put production journal data
or credentials into CI.

A successful run will verify that the application can call the native plugin
in these runner environments. Until all three jobs pass, native integration
coverage is pending. Even after they pass, this is not a hardware-backed
security audit: an Android emulator is not a physical handset, the Windows
test uses the hosted runner's user profile, and the Linux test uses an
ephemeral CI keyring. Native database runtime tests on Android and Windows,
plus a physical-device recovery drill, remain separate release acceptance
items.

Do not use this prototype with real private journal content.
