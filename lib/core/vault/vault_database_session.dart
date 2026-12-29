import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../database/dayfold_database.dart';
import 'vault_recovery_service.dart';
import 'vault_session_manager.dart';

typedef DayfoldDatabaseFactory =
    DayfoldDatabase Function({required File file, required String databaseKey});

/// Owns the ordering between a vault session and its encrypted local database.
///
/// A database is not made available until Drift has opened it and its setup
/// callback has verified the configured cipher and database key. Locking
/// closes the database before clearing the manager-owned vault key.
final class VaultDatabaseSession {
  VaultDatabaseSession({
    required File databaseFile,
    required VaultSessionManager vaultSession,
    DayfoldDatabaseFactory? databaseFactory,
  }) : this._(
         databaseFile,
         vaultSession,
         databaseFactory ?? _createDatabase,
       );

  VaultDatabaseSession._(
    this._databaseFile,
    this._vaultSession,
    this._databaseFactory,
  );

  final File _databaseFile;
  final VaultSessionManager _vaultSession;
  final DayfoldDatabaseFactory _databaseFactory;

  DayfoldDatabase? _database;
  bool _operationRunning = false;

  bool get isOpen => _database != null;

  String? get activeVaultId => _vaultSession.activeVaultId;

  /// The active database. It is unavailable until encrypted opening succeeds.
  DayfoldDatabase get database {
    final DayfoldDatabase? current = _database;
    if (current == null) {
      throw StateError('Unlock and open a vault before using its database.');
    }
    return current;
  }

  /// Opens the database for a vault that the caller has already created or
  /// unlocked through [VaultSessionManager].
  ///
  /// This separate step intentionally leaves the recovery envelope returned
  /// by createVault available to the caller, so it can be saved and verified
  /// before database opening or later onboarding steps fail.
  Future<void> openForActiveVault() {
    return _runExclusive<void>(() async {
      _requireUnlockedVault();
      try {
        await _openDatabase();
      } catch (_) {
        _vaultSession.lock();
        rethrow;
      }
    });
  }

  /// Unlocks from this device's protected key and opens the encrypted database.
  ///
  /// Returns false only when this device has no key for [vaultId]. Native
  /// secure-storage errors and database authentication failures propagate.
  Future<bool> unlockWithDeviceKey({required String vaultId}) {
    return _runExclusive<bool>(() async {
      final bool unlocked = await _vaultSession.unlockWithDeviceKey(
        vaultId: vaultId,
      );
      if (!unlocked) {
        return false;
      }

      try {
        await _openDatabase();
        return true;
      } catch (_) {
        _vaultSession.lock();
        rethrow;
      }
    });
  }

  /// Recovers a vault key from its portable envelope, stores the new device
  /// copy, then opens the existing encrypted database.
  Future<void> unlockWithRecovery({
    required VaultRecoveryEnvelope envelope,
    required String recoveryPassphrase,
  }) {
    return _runExclusive<void>(() async {
      await _vaultSession.unlockWithRecovery(
        envelope: envelope,
        recoveryPassphrase: recoveryPassphrase,
      );

      try {
        await _openDatabase();
      } catch (_) {
        _vaultSession.lock();
        rethrow;
      }
    });
  }

  /// Closes the encrypted database before locking and clearing the vault key.
  ///
  /// If database close reports an error, the manager is still locked in the
  /// finally block. The close error is propagated so the application can
  /// report that the storage shutdown was not clean.
  Future<void> lock() {
    return _runExclusive<void>(
      () async {
        final DayfoldDatabase? current = _database;
        _database = null;

        try {
          await current?.close();
        } finally {
          if (_vaultSession.isUnlocked) {
            _vaultSession.lock();
          }
        }
      },
      allowOpenDatabase: true,
    );
  }

  Future<void> _openDatabase() async {
    _requireUnlockedVault();

    final Uint8List databaseKeyBytes = await _vaultSession.derivePurposeKey(
      purpose: 'database',
    );
    DayfoldDatabase? candidate;

    try {
      final String databaseKey = base64Url
          .encode(databaseKeyBytes)
          .replaceAll('=', '');
      candidate = _databaseFactory(
        file: _databaseFile,
        databaseKey: databaseKey,
      );

      // Drift opens lazily. This first query forces the executor setup callback
      // to select and verify SQLite3MultipleCiphers, set the key, and read the
      // encrypted schema before the database is exposed to the application.
      await candidate.customSelect('SELECT 1').getSingle();
      _database = candidate;
    } catch (_) {
      if (candidate != null) {
        try {
          await candidate.close();
        } catch (_) {
          // Preserve the original open/authentication error.
        }
      }
      rethrow;
    } finally {
      databaseKeyBytes.fillRange(0, databaseKeyBytes.length, 0);
    }
  }

  void _requireUnlockedVault() {
    if (!_vaultSession.isUnlocked || _vaultSession.activeVaultId == null) {
      throw StateError('Unlock or create a vault before opening its database.');
    }
  }

  Future<T> _runExclusive<T>(
    Future<T> Function() operation, {
    bool allowOpenDatabase = false,
  }) async {
    if (_operationRunning) {
      throw StateError('Another database-session operation is already running.');
    }
    if (isOpen && !allowOpenDatabase) {
      throw StateError(
        'Lock the currently open database before changing vault sessions.',
      );
    }

    _operationRunning = true;
    try {
      return await operation();
    } finally {
      _operationRunning = false;
    }
  }

  static DayfoldDatabase _createDatabase({
    required File file,
    required String databaseKey,
  }) {
    return DayfoldDatabase(file: file, databaseKey: databaseKey);
  }
}
