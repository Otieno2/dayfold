import 'dart:typed_data';

import 'device_vault_key_store.dart';
import 'vault_recovery_service.dart';

/// Coordinates the in-memory vault session with device storage and recovery.
///
/// It never exposes the master vault key to callers. Callers request
/// purpose-specific subkeys instead, such as the database key. Locking clears
/// the manager-owned in-memory key buffer on a best-effort basis; Dart and
/// native cryptographic implementations may have made other copies.
final class VaultSessionManager {
  VaultSessionManager({
    required VaultRecoveryService recoveryService,
    required DeviceVaultKeyStore deviceKeyStore,
  }) : this._(recoveryService, deviceKeyStore);

  VaultSessionManager._(this._recoveryService, this._deviceKeyStore);

  final VaultRecoveryService _recoveryService;
  final DeviceVaultKeyStore _deviceKeyStore;

  Uint8List? _masterVaultKey;
  String? _vaultId;
  bool _lifecycleOperationRunning = false;

  bool get isUnlocked => _masterVaultKey != null;

  /// The opaque identifier for the active vault, or null while locked.
  String? get activeVaultId => _vaultId;

  /// Creates a vault, creates its portable recovery envelope, and stores its
  /// device-protected master key before opening the in-memory session.
  ///
  /// An existing device key for [vaultId] is never silently overwritten.
  /// Persist or export the returned envelope before treating the vault as
  /// recoverable. If secure storage fails, this manager remains locked.
  Future<VaultRecoveryEnvelope> createVault({
    required String vaultId,
    required String recoveryPassphrase,
  }) {
    return _runWhileLocked<VaultRecoveryEnvelope>(() async {
      final Uint8List? existing = await _deviceKeyStore.readMasterKey(
        vaultId: vaultId,
      );
      if (existing != null) {
        _clear(existing);
        throw StateError(
          'A device key already exists for this vault. Recover or unlock it '
          'instead of creating a replacement.',
        );
      }

      final Uint8List masterKey = await _recoveryService.createVaultKey();
      try {
        final VaultRecoveryEnvelope envelope = await _recoveryService
            .createRecoveryEnvelope(
              vaultId: vaultId,
              vaultKey: masterKey,
              recoveryPassphrase: recoveryPassphrase,
            );

        await _deviceKeyStore.writeMasterKey(
          vaultId: vaultId,
          masterKey: masterKey,
        );
        _activate(vaultId: vaultId, masterKey: masterKey);
        return envelope;
      } finally {
        _clear(masterKey);
      }
    });
  }

  /// Opens an existing vault using this installation's protected key copy.
  ///
  /// Returns false when no key exists for [vaultId]. Malformed storage values
  /// and platform key-store failures propagate; they are not treated as an
  /// empty vault and never trigger a plaintext fallback.
  Future<bool> unlockWithDeviceKey({required String vaultId}) {
    return _runWhileLocked<bool>(() async {
      final Uint8List? masterKey = await _deviceKeyStore.readMasterKey(
        vaultId: vaultId,
      );
      if (masterKey == null) {
        return false;
      }

      try {
        _activate(vaultId: vaultId, masterKey: masterKey);
        return true;
      } finally {
        _clear(masterKey);
      }
    });
  }

  /// Recovers a vault on this or a fresh installation.
  ///
  /// The passphrase is used only for this recovery operation. Once the
  /// recovered key has been written to device-protected storage, the manager
  /// opens a session. If writing to secure storage fails, no session is
  /// activated and the recovered temporary key buffer is cleared.
  Future<void> unlockWithRecovery({
    required VaultRecoveryEnvelope envelope,
    required String recoveryPassphrase,
  }) {
    return _runWhileLocked<void>(() async {
      final Uint8List masterKey = await _recoveryService.recoverVaultKey(
        envelope: envelope,
        recoveryPassphrase: recoveryPassphrase,
      );

      try {
        await _deviceKeyStore.writeMasterKey(
          vaultId: envelope.vaultId,
          masterKey: masterKey,
        );
        _activate(vaultId: envelope.vaultId, masterKey: masterKey);
      } finally {
        _clear(masterKey);
      }
    });
  }

  /// Derives a subsystem key without returning the master vault key.
  ///
  /// The returned key is owned by the caller and must be cleared when no
  /// longer needed. This method takes a short-lived copy so [lock] can clear
  /// the manager's key buffer while a derivation is in progress.
  Future<Uint8List> derivePurposeKey({required String purpose}) async {
    final Uint8List? activeKey = _masterVaultKey;
    final String? vaultId = _vaultId;
    if (activeKey == null || vaultId == null) {
      throw StateError('Unlock a vault before deriving a purpose key.');
    }

    final Uint8List snapshot = Uint8List.fromList(activeKey);
    try {
      return await _recoveryService.derivePurposeKey(
        vaultKey: snapshot,
        vaultId: vaultId,
        purpose: purpose,
      );
    } finally {
      _clear(snapshot);
    }
  }

  /// Locks the active vault and clears the manager-owned key buffer.
  ///
  /// The device-protected key and portable recovery envelope remain available.
  /// This is best-effort memory clearing, not a guarantee of process-wide
  /// zeroisation.
  void lock() {
    if (_lifecycleOperationRunning) {
      throw StateError(
        'Cannot lock while a vault creation or unlock operation is running.',
      );
    }

    final Uint8List? key = _masterVaultKey;
    if (key != null) {
      _clear(key);
    }
    _masterVaultKey = null;
    _vaultId = null;
  }

  Future<T> _runWhileLocked<T>(Future<T> Function() operation) async {
    if (_lifecycleOperationRunning) {
      throw StateError('Another vault lifecycle operation is already running.');
    }
    if (isUnlocked) {
      throw StateError('Lock the active vault before changing vault sessions.');
    }

    _lifecycleOperationRunning = true;
    try {
      return await operation();
    } finally {
      _lifecycleOperationRunning = false;
    }
  }

  void _activate({required String vaultId, required List<int> masterKey}) {
    if (masterKey.length != DeviceVaultKeyStore.masterKeyLength) {
      throw const FormatException(
        'The master vault key has an invalid length.',
      );
    }
    _masterVaultKey = Uint8List.fromList(masterKey);
    _vaultId = vaultId;
  }

  static void _clear(Uint8List bytes) {
    bytes.fillRange(0, bytes.length, 0);
  }
}
